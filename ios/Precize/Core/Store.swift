import Foundation
import Observation

enum SyncStatus: Equatable {
    case idle, syncing, offline, error(String)
}

struct Totals: Equatable {
    var entrou = 0, saiu = 0, aReceber = 0, aPagar = 0, antes = 0
    var saldo: Int { antes + entrou - saiu }
}

struct CatTotal: Identifiable, Hashable {
    var cat: String
    var v: Int
    var n: Int
    var id: String { cat }
}

/// O coração do app: guarda os dados, calcula tudo e conversa com o Firebase.
@MainActor @Observable
final class Store {
    var session: Session?
    var config = Config.blank
    var months: [String: [Entry]] = [:]
    var rm: [String: [String: String]] = [:]
    var status: SyncStatus = .idle
    var ready = false
    var demo = false
    var lastSync: Date?
    /// muda a cada alteração local ou remota (as telas usam para animar números)
    var revision = 0

    @ObservationIgnored private var seen: [String: String] = [:]
    @ObservationIgnored private var dirtyMonths: Set<String> = []
    @ObservationIgnored private var dirtyConfig: Set<String> = []
    @ObservationIgnored private var versions: [String: Int] = [:]
    @ObservationIgnored private var pushTask: Task<Void, Never>?
    @ObservationIgnored private var pulling = false
    @ObservationIgnored private var saveTask: Task<Void, Never>?
    @ObservationIgnored private var pushing = false

    var pendingCount: Int { dirtyMonths.count + (dirtyConfig.isEmpty ? 0 : 1) }

    init(demo: Bool = false) {
        self.demo = demo
    }

    // MARK: - Início e conta

    func bootstrap() async {
        if demo {
            Demo.fill(self)
            session = Session(uid: "demo", email: "voce@precize.app", refreshToken: "")
            ready = true
            return
        }
        session = await AuthClient.shared.current()
        if let s = session {
            loadCache(uid: s.uid)
            ready = true
            await pull()
        } else {
            ready = true
        }
    }

    func signIn(email: String, password: String, create: Bool) async throws {
        let s = create ? try await AuthClient.shared.signUp(email: email, password: password)
                       : try await AuthClient.shared.signIn(email: email, password: password)
        resetLocal()
        session = s
        loadCache(uid: s.uid)
        await pull()
    }

    func signOut() async {
        await AuthClient.shared.signOut()
        resetLocal()
        session = nil
    }

    private func resetLocal() {
        config = Config.blank
        months = [:]; rm = [:]; seen = [:]
        dirtyMonths = []; dirtyConfig = []; versions = [:]
        status = .idle; lastSync = nil
        revision += 1
    }

    // MARK: - Leituras

    func live(_ ym: String) -> [Entry] {
        (months[ym] ?? []).filter { !$0.deleted }.sorted(by: Store.ordem)
    }

    var allLive: [Entry] { months.values.flatMap { $0 }.filter { !$0.deleted } }

    static func ordem(_ a: Entry, _ b: Entry) -> Bool {
        a.d == b.d ? a.ts > b.ts : a.d > b.d
    }

    func find(_ id: String) -> Entry? {
        for list in months.values { if let e = list.first(where: { $0.id == id }) { return e } }
        return nil
    }

    func totals(_ ym: String) -> Totals {
        var t = Totals()
        for e in live(ym) {
            if e.paid { if e.kind == .in { t.entrou += e.v } else { t.saiu += e.v } }
            else { if e.kind == .in { t.aReceber += e.v } else { t.aPagar += e.v } }
        }
        t.antes = saldoAntes(ym)
        return t
    }

    static let saldoDesde = "2026-11"

    private func depoisDaConferencia(_ e: Entry, _ s: (v: Int, d: String, ts: String)) -> Bool {
        if e.d > s.d { return true }
        if e.d < s.d { return false }
        return s.ts.isEmpty || e.ts > s.ts
    }

    /// O que sobrou dos meses anteriores (porte de saldoAntes do web)
    func saldoAntes(_ ym: String) -> Int {
        let ini = ym + "-01"
        if let cf = config.saldo {
            var b = cf.v
            for e in allLive where e.paid {
                let depois = depoisDaConferencia(e, cf)
                if depois && e.d < ini { b += e.signed }
                else if !depois && e.d >= ini { b -= e.signed }
            }
            return b
        }
        var s = 0
        for (k, list) in months where k >= Store.saldoDesde && k < ym {
            for e in list where !e.deleted && e.paid { s += e.signed }
        }
        return s
    }

    /// Saldo de hoje: último saldo informado + o que entrou e saiu (já pago) depois dele
    var saldoHoje: Int? {
        guard let s = config.saldo else { return nil }
        let hoje = Clock.today()
        return s.v + allLive.filter { depoisDaConferencia($0, s) && $0.d <= hoje && $0.paid }.reduce(0) { $0 + $1.signed }
    }

    /// Saldo que aparece em destaque no Início (o do mês atual, com os centavos)
    var saldoAtual: Int { totals(Clock.ymNow()).saldo }

    func porCategoria(_ ym: String, _ k: Kind) -> [CatTotal] {
        var m: [String: (Int, Int)] = [:]
        for e in live(ym) where e.kind == k { let c = m[e.cat] ?? (0, 0); m[e.cat] = (c.0 + e.v, c.1 + 1) }
        return m.map { CatTotal(cat: $0.key, v: $0.value.0, n: $0.value.1) }.sorted { $0.v > $1.v }
    }

    /// Últimos lançamentos até hoje (mês atual e anterior)
    func recentes(_ n: Int = 12) -> [Entry] {
        let ym = Clock.ymNow(), hoje = Clock.today()
        let l = (live(ym) + live(Clock.ymAdd(ym, -1))).filter { $0.d <= hoje }.sorted(by: Store.ordem)
        return Array(l.prefix(n))
    }

    /// O que vence ou entra depois de hoje e o que ainda está pendente neste mês
    func proximos() -> [Entry] {
        let ym = Clock.ymNow(), hoje = Clock.today()
        let l = (live(ym) + live(Clock.ymAdd(ym, 1))).filter { !$0.paid || $0.d > hoje }
        return l.sorted { $0.d == $1.d ? $0.v > $1.v : $0.d < $1.d }
    }

    /// Entradas e saídas (pagas) de vários meses até `ym`, do mais antigo ao mais novo
    func serie(ate ym: String, meses: Int) -> [(ym: String, entrou: Int, saiu: Int)] {
        (0..<meses).reversed().map { i in
            let k = Clock.ymAdd(ym, -i)
            let t = totals(k)
            return (k, t.entrou + t.aReceber, t.saiu + t.aPagar)
        }
    }

    var lixeira: [Entry] {
        months.values.flatMap { $0 }.filter { $0.deleted }.sorted { ($0.raw["del"]?.string ?? "") > ($1.raw["del"]?.string ?? "") }
    }

    var mesesComDados: [String] { months.keys.filter { !(months[$0] ?? []).isEmpty }.sorted() }

    /// Categorias mais usadas nos últimos meses
    func maisUsadas(_ k: Kind, limite: Int = 6) -> [String] {
        var n: [String: Int] = [:]
        let ym = Clock.ymNow()
        for i in 0..<3 { for e in live(Clock.ymAdd(ym, -i)) where e.kind == k { n[e.cat, default: 0] += 1 } }
        let validas = Set(config.cats(k))
        let top = n.filter { validas.contains($0.key) }.sorted { $0.value == $1.value ? $0.key < $1.key : $0.value > $1.value }.map(\.key)
        var out = Array(top.prefix(limite))
        for c in config.cats(k) where out.count < limite && !out.contains(c) { out.append(c) }
        return out
    }

    /// Descrições já usadas nessa categoria (para sugerir)
    func sugestoes(_ k: Kind, cat: String?) -> [String] {
        var n: [String: Int] = [:]
        for e in allLive where e.kind == k && (cat == nil || e.cat == cat) && !e.desc.isEmpty && e.desc != e.cat { n[e.desc, default: 0] += 1 }
        return n.sorted { $0.value > $1.value }.prefix(6).map(\.key)
    }

    // MARK: - Alterações

    private func mark(_ ym: String) {
        dirtyMonths.insert(ym)
        versions[ym, default: 0] += 1
        revision += 1
        persistSoon()
        schedulePush()
    }

    func add(_ e: Entry) {
        months[e.ym, default: []].append(e)
        rm[e.ym]?.removeValue(forKey: e.id)
        mark(e.ym)
    }

    /// Parcelado: divide o total, a primeira parcela fica com o centavo que sobra
    func addParcelado(_ base: Entry, parcelas n: Int) -> [Entry] {
        let total = base.v, pg = "p" + Ids.make()
        let parte = total / n, resto = total - parte * n
        var criados: [Entry] = []
        for i in 0..<n {
            var e = Entry.new(kind: base.kind, v: parte + (i == 0 ? resto : 0), desc: base.desc, cat: base.cat, met: base.met,
                              paid: i == 0 ? base.paid : false, d: i == 0 ? base.d : Clock.addMonths(base.d, i), area: base.area, obs: base.obs,
                              cartao: base.cartaoId)
            e.raw["pg"] = .string(pg); e.raw["pn"] = .int(Int64(i + 1)); e.raw["pt"] = .int(Int64(n))
            e.touch(Clock.nowISO())
            criados.append(e)
            months[e.ym, default: []].append(e)
        }
        for ym in Set(criados.map(\.ym)) { mark(ym) }
        return criados
    }

    func update(_ novo: Entry) {
        var e = novo
        e.touch(Clock.nowISO())
        // pode ter mudado de mês
        for (ym, list) in months {
            if let i = list.firstIndex(where: { $0.id == e.id }) {
                if ym == e.ym {
                    months[ym]![i] = e
                    mark(ym)
                    return
                }
                months[ym]!.remove(at: i)
                rm[ym, default: [:]][e.id] = Clock.nowISO()
                mark(ym)
                break
            }
        }
        months[e.ym, default: []].append(e)
        e.touch(Clock.nowISO())
        if let i = months[e.ym]!.firstIndex(where: { $0.id == e.id }) { months[e.ym]![i] = e }
        rm[e.ym]?.removeValue(forKey: e.id)
        mark(e.ym)
    }

    func delete(_ e: Entry) {
        var x = e
        x.raw["del"] = .string(Clock.nowISO())
        update(x)
    }

    func restore(_ e: Entry) {
        var x = e
        x.raw["del"] = .null
        update(x)
    }

    /// Apaga de vez (só para desfazer um lançamento recém-criado)
    func remove(_ e: Entry) {
        guard var list = months[e.ym], let i = list.firstIndex(where: { $0.id == e.id }) else { return }
        list.remove(at: i)
        months[e.ym] = list
        rm[e.ym, default: [:]][e.id] = Clock.nowISO()
        mark(e.ym)
    }

    func togglePaid(_ e: Entry) {
        var x = e
        x.paid.toggle()
        update(x)
    }

    func editConfig(_ campos: Set<String>, _ f: (inout Config) -> Void) {
        f(&config)
        config.raw["updatedAt"] = .string(Clock.nowISO())
        dirtyConfig.formUnion(campos)
        revision += 1
        persistSoon()
        schedulePush()
    }

    /// Guarda o saldo real da conta; devolve a diferença para o que o app esperava
    @discardableResult
    func informarSaldo(_ v: Int) -> Int {
        let esperado = saldoHoje
        editConfig(["saldo"]) { $0.setSaldo(v) }
        return esperado.map { v - $0 } ?? 0
    }

    func lancarAjuste(_ dif: Int) {
        let entrada = dif > 0
        let cats = config.cats(entrada ? .in : .out)
        let cat = cats.first(where: { $0 == "Outros" || $0 == "Other" }) ?? cats.first ?? "Outros"
        let e = Entry.new(kind: entrada ? .in : .out, v: abs(dif), desc: "Ajuste de saldo", cat: cat, met: config.mets.first ?? "",
                          paid: true, d: Clock.today(), obs: "Lançado ao conferir o saldo")
        add(e)
    }

    /// No começo de cada mês as contas fixas entram sozinhas como pendentes (uma vez só)
    func autoFixos() {
        guard config.autoFixos, !demo else { return }
        let ym = Clock.ymNow()
        var feitos: [String] = []
        var lancou = false
        for f in config.fixos {
            if let from = f.from, ym < from { continue }
            let key = f.id + "|" + ym
            if config.fxDone[key] != nil { continue }
            feitos.append(key)
            if (months[ym] ?? []).contains(where: { $0.fx == f.id }) { continue }
            let id = "fx-\(f.id)-\(ym)"
            let d = ym + String(format: "-%02d", min(f.dia, Clock.lastDay(ym)))
            var e = Entry(raw: ["id": .string(id), "d": .string(d), "t": .string(f.kind.rawValue), "v": .int(Int64(f.v)), "desc": .string(f.nome),
                                "cat": .string(f.cat), "area": .string(f.area), "met": .string(f.met), "st": .string("pend"), "obs": .string(""),
                                "fx": .string(f.id), "fv": f.varia ? .int(1) : .null, "q": .null, "del": .null, "ts": .string(Clock.nowISO())])
            e.touch(Clock.nowISO())
            months[ym, default: []].append(e)
            lancou = true
        }
        if lancou { mark(ym) }
        if !feitos.isEmpty {
            editConfig(["fxDone"]) { c in
                var o = c.fxDone
                for k in feitos { o[k] = .int(1) }
                c.raw["fxDone"] = .object(o)
            }
        }
    }

    // MARK: - Nuvem

    func pull() async {
        guard !demo, session != nil, !pulling else { return }
        pulling = true
        defer { pulling = false }
        status = .syncing
        do {
            async let cfg = Firestore.get("config/main")
            async let ms = Firestore.list("months")
            let (c, docs) = try await (cfg, ms)
            if let c { applyRemoteConfig(c.fields) }
            var remotos = Set<String>()
            for d in docs {
                remotos.insert(d.id)
                applyRemoteMonth(d.id, MonthDoc(fields: d.fields))
            }
            for k in months.keys where !remotos.contains(k) && !dirtyMonths.contains(k) && !(months[k] ?? []).isEmpty {
                dirtyMonths.insert(k)   // mês que só existe aqui: manda para a nuvem
            }
            if c == nil { dirtyConfig.formUnion(["cats", "mets", "fotoCats"]) }
            lastSync = Date()
            status = .idle
            revision += 1
            persistSoon()
            autoFixos()
            if pendingCount > 0 { await pushAll() }
        } catch NetError.unauthorized {
            status = .error("Sua sessão expirou. Entre de novo.")
            await signOut()
        } catch NetError.offline {
            status = .offline
        } catch {
            status = .error("A nuvem não respondeu agora.")
        }
    }

    private func applyRemoteConfig(_ f: [String: JSON]) {
        var novo = f
        for k in dirtyConfig { novo[k] = config.raw[k] ?? .null }
        if dirtyConfig.contains("fxDone") { novo["fxDone"] = .object((f["fxDone"]?.object ?? [:]).merging(config.fxDone) { a, _ in a }) }
        config = Config(raw: novo)
    }

    private func applyRemoteMonth(_ ym: String, _ doc: MonthDoc) {
        if dirtyMonths.contains(ym) {
            let m = Merge.month(local: months[ym] ?? [], localRm: rm[ym] ?? [:], remote: doc, desde: seen[ym])
            months[ym] = m.items
            rm[ym] = m.rm.isEmpty ? nil : m.rm
        } else {
            months[ym] = doc.items
            rm[ym] = (doc.rm ?? [:]).isEmpty ? nil : doc.rm
        }
        seen[ym] = doc.updatedAt
    }

    private func schedulePush() {
        guard !demo, session != nil else { return }
        pushTask?.cancel()
        pushTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 450_000_000)
            guard !Task.isCancelled else { return }
            await self?.pushAll()
        }
    }

    func pushAll() async {
        guard !demo, session != nil, !pushing else { return }
        pushing = true
        defer { pushing = false }
        status = .syncing
        do {
            for ym in dirtyMonths.sorted() { try await pushMonth(ym) }
            if !dirtyConfig.isEmpty { try await pushConfig() }
            status = .idle
            lastSync = Date()
            persistSoon()
            if pendingCount > 0 { schedulePush() }
        } catch NetError.offline {
            status = .offline
        } catch NetError.unauthorized {
            status = .error("Sua sessão expirou. Entre de novo.")
        } catch {
            status = .error("A nuvem não confirmou. Seus dados seguem neste iPhone.")
        }
    }

    private func pushMonth(_ ym: String) async throws {
        for _ in 0..<6 {
            let v0 = versions[ym, default: 0]
            let remoto = try await Firestore.get("months/\(ym)")
            let rem = remoto.map { MonthDoc(fields: $0.fields) }
            let m = Merge.month(local: months[ym] ?? [], localRm: rm[ym] ?? [:], remote: rem, desde: seen[ym])
            let corpo = MonthDoc(items: m.items, rm: m.rm, updatedAt: Clock.nowISO())
            do {
                try await Firestore.set("months/\(ym)", fields: corpo.fields, ifUpdateTime: remoto?.updateTime)
            } catch NetError.conflict {
                continue
            }
            seen[ym] = corpo.updatedAt
            if versions[ym, default: 0] == v0 {
                months[ym] = m.items
                rm[ym] = m.rm.isEmpty ? nil : m.rm
                dirtyMonths.remove(ym)
            } else {
                let mm = Merge.month(local: months[ym] ?? [], localRm: rm[ym] ?? [:], remote: corpo, desde: corpo.updatedAt)
                months[ym] = mm.items
                rm[ym] = mm.rm.isEmpty ? nil : mm.rm
            }
            revision += 1
            return
        }
        throw NetError.conflict
    }

    private func pushConfig() async throws {
        for _ in 0..<6 {
            let campos = dirtyConfig
            let remoto = try await Firestore.get("config/main")
            var f = remoto?.fields ?? Config.blank.raw
            for k in campos { f[k] = config.raw[k] ?? .null }
            if campos.contains("fxDone") {
                f["fxDone"] = .object((remoto?.fields["fxDone"]?.object ?? [:]).merging(config.fxDone) { a, _ in a })
            }
            let agora = Clock.nowISO()
            f["updatedAt"] = .string(agora)
            do {
                try await Firestore.set("config/main", fields: f, ifUpdateTime: remoto?.updateTime)
            } catch NetError.conflict {
                continue
            }
            dirtyConfig.subtract(campos)
            var novo = f
            for k in dirtyConfig { novo[k] = config.raw[k] ?? .null }
            config = Config(raw: novo)
            seen["config"] = agora
            return
        }
        throw NetError.conflict
    }

    // MARK: - Cópia local (para abrir instantâneo e funcionar sem internet)

    private func cacheURL(_ uid: String) -> URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("precize-\(uid).json")
    }

    private func loadCache(uid: String) {
        guard let data = try? Data(contentsOf: cacheURL(uid)), let j = JSON.parse(data), let o = j.object else { return }
        if let c = o["config"]?.object { config = Config(raw: c) }
        var ms: [String: [Entry]] = [:]
        for (k, v) in o["months"]?.object ?? [:] { ms[k] = (v.array ?? []).compactMap { $0.object.map(Entry.init(raw:)) } }
        months = ms
        var r: [String: [String: String]] = [:]
        for (k, v) in o["rm"]?.object ?? [:] { r[k] = (v.object ?? [:]).compactMapValues { $0.string } }
        rm = r
        seen = (o["seen"]?.object ?? [:]).compactMapValues { $0.string }
        dirtyMonths = Set((o["dirtyMonths"]?.array ?? []).compactMap { $0.string })
        dirtyConfig = Set((o["dirtyConfig"]?.array ?? []).compactMap { $0.string })
        revision += 1
    }

    private func persistSoon() {
        guard !demo, let uid = session?.uid else { return }
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 300_000_000)
            guard !Task.isCancelled, let self else { return }
            let j: JSON = .object([
                "config": .object(self.config.raw),
                "months": .object(self.months.mapValues { .array($0.map { $0.json }) }),
                "rm": .object(self.rm.mapValues { .object($0.mapValues(JSON.string)) }),
                "seen": .object(self.seen.mapValues(JSON.string)),
                "dirtyMonths": .array(self.dirtyMonths.sorted().map(JSON.string)),
                "dirtyConfig": .array(self.dirtyConfig.sorted().map(JSON.string))
            ])
            let url = self.cacheURL(uid)
            let data = j.data()
            await Task.detached(priority: .utility) {
                try? data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            }.value
        }
    }
}
