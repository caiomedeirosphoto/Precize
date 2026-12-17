import SwiftUI

// MARK: - Barra de abas (vidro líquido, encolhe de leve ao rolar, como no Instagram)

private struct TabItem: Identifiable {
    let tab: AppTab
    let title: String
    let symbol: String
    var id: String { title }
}

/// Barra própria por cima das abas: maior parada, um pouco menor rolando para baixo,
/// volta ao tamanho normal assim que a pessoa puxa um pouco para cima.
struct GlassTabBar: View {
    @Environment(Nav.self) private var nav
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var selNS

    private let items = [
        TabItem(tab: .home, title: "Início", symbol: "home"),
        TabItem(tab: .extrato, title: "Extrato", symbol: "extrato"),
        TabItem(tab: .relatorios, title: "Relatórios", symbol: "relatorios"),
        TabItem(tab: .planejar, title: "Planejar", symbol: "planejar"),
    ]

    static let fullHeight: CGFloat = 62
    static let compactHeight: CGFloat = 50

    var body: some View {
        let c = nav.barCompact
        let h = c ? Self.compactHeight : Self.fullHeight
        GlassEffectContainer(spacing: 12) {
            HStack(spacing: c ? 8 : 10) {
                HStack(spacing: 0) {
                    ForEach(items) { item in
                        tabButton(item, compact: c, height: h - 8)
                    }
                }
                .padding(4)
                .frame(height: h)
                .glassCapsule(interactive: true)

                Button { nav.openLaunch(.out) } label: {
                    Glyph(symbol: "ic-plus", size: c ? 20 : 23)
                        .foregroundStyle(.white)
                        .frame(width: h, height: h)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .glassCircle(interactive: true)
                .accessibilityLabel("Lançar")
                .accessibilityIdentifier("tab-Lançar")
            }
        }
        .padding(.horizontal, c ? 34 : 16)
        .animation(reduceMotion ? .easeOut(duration: 0.2) : .spring(response: 0.38, dampingFraction: 0.86), value: c)
    }

    private func tabButton(_ item: TabItem, compact: Bool, height: CGFloat) -> some View {
        let selected = nav.tab == item.tab
        return Button {
            guard nav.tab != item.tab else { return }
            withAnimation(.spring(response: 0.34, dampingFraction: 0.82)) {
                nav.tab = item.tab
                nav.barCompact = false
            }
        } label: {
            VStack(spacing: 3) {
                // vazado; quando escolhido, cheio e branco (troca com um pulinho suave)
                ZStack {
                    Glyph(symbol: "ic-\(item.symbol)", size: compact ? 21 : 23)
                        .opacity(selected ? 0 : 1)
                        .scaleEffect(selected ? 0.8 : 1)
                    Glyph(symbol: "ic-\(item.symbol)-fill", size: compact ? 21 : 23)
                        .opacity(selected ? 1 : 0)
                        .scaleEffect(selected ? 1 : 0.8)
                }
                .frame(height: 24)
                if !compact {
                    Text(item.title)
                        .font(.app(10, .semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .transition(.opacity.combined(with: .scale(scale: 0.8, anchor: .top)))
                }
            }
            .foregroundStyle(selected ? Color.white : Color.white.opacity(0.72))
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .background {
                if selected {
                    Capsule()
                        .fill(Color.white.opacity(0.13))
                        .matchedGeometryEffect(id: "sel", in: selNS)
                }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(item.title)
        .accessibilityIdentifier("tab-\(item.title)")
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }
}

/// Avisa a barra quando a tela rola: para baixo encolhe, um puxão para cima já volta.
private struct TabScrollReporter: ViewModifier {
    @Environment(Nav.self) private var nav
    @State private var anchor: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .onScrollGeometryChange(for: CGFloat.self) { g in
                g.contentOffset.y + g.contentInsets.top
            } action: { _, y in
                if y <= 12 {
                    anchor = y
                    if nav.barCompact { nav.barCompact = false }
                    return
                }
                if nav.barCompact {
                    if y > anchor { anchor = y } else if anchor - y > 14 { anchor = y; nav.barCompact = false }
                } else {
                    if y < anchor { anchor = y } else if y - anchor > 28 { anchor = y; nav.barCompact = true }
                }
            }
    }
}

extension View {
    /// Use no ScrollView principal de cada aba
    func reportsTabScroll() -> some View { modifier(TabScrollReporter()) }

    /// Conteúdo da aba: esconde a barra do sistema e reserva o espaço da barra própria
    func underGlassTabBar() -> some View {
        self
            .toolbar(.hidden, for: .tabBar)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                Color.clear.frame(height: GlassTabBar.fullHeight + 6).allowsHitTesting(false)
            }
    }
}
