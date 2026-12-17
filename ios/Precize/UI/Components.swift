import SwiftUI

// MARK: - Liquid Glass

func makeGlass(_ tint: Color?, _ interactive: Bool, clear: Bool = false) -> Glass {
    var g: Glass = clear ? .clear : .regular
    if let tint { g = g.tint(tint) }
    if interactive { g = g.interactive() }
    return g
}

extension View {
    /// Vidro líquido do iOS 26 em qualquer forma
    func glass<S: Shape>(_ shape: S, tint: Color? = nil, interactive: Bool = false, clear: Bool = false) -> some View {
        glassEffect(makeGlass(tint, interactive, clear: clear), in: shape)
    }
    func glassCard(_ radius: CGFloat = Theme.radius, tint: Color? = nil, interactive: Bool = false) -> some View {
        glass(RoundedRectangle(cornerRadius: radius, style: .continuous), tint: tint, interactive: interactive)
    }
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
}

// MARK: - Botões

/// Toque com afundada suave (estilo dos apps da Apple)
struct PressStyle: ButtonStyle {
    var scale: CGFloat = 0.96
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(.spring(response: 0.22, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

extension ButtonStyle where Self == PressStyle {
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
                if let symbol { Image(systemName: symbol).font(.system(size: 17, weight: .bold)) }
                Text(title).font(.mont(17, .semibold)).tracking(-0.34)
                    .contentTransition(.interpolate)
            }
            .foregroundStyle(enabled ? Color.black : Theme.text2)
            .frame(maxWidth: .infinity)
            .frame(height: 56)
            .background(
                Capsule().fill(enabled ? AnyShapeStyle(LinearGradient(colors: [tint, tint.opacity(0.85)], startPoint: .top, endPoint: .bottom)) : AnyShapeStyle(Theme.s3))
            )
            .overlay(Capsule().strokeBorder(.white.opacity(enabled ? 0.25 : 0.06), lineWidth: 0.8).blendMode(.plusLighter))
            .shadow(color: enabled ? tint.opacity(0.35) : .clear, radius: 18, y: 8)
            .contentShape(Capsule())
        }
        .buttonStyle(.press)
        .disabled(!enabled)
        .animation(Theme.snappy, value: enabled)
    }
}

/// Botão redondo de vidro (fechar, voltar, ações da barra)
struct GlassIconButton: View {
    let symbol: String
    var size: CGFloat = 44
    var tint: Color? = nil
    var label: String = ""
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size * 0.38, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: size, height: size)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .glassCircle(tint: tint, interactive: true)
        .accessibilityLabel(label.isEmpty ? symbol : label)
    }
}

// MARK: - Ícones

struct CatIcon: View {
    let cat: String
    var size: CGFloat = 42
    var body: some View {
        let st = Cats.style(cat)
        RoundedRectangle(cornerRadius: size * 0.3, style: .continuous)
            .fill(LinearGradient(colors: [st.color, st.color.opacity(0.78)], startPoint: .top, endPoint: .bottom))
            .overlay(
                RoundedRectangle(cornerRadius: size * 0.3, style: .continuous)
                    .strokeBorder(LinearGradient(colors: [.white.opacity(0.35), .white.opacity(0.02)], startPoint: .top, endPoint: .bottom), lineWidth: 0.8)
            )
            .overlay(
                Image(systemName: st.symbol)
                    .font(.system(size: size * 0.44, weight: .semibold))
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.15), radius: 1, y: 1)
            )
            .frame(width: size, height: size)
            .shadow(color: st.color.opacity(0.28), radius: 8, y: 4)
    }
}

struct MetIcon: View {
    let met: String
    var cards: [Card] = []
    var size: CGFloat = 34
    var body: some View {
        let card = cards.first { $0.nome == met }
        let color = card.map { Color(hex: $0.cor) } ?? Color(hex: "#3A3F46")
        RoundedRectangle(cornerRadius: size * 0.3, style: .continuous)
            .fill(color)
            .overlay(Image(systemName: card != nil ? "creditcard.fill" : Methods.symbol(met)).font(.system(size: size * 0.44, weight: .semibold)).foregroundStyle(.white))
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
            .overlay(Text(String(name.prefix(1)).uppercased()).font(.mont(size * 0.42, .semibold)).tracking(-(size * 0.42) * 0.025).foregroundStyle(Theme.green2))
            .overlay(Circle().strokeBorder(Theme.green.opacity(0.45), lineWidth: 1))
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
            Text(p.0).font(.mont(size * 0.42, .semibold)).tracking(-size * 0.42 * 0.03).foregroundStyle(color.opacity(0.6))
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                Text(p.1).font(.mont(size, .bold)).tracking(-size * 0.045)
                if showCents { Text(p.2).font(.mont(size * 0.5, .semibold)).tracking(-size * 0.5 * 0.03).foregroundStyle(color.opacity(0.6)) }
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
            .font(.mont(size, .semibold)).tracking(-(size) * 0.025)
            .foregroundStyle(e.kind == .in ? Theme.green : .white)
            .opacity(e.paid ? 1 : 0.55)
    }
}

// MARK: - Linhas e grupos

struct EntryRow: View {
    let e: Entry
    var showDate = false
    var cards: [Card] = []

    var body: some View {
        HStack(spacing: 14) {
            CatIcon(cat: e.cat, size: 42)
            VStack(alignment: .leading, spacing: 3) {
                Text(e.desc.isEmpty ? e.cat : e.desc)
                    .font(.mont(16, .semibold)).tracking(-0.32)
                    .foregroundStyle(.white)
                    .lineLimit(1)
                HStack(spacing: 5) {
                    Text(showDate ? Fmt.dayShort(e.d) : e.cat)
                    if !e.met.isEmpty { Text("·"); Text(e.met) }
                    if let n = e.parcelaN, let t = e.parcelaT {
                        Text("\(n)/\(t)").font(.mont(11, .bold)).tracking(-0.22)
                            .padding(.horizontal, 5).padding(.vertical, 1)
                            .background(Capsule().fill(Theme.s3))
                    }
                }
                .font(.mont(13)).tracking(-0.26)
                .foregroundStyle(Theme.text2)
                .lineLimit(1)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 3) {
                EntryAmount(e: e)
                if !e.paid {
                    Text(e.kind == .in ? "A receber" : "A pagar")
                        .font(.mont(11, .semibold)).tracking(-0.22)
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
            Text(title).font(.mont(20, .bold)).tracking(-0.6).foregroundStyle(.white)
            Spacer()
            if let action, let onAction {
                Button(action: onAction) {
                    HStack(spacing: 3) {
                        Text(action)
                        Image(systemName: "chevron.right").font(.system(size: 11, weight: .bold))
                    }
                    .font(.mont(15, .semibold)).tracking(-0.3)
                    .foregroundStyle(Theme.green)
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
    var body: some View {
        VStack(spacing: 0) { content }
            .padding(.horizontal, 16)
            .surface(22)
    }
}

struct Divider2: View {
    var inset: CGFloat = 56
    var body: some View {
        Rectangle().fill(Theme.line).frame(height: 0.6).padding(.leading, inset)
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
            RoundedRectangle(cornerRadius: 9, style: .continuous).fill(color)
                .overlay(Image(systemName: symbol).font(.system(size: 15, weight: .semibold)).foregroundStyle(.white))
                .frame(width: 32, height: 32)
            Text(title).font(.mont(16, .medium)).tracking(-0.32).foregroundStyle(destructive ? Theme.red : .white)
            Spacer(minLength: 6)
            if let value { Text(value).font(.mont(15)).tracking(-0.3).foregroundStyle(Theme.text2).lineLimit(1) }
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

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options.indices, id: \.self) { i in
                let (value, label) = options[i]
                let on = value == selection
                Button {
                    withAnimation(Theme.snappy) { selection = value }
                } label: {
                    Text(label)
                        .font(.mont(14, .semibold)).tracking(-0.28)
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
        .glassCapsule()
        .sensoryFeedback(.selection, trigger: selection)
    }
}

struct Chip: View {
    let text: String
    var symbol: String? = nil
    var selected = false
    var color: Color = Theme.green
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let symbol { Image(systemName: symbol).font(.system(size: 12, weight: .bold)) }
                Text(text).font(.mont(14, .semibold)).tracking(-0.28).lineLimit(1)
            }
            .foregroundStyle(selected ? Color.black : .white)
            .padding(.horizontal, 14)
            .frame(height: 36)
            .background(Capsule().fill(selected ? AnyShapeStyle(color) : AnyShapeStyle(Theme.s2)))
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
    var color: Color = Theme.green
    var height: CGFloat = 8
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.08))
                Capsule()
                    .fill(LinearGradient(colors: [color.opacity(0.85), color], startPoint: .leading, endPoint: .trailing))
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
    var color: Color = Theme.green
    var lineWidth: CGFloat = 8
    var body: some View {
        ZStack {
            Circle().stroke(Color.white.opacity(0.08), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: min(1, max(0, value)))
                .stroke(AngularGradient(colors: [color.opacity(0.6), color], center: .center), style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .animation(Theme.spring, value: value)
    }
}

// MARK: - Fundo e estados vazios

struct ScreenBackground: View {
    var glow: Color = Theme.green
    var body: some View {
        ZStack {
            Theme.bg
            RadialGradient(colors: [glow.opacity(0.16), .clear], center: .init(x: 0.85, y: -0.05), startRadius: 10, endRadius: 420)
            RadialGradient(colors: [Theme.blue.opacity(0.06), .clear], center: .init(x: 0.0, y: 0.35), startRadius: 10, endRadius: 380)
        }
        .ignoresSafeArea()
    }
}

struct EmptyState: View {
    let symbol: String
    let title: String
    var message: String = ""
    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 30, weight: .semibold))
                .foregroundStyle(Theme.green)
                .frame(width: 64, height: 64)
                .tonal(Circle(), Theme.green)
            Text(title).font(.mont(17, .semibold)).tracking(-0.34).foregroundStyle(.white)
            if !message.isEmpty {
                Text(message).font(.mont(14)).tracking(-0.28).foregroundStyle(Theme.text2).multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
        .padding(.horizontal, 20)
    }
}

// MARK: - Emblema 3D do Precize

struct EmblemView: View {
    var size: CGFloat = 150
    var glow = true
    var animate = true
    @State private var t = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            if glow {
                Circle()
                    .fill(RadialGradient(colors: [Theme.green.opacity(0.55), Theme.green.opacity(0.0)], center: .center, startRadius: 0, endRadius: size * 0.75))
                    .frame(width: size * 1.6, height: size * 1.6)
                    .blur(radius: 20)
                    .scaleEffect(t ? 1.06 : 0.94)
                    .opacity(t ? 0.95 : 0.7)
            }
            Image("Emblem")
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .frame(width: size, height: size)
                .shadow(color: Theme.green.opacity(glow ? 0.55 : 0), radius: 18)
                .shadow(color: .black.opacity(0.5), radius: 16, y: 18)
                .rotation3DEffect(.degrees(t ? -14 : -22), axis: (x: 0.2, y: 1, z: 0), perspective: 0.6)
                .offset(y: t ? -4 : 4)
        }
        .onAppear {
            guard animate, !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 3.2).repeatForever(autoreverses: true)) { t = true }
        }
        .accessibilityHidden(true)
    }
}

/// Partículas verdes brilhando em volta do emblema
struct Particles: View {
    var count = 46
    var spread: CGFloat = 150
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion)) { tl in
            Canvas { ctx, size in
                let t = tl.date.timeIntervalSinceReferenceDate
                let c = CGPoint(x: size.width / 2, y: size.height / 2)
                for i in 0..<count {
                    let seed = Double(i) * 12.9898
                    let a = (seed.truncatingRemainder(dividingBy: 6.283)) + t * (0.05 + Double(i % 5) * 0.012)
                    let r = spread * (0.35 + (sin(seed) * 0.5 + 0.5) * 0.85)
                    let x = c.x + cos(a) * r * 1.25
                    let y = c.y + sin(a) * r * 0.8 + sin(t * 0.8 + seed) * 6
                    let s = 1.2 + Double(i % 4) * 0.7
                    let o = 0.25 + 0.75 * (sin(t * 1.6 + seed) * 0.5 + 0.5)
                    ctx.opacity = o
                    ctx.fill(Path(ellipseIn: CGRect(x: x, y: y, width: s, height: s)), with: .color(Theme.green2))
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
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
                .font(.mont(16, .semibold)).tracking(-0.32)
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
            cell("Saiu", Fmt.money0(t.saiu), .white, t.aPagar > 0 ? "+\(Fmt.short(t.aPagar)) a pagar" : nil)
            Rectangle().fill(Theme.line).frame(width: 0.6, height: 38)
            Button { onSaldo?() } label: {
                cell("Saldo", Fmt.money(t.saldo), t.saldo >= 0 ? .white : Theme.red, t.antes != 0 ? "\(t.antes > 0 ? "+" : "−")\(Fmt.short(abs(t.antes))) de antes" : nil)
            }
            .buttonStyle(.press)
            .disabled(onSaldo == nil)
        }
        .padding(.vertical, 14)
        .surface(22)
    }

    private func cell(_ label: String, _ value: String, _ color: Color, _ sub: String?) -> some View {
        VStack(spacing: 4) {
            Text(label).font(.mont(12, .medium)).tracking(-0.24).foregroundStyle(Theme.text2)
            Text(value).font(.mont(16, .bold)).tracking(-0.32).foregroundStyle(color)
                .lineLimit(1).minimumScaleFactor(0.6)
                .contentTransition(.numericText())
            Text(sub ?? " ").font(.mont(10.5, .medium)).tracking(-0.21).foregroundStyle(Theme.text3).lineLimit(1).minimumScaleFactor(0.7)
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
            .font(.mont(17)).tracking(-0.34)
            if secure {
                Button { mostrar.toggle() } label: {
                    Image(systemName: mostrar ? "eye.slash.fill" : "eye.fill")
                        .foregroundStyle(Theme.text2)
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(mostrar ? "Esconder senha" : "Mostrar senha")
            }
        }
        .padding(.horizontal, 18)
        .frame(height: 56)
        .tonal(RoundedRectangle(cornerRadius: 18, style: .continuous), .white, 0.06)
    }
}

// MARK: - Recursos do iOS 27 (entram sozinhos quando o iPhone está no iOS 27)

/// Barra de título que encolhe ao rolar para baixo e volta ao chegar no topo
private struct ShrinkingNavBar: ViewModifier {
    func body(content: Content) -> some View {
        #if compiler(>=6.4)
        if #available(iOS 27, *) {
            content
                .toolbarMinimizationBehavior(.onScrollDown, for: .navigationBar)
                .toolbarMinimizationRestoration(.atScrollEdge, for: .navigationBar)
        } else {
            content
        }
        #else
        content
        #endif
    }
}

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
    func shrinkingNavBar() -> some View { modifier(ShrinkingNavBar()) }
    func swipeContainer() -> some View { modifier(SwipeContainer()) }
}
