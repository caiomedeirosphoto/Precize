import SwiftUI
import UIKit

// MARK: - Cores

extension Color {
    init(hex: String) {
        var s = hex.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("#") { s.removeFirst() }
        var v: UInt64 = 0
        Scanner(string: s).scanHexInt64(&v)
        if s.count == 3 {
            let r = (v >> 8) & 0xF, g = (v >> 4) & 0xF, b = v & 0xF
            self = Color(red: Double(r * 17) / 255, green: Double(g * 17) / 255, blue: Double(b * 17) / 255)
        } else {
            self = Color(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
        }
    }
}

/// Visual neutro (preto, branco e cinzas) com cor só onde ajuda a ler:
/// verde = marca, ação principal e dinheiro entrando; vermelho = apagar e estouro; amarelo = pendente.
enum Theme {
    static let bg = Color(hex: "#09090A")
    static let s1 = Color(hex: "#151517")
    static let s2 = Color(hex: "#1D1D20")
    static let s3 = Color(hex: "#28282C")
    static let line = Color.white.opacity(0.08)
    static let green = Color(hex: "#2FDE8C")
    static let green2 = Color(hex: "#7CF0B5")
    static let greenDeep = Color(hex: "#1FB870")
    /// começo dos degradês verdes suaves (barras, anéis, interruptores)
    static let greenSoftStart = Color(hex: "#1C9A63")
    static let red = Color(hex: "#FF4D5A")
    /// vermelho/verde suaves para valores e seleção de Saída/Entrada (nem fortes, nem apagados)
    static let outSoft = Color(hex: "#FF6B72")
    static let inSoft = Color(hex: "#3FE296")
    static let yellow = Color(hex: "#FFC447")
    static let blue = Color(hex: "#6E8BFA")
    static let text = Color.white
    static let text2 = Color.white.opacity(0.6)
    static let text3 = Color.white.opacity(0.36)
    /// fundo dos ícones neutros (categorias, formas de pagamento, ajustes)
    static let iconBg = Color(hex: "#232327")

    static let greenGradient = LinearGradient(colors: [greenDeep, green, green2], startPoint: .bottomLeading, endPoint: .topTrailing)

    static let spring = Animation.spring(response: 0.38, dampingFraction: 0.86)
    static let snappy = Animation.spring(response: 0.28, dampingFraction: 0.82)
    static let bouncy = Animation.spring(response: 0.42, dampingFraction: 0.68)

    /// só dois formatos no app: pílula (Capsule) para controles e este canto para cartões
    static let radius: CGFloat = 28
    static let pad: CGFloat = 20
}

// MARK: - Categorias e formas de pagamento

struct CatStyle {
    let color: Color
    let symbol: String
}

enum Cats {
    private static let map: [String: (String, String)] = [
        "Alimentação": ("#FF4D6D", "fork.knife"), "Mercado": ("#2FD889", "cart.fill"), "Moradia": ("#5B7CFA", "house.fill"),
        "Transporte": ("#22C3B5", "car.fill"), "Saúde": ("#34C759", "heart.fill"), "Lazer": ("#9B6BFF", "gamecontroller.fill"),
        "Assinaturas": ("#F5B83D", "arrow.triangle.2.circlepath"), "Educação": ("#3B9BFF", "graduationcap.fill"),
        "Roupas": ("#FF7A45", "tshirt.fill"), "Casa": ("#14B8A6", "sofa.fill"), "Beleza": ("#EC4899", "scissors"),
        "Pets": ("#F59E0B", "pawprint.fill"), "Viagem": ("#06B6D4", "airplane"), "Presentes": ("#F43F5E", "gift.fill"),
        "Impostos": ("#94A3B8", "building.columns.fill"), "Outros": ("#8E8E93", "square.grid.2x2.fill"),
        "Salário": ("#2FD889", "banknote.fill"), "Freela": ("#22C3B5", "briefcase.fill"), "Venda": ("#34D399", "tag.fill"),
        "Reembolso": ("#60A5FA", "arrow.uturn.backward"), "Rendimentos": ("#A3E635", "chart.line.uptrend.xyaxis"),
        "Equipamento": ("#F97316", "camera.fill"), "Manutenção": ("#EAB308", "wrench.and.screwdriver.fill"),
        "Software e edição": ("#A855F7", "wand.and.stars"), "Divulgação": ("#EC4899", "megaphone.fill"), "Cursos": ("#3B82F6", "book.fill"),
        "Trabalho de fotografia": ("#2FD889", "camera.aperture"), "Café": ("#C08457", "cup.and.saucer.fill"),
        "Restaurante": ("#FF4D6D", "fork.knife"), "Combustível": ("#22C3B5", "fuelpump.fill"), "Farmácia": ("#34C759", "cross.case.fill"),
        "Housing": ("#5B7CFA", "house.fill"), "Groceries": ("#2FD889", "cart.fill"), "Dining": ("#FF4D6D", "fork.knife"),
        "Transportation": ("#22C3B5", "car.fill"), "Health": ("#34C759", "heart.fill"), "Entertainment": ("#9B6BFF", "gamecontroller.fill"),
        "Subscriptions": ("#F5B83D", "arrow.triangle.2.circlepath"), "Salary": ("#2FD889", "banknote.fill"), "Other": ("#8E8E93", "square.grid.2x2.fill")
    ]
    private static let palette = ["#7489F6", "#4FCBB2", "#F2A160", "#A985F5", "#F27575", "#5EB1EC", "#E9C653", "#93C76D", "#EC89B5", "#9CA7BA", "#5ECC8C", "#D69962"]
    private static let keywords: [(String, String)] = [
        ("comida", "fork.knife"), ("aliment", "fork.knife"), ("restaur", "fork.knife"), ("mercad", "cart.fill"), ("carro", "car.fill"),
        ("uber", "car.fill"), ("gasol", "fuelpump.fill"), ("saúde", "heart.fill"), ("médic", "stethoscope"), ("academ", "dumbbell.fill"),
        ("viag", "airplane"), ("casa", "house.fill"), ("aluguel", "house.fill"), ("luz", "bolt.fill"), ("energia", "bolt.fill"),
        ("água", "drop.fill"), ("internet", "wifi"), ("celular", "iphone"), ("telefone", "phone.fill"), ("filho", "figure.and.child.holdinghands"),
        ("escola", "graduationcap.fill"), ("livro", "book.fill"), ("jogo", "gamecontroller.fill"), ("música", "music.note"),
        ("presente", "gift.fill"), ("doaç", "hands.sparkles.fill"), ("igreja", "building.fill"), ("invest", "chart.line.uptrend.xyaxis"),
        ("cart", "creditcard.fill"), ("banco", "building.columns.fill"), ("pet", "pawprint.fill"), ("cachorr", "pawprint.fill"),
        ("gato", "pawprint.fill"), ("roupa", "tshirt.fill"), ("beleza", "scissors"), ("cabel", "scissors"), ("foto", "camera.fill"),
        ("câmer", "camera.fill"), ("lazer", "party.popper.fill"), ("bar", "wineglass.fill"), ("café", "cup.and.saucer.fill"),
        ("delivery", "takeoutbag.and.cup.and.straw.fill"), ("ifood", "takeoutbag.and.cup.and.straw.fill"), ("sal", "banknote.fill")
    ]

    /// Cor suave da categoria (gráficos e barras) e ícone vazado (sem ".fill")
    static func style(_ name: String) -> CatStyle {
        let symbol: String
        let hex: String
        if let m = map[name] {
            symbol = m.1
            hex = soft[m.0] ?? m.0
        } else {
            let low = name.lowercased()
            var h: UInt32 = 5381
            for u in name.unicodeScalars { h = (h &* 33) ^ u.value }
            hex = palette[Int(h % UInt32(palette.count))]
            symbol = keywords.first(where: { low.contains($0.0) })?.1 ?? "tag"
        }
        return CatStyle(color: Color(hex: hex), symbol: outline(symbol))
    }

    /// cores do mapa antigo trocadas pelos tons da paleta (vivos na medida, sem neon)
    private static let soft: [String: String] = [
        "#FF4D6D": "#F27575", "#2FD889": "#5ECC8C", "#5B7CFA": "#7489F6", "#22C3B5": "#4FCBB2", "#34C759": "#93C76D",
        "#9B6BFF": "#A985F5", "#F5B83D": "#E9C653", "#3B9BFF": "#5EB1EC", "#FF7A45": "#F2A160", "#14B8A6": "#4FCBB2",
        "#EC4899": "#EC89B5", "#F59E0B": "#F2A160", "#06B6D4": "#5EB1EC", "#F43F5E": "#F27575", "#94A3B8": "#9CA7BA",
        "#8E8E93": "#9CA7BA", "#34D399": "#5ECC8C", "#60A5FA": "#5EB1EC", "#A3E635": "#93C76D", "#F97316": "#F2A160",
        "#EAB308": "#E9C653", "#A855F7": "#A985F5", "#3B82F6": "#7489F6", "#C08457": "#D69962"
    ]

    /// Versão vazada do símbolo (o app usa ícones de contorno; preenchido só no que está selecionado)
    static func outline(_ symbol: String) -> String {
        symbol.hasSuffix(".fill") ? String(symbol.dropLast(5)) : symbol
    }

    static func color(_ name: String) -> Color { style(name).color }
}

enum Methods {
    static func symbol(_ m: String) -> String {
        switch m {
        case "Pix": return "bolt"
        case "Débito", "Debit": return "creditcard"
        case "Crédito", "Credit": return "creditcard.and.123"
        case "Dinheiro", "Cash": return "banknote"
        case "Boleto", "Check": return "barcode"
        case "Transferência", "Transfer": return "arrow.left.arrow.right"
        default: return "creditcard"
        }
    }
}

// MARK: - Dinheiro e datas

enum Fmt {
    private static let br: NumberFormatter = {
        let f = NumberFormatter()
        f.locale = Locale(identifier: "pt_BR")
        f.numberStyle = .decimal
        f.minimumFractionDigits = 2
        f.maximumFractionDigits = 2
        return f
    }()
    private static let br0: NumberFormatter = {
        let f = NumberFormatter()
        f.locale = Locale(identifier: "pt_BR")
        f.numberStyle = .decimal
        f.maximumFractionDigits = 0
        return f
    }()

    /// R$ 1.234,56
    static func money(_ c: Int, sign: Bool = false) -> String {
        let s = br.string(from: NSNumber(value: Double(abs(c)) / 100)) ?? "0,00"
        let pre = c < 0 ? "−" : (sign && c > 0 ? "+" : "")
        return pre + "R$ " + s
    }
    /// R$ 1.235 (sem centavos)
    static func money0(_ c: Int) -> String {
        let s = br0.string(from: NSNumber(value: (Double(abs(c)) / 100).rounded())) ?? "0"
        return (c < 0 ? "−" : "") + "R$ " + s
    }
    /// R$ 12,4 mil
    static func short(_ c: Int) -> String {
        let v = Double(abs(c)) / 100
        let sg = c < 0 ? "−" : ""
        if v >= 1_000_000 { return sg + "R$ " + String(format: "%.1f", v / 1_000_000).replacingOccurrences(of: ".", with: ",") + " mi" }
        if v >= 10_000 { return sg + "R$ " + String(format: "%.1f", v / 1000).replacingOccurrences(of: ".", with: ",").replacingOccurrences(of: ",0", with: "") + " mil" }
        return sg + money0(c).replacingOccurrences(of: "−", with: "")
    }
    /// Partes para o número grande: ("R$", "1.234", ",56")
    static func parts(_ c: Int) -> (String, String, String) {
        let s = br.string(from: NSNumber(value: Double(abs(c)) / 100)) ?? "0,00"
        let p = s.split(separator: ",", maxSplits: 1).map(String.init)
        return ("R$", (c < 0 ? "−" : "") + (p.first ?? "0"), "," + (p.count > 1 ? p[1] : "00"))
    }

    static let monthNames = ["janeiro", "fevereiro", "março", "abril", "maio", "junho", "julho", "agosto", "setembro", "outubro", "novembro", "dezembro"]
    static let monthShort = ["jan", "fev", "mar", "abr", "mai", "jun", "jul", "ago", "set", "out", "nov", "dez"]
    static let weekdays = ["domingo", "segunda", "terça", "quarta", "quinta", "sexta", "sábado"]

    static func monthTitle(_ ym: String) -> String {
        let p = ym.split(separator: "-").compactMap { Int($0) }
        guard p.count == 2 else { return ym }
        let nome = monthNames[p[1] - 1].capitalized
        return p[0] == Int(Clock.ymNow().prefix(4)) ? nome : "\(nome) de \(p[0])"
    }
    static func monthShortTitle(_ ym: String) -> String {
        let p = ym.split(separator: "-").compactMap { Int($0) }
        guard p.count == 2 else { return ym }
        return monthShort[p[1] - 1].capitalized
    }
    /// "Hoje", "Ontem", "Segunda, 14 de dezembro"
    static func day(_ ymd: String) -> String {
        let hoje = Clock.today()
        if ymd == hoje { return "Hoje" }
        if ymd == Clock.ymd(Clock.cal.date(byAdding: .day, value: -1, to: Date())!) { return "Ontem" }
        if ymd == Clock.ymd(Clock.cal.date(byAdding: .day, value: 1, to: Date())!) { return "Amanhã" }
        let d = Clock.parse(ymd)
        let c = Clock.cal.dateComponents([.weekday, .day, .month, .year], from: d)
        var s = weekdays[(c.weekday ?? 1) - 1].capitalized + ", \(c.day ?? 1) de " + monthNames[(c.month ?? 1) - 1]
        if c.year != Int(hoje.prefix(4)) { s += " de \(c.year ?? 0)" }
        return s
    }
    /// "16 dez"
    static func dayShort(_ ymd: String) -> String {
        let p = ymd.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3 else { return ymd }
        return "\(p[2]) \(monthShort[p[1] - 1])"
    }
    static func greeting() -> String {
        let h = Clock.cal.component(.hour, from: Date())
        return h < 5 ? "Boa noite" : h < 12 ? "Bom dia" : h < 18 ? "Boa tarde" : "Boa noite"
    }
    /// Lê "1.234,56" ou "1234.56" em centavos
    static func parse(_ s: String) -> Int? {
        var t = s.replacingOccurrences(of: "R$", with: "").replacingOccurrences(of: " ", with: "").replacingOccurrences(of: "\u{00A0}", with: "")
        if t.isEmpty { return nil }
        if t.contains(",") { t = t.replacingOccurrences(of: ".", with: "").replacingOccurrences(of: ",", with: ".") }
        guard let d = Double(t) else { return nil }
        return Int((d * 100).rounded())
    }
}

// MARK: - Tipografia (fonte do iPhone, SF Pro)

extension Font {
    /// Fonte do sistema com um pouco mais de corpo: o texto comum sai em "medium" em vez de "regular".
    /// Títulos e valores continuam semibold/bold, como nos apps grandes (sem exagerar no negrito).
    static func app(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight == .regular ? .medium : weight)
    }
    static func num(_ size: CGFloat, _ weight: Font.Weight = .semibold) -> Font { app(size, weight) }
    static func rounded(_ size: CGFloat, _ weight: Font.Weight = .semibold) -> Font { app(size, weight) }
}
