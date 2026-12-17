import Foundation

enum Kind: String, CaseIterable, Identifiable {
    case out, `in`
    var id: String { rawValue }
}

/// Um lançamento. Guarda o dicionário completo (`raw`) para não perder nenhum campo do app web.
struct Entry: Identifiable, Hashable {
    var raw: [String: JSON]

    init(raw: [String: JSON]) { self.raw = raw }

    var id: String { raw["id"]?.string ?? "" }
    var d: String { get { raw["d"]?.string ?? "" } set { raw["d"] = .string(newValue) } }
    var kind: Kind { get { raw["t"]?.string == "in" ? .in : .out } set { raw["t"] = .string(newValue.rawValue) } }
    var v: Int { get { raw["v"]?.int ?? 0 } set { raw["v"] = .int(Int64(newValue)) } }
    var desc: String { get { raw["desc"]?.string ?? "" } set { raw["desc"] = .string(newValue) } }
    var cat: String { get { raw["cat"]?.string ?? "" } set { raw["cat"] = .string(newValue) } }
    var area: String { get { raw["area"]?.string ?? "pessoal" } set { raw["area"] = .string(newValue) } }
    var met: String { get { raw["met"]?.string ?? "" } set { raw["met"] = .string(newValue) } }
    var paid: Bool { get { raw["st"]?.string != "pend" } set { raw["st"] = .string(newValue ? "pago" : "pend") } }
    var obs: String { get { raw["obs"]?.string ?? "" } set { raw["obs"] = .string(newValue) } }
    var ts: String { raw["ts"]?.string ?? "" }
    var up: String { raw["up"]?.string ?? "" }
    var deleted: Bool { raw["del"]?.truthy ?? false }
    var fx: String? { raw["fx"]?.string }
    var parcelaN: Int? { raw["pn"]?.int }
    var parcelaT: Int? { raw["pt"]?.int }
    var grupoParcela: String? { raw["pg"]?.string }
    var cartaoId: String? { raw["cc"]?.string }

    var ym: String { String(d.prefix(7)) }
    /// Momento da última mudança (igual a `quando()` do web)
    var quando: String { raw["up"]?.string ?? raw["ts"]?.string ?? "" }
    var signed: Int { kind == .in ? v : -v }
    var json: JSON { .object(raw) }

    static func == (a: Entry, b: Entry) -> Bool { a.raw == b.raw }
    func hash(into h: inout Hasher) { h.combine(id) }

    /// Marca como alterado agora: `up` e a impressão `_h`, do jeito que o web espera.
    mutating func touch(_ agora: String) {
        raw["up"] = .string(Clock.after(quando, agora))
        raw["_h"] = .string(Stable.hash(.object(raw)))
    }

    static func new(kind: Kind, v: Int, desc: String, cat: String, met: String, paid: Bool, d: String, area: String = "pessoal", obs: String = "", cartao: String? = nil) -> Entry {
        let agora = Clock.nowISO()
        var e = Entry(raw: [
            "id": .string(Ids.make()), "t": .string(kind.rawValue), "v": .int(Int64(v)), "desc": .string(desc), "cat": .string(cat),
            "area": .string(area), "met": .string(met), "cc": cartao.map { .string($0) } ?? .null, "st": .string(paid ? "pago" : "pend"),
            "obs": .string(obs), "d": .string(d), "fx": .null, "q": .null, "del": .null, "ts": .string(agora)
        ])
        e.touch(agora)
        return e
    }
}

// MARK: - Relógio e ids (mesmos formatos do web)

enum Clock {
    private static let iso: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        f.timeZone = TimeZone(identifier: "UTC")
        return f
    }()
    private static var last = ""

    /// Igual a `new Date().toISOString()`: 2026-12-16T12:34:56.789Z
    static func nowISO() -> String {
        var s = iso.string(from: Date())
        // nunca repete nem volta: duas mudanças seguidas precisam ficar em ordem
        if s <= last, let d = iso.date(from: last) { s = iso.string(from: d.addingTimeInterval(0.001)) }
        last = s
        return s
    }

    static func date(_ isoString: String) -> Date? { iso.date(from: isoString) }

    /// `agora`, mas sempre depois de `prev` (se outro aparelho estiver com o relógio adiantado,
    /// a mudança feita aqui ainda precisa ganhar da anterior)
    /// Volta `segundos` num horário ISO (margem para leituras "o que mudou desde")
    static func minus(_ s: String, seconds: Double) -> String {
        guard let d = iso.date(from: s) else { return s }
        return iso.string(from: d.addingTimeInterval(-seconds))
    }

    static func after(_ prev: String, _ agora: String) -> String {
        guard !prev.isEmpty, agora <= prev, let d = iso.date(from: prev) else { return agora }
        return iso.string(from: d.addingTimeInterval(0.001))
    }

    static let cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = .current
        c.locale = Locale(identifier: "pt_BR")
        return c
    }()

    static func today() -> String { ymd(Date()) }
    static func ymd(_ d: Date) -> String {
        let c = cal.dateComponents([.year, .month, .day], from: d)
        return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
    }
    static func ymNow() -> String { String(today().prefix(7)) }
    static func parse(_ ymd: String) -> Date {
        let p = ymd.split(separator: "-").compactMap { Int($0) }
        guard p.count >= 2 else { return Date() }
        return cal.date(from: DateComponents(year: p[0], month: p[1], day: p.count > 2 ? p[2] : 1, hour: 12)) ?? Date()
    }
    static func ymAdd(_ ym: String, _ n: Int) -> String {
        let p = ym.split(separator: "-").compactMap { Int($0) }
        guard p.count == 2 else { return ym }
        var y = p[0], m = p[1] + n
        while m > 12 { m -= 12; y += 1 }
        while m < 1 { m += 12; y -= 1 }
        return String(format: "%04d-%02d", y, m)
    }
    static func lastDay(_ ym: String) -> Int {
        let d = parse(ym + "-01")
        return cal.range(of: .day, in: .month, for: d)?.count ?? 30
    }
    /// Mesmo dia k meses depois, encaixando meses curtos (parcelas)
    static func addMonths(_ ymd: String, _ k: Int) -> String {
        let ym = ymAdd(String(ymd.prefix(7)), k)
        let dia = Int(ymd.suffix(2)) ?? 1
        return ym + String(format: "-%02d", min(dia, lastDay(ym)))
    }
}

enum Ids {
    /// Igual a `Date.now().toString(36) + 5 letras aleatórias`
    static func make() -> String {
        let ms = UInt64(Date().timeIntervalSince1970 * 1000)
        let alfa = Array("0123456789abcdefghijklmnopqrstuvwxyz")
        let r = String((0..<5).map { _ in alfa[Int.random(in: 0..<36)] })
        return String(ms, radix: 36) + r
    }
}

// MARK: - Junção de meses (porte fiel de mesclarMes do web)

struct MonthDoc {
    var items: [Entry]
    var rm: [String: String]?       // nil = documento antigo sem avisos de remoção
    var updatedAt: String?

    init(items: [Entry], rm: [String: String]?, updatedAt: String?) {
        self.items = items; self.rm = rm; self.updatedAt = updatedAt
    }

    init(fields: [String: JSON]) {
        items = (fields["items"]?.array ?? []).compactMap { $0.object.map(Entry.init(raw:)) }
        if let r = fields["rm"]?.object {
            var m: [String: String] = [:]
            for (k, v) in r { if let s = v.string { m[k] = s } }
            rm = m
        } else { rm = nil }
        updatedAt = fields["updatedAt"]?.string
    }

    var fields: [String: JSON] {
        [
            "items": .array(items.map { $0.json }),
            "rm": .object((rm ?? [:]).mapValues { .string($0) }),
            "updatedAt": updatedAt.map { .string($0) } ?? .null
        ]
    }
}

enum Merge {
    static func podar(_ rm: [String: String]) -> [String: String] {
        let lim = ISO8601DateFormatter.fractional.string(from: Date().addingTimeInterval(-120 * 86400))
        return rm.filter { $0.value >= lim }
    }

    static func month(local: [Entry], localRm: [String: String], remote: MonthDoc?, desde: String?) -> (items: [Entry], rm: [String: String]) {
        let semId = (remote?.items ?? []).filter { $0.id.isEmpty }
        let rItems = (remote?.items ?? []).filter { !$0.id.isEmpty }
        let local = local.filter { !$0.id.isEmpty }
        let legado = remote?.rm == nil && !(remote?.items ?? []).isEmpty
        var rm = remote?.rm ?? [:]
        for (id, t) in localRm where rm[id] == nil || t > rm[id]! { rm[id] = t }
        var por: [String: Entry] = [:]
        var ordem: [String] = []
        for e in rItems {
            if por[e.id] == nil { ordem.append(e.id) }
            por[e.id] = e
        }
        for e in local {
            if let r = por[e.id] {
                if e.quando > r.quando { por[e.id] = e }
            } else {
                if legado && !(e.quando > (desde ?? "")) { continue }
                por[e.id] = e
                ordem.append(e.id)
            }
        }
        let items = ordem.compactMap { por[$0] }.filter { e in
            guard let t = rm[e.id] else { return true }
            return !(t >= e.quando)
        }
        return (items + semId, podar(rm))
    }

    /// Junta uma lista simples (ex.: categorias) em 3 vias, mantendo a ordem daqui
    static func list(was: [String], mine: [String], theirs: [String]) -> [String] {
        let r = field(was: .array(was.map(JSON.string)), mine: .array(mine.map(JSON.string)), theirs: .array(theirs.map(JSON.string)))
        return r.array?.compactMap(\.string) ?? mine
    }

    /// Junta um campo dos ajustes em 3 vias: o que era (`was`), o que mudou aqui (`mine`) e o que está na nuvem (`theirs`).
    /// Listas com `id` (cartões, fixas, metas) e dicionários (limites, fxDone) juntam item por item.
    static func field(was: JSON, mine: JSON, theirs: JSON) -> JSON {
        // base desconhecida numa lista/dicionário = "vazio": junta (soma) em vez de trocar tudo
        if case .null = was {
            if case .array = mine, case .array = theirs { return field(was: .array([]), mine: mine, theirs: theirs) }
            if case .object = mine, case .object = theirs { return field(was: .object([:]), mine: mine, theirs: theirs) }
        }
        if theirs == was { return mine }
        if mine == was { return theirs }
        switch (was, mine, theirs) {
        case let (.object(b), .object(m), .object(t)):
            var o = t
            for k in Set(b.keys).union(m.keys) where b[k] != m[k] {
                if let mv = m[k] {
                    o[k] = field(was: b[k] ?? .null, mine: mv, theirs: t[k] ?? .null)
                } else {
                    o.removeValue(forKey: k)
                }
            }
            return .object(o)
        case let (.array(b), .array(m), .array(t)):
            func key(_ e: JSON) -> String { e["id"]?.string ?? Stable.string(e) }
            let bk = Set(b.map(key)), mk = Set(m.map(key))
            // tira da nuvem só o que foi apagado aqui
            var out = t.filter { !(bk.contains(key($0)) && !mk.contains(key($0))) }
            // o que foi criado ou mudado aqui entra por cima, na ordem daqui
            for e in m where !b.contains(e) {
                if let i = out.firstIndex(where: { key($0) == key(e) }) { out[i] = e } else { out.append(e) }
            }
            // listas simples (categorias, formas de pagamento): mantém a ordem escolhida aqui
            if m.allSatisfy({ $0["id"] == nil }) {
                let ordem = m.map(key)
                out.sort { (ordem.firstIndex(of: key($0)) ?? Int.max) < (ordem.firstIndex(of: key($1)) ?? Int.max) }
            }
            return .array(out)
        default:
            return mine
        }
    }

    static func assinatura(_ items: [Entry], _ rm: [String: String]) -> String {
        items.map { "\($0.id):\($0.raw["_h"]?.string ?? Stable.hash($0.json)):\($0.quando)" }.sorted().joined(separator: "|")
            + "#" + rm.keys.sorted().joined(separator: ",")
    }
}

extension ISO8601DateFormatter {
    static let fractional: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()
}

// MARK: - Ajustes (config/main)

/// Os ajustes do usuário. Mantém o JSON completo; só lemos/escrevemos os campos que o app do iPhone usa.
struct Config: Equatable {
    var raw: [String: JSON]

    static let defaultOut = ["Moradia", "Mercado", "Alimentação", "Transporte", "Saúde", "Lazer", "Assinaturas", "Educação", "Roupas", "Casa", "Beleza", "Pets", "Viagem", "Presentes", "Impostos", "Outros"]
    static let defaultIn = ["Salário", "Freela", "Venda", "Reembolso", "Rendimentos", "Outros"]
    static let defaultFoto = ["Equipamento", "Manutenção", "Software e edição", "Divulgação", "Cursos", "Impostos", "Trabalho de fotografia"]
    static let defaultMets = ["Pix", "Débito", "Crédito", "Dinheiro", "Boleto", "Transferência"]

    static var blank: Config {
        Config(raw: [
            "v": .int(2),
            "cats": .object(["out": .array(defaultOut.map(JSON.string)), "in": .array(defaultIn.map(JSON.string))]),
            "fotoCats": .array(defaultFoto.map(JSON.string)), "mets": .array(defaultMets.map(JSON.string)),
            "budgets": .object([:]), "fixos": .array([]), "metas": .array([]), "cartoes": .array([]), "saldo": .null,
            "fechados": .object([:]), "quotes": .array([]), "autoFixos": .bool(true), "fxDone": .object([:]), "lastBackup": .null,
            "updatedAt": .string(Clock.nowISO())
        ])
    }

    func cats(_ k: Kind) -> [String] {
        let a = raw["cats"]?[k.rawValue]?.array?.compactMap { $0.string }
        return a ?? (k == .out ? Config.defaultOut : Config.defaultIn)
    }
    mutating func setCats(_ k: Kind, _ list: [String]) {
        var c = raw["cats"]?.object ?? [:]
        c[k.rawValue] = .array(list.map(JSON.string))
        raw["cats"] = .object(c)
    }
    var fotoCats: [String] { raw["fotoCats"]?.array?.compactMap { $0.string } ?? Config.defaultFoto }
    var mets: [String] { raw["mets"]?.array?.compactMap { $0.string } ?? Config.defaultMets }
    var cartoes: [Card] { (raw["cartoes"]?.array ?? []).compactMap { $0.object.map(Card.init(raw:)) } }
    var metodos: [String] { mets + cartoes.map(\.nome) }

    var budgets: [String: Int] {
        var o: [String: Int] = [:]
        for (k, v) in raw["budgets"]?.object ?? [:] { if let i = v.int { o[k] = i } }
        return o
    }
    mutating func setBudget(_ cat: String, _ v: Int?) {
        var b = raw["budgets"]?.object ?? [:]
        if let v, v > 0 { b[cat] = .int(Int64(v)) } else { b.removeValue(forKey: cat) }
        raw["budgets"] = .object(b)
    }

    var fixos: [Fixed] { (raw["fixos"]?.array ?? []).compactMap { $0.object.map(Fixed.init(raw:)) } }
    mutating func setFixos(_ l: [Fixed]) { raw["fixos"] = .array(l.map { .object($0.raw) }) }
    var metas: [Goal] { (raw["metas"]?.array ?? []).compactMap { $0.object.map(Goal.init(raw:)) } }
    mutating func setMetas(_ l: [Goal]) { raw["metas"] = .array(l.map { .object($0.raw) }) }
    mutating func setCartoes(_ l: [Card]) { raw["cartoes"] = .array(l.map { .object($0.raw) }) }

    /// Saldo real informado: valor, dia e momento da conferência
    var saldo: (v: Int, d: String, ts: String)? {
        guard let s = raw["saldo"]?.object, let v = s["v"]?.int, let d = s["d"]?.string else { return nil }
        return (v, d, s["ts"]?.string ?? "")
    }
    mutating func setSaldo(_ v: Int?) {
        if let v { raw["saldo"] = .object(["v": .int(Int64(v)), "d": .string(Clock.today()), "ts": .string(Clock.nowISO())]) }
        else { raw["saldo"] = .null }
    }
    var autoFixos: Bool { raw["autoFixos"]?.bool ?? true }
    var fxDone: [String: JSON] { raw["fxDone"]?.object ?? [:] }
    var updatedAt: String { raw["updatedAt"]?.string ?? "" }

    static func == (a: Config, b: Config) -> Bool { a.raw == b.raw }
}

struct Card: Identifiable, Hashable {
    var raw: [String: JSON]
    var id: String { raw["id"]?.string ?? "" }
    var nome: String { get { raw["nome"]?.string ?? "Cartão" } set { raw["nome"] = .string(newValue) } }
    var cor: String { get { raw["cor"]?.string ?? "#8B5CF6" } set { raw["cor"] = .string(newValue) } }
    var limite: Int { get { raw["limite"]?.int ?? 0 } set { raw["limite"] = .int(Int64(newValue)) } }
    var fech: Int { get { raw["fech"]?.int ?? 1 } set { raw["fech"] = .int(Int64(newValue)) } }
    var venc: Int { get { raw["venc"]?.int ?? 10 } set { raw["venc"] = .int(Int64(newValue)) } }
    static func new(nome: String, cor: String, limite: Int, fech: Int, venc: Int) -> Card {
        Card(raw: ["id": .string("c" + Ids.make()), "nome": .string(nome), "cor": .string(cor), "limite": .int(Int64(limite)), "fech": .int(Int64(fech)), "venc": .int(Int64(venc))])
    }
}

struct Fixed: Identifiable, Hashable {
    var raw: [String: JSON]
    var id: String { raw["id"]?.string ?? "" }
    var nome: String { get { raw["nome"]?.string ?? "" } set { raw["nome"] = .string(newValue) } }
    var v: Int { get { raw["v"]?.int ?? 0 } set { raw["v"] = .int(Int64(newValue)) } }
    var dia: Int { get { raw["dia"]?.int ?? 1 } set { raw["dia"] = .int(Int64(newValue)) } }
    var kind: Kind { get { raw["t"]?.string == "in" ? .in : .out } set { raw["t"] = .string(newValue.rawValue) } }
    var cat: String { get { raw["cat"]?.string ?? "" } set { raw["cat"] = .string(newValue) } }
    var area: String { raw["area"]?.string ?? "pessoal" }
    var met: String { raw["met"]?.string ?? "" }
    var varia: Bool { get { raw["varia"]?.truthy ?? false } set { raw["varia"] = .bool(newValue) } }
    var from: String? { raw["from"]?.string }
    static func new(nome: String, v: Int, dia: Int, kind: Kind, cat: String, varia: Bool) -> Fixed {
        Fixed(raw: ["id": .string("f" + Ids.make()), "nome": .string(nome), "v": .int(Int64(v)), "dia": .int(Int64(dia)), "t": .string(kind.rawValue),
                    "cat": .string(cat), "area": .string("pessoal"), "met": .string(""), "varia": .bool(varia), "from": .string(Clock.ymAdd(Clock.ymNow(), 1))])
    }
}

struct Goal: Identifiable, Hashable {
    var raw: [String: JSON]
    var id: String { raw["id"]?.string ?? "" }
    var nome: String { get { raw["nome"]?.string ?? "" } set { raw["nome"] = .string(newValue) } }
    var alvo: Int { get { raw["alvo"]?.int ?? 0 } set { raw["alvo"] = .int(Int64(newValue)) } }
    var guardado: Int { get { raw["guardado"]?.int ?? 0 } set { raw["guardado"] = .int(Int64(newValue)) } }
    var prazo: String { get { raw["prazo"]?.string ?? "" } set { raw["prazo"] = .string(newValue) } }
    var progresso: Double { alvo > 0 ? min(1, Double(guardado) / Double(alvo)) : 0 }
    static func new(nome: String, alvo: Int, guardado: Int, prazo: String) -> Goal {
        Goal(raw: ["id": .string("m" + Ids.make()), "nome": .string(nome), "alvo": .int(Int64(alvo)), "guardado": .int(Int64(guardado)), "prazo": .string(prazo), "hist": .array([])])
    }
}
