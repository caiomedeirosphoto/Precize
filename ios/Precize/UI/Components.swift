import SwiftUI

// MARK: - Liquid Glass

/// Sempre o vidro padrão do sistema (.regular): ele segue sozinho o ajuste de
/// transparência do Liquid Glass (Ajustes > Aparência), Reduzir Transparência e
/// Aumentar Contraste — igual às barras e botões dos apps da Apple.
func makeGlass(_ tint: Color?, _ interactive: Bool) -> Glass {
    var g: Glass = .regular
    if let tint { g = g.tint(tint) }
    if interactive { g = g.interactive() }
    return g
}

extension View {
    /// Vidro líquido do sistema em qualquer forma (segue o ajuste de transparência do iPhone)
    func glass<S: Shape>(_ shape: S, tint: Color? = nil, interactive: Bool = false) -> some View {
        glassEffect(makeGlass(tint, interactive), in: shape)
    }
    func glassCard(_ radius: CGFloat = Theme.radius, tint: Color? = nil, interactive: Bool = false) -> some View {
        glass(RoundedRectangle(cornerRadius: radius, style: .continuous), tint: tint, interactive: interactive)
    }
    /// Controles flutuantes: vidro do sistema
    func glassCapsule(tint: Color? = nil, interactive: Bool = false) -> some View {
        glass(Capsule(), tint: tint, interactive: interactive)
    }
    func glassCircle(tint: Color? = nil, interactive: Bool = false) -> some View {
        glass(Circle(), tint: tint, interactive: interactive)
    }
    /// Superfície tonal (camada de conteúdo, sem vidro): cor suave + borda fina.
    /// Vidro fica só nos controles que flutuam; dentro de folhas e no conteúdo usa isto.
    func tonal<S: InsettableShape>(_ shape: S, _ color: Color, _ opacity: Double = 0.14) -> some View {
        background(
            shape.fill(color.opacity(opacity))
                .overlay(shape.strokeBorder(color.opacity(min(0.4, opacity + 0.1)), lineWidth: 0.7))
        )
    }
    /// Cartão sólido (conteúdo): superfície escura com borda fininha
    func surface(_ radius: CGFloat = Theme.radius, fill: Color = Theme.s1) -> some View {
        background(
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(fill)
                .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(Theme.line, lineWidth: 0.6))
        )
    }
    /// Grupo/cartão DENTRO de folha de vidro: branco translúcido (deixa o vidro aparecer, nunca cinza opaco)
    func sheetSurface(_ radius: CGFloat = 26) -> some View {
        background(
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(Color.white.opacity(0.07))
                .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(Color.white.opacity(0.07), lineWidth: 0.6))
        )
    }
    /// Mesmo, em pílula (campos e linhas soltas dentro de folhas de vidro)
    func sheetPill() -> some View {
        background(
            Capsule().fill(Color.white.opacity(0.08))
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.07), lineWidth: 0.6))
        )
    }
    /// Mesma superfície, em pílula (linhas soltas, campos, botões)
    func surfacePill(fill: Color = Theme.s2) -> some View {
        background(
            Capsule().fill(fill)
                .overlay(Capsule().strokeBorder(Theme.line, lineWidth: 0.6))
        )
    }
    /// O conteúdo some suavemente sob a barra de status (telas sem barra de navegação)
    func topFade(_ height: CGFloat = 56) -> some View {
        mask {
            VStack(spacing: 0) {
                LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .clear, location: 0.5), .init(color: .black, location: 1)],
                               startPoint: .top, endPoint: .bottom)
                    .frame(height: height)
                Color.black
            }
            .ignoresSafeArea()
        }
    }
}

// MARK: - Botões

/// Toque com afundada suave (estilo dos apps da Apple)
/// Vibra de leve quando o toque vira ação (não ao encostar nem ao rolar a lista por cima do botão)
struct PressStyle: PrimitiveButtonStyle {
    var scale: CGFloat = 0.96
    func makeBody(configuration: Configuration) -> some View {
        PressBody(configuration: configuration, scale: scale)
    }
}

private struct PressBody: View {
    let configuration: PrimitiveButtonStyleConfiguration
    let scale: CGFloat
    @State private var taps = 0
    var body: some View {
        Button { taps += 1; configuration.trigger() } label: { configuration.label }
            .buttonStyle(PressVisual(scale: scale))
            .sensoryFeedback(.impact(flexibility: .soft, intensity: 0.55), trigger: taps)
    }
}

private struct PressVisual: ButtonStyle {
    let scale: CGFloat
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(.spring(response: 0.22, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

extension PrimitiveButtonStyle where Self == PressStyle {
    static var press: PressStyle { PressStyle() }
    static var pressSoft: PressStyle { PressStyle(scale: 0.98) }
}

/// Botão principal verde (CTA)
struct PrimaryButton: View {
    let title: String
    var symbol: String? = nil
    var enabled: Bool = true
    var tint: Color = Theme.green
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let symbol { Image(systemName: symbol).font(.system(size: 17, weight: .bold)).contentTransition(.symbolEffect(.replace)) }
                Text(title).font(.app(17, .semibold)).tracking(-0.17)
                    .contentTransition(.interpolate)
            }
            .foregroundStyle(enabled ? Color.black : Theme.text2)
            .frame(maxWidth: .infinity)
            .frame(height: 56)
            .background(Capsule().fill(enabled ? AnyShapeStyle(tint) : AnyShapeStyle(Theme.s3)))
            .overlay(Capsule().strokeBorder(.white.opacity(enabled ? 0.2 : 0.06), lineWidth: 0.7).blendMode(.plusLighter))
            .shadow(color: .black.opacity(enabled ? 0.25 : 0), radius: 10, y: 5)
            .contentShape(Capsule())
        }
        .buttonStyle(.press)
        .disabled(!enabled)
        .animation(Theme.snappy, value: enabled)
    }
}

/// Botão redondo de vidro (fechar, voltar, ações da barra)
/// Ícone do app: os desenhos próprios ("ic-…", traço cheinho) ou um SF Symbol
struct Glyph: View {
    let symbol: String
    var size: CGFloat = 20
    var weight: Font.Weight = .semibold
    var body: some View {
        if symbol.hasPrefix("ic-") {
            Image(symbol)
                .renderingMode(.template)
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .frame(width: size, height: size)
        } else {
            Image(systemName: symbol)
                .font(.system(size: size * 0.86, weight: weight))
        }
    }
}

struct GlassIconButton: View {
    let symbol: String
    var size: CGFloat = 44
    var tint: Color? = nil
    var label: String = ""
    let action: () -> Void
    @State private var taps = 0

    var body: some View {
        Button { taps += 1; action() } label: {
            Glyph(symbol: symbol, size: size * 0.46)
                .foregroundStyle(.white)
                .frame(width: size, height: size)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .glassCircle(tint: tint, interactive: true)
        .sensoryFeedback(.impact(flexibility: .soft, intensity: 0.6), trigger: taps)
        .accessibilityLabel(label.isEmpty ? symbol : label)
    }
}

// MARK: - Ícones

/// Ícone da categoria: círculo neutro com o símbolo vazado (cor só nos gráficos)
struct CatIcon: View {
    let cat: String
    var size: CGFloat = 42
    var body: some View {
        NeutralIcon(symbol: Cats.style(cat).symbol, size: size)
    }
}

/// Ícone da forma de pagamento; cartão de crédito ganha um toque da cor do cartão
struct MetIcon: View {
    let met: String
    var cards: [Card] = []
    var size: CGFloat = 34
    var body: some View {
        let card = cards.first { $0.nome == met }
        NeutralIcon(symbol: card != nil ? "creditcard" : Methods.symbol(met), size: size,
                    tint: card.map { Color(hex: $0.cor) } ?? .white)
    }
}

/// Base de todos os ícones redondos do app: fundo cinza, borda fininha, símbolo de contorno
struct NeutralIcon: View {
    let symbol: String
    var size: CGFloat = 40
    var tint: Color = .white
    var filled = false
    @Environment(\.onGlassSheet) private var onGlass
    var body: some View {
        Circle()
            .fill(filled ? Color.white : (onGlass ? Color.white.opacity(0.1) : Theme.iconBg))
            .overlay(Circle().strokeBorder(Color.white.opacity(filled ? 0 : 0.07), lineWidth: 0.6))
            .overlay(
                Image(systemName: Cats.outline(symbol))
                    .symbolVariant(filled ? .fill : .none)
                    .font(.system(size: size * 0.42, weight: .medium))
                    .foregroundStyle(filled ? Color.black : tint.opacity(0.92))
            )
            .frame(width: size, height: size)
    }
}

/// Ícone com um toque de cor (fundo da cor bem suave, desenho na cor)
struct TintIcon: View {
    let symbol: String
    var size: CGFloat = 40
    let color: Color
    var body: some View {
        Circle()
            .fill(color.opacity(0.15))
            .overlay(Circle().strokeBorder(color.opacity(0.22), lineWidth: 0.7))
            .overlay(
                Glyph(symbol: symbol, size: size * 0.46)
                    .foregroundStyle(color)
            )
            .frame(width: size, height: size)
    }
}

/// Avatar com a inicial do nome
struct Avatar: View {
    let name: String
    var size: CGFloat = 40
    var body: some View {
        Circle()
            .fill(LinearGradient(colors: [Color(hex: "#2B3138"), Color(hex: "#14181C")], startPoint: .top, endPoint: .bottom))
            .overlay(Text(String(name.prefix(1)).uppercased()).font(.app(size * 0.42, .semibold)).tracking(-(size * 0.42) * 0.015).foregroundStyle(.white))
            .overlay(Circle().strokeBorder(Color.white.opacity(0.14), lineWidth: 1))
            .frame(width: size, height: size)
    }
}

// MARK: - Valores

/// Número grande do jeito do app: "R$" pequeno, inteiro grande e centavos menores
struct AmountText: View {
    let cents: Int
    var size: CGFloat = 44
    var color: Color = .white
    var showCents = true
    var body: some View {
        let p = Fmt.parts(cents)
        HStack(alignment: .firstTextBaseline, spacing: size * 0.06) {
            Text(p.0).font(.app(size * 0.42, .semibold)).tracking(-(size * 0.42) * 0.015).foregroundStyle(color.opacity(0.6))
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                Text(p.1).font(.app(size, .bold)).tracking(-(size) * 0.015)
                if showCents { Text(p.2).font(.app(size * 0.5, .semibold)).tracking(-(size * 0.5) * 0.015).foregroundStyle(color.opacity(0.6)) }
            }
        }
        .foregroundStyle(color)
        .contentTransition(.numericText(value: Double(cents)))
        .lineLimit(1)
        .minimumScaleFactor(0.5)
    }
}

/// Valor de um lançamento: −R$ 38,90 (vermelho só se quiser), +R$ 1.200,00 verde
struct EntryAmount: View {
    let e: Entry
    var size: CGFloat = 16
    var body: some View {
        Text((e.kind == .in ? "+" : "−") + Fmt.money(e.v))
            .font(.app(size, .semibold)).tracking(-(size) * 0.015)
            .foregroundStyle(e.kind == .in ? Theme.green : .white)
            .opacity(e.paid ? 1 : 0.8)
    }
}

// MARK: - Linhas e grupos

struct EntryRow: View {
    @Environment(\.onGlassSheet) private var onGlass
    let e: Entry
    var showDate = false
    var cards: [Card] = []

    var body: some View {
        HStack(spacing: 14) {
            CatIcon(cat: e.cat, size: 42)
            VStack(alignment: .leading, spacing: 3) {
                Text(e.desc.isEmpty ? e.cat : e.desc)
                    .font(.app(16, .semibold)).tracking(-0.16)
                    .foregroundStyle(.white)
                    .lineLimit(1)
                HStack(spacing: 5) {
                    Text(showDate ? Fmt.dayShort(e.d) : e.cat)
                    if !e.met.isEmpty { Text("·"); Text(e.met) }
                    if let n = e.parcelaN, let t = e.parcelaT {
                        Text("\(n)/\(t)").font(.app(11, .bold))
                            .padding(.horizontal, 5).padding(.vertical, 1)
                            .background(Capsule().fill(onGlass ? Color.white.opacity(0.1) : Theme.s3))
                    }
                }
                .font(.app(13))
                .foregroundStyle(Theme.text2)
                .lineLimit(1)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 3) {
                EntryAmount(e: e)
                if !e.paid {
                    Text(e.kind == .in ? "A receber" : "A pagar")
                        .font(.app(11, .semibold))
                        .foregroundStyle(Theme.yellow)
                }
            }
        }
        .padding(.vertical, 10)
        .contentShape(Rectangle())
    }
}

/// Título de seção com ação opcional à direita
struct SectionHeader: View {
    let title: String
    var action: String? = nil
    var onAction: (() -> Void)? = nil
    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(.app(20, .bold)).tracking(-0.4).foregroundStyle(.white)
            Spacer()
            if let action, let onAction {
                Button(action: onAction) {
                    HStack(spacing: 3) {
                        Text(action)
                        Image(systemName: "chevron.right").font(.system(size: 11, weight: .bold))
                    }
                    .font(.app(15, .semibold)).tracking(-0.15)
                    .foregroundStyle(Color.white.opacity(0.7))
                }
                .buttonStyle(.press)
            }
        }
        .padding(.horizontal, 4)
    }
}

/// Grupo de linhas no estilo Ajustes, com divisórias
struct RowGroup<Content: View>: View {
    @ViewBuilder let content: Content
    @Environment(\.onGlassSheet) private var onGlass
    var body: some View {
        let group = VStack(spacing: 0) { content }.padding(.horizontal, 16)
        if onGlass { group.sheetSurface() } else { group.surface() }
    }
}

struct Divider2: View {
    var inset: CGFloat = 56
    @Environment(\.onGlassSheet) private var onGlass
    var body: some View {
        Rectangle().fill(onGlass ? Color.white.opacity(0.09) : Theme.line).frame(height: 0.6).padding(.leading, inset)
    }
}

/// Linha de ajuste: ícone colorido, título, valor e seta
struct SettingRow: View {
    let symbol: String
    var color: Color = Theme.s3
    let title: String
    var value: String? = nil
    var chevron = true
    var destructive = false
    var body: some View {
        HStack(spacing: 14) {
            NeutralIcon(symbol: symbol, size: 34, tint: destructive ? Theme.red : .white)
            Text(title).font(.app(16, .medium)).tracking(-0.16).foregroundStyle(destructive ? Theme.red : .white)
            Spacer(minLength: 6)
            if let value { Text(value).font(.app(15)).tracking(-0.15).foregroundStyle(Theme.text2).lineLimit(1) }
            if chevron { Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.text3) }
        }
        .frame(minHeight: 54)
        .contentShape(Rectangle())
    }
}

// MARK: - Seleção

/// Segmentado em pílula de vidro, com a bolinha deslizando entre as opções
struct SegmentedPill<T: Hashable>: View {
    let options: [(T, String)]
    @Binding var selection: T
    var height: CGFloat = 40
    @Namespace private var ns
    @Environment(\.onGlassSheet) private var onGlass

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options.indices, id: \.self) { i in
                let (value, label) = options[i]
                let on = value == selection
                Button {
                    withAnimation(Theme.snappy) { selection = value }
                } label: {
                    Text(label)
                        .font(.app(14, .semibold)).tracking(-0.14)
                        .foregroundStyle(on ? Color.black : Theme.text2)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .padding(.horizontal, options.count > 3 ? 7 : 10)
                        .frame(maxWidth: .infinity)
                        .frame(height: height - 8)
                        .background {
                            if on { Capsule().fill(.white).matchedGeometryEffect(id: "seg", in: ns) }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(
            Capsule().fill(onGlass ? Color.white.opacity(0.08) : Theme.s2)
                .overlay(Capsule().strokeBorder(onGlass ? Color.white.opacity(0.07) : Theme.line, lineWidth: 0.6))
        )
        .sensoryFeedback(.selection, trigger: selection)
    }
}

struct Chip: View {
    let text: String
    var symbol: String? = nil
    var selected = false
    var color: Color = .white
    let action: () -> Void
    @Environment(\.onGlassSheet) private var onGlass
    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let symbol { Image(systemName: symbol).font(.system(size: 12, weight: .bold)) }
                Text(text).font(.app(14, .semibold)).tracking(-0.14).lineLimit(1)
            }
            .foregroundStyle(selected ? Color.black : .white)
            .padding(.horizontal, 14)
            .frame(height: 36)
            .background(Capsule().fill(selected ? AnyShapeStyle(color) : AnyShapeStyle(onGlass ? Color.white.opacity(0.08) : Theme.s2)))
            .overlay(Capsule().strokeBorder(selected ? Color.clear : Theme.line, lineWidth: 0.8))
            .contentShape(Capsule())
        }
        .buttonStyle(.press)
        .animation(Theme.snappy, value: selected)
    }
}

// MARK: - Progresso

struct ProgressBar: View {
    let value: Double
    var color: Color = .white
    var height: CGFloat = 8
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.08))
                Capsule()
                    .fill(LinearGradient(colors: color == Theme.green ? [Theme.greenSoftStart, Theme.green] : [color.opacity(0.85), color],
                                         startPoint: .leading, endPoint: .trailing))
                    .frame(width: max(height, g.size.width * min(1, max(0, value))))
                    .opacity(value <= 0 ? 0 : 1)
            }
        }
        .frame(height: height)
        .animation(Theme.spring, value: value)
    }
}

struct Ring: View {
    let value: Double
    var color: Color = .white
    var lineWidth: CGFloat = 8
    var body: some View {
        ZStack {
            Circle().stroke(Color.white.opacity(0.08), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: min(1, max(0, value)))
                .stroke(AngularGradient(colors: color == Theme.green ? [Theme.greenSoftStart, Theme.green] : [color.opacity(0.6), color],
                                        center: .center, startAngle: .degrees(0), endAngle: .degrees(360 * max(0.01, min(1, value)))),
                        style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .animation(Theme.spring, value: value)
    }
}

// MARK: - Fundo e estados vazios

/// Fundo quase preto com um degradê verde bem suave no alto (estático)
struct ScreenBackground: View {
    var glow: Color = Theme.green
    var body: some View {
        ZStack {
            Theme.bg
            LinearGradient(colors: [glow.opacity(0.075), glow.opacity(0.02), .clear],
                           startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.38))
            RadialGradient(colors: [glow.opacity(0.09), .clear], center: .init(x: 0.85, y: -0.04), startRadius: 10, endRadius: 420)
        }
        .ignoresSafeArea()
    }
}

/// Interruptor com verde em degradê suave (substitui o padrão do sistema no app todo)
struct SoftToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 12) {
            configuration.label
            Spacer(minLength: 8)
            ZStack(alignment: configuration.isOn ? .trailing : .leading) {
                Capsule()
                    .fill(configuration.isOn
                          ? AnyShapeStyle(LinearGradient(colors: [Theme.greenSoftStart, Theme.green], startPoint: .leading, endPoint: .trailing))
                          : AnyShapeStyle(Color.white.opacity(0.16)))
                    .overlay(Capsule().strokeBorder(Color.white.opacity(configuration.isOn ? 0.18 : 0.06), lineWidth: 0.6))
                Circle()
                    .fill(.white)
                    .shadow(color: .black.opacity(0.25), radius: 3, y: 1.5)
                    .padding(2.5)
            }
            .frame(width: 52, height: 32)
            .contentShape(Capsule())
            .onTapGesture {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.78)) { configuration.isOn.toggle() }
            }
            .sensoryFeedback(.selection, trigger: configuration.isOn)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isToggle)
        .accessibilityValue(configuration.isOn ? "Ligado" : "Desligado")
        .accessibilityAction { configuration.isOn.toggle() }
    }
}

struct EmptyState: View {
    let symbol: String
    let title: String
    var message: String = ""
    var body: some View {
        VStack(spacing: 10) {
            NeutralIcon(symbol: symbol, size: 64)
            Text(title).font(.app(17, .semibold)).tracking(-0.17).foregroundStyle(.white)
            if !message.isEmpty {
                Text(message).font(.app(14)).tracking(-0.14).foregroundStyle(Theme.text2).multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
        .padding(.horizontal, 20)
    }
}

// MARK: - Navegação entre meses

struct MonthSwitcher: View {
    @Binding var ym: String
    var body: some View {
        HStack(spacing: 6) {
            Button { withAnimation(Theme.snappy) { ym = Clock.ymAdd(ym, -1) } } label: {
                Image(systemName: "chevron.left").font(.system(size: 15, weight: .bold)).frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            Text(Fmt.monthTitle(ym))
                .font(.app(16, .semibold)).tracking(-0.16)
                .frame(minWidth: 120)
                .contentTransition(.numericText())
            Button { withAnimation(Theme.snappy) { ym = Clock.ymAdd(ym, 1) } } label: {
                Image(systemName: "chevron.right").font(.system(size: 15, weight: .bold)).frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 4)
        .glassCapsule(interactive: true)
        .sensoryFeedback(.selection, trigger: ym)
    }
}

/// Faixa com três números (Entrou, Saiu, Saldo)
struct TotalsStrip: View {
    let t: Totals
    var onSaldo: (() -> Void)? = nil
    var body: some View {
        HStack(spacing: 0) {
            cell("Entrou", Fmt.money0(t.entrou), Theme.green, t.aReceber > 0 ? "+\(Fmt.short(t.aReceber)) a receber" : nil)
            Rectangle().fill(Theme.line).frame(width: 0.6, height: 38)
            cell("Saiu", Fmt.money0(t.saiu), Theme.red, t.aPagar > 0 ? "+\(Fmt.short(t.aPagar)) a pagar" : nil)
            Rectangle().fill(Theme.line).frame(width: 0.6, height: 38)
            Button { onSaldo?() } label: {
                cell("Saldo", Fmt.money(t.saldo), t.saldo >= 0 ? .white : Theme.red, t.antes != 0 ? "\(t.antes > 0 ? "+" : "−")\(Fmt.short(abs(t.antes))) de antes" : nil)
            }
            .buttonStyle(.press)
            .disabled(onSaldo == nil)
        }
        .padding(.vertical, 14)
        .surface()
    }

    private func cell(_ label: String, _ value: String, _ color: Color, _ sub: String?) -> some View {
        VStack(spacing: 4) {
            Text(label).font(.app(12, .medium)).foregroundStyle(Theme.text2)
            Text(value).font(.app(16, .bold)).tracking(-0.16).foregroundStyle(color)
                .lineLimit(1).minimumScaleFactor(0.6)
                .contentTransition(.numericText())
            Text(sub ?? " ").font(.app(10.5, .medium)).foregroundStyle(Theme.text3).lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 4)
    }
}

// MARK: - Campo de texto em vidro

struct GlassField: View {
    let placeholder: String
    @Binding var text: String
    var symbol: String? = nil
    var secure = false
    var keyboard: UIKeyboardType = .default
    @State private var mostrar = false
    /// E-mail e senha nunca ganham maiúscula automática nem correção (a senha ia com a 1ª letra maiúscula)
    private var literal: Bool { secure || keyboard == .emailAddress }
    var body: some View {
        HStack(spacing: 10) {
            if let symbol { Image(systemName: symbol).foregroundStyle(Theme.text2).frame(width: 22) }
            Group {
                if secure && !mostrar { SecureField(placeholder, text: $text) } else { TextField(placeholder, text: $text) }
            }
            .keyboardType(keyboard)
            .textInputAutocapitalization(literal ? .never : .sentences)
            .autocorrectionDisabled(literal)
            .foregroundStyle(.white)
            .font(.app(17)).tracking(-0.17)
            if secure {
                Button { mostrar.toggle() } label: {
                    Image(systemName: mostrar ? "eye.slash.fill" : "eye.fill")
                        .foregroundStyle(Theme.text2)
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
                .sensoryFeedback(.selection, trigger: mostrar)
                .accessibilityLabel(mostrar ? "Esconder senha" : "Mostrar senha")
            }
        }
        .padding(.leading, 20)
        .padding(.trailing, secure ? 6 : 20)
        .frame(height: 56)
        .tonal(Capsule(), .white, 0.06)
    }
}

// MARK: - Recursos do iOS 27 (entram sozinhos quando o iPhone está no iOS 27)

/// Deslizar nas linhas fora de List (pagar / apagar) — iOS 27
private struct SwipeContainer: ViewModifier {
    func body(content: Content) -> some View {
        #if compiler(>=6.4)
        if #available(iOS 27, *) {
            content.swipeActionsContainer()
        } else {
            content
        }
        #else
        content
        #endif
    }
}

extension View {
    func swipeContainer() -> some View { modifier(SwipeContainer()) }
}


// MARK: - Título das telas (alinhado com o conteúdo, no alto, com ações à direita)

struct ScreenHeader<Trailing: View>: View {
    let title: String
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            Text(title)
                .font(.app(32, .bold)).tracking(-0.64)
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            trailing
        }
        .frame(minHeight: 48)
        .padding(.top, 6)
    }
}

extension ScreenHeader where Trailing == EmptyView {
    init(title: String) {
        self.init(title: title) { EmptyView() }
    }
}

// MARK: - Confirmação (apagar, sair): diálogo nativo do iOS em Liquid Glass

extension View {
    /// Pede confirmação com o diálogo nativo (vidro líquido, sai do botão que chamou).
    /// Use no próprio botão para o balão nascer dele.
    func confirmDialog(_ title: String, isPresented: Binding<Bool>, message: String = "", confirmTitle: String = "Apagar",
                       symbol: String = "trash", destructive: Bool = true, action: @escaping () -> Void) -> some View {
        confirmationDialog(title, isPresented: isPresented, titleVisibility: .visible) {
            Button(confirmTitle, role: destructive ? .destructive : nil) { action() }
            Button("Cancelar", role: .cancel) {}
        } message: {
            if !message.isEmpty { Text(message) }
        }
        .sensoryFeedback(.warning, trigger: isPresented.wrappedValue) { _, novo in novo && destructive }
    }
}

// MARK: - Folhas de vidro

/// Diz aos componentes comuns que estão dentro de uma folha de vidro do sistema:
/// grupos, ícones, segmentados e chips trocam o cinza opaco por branco translúcido.
private struct OnGlassSheetKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    var onGlassSheet: Bool {
        get { self[OnGlassSheetKey.self] }
        set { self[OnGlassSheetKey.self] = newValue }
    }
}
extension View {
    /// Marca o conteúdo de uma folha de vidro (use na raiz de cada .sheet)
    func glassSheetContent() -> some View { environment(\.onGlassSheet, true) }
}

extension PresentationDetent {
    /// Altura "alta" das folhas: quase a tela toda, mas ainda flutuando.
    /// Na altura .large o sistema troca o vidro por fundo cinza opaco; aqui ele continua Liquid Glass.
    static let tall: PresentationDetent = .fraction(0.92)
}
