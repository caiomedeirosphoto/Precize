import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
#if canImport(Security)
import Security
#endif

/// Mesmo projeto do Firebase usado pelo app web (plano grátis).
enum FirebaseConfig {
    static let apiKey = "AIzaSyCFxE4Yp47gvkGbxdwZCD6b-zOcY62FiG8"
    static let projectId = "precize-2263c"
}

enum NetError: Error, Equatable {
    case offline
    case auth(String)          // código do Firebase Auth (ex.: INVALID_LOGIN_CREDENTIALS)
    case unauthorized
    case conflict              // outro aparelho gravou no meio: tentar de novo
    case notFound
    case accountChanged        // saiu da conta (ou trocou) no meio de uma chamada: descarta a resposta
    case server(Int, String)
}

// MARK: - Sessão guardada no Keychain

struct Session: Codable, Equatable {
    var uid: String
    var email: String
    var refreshToken: String
    var idToken: String = ""
    var expiresAt: Date = .distantPast
}

enum Keychain {
#if canImport(Security)
    private static let service = "com.precize.app.session"

    static func save(_ s: Session) {
        guard let data = try? JSONEncoder().encode(s) else { return }
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: "main"]
        SecItemDelete(q as CFDictionary)
        var add = q
        add[kSecValueData as String] = data
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        SecItemAdd(add as CFDictionary, nil)
    }

    static func load() -> Session? {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: "main",
                                kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne]
        var out: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return nil }
        return try? JSONDecoder().decode(Session.self, from: data)
    }

    static func clear() {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: "main"]
        SecItemDelete(q as CFDictionary)
    }
#else
    static func save(_ s: Session) {}
    static func load() -> Session? { nil }
    static func clear() {}
#endif
}

// MARK: - Login (Firebase Auth REST)

actor AuthClient {
    static let shared = AuthClient()
    private(set) var session: Session?
    private var refreshing: Task<Session, Error>?

    init() { session = Keychain.load() }

    func current() -> Session? { session }

    func signIn(email: String, password: String) async throws -> Session {
        try await account("signInWithPassword", email: email, password: password)
    }

    func signUp(email: String, password: String) async throws -> Session {
        try await account("signUp", email: email, password: password)
    }

    func sendReset(email: String) async throws {
        let url = URL(string: "https://identitytoolkit.googleapis.com/v1/accounts:sendOobCode?key=\(FirebaseConfig.apiKey)")!
        _ = try await Http.json(url, method: "POST", body: .object(["requestType": .string("PASSWORD_RESET"), "email": .string(email)]))
    }

    func signOut() {
        session = nil
        Keychain.clear()
    }

    /// Nome da conta guardado no Firebase Auth (é o mesmo que a web mostra e edita)
    func lookupName() async throws -> String {
        let s = try await token()
        let url = URL(string: "https://identitytoolkit.googleapis.com/v1/accounts:lookup?key=\(FirebaseConfig.apiKey)")!
        let r = try await Http.json(url, method: "POST", body: .object(["idToken": .string(s.idToken)]))
        guard session?.uid == s.uid else { throw NetError.accountChanged }
        return r["users"]?.array?.first?["displayName"]?.string ?? ""
    }

    func updateName(_ nome: String) async throws {
        let s = try await token()
        let url = URL(string: "https://identitytoolkit.googleapis.com/v1/accounts:update?key=\(FirebaseConfig.apiKey)")!
        var body: [String: JSON] = ["idToken": .string(s.idToken), "returnSecureToken": .bool(false)]
        if nome.isEmpty { body["deleteAttribute"] = .array([.string("DISPLAY_NAME")]) } else { body["displayName"] = .string(nome) }
        _ = try await Http.json(url, method: "POST", body: .object(body))
        guard session?.uid == s.uid else { throw NetError.accountChanged }
    }

    private func account(_ op: String, email: String, password: String) async throws -> Session {
        let url = URL(string: "https://identitytoolkit.googleapis.com/v1/accounts:\(op)?key=\(FirebaseConfig.apiKey)")!
        let r = try await Http.json(url, method: "POST", body: .object(["email": .string(email), "password": .string(password), "returnSecureToken": .bool(true)]))
        guard let id = r["idToken"]?.string, let rt = r["refreshToken"]?.string, let uid = r["localId"]?.string else { throw NetError.auth("UNKNOWN") }
        let exp = Double(r["expiresIn"]?.string ?? "3600") ?? 3600
        let s = Session(uid: uid, email: r["email"]?.string ?? email, refreshToken: rt, idToken: id, expiresAt: Date().addingTimeInterval(exp - 120))
        session = s
        Keychain.save(s)
        return s
    }

    /// Token válido para o Firestore; renova sozinho quando está perto de vencer.
    func token(force: Bool = false) async throws -> Session {
        guard let s = session else { throw NetError.unauthorized }
        if !force, !s.idToken.isEmpty, s.expiresAt > Date() { return s }
        if let t = refreshing { return try await t.value }
        let t = Task { () throws -> Session in
            var req = URLRequest(url: URL(string: "https://securetoken.googleapis.com/v1/token?key=\(FirebaseConfig.apiKey)")!)
            req.httpMethod = "POST"
            req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
            let rt = s.refreshToken.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? s.refreshToken
            req.httpBody = "grant_type=refresh_token&refresh_token=\(rt)".data(using: .utf8)
            let r = try await Http.send(req)
            guard let id = r["id_token"]?.string, let nrt = r["refresh_token"]?.string else { throw NetError.unauthorized }
            let exp = Double(r["expires_in"]?.string ?? "3600") ?? 3600
            var ns = s
            ns.idToken = id
            ns.refreshToken = nrt
            ns.expiresAt = Date().addingTimeInterval(exp - 120)
            return ns
        }
        refreshing = t
        defer { refreshing = nil }
        do {
            let ns = try await t.value
            // saiu da conta enquanto renovava: não ressuscita a sessão antiga
            guard session?.uid == ns.uid, session?.refreshToken == s.refreshToken || session?.refreshToken == ns.refreshToken else {
                throw NetError.accountChanged
            }
            session = ns
            Keychain.save(ns)
            return ns
        } catch NetError.auth(let code) where ["TOKEN_EXPIRED", "USER_DISABLED", "USER_NOT_FOUND", "INVALID_REFRESH_TOKEN"].contains(code) {
            // a conta não aceita mais este aparelho: só aqui a sessão acaba de verdade
            if session?.uid == s.uid {
                session = nil
                Keychain.clear()
            }
            throw NetError.unauthorized
        }
    }
}

// MARK: - HTTP

enum Http {
    static let session: URLSession = {
        let c = URLSessionConfiguration.default
        c.timeoutIntervalForRequest = 20
        c.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: c)
    }()

    static func json(_ url: URL, method: String, body: JSON?, token: String? = nil) async throws -> JSON {
        var req = URLRequest(url: url)
        req.httpMethod = method
        if let body {
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = body.data()
        }
        if let token { req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        return try await send(req)
    }

    static func send(_ req: URLRequest) async throws -> JSON {
        let data: Data
        let resp: URLResponse
        do {
            (data, resp) = try await session.data(for: req)
        } catch let e as URLError where e.code == .cancelled {
            throw CancellationError()
        } catch {
            throw NetError.offline
        }
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        let j = JSON.parse(data) ?? .null
        if (200..<300).contains(code) { return j }
        let err = j["error"]
        let msg = err?["message"]?.string ?? ""
        let status = err?["status"]?.string ?? ""
        let isAuth = req.url?.host?.contains("identitytoolkit") == true || req.url?.host?.contains("securetoken") == true
        if isAuth && code != 401 {
            throw NetError.auth(msg.components(separatedBy: " ").first ?? msg)
        }
        if code == 404 { throw NetError.notFound }
        if code == 401 { throw NetError.unauthorized }
        if status == "FAILED_PRECONDITION" || status == "ABORTED" || status == "ALREADY_EXISTS" || code == 409 { throw NetError.conflict }
        // 403 do Firestore é regra de segurança, não sessão vencida: nunca desloga por isso
        throw NetError.server(code, msg)
    }
}

// MARK: - Firestore REST

struct FireDoc {
    var fields: [String: JSON]
    var updateTime: String?
    var id: String
}

enum Firestore {
    static var base: String { "https://firestore.googleapis.com/v1/projects/\(FirebaseConfig.projectId)/databases/(default)/documents" }

    static func url(_ path: String, query: [URLQueryItem] = []) -> URL {
        var c = URLComponents(string: base + "/" + path)!
        if !query.isEmpty { c.queryItems = query }
        return c.url!
    }

    /// Chama o Firestore com o token; se o token venceu no meio, renova e tenta uma vez de novo.
    /// Só fala com os dados de `uid`; se a conta mudou no meio, para na hora.
    static func call(_ path: String, uid: String, method: String = "GET", query: [URLQueryItem] = [], body: JSON? = nil) async throws -> JSON {
        var s = try await AuthClient.shared.token()
        guard s.uid == uid else { throw NetError.accountChanged }
        do {
            return try await Http.json(url(docPath(uid, path), query: query), method: method, body: body, token: s.idToken)
        } catch NetError.unauthorized {
            s = try await AuthClient.shared.token(force: true)
            guard s.uid == uid else { throw NetError.accountChanged }
            return try await Http.json(url(docPath(uid, path), query: query), method: method, body: body, token: s.idToken)
        }
    }

    /// `months/2026-12` → users/{uid}/months/2026-12; `:runQuery` → users/{uid}:runQuery
    static func docPath(_ uid: String, _ path: String) -> String {
        path.hasPrefix(":") ? "users/\(uid)" + path : "users/\(uid)/" + path
    }

    /// Só os meses gravados depois de `since` (consulta simples por um campo: o Firestore indexa sozinho)
    static func changedMonths(since: String, uid: String) async throws -> [FireDoc] {
        let q: JSON = .object(["structuredQuery": .object([
            "from": .array([.object(["collectionId": .string("months")])]),
            "where": .object(["fieldFilter": .object([
                "field": .object(["fieldPath": .string("updatedAt")]),
                "op": .string("GREATER_THAN"),
                "value": .object(["stringValue": .string(since)])
            ])])
        ])])
        let j = try await call(":runQuery", uid: uid, method: "POST", body: q)
        return (j.array ?? []).compactMap { r in r["document"].flatMap { doc($0) } }
    }

    static func get(_ path: String, uid: String) async throws -> FireDoc? {
        do {
            let j = try await call(path, uid: uid)
            return doc(j)
        } catch NetError.notFound {
            return nil
        }
    }

    static func list(_ collection: String, uid: String) async throws -> [FireDoc] {
        var out: [FireDoc] = []
        var token: String?
        repeat {
            var q = [URLQueryItem(name: "pageSize", value: "300")]
            if let token { q.append(URLQueryItem(name: "pageToken", value: token)) }
            let j = try await call(collection, uid: uid, query: q)
            for d in j["documents"]?.array ?? [] { if let fd = doc(d) { out.append(fd) } }
            token = j["nextPageToken"]?.string
        } while token != nil
        return out
    }

    /// Grava o documento inteiro, mas só se ninguém mexeu nele desde `updateTime`
    /// (ou só se ele ainda não existe, quando `updateTime` é nil).
    @discardableResult
    static func set(_ path: String, uid: String, fields: [String: JSON], ifUpdateTime updateTime: String?) async throws -> FireDoc? {
        let q: [URLQueryItem] = updateTime.map { [URLQueryItem(name: "currentDocument.updateTime", value: $0)] }
            ?? [URLQueryItem(name: "currentDocument.exists", value: "false")]
        let j = try await call(path, uid: uid, method: "PATCH", query: q, body: .object(["fields": .object(fields.mapValues(encode))]))
        return doc(j)
    }

    static func doc(_ j: JSON) -> FireDoc? {
        guard let name = j["name"]?.string else { return nil }
        let f = (j["fields"]?.object ?? [:]).mapValues(decode)
        return FireDoc(fields: f, updateTime: j["updateTime"]?.string, id: String(name.split(separator: "/").last ?? ""))
    }

    static func decode(_ v: JSON) -> JSON {
        guard let o = v.object else { return .null }
        if let s = o["stringValue"]?.string { return .string(s) }
        if let i = o["integerValue"] { return .int(Int64(i.string ?? "") ?? Int64(i.int ?? 0)) }
        if let d = o["doubleValue"] { return d.double.map { $0 == $0.rounded() && abs($0) < 9e15 ? JSON.double($0) : .double($0) } ?? .null }
        if let b = o["booleanValue"]?.bool { return .bool(b) }
        if o["nullValue"] != nil { return .null }
        if let m = o["mapValue"] { return .object((m["fields"]?.object ?? [:]).mapValues(decode)) }
        if let a = o["arrayValue"] { return .array((a["values"]?.array ?? []).map(decode)) }
        if let t = o["timestampValue"]?.string { return .string(t) }
        if let r = o["referenceValue"]?.string { return .string(r) }
        return .null
    }

    static func encode(_ v: JSON) -> JSON {
        switch v {
        case .null: return .object(["nullValue": .null])
        case .bool(let b): return .object(["booleanValue": .bool(b)])
        case .int(let i): return .object(["integerValue": .string(String(i))])
        case .double(let d): return .object(["doubleValue": .double(d)])
        case .string(let s): return .object(["stringValue": .string(s)])
        case .array(let a): return .object(["arrayValue": .object(["values": .array(a.map(encode))])])
        case .object(let o): return .object(["mapValue": .object(["fields": .object(o.mapValues(encode))])])
        }
    }
}
