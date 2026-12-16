import Foundation

/// Dados de exemplo (modo demonstração, usado nas capturas de tela automáticas)
enum Demo {
    struct Rng {
        var s: UInt64
        mutating func next() -> Double {
            s = s &* 6364136223846793005 &+ 1442695040888963407
            return Double((s >> 33) % 1_000_000) / 1_000_000
        }
        mutating func pick<T>(_ a: [T]) -> T { a[Int(next() * Double(a.count)) % a.count] }
    }

    static var args: [String: String] {
        var o: [String: String] = [:]
        let a = ProcessInfo.processInfo.arguments
        var i = 1
        while i < a.count {
            if a[i].hasPrefix("-"), i + 1 < a.count { o[String(a[i].dropFirst())] = a[i + 1]; i += 2 } else { i += 1 }
        }
        return o
    }
    static var isOn: Bool { args["demo"] == "1" }
    static var screen: String { args["screen"] ?? "" }

    @MainActor
    static func fill(_ store: Store) {
        var cfg = Config.blank
        cfg.setCartoes([
            Card(raw: ["id": .string("c1"), "nome": .string("Nubank"), "cor": .string("#8B5CF6"), "limite": .int(800000), "fech": .int(3), "venc": .int(10)]),
            Card(raw: ["id": .string("c2"), "nome": .string("Inter"), "cor": .string("#F59E0B"), "limite": .int(450000), "fech": .int(20), "venc": .int(28)])
        ])
        cfg.raw["budgets"] = .object(["Alimentação": .int(90000), "Mercado": .int(120000), "Lazer": .int(40000), "Transporte": .int(50000), "Assinaturas": .int(15000)])
        cfg.setFixos([
            Fixed(raw: ["id": .string("f1"), "nome": .string("Aluguel"), "v": .int(180000), "dia": .int(5), "t": .string("out"), "cat": .string("Moradia"), "area": .string("pessoal"), "met": .string("Pix"), "varia": .bool(false)]),
            Fixed(raw: ["id": .string("f2"), "nome": .string("Internet"), "v": .int(11990), "dia": .int(12), "t": .string("out"), "cat": .string("Moradia"), "area": .string("pessoal"), "met": .string("Débito"), "varia": .bool(false)]),
            Fixed(raw: ["id": .string("f3"), "nome": .string("Academia"), "v": .int(9990), "dia": .int(15), "t": .string("out"), "cat": .string("Saúde"), "area": .string("pessoal"), "met": .string("Crédito"), "varia": .bool(false)]),
            Fixed(raw: ["id": .string("f4"), "nome": .string("Spotify"), "v": .int(2190), "dia": .int(18), "t": .string("out"), "cat": .string("Assinaturas"), "area": .string("pessoal"), "met": .string("Nubank"), "varia": .bool(false)]),
            Fixed(raw: ["id": .string("f5"), "nome": .string("Salário"), "v": .int(650000), "dia": .int(5), "t": .string("in"), "cat": .string("Salário"), "area": .string("pessoal"), "met": .string("Pix"), "varia": .bool(false)])
        ])
        cfg.setMetas([
            Goal(raw: ["id": .string("m1"), "nome": .string("Reserva de emergência"), "alvo": .int(2000000), "guardado": .int(1240000), "prazo": .string("2027-06")]),
            Goal(raw: ["id": .string("m2"), "nome": .string("Viagem para o Chile"), "alvo": .int(800000), "guardado": .int(310000), "prazo": .string("2027-03")]),
            Goal(raw: ["id": .string("m3"), "nome": .string("Câmera nova"), "alvo": .int(1200000), "guardado": .int(950000), "prazo": .string("2027-01")])
        ])
        store.config = cfg

        var rng = Rng(s: 42)
        let hoje = Clock.today()
        let ymHoje = Clock.ymNow()
        let diaHoje = Int(hoje.suffix(2)) ?? 16
        var months: [String: [Entry]] = [:]
        var n = 0
        func add(_ ym: String, _ dia: Int, _ k: Kind, _ v: Int, _ desc: String, _ cat: String, _ met: String, paid: Bool = true) {
            let d = ym + String(format: "-%02d", min(dia, Clock.lastDay(ym)))
            n += 1
            let ts = d + String(format: "T%02d:%02d:00.000Z", 9 + n % 12, n % 60)
            var e = Entry(raw: [
                "id": .string("demo\(n)"), "t": .string(k.rawValue), "v": .int(Int64(v)), "desc": .string(desc), "cat": .string(cat),
                "area": .string("pessoal"), "met": .string(met), "cc": .null, "st": .string(paid ? "pago" : "pend"), "obs": .string(""),
                "d": .string(d), "fx": .null, "q": .null, "del": .null, "ts": .string(ts)
            ])
            e.raw["up"] = .string(ts)
            e.raw["_h"] = .string(Stable.hash(e.json))
            months[ym, default: []].append(e)
        }
        let gastos: [(String, String, [Int], [String])] = [
            ("Alimentação", "Almoço", [3290, 4150, 2890, 5600], ["Pix", "Nubank", "Débito"]),
            ("Alimentação", "iFood", [5890, 7240, 4390], ["Nubank", "Crédito"]),
            ("Alimentação", "Café", [890, 1250, 1500], ["Pix", "Débito"]),
            ("Mercado", "Supermercado", [18740, 24390, 9860, 31220], ["Débito", "Nubank"]),
            ("Transporte", "Uber", [1890, 2340, 3120, 1460], ["Nubank", "Pix"]),
            ("Transporte", "Combustível", [15000, 18000], ["Débito"]),
            ("Lazer", "Cinema", [6400, 4800], ["Nubank"]),
            ("Lazer", "Show", [18000], ["Inter"]),
            ("Saúde", "Farmácia", [4790, 8920, 2350], ["Pix", "Débito"]),
            ("Roupas", "Camiseta", [8990, 12990], ["Inter"]),
            ("Casa", "Material de limpeza", [3890, 5240], ["Pix"]),
            ("Beleza", "Barbeiro", [5000], ["Pix"]),
            ("Pets", "Ração", [12900], ["Débito"]),
            ("Educação", "Curso online", [9700], ["Nubank"])
        ]
        for back in (0...5).reversed() {
            let ym = Clock.ymAdd(ymHoje, -back)
            let ate = back == 0 ? diaHoje : Clock.lastDay(ym)
            add(ym, 5, .in, 650000, "Salário", "Salário", "Pix")
            if back % 2 == 0 { add(ym, 14, .in, 120000 + Int(rng.next() * 60000) / 100 * 100, "Ensaio fotográfico", "Freela", "Pix") }
            add(ym, 5, .out, 180000, "Aluguel", "Moradia", "Pix", paid: back > 0 || diaHoje >= 5)
            add(ym, 12, .out, 11990, "Internet", "Moradia", "Débito", paid: back > 0 || diaHoje >= 12)
            add(ym, 15, .out, 9990, "Academia", "Saúde", "Crédito", paid: back > 0 || diaHoje >= 15)
            add(ym, 18, .out, 2190, "Spotify", "Assinaturas", "Nubank", paid: back > 0 || diaHoje >= 18)
            add(ym, 9, .out, 5590, "Netflix", "Assinaturas", "Nubank")
            let qtd = back == 0 ? max(6, diaHoje * 2 / 3) : 16 + Int(rng.next() * 6)
            for _ in 0..<qtd {
                let g = rng.pick(gastos)
                let dia = 1 + Int(rng.next() * Double(max(1, ate)))
                add(ym, dia, .out, rng.pick(g.2), g.1, g.0, rng.pick(g.3))
            }
        }
        // o que ainda vem neste mês
        add(ymHoje, min(28, diaHoje + 4), .out, 34900, "Conta de luz", "Moradia", "Boleto", paid: false)
        add(ymHoje, min(28, diaHoje + 9), .in, 85000, "Ensaio de casamento", "Freela", "Pix", paid: false)
        // hoje
        add(ymHoje, diaHoje, .out, 3890, "Almoço", "Alimentação", "Pix")
        add(ymHoje, diaHoje, .out, 1450, "Café", "Alimentação", "Pix")
        store.months = months
        store.rm = [:]
        // saldo real conferido no começo do mês passado
        store.config.raw["saldo"] = .object(["v": .int(312051), "d": .string(Clock.ymAdd(ymHoje, -1) + "-01"), "ts": .string(Clock.ymAdd(ymHoje, -1) + "-01T08:00:00.000Z")])
        store.revision += 1
    }
}
