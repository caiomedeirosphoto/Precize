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
///
/// Regras para nunca perder dados (iguais às do app web):
/// - lançamentos: cada mês junta item por item (`Merge.month`), o mais recente ganha, e o que sai vira aviso de remoção (`rm`);
/// - ajustes: só os campos mudados aqui são enviados, juntando em 3 vias com a nuvem (`Merge.field`);
/// - toda gravação confere se ninguém gravou no meio (pré-condição do Firestore) e tenta de novo se precisar.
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
    /// nome da pessoa (o mesmo da web); vazio = ainda não escolheu
    var accountName = ""
    /// muda a cada alteração local ou remota (as telas usam para animar números)
    var revision = 0

    @ObservationIgnored private var seen: [String: String] = [:]
    @ObservationIgnored private var dirtyMonths: Set<String> = []
    @ObservationIgnored private var dirtyConfig: Set<String> = []
    /// última versão dos ajustes vinda da nuvem (base da junção em 3 vias)
    @ObservationIgnored private var cfgBase: [String: JSON] = [:]
    /// já recebeu os ajustes da nuvem pelo menos uma vez (sem isso, nunca envia ajustes)
    @ObservationIgnored private var cfgSynced = false
    /// o documento de ajustes existia na nuvem na última leitura (se sumir depois, a conta foi apagada: não recria)
    @ObservationIgnored private var cfgExisted = false
    /// pediram envio enquanto outro envio rodava: roda de novo no fim
    @ObservationIgnored private var pushAgain = false
    /// gravações da cópia local em fila única (a mais nova sempre fica por último)
    private let cacheQueue = DispatchQueue(label: "precize.cache")
    @ObservationIgnored private var versions: [String: Int] = [:]
    @ObservationIgnored private var epoch = 0
    @ObservationIgnored private var writes = 0
    @ObservationIgnored private var pushTask: Task<Void, Never>?
    /// sincronização do nome: uma por vez (pediram outra no meio: roda de novo no fim)
    @ObservationIgnored private var nameTask: Task<Void, Never>?
    @ObservationIgnored private var nameAgain = false
    @ObservationIgnored private var saveTask: Task<Void, Never>?
    @ObservationIgnored private var pulling = false
    @ObservationIgnored private var pushing = false

    var pendingCount: Int { dirtyMonths.count + (dirtyConfig.isEmpty ? 0 : 1) }
    private var temEnvio: Bool { !dirtyMonths.isEmpty || (cfgSynced && !dirtyConfig.isEmpty) }

    init(demo: Bool = false) {
        self.demo = demo
    }

    // MARK: - Início e conta

    func bootstrap() async {
        if demo {
            Demo.fill(self)
            session = Session(uid: "demo", email: "alex@precize.app", refreshToken: "")
            accountName = "Alex"
            ready = true
            return
        }
        session = await AuthClient.shared.current()
        if let s = session {
            loadCache(uid: s.uid)
            loadName(uid: s.uid)
            ready = true
            Task { await syncName() }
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
        loadName(uid: s.uid)
        Task { await syncName() }
        await pull()
    }

    // MARK: - Nome da pessoa (displayName da conta, igual na web e no iPhone)

    private func loadName(uid: String) {
        let d = UserDefaults.standard
        if let n = d.string(forKey: "perfil.nome.\(uid)") {
            accountName = n
        } else if let antigo = d.string(forKey: "perfil.nome"), !antigo.isEmpty {
            // nome escolhido na versão anterior (só no aparelho): vale só se a conta ainda não tiver nome
            accountName = antigo
            d.set(antigo, forKey: "perfil.nome.\(uid)")
            d.set(true, forKey: "perfil.nome.migrar.\(uid)")
            d.removeObject(forKey: "perfil.nome")
        } else {
            accountName = ""
        }
    }

    /// Envia o nome mudado aqui ou traz o nome mudado na web (uma sincronização por vez)
    func syncName() async {
        guard !demo, session != nil else { return }
        if let t = nameTask { nameAgain = true; await t.value; return }
        let t = Task { @MainActor in
            repeat {
                nameAgain = false
                await syncNameOnce()
            } while nameAgain
            nameTask = nil
        }
        nameTask = t
        await t.value
    }

    private func syncNameOnce() async {
        guard !demo, let uid = session?.uid else { return }
        let d = UserDefaults.standard
        let kPend = "perfil.nome.pendente.\(uid)"
        let kBase = "perfil.nome.base.\(uid)"   // último nome igual nos dois lados
        let kMigr = "perfil.nome.migrar.\(uid)"
        func adopt(_ remoto: String) {
            accountName = remoto
            d.set(remoto, forKey: "perfil.nome.\(uid)")
            d.set(remoto, forKey: kBase)
            d.set(false, forKey: kPend)
        }
        do {
            let remoto = try await AuthClient.shared.lookupName()
            guard session?.uid == uid else { return }
            if d.bool(forKey: kMigr) {
                d.removeObject(forKey: kMigr)
                // a conta já tem nome (da web): ele vale; senão, leva o nome antigo do aparelho
                if !remoto.isEmpty || accountName.isEmpty { adopt(remoto); return }
                d.set(true, forKey: kPend)
            }
            if d.bool(forKey: kPend) {
                // mudaram na web depois da última sincronização: o da web é o mais novo
                if let base = d.string(forKey: kBase), remoto != base { adopt(remoto); return }
                let enviado = accountName
                if enviado != remoto { try await AuthClient.shared.updateName(enviado) }
                guard session?.uid == uid else { return }
                d.set(enviado, forKey: kBase)
                if accountName == enviado { d.set(false, forKey: kPend) } else { nameAgain = true }
            } else if remoto != accountName {
                adopt(remoto)
            } else {
                d.set(remoto, forKey: kBase)
            }
        } catch {
            // sem internet: tenta de novo ao voltar para o app
        }
    }

    func setName(_ nome: String) {
        let n = nome.trimmingCharacters(in: .whitespacesAndNewlines)
        accountName = n
        guard !demo, let uid = session?.uid else { return }
        let d = UserDefaults.standard
        d.set(n, forKey: "perfil.nome.\(uid)")
        d.set(true, forKey: "perfil.nome.pendente.\(uid)")
        Task { await syncName() }
    }

    func signOut() async {
        flushNow()
        await AuthClient.shared.signOut()
        resetLocal()
        session = nil
    }

    private func resetLocal() {
        pushTask?.cancel(); pushTask = nil
        saveTask?.cancel(); saveTask = nil
        epoch += 1
        pulling = false; pushing = false
        config = Config.blank
        months = [:]; rm = [:]; seen = [:]
        dirtyMonths = []; dirtyConfig = []; versions = [:]
        cfgBase = [:]; cfgSynced = false; cfgExisted = false; pushAgain = false
        status = .idle; lastSync = nil
        accountName = ""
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

    /// Grava a versão nova de um lançamento (pode ter mudado de mês)
    func update(_ novo: Entry) {
        var e = novo
        e.touch(Clock.nowISO())
        for (ym, list) in months {
            guard let i = list.firstIndex(where: { $0.id == e.id }) else { continue }
            if ym == e.ym {
                months[ym]![i] = e
                rm[ym]?.removeValue(forKey: e.id)
                mark(ym)
                return
            }
            let antigo = list[i]
            months[ym]!.remove(at: i)
            rm[ym, default: [:]][e.id] = Clock.after(antigo.quando, Clock.nowISO())
            mark(ym)
            e.touch(Clock.after(rm[ym]?[e.id] ?? "", Clock.nowISO()))
        }
        months[e.ym, default: []].append(e)
        rm[e.ym]?.removeValue(forKey: e.id)
        mark(e.ym)
    }

    /// Aplica só os campos que a pessoa mudou sobre a versão mais nova (não desfaz o que veio da web no meio)
    func applyEdit(original: Entry, edited: Entry) {
        var atual = find(original.id) ?? original
        for (k, v) in edited.raw where original.raw[k] != v { atual.raw[k] = v }
        for k in original.raw.keys where edited.raw[k] == nil { atual.raw.removeValue(forKey: k) }
        update(atual)
    }

    func delete(_ e: Entry) {
        // sempre sobre a versão guardada agora; se já sumiu (apagado em outro aparelho), não recria
        guard var x = find(e.id) else { return }
        x.raw["del"] = .string(Clock.nowISO())
        update(x)
    }

    func restore(_ e: Entry) {
        guard var x = find(e.id) else { return }
        x.raw["del"] = .null
        update(x)
    }

    /// Apaga de vez (só para desfazer um lançamento recém-criado)
    func remove(_ e: Entry) {
        for (ym, list) in months {
            guard let i = list.firstIndex(where: { $0.id == e.id }) else { continue }
            let antigo = list[i]
            months[ym]!.remove(at: i)
            rm[ym, default: [:]][e.id] = Clock.after(antigo.quando, Clock.nowISO())
            mark(ym)
        }
    }

    func togglePaid(_ e: Entry) {
        guard var x = find(e.id) else { return }
        x.paid.toggle()
        update(x)
    }

    func editConfig(_ campos: Set<String>, _ f: (inout Config) -> Void) {
        // base da junção = o valor antes desta edição (vale mesmo antes da primeira leitura da nuvem)
        for k in campos where cfgBase[k] == nil && !dirtyConfig.contains(k) { cfgBase[k] = config.raw[k] ?? .null }
        f(&config)
        config.raw["updatedAt"] = .string(Clock.nowISO())
        dirtyConfig.formUnion(campos)
        revision += 1
        persistSoon()
        schedulePush()
    }

    /// Ajusta o saldo para o valor real da conta.
    /// Primeira vez: só guarda o ponto de partida. Depois: lança a diferença no histórico
    /// como "Ajuste de saldo" (o ponto de partida não muda, então nada é contado em dobro
    /// e a web calcula igual). Devolve o lançamento criado, para poder desfazer.
    @discardableResult
    func ajustarSaldo(_ v: Int) -> Entry? {
        guard let esperado = saldoHoje else {
            editConfig(["saldo"]) { $0.setSaldo(v) }
            return nil
        }
        let dif = v - esperado
        guard dif != 0 else { return nil }
        let entrada = dif > 0
        let cats = config.cats(entrada ? .in : .out)
        let cat = cats.first(where: { $0 == "Outros" || $0 == "Other" }) ?? cats.first ?? "Outros"
        let e = Entry.new(kind: entrada ? .in : .out, v: abs(dif), desc: "Ajuste de saldo", cat: cat, met: config.mets.first ?? "",
                          paid: true, d: Clock.today(), obs: "Ajustado ao conferir o saldo")
        add(e)
        return e
    }

    /// No começo de cada mês as contas fixas entram sozinhas como pendentes (uma vez só, mesmo id do web)
    func autoFixos() {
        guard config.autoFixos, !demo, cfgSynced else { return }
        let ym = Clock.ymNow()
        var feitos: [String] = []
        var lancou = false
        for f in config.fixos where !f.id.isEmpty {
            if let from = f.from, ym < from { continue }
            let key = f.id + "|" + ym
            if config.fxDone[key] != nil { continue }
            feitos.append(key)
            if (months[ym] ?? []).contains(where: { $0.fx == f.id }) { continue }
            let id = "fx-\(f.id)-\(ym)"
            if (months[ym] ?? []).contains(where: { $0.id == id }) || rm[ym]?[id] != nil { continue }
            let d = ym + String(format: "-%02d", min(max(1, f.dia), Clock.lastDay(ym)))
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

    /// Lê a nuvem. Completa ao abrir, voltar ao app e puxar a tela; leve (só meses que mudaram) no relógio de 60 s,
    /// para não gastar a cota grátis de leituras do Firebase.
    func pull(full: Bool = true) async {
        guard !demo, let uid = session?.uid, !pulling else { return }
        let e0 = epoch, w0 = writes
        let desde = seen.values.max().map { Clock.minus($0, seconds: 3600) }
        let leve = !full && cfgSynced && desde != nil
        pulling = true
        defer { if epoch == e0 { pulling = false } }
        if !leve { status = .syncing }
        do {
            async let cfg = Firestore.get("config/main", uid: uid)
            async let ms = Store.fetchMonths(uid: uid, desde: leve ? desde : nil)
            let (c, docs) = try await (cfg, ms)
            guard epoch == e0 else { return }
            if writes != w0 {
                // uma gravação terminou durante a leitura: o que chegou já está velho; lê de novo
                pulling = false
                status = .idle
                Task { [weak self] in
                    try? await Task.sleep(nanoseconds: 700_000_000)
                    await self?.pull()
                }
                return
            }
            applyRemoteConfig(c?.fields)
            cfgExisted = c != nil
            var remotos = Set<String>()
            for d in docs where !d.id.isEmpty {
                remotos.insert(d.id)
                applyRemoteMonth(d.id, MonthDoc(fields: d.fields))
            }
            // mês que sumiu da nuvem e não tem nada novo daqui: some daqui também (só na leitura completa)
            if !leve {
                for k in Array(months.keys) where !remotos.contains(k) && !dirtyMonths.contains(k) {
                    months[k] = nil; rm[k] = nil; seen[k] = nil
                }
            }
            dedupe()
            lastSync = Date()
            status = .idle
            revision += 1
            persistSoon()
            autoFixos()
            if temEnvio { await pushAll() }
        } catch {
            guard epoch == e0 else { return }
            await handle(error)
        }
    }

    /// Meses: todos, ou só os que mudaram desde `desde` (se a consulta falhar, lê todos)
    nonisolated private static func fetchMonths(uid: String, desde: String?) async throws -> [FireDoc] {
        if let desde {
            do { return try await Firestore.changedMonths(since: desde, uid: uid) }
            catch NetError.accountChanged { throw NetError.accountChanged }
            catch NetError.offline { throw NetError.offline }
            catch {}
        }
        return try await Firestore.list("months", uid: uid)
    }

    private func handle(_ error: Error) async {
        if error is CancellationError { status = .idle; return }
        switch error {
        case NetError.offline:
            status = .offline
        case NetError.unauthorized:
            if await AuthClient.shared.current() == nil {
                await signOut()
                status = .error("Sua sessão expirou. Entre de novo.")
            } else {
                status = .error("Não consegui confirmar sua conta agora. Tento de novo já já.")
            }
        case NetError.accountChanged:
            break
        default:
            status = .error("A nuvem não confirmou agora. Seus dados seguem guardados neste iPhone.")
        }
    }

    private func applyRemoteConfig(_ f: [String: JSON]?) {
        defer { cfgSynced = true }
        guard let remote = f else {
            // conta sem ajustes na nuvem ainda: fica com os daqui (padrão) e cria o documento na primeira mudança
            cfgBase = cfgBase.filter { dirtyConfig.contains($0.key) }
            return
        }
        var novo = remote
        for k in dirtyConfig { novo[k] = config.raw[k] ?? .null }
        for (k, v) in remote where !dirtyConfig.contains(k) { cfgBase[k] = v }
        for k in Array(cfgBase.keys) where remote[k] == nil && !dirtyConfig.contains(k) { cfgBase[k] = nil }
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

    /// O mesmo lançamento em dois meses (mudança de data feita em dois aparelhos ao mesmo tempo):
    /// fica a versão mais nova, a outra vira aviso de remoção
    private func dedupe() {
        var onde: [String: (ym: String, q: String)] = [:]
        var remover: [(ym: String, id: String)] = []
        for ym in months.keys.sorted() {
            for e in months[ym] ?? [] where !e.id.isEmpty {
                if let o = onde[e.id] {
                    if o.ym == ym { continue }
                    if e.quando > o.q { remover.append((o.ym, e.id)); onde[e.id] = (ym, e.quando) }
                    else { remover.append((ym, e.id)) }
                } else {
                    onde[e.id] = (ym, e.quando)
                }
            }
        }
        for r in remover {
            months[r.ym]?.removeAll { $0.id == r.id }
            rm[r.ym, default: [:]][r.id] = Clock.after(onde[r.id]?.q ?? "", Clock.nowISO())
            mark(r.ym)
        }
    }

    private func schedulePush() {
        guard !demo, session != nil else { return }
        pushTask?.cancel()
        pushTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 450_000_000)
            guard !Task.isCancelled else { return }
            // envio solto: uma edição nova adia o próximo envio, mas nunca cancela o que já está no ar
            Task { await self?.pushAll() }
        }
    }

    func pushAll() async {
        guard !demo, let uid = session?.uid, temEnvio else { return }
        if pushing { pushAgain = true; return }
        let e0 = epoch
        pushing = true
        pushAgain = false
        defer { if epoch == e0 { pushing = false } }
        status = .syncing
        var falha: Error?
        for ym in dirtyMonths.sorted() {
            do {
                try await pushMonth(ym, uid: uid, e0: e0)
            } catch {
                guard epoch == e0 else { return }
                falha = falha ?? error
                if case NetError.offline = error { break }
            }
        }
        if cfgSynced && !dirtyConfig.isEmpty && !(falha.map { if case NetError.offline = $0 { return true } else { return false } } ?? false) {
            do {
                try await pushConfig(uid: uid, e0: e0)
            } catch {
                guard epoch == e0 else { return }
                falha = falha ?? error
            }
        }
        guard epoch == e0 else { return }
        persistSoon()
        if let falha {
            pushAgain = false
            await handle(falha)
        } else {
            status = .idle
            lastSync = Date()
            if temEnvio || pushAgain { pushAgain = false; schedulePush() }
        }
    }

    private func pushMonth(_ ym: String, uid: String, e0: Int) async throws {
        for _ in 0..<6 {
            let v0 = versions[ym, default: 0]
            let remoto = try await Firestore.get("months/\(ym)", uid: uid)
            guard epoch == e0 else { throw NetError.accountChanged }
            if remoto == nil && seen[ym] != nil {
                // o mês existia na nuvem e foi apagado lá (conta excluída na web): não recria
                dirtyMonths.remove(ym)
                months[ym] = nil; rm[ym] = nil; seen[ym] = nil
                revision += 1
                return
            }
            let rem = remoto.map { MonthDoc(fields: $0.fields) }
            let m = Merge.month(local: months[ym] ?? [], localRm: rm[ym] ?? [:], remote: rem, desde: seen[ym])
            let corpo = MonthDoc(items: m.items, rm: m.rm, updatedAt: Clock.after(rem?.updatedAt ?? "", Clock.nowISO()))
            do {
                try await Firestore.set("months/\(ym)", uid: uid, fields: corpo.fields, ifUpdateTime: remoto?.updateTime)
            } catch NetError.conflict {
                continue
            } catch NetError.notFound {
                continue
            }
            guard epoch == e0 else { throw NetError.accountChanged }
            writes += 1
            seen[ym] = corpo.updatedAt
            if versions[ym, default: 0] == v0 {
                months[ym] = m.items
                rm[ym] = m.rm.isEmpty ? nil : m.rm
                dirtyMonths.remove(ym)
            } else {
                // mudou de novo enquanto enviava: junta e continua marcado para enviar
                let mm = Merge.month(local: months[ym] ?? [], localRm: rm[ym] ?? [:], remote: corpo, desde: corpo.updatedAt)
                months[ym] = mm.items
                rm[ym] = mm.rm.isEmpty ? nil : mm.rm
            }
            revision += 1
            return
        }
        throw NetError.conflict
    }

    private func pushConfig(uid: String, e0: Int) async throws {
        for _ in 0..<6 {
            let campos = dirtyConfig
            if campos.isEmpty { return }
            let remoto = try await Firestore.get("config/main", uid: uid)
            guard epoch == e0 else { throw NetError.accountChanged }
            if remoto == nil && cfgExisted {
                // os ajustes existiam e foram apagados lá (conta excluída na web): não recria a partir da cópia daqui
                dirtyConfig = []
                cfgBase = [:]
                return
            }
            var enviado: [String: JSON] = [:]
            for k in campos { enviado[k] = config.raw[k] ?? .null }
            var f = remoto?.fields ?? config.raw
            if remoto != nil {
                for k in campos {
                    let mine = enviado[k] ?? .null
                    let theirs = f[k] ?? .null
                    let was = cfgBase[k] ?? .null
                    var v = Merge.field(was: was, mine: mine, theirs: theirs)
                    if k == "saldo", let tt = theirs["ts"]?.string, let mt = mine["ts"]?.string, tt > mt { v = theirs }
                    f[k] = v
                }
            }
            f["updatedAt"] = .string(Clock.after(remoto?.fields["updatedAt"]?.string ?? "", Clock.nowISO()))
            do {
                try await Firestore.set("config/main", uid: uid, fields: f, ifUpdateTime: remoto?.updateTime)
            } catch NetError.conflict {
                continue
            } catch NetError.notFound {
                continue
            }
            guard epoch == e0 else { throw NetError.accountChanged }
            writes += 1
            var novo = f
            for k in campos {
                let atual = config.raw[k] ?? .null
                if atual == (enviado[k] ?? .null) {
                    dirtyConfig.remove(k)
                } else {
                    // mudou de novo enquanto enviava: refaz em cima do que ficou na nuvem
                    novo[k] = Merge.field(was: enviado[k] ?? .null, mine: atual, theirs: f[k] ?? .null)
                }
            }
            for k in dirtyConfig where !campos.contains(k) { novo[k] = config.raw[k] ?? .null }
            cfgBase = f
            config = Config(raw: novo)
            revision += 1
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
        cfgBase = o["cfgBase"]?.object ?? [:]
        cfgSynced = o["cfgSynced"]?.bool ?? false
        cfgExisted = o["cfgExisted"]?.bool ?? false
        revision += 1
    }

    private func snapshot() -> Data {
        let j: JSON = .object([
            "config": .object(config.raw),
            "months": .object(months.mapValues { .array($0.map { $0.json }) }),
            "rm": .object(rm.mapValues { .object($0.mapValues(JSON.string)) }),
            "seen": .object(seen.mapValues(JSON.string)),
            "dirtyMonths": .array(dirtyMonths.sorted().map(JSON.string)),
            "dirtyConfig": .array(dirtyConfig.sorted().map(JSON.string)),
            "cfgBase": .object(cfgBase),
            "cfgSynced": .bool(cfgSynced),
            "cfgExisted": .bool(cfgExisted)
        ])
        return j.data()
    }

    private func persistSoon() {
        guard !demo, let uid = session?.uid else { return }
        let e0 = epoch
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 300_000_000)
            guard !Task.isCancelled, let self, self.epoch == e0 else { return }
            let data = self.snapshot()
            let url = self.cacheURL(uid)
            self.cacheQueue.async {
                try? data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            }
        }
    }

    /// Grava a cópia local agora (app indo para o fundo ou saindo da conta)
    func flushNow() {
        guard !demo, let uid = session?.uid else { return }
        saveTask?.cancel()
        let data = snapshot()
        let url = cacheURL(uid)
        // na mesma fila das gravações em segundo plano: esta (a mais nova) termina por último
        cacheQueue.sync {
            try? data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        }
    }
}
