import SwiftUI

// MARK: - Barra de abas (Liquid Glass nativo, lente que segue o dedo, encolhe ao rolar)

private struct TabItem: Identifiable {
    let tab: AppTab
    let title: String
    let symbol: String
    var id: String { title }
}

/// Barra de abas em vidro líquido do sistema (segue o ajuste de transparência do iPhone).
/// - Toque ou segure e arraste: a lente de vidro acompanha o dedo e escolhe a aba ao soltar.
/// - Rolando para baixo encolhe de leve; um puxão para cima já volta ao tamanho normal.
struct GlassTabBar: View {
    @Environment(Nav.self) private var nav
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// posição do dedo na barra (nil = ninguém tocando)
    @State private var touchX: CGFloat?
    @State private var dragging = false
    @State private var hovered: Int?
    @State private var barWidth: CGFloat = 0

    private let items = [
        TabItem(tab: .home, title: "Início", symbol: "home"),
        TabItem(tab: .extrato, title: "Extrato", symbol: "extrato"),
        TabItem(tab: .relatorios, title: "Relatórios", symbol: "relatorios"),
        TabItem(tab: .planejar, title: "Planejar", symbol: "planejar"),
    ]

    static let fullHeight: CGFloat = 62
    static let compactHeight: CGFloat = 50
    private let inset: CGFloat = 4

    private var selectedIndex: Int { items.firstIndex { $0.tab == nav.tab } ?? 0 }
    /// aba que está "acesa": a do dedo enquanto toca, senão a escolhida
    private var litIndex: Int { hovered ?? selectedIndex }

    var body: some View {
        let c = nav.barCompact
        let h = c ? Self.compactHeight : Self.fullHeight
        GlassEffectContainer(spacing: 14) {
            HStack(spacing: c ? 8 : 10) {
                tabs(compact: c, height: h)
                plus(size: h, compact: c)
            }
        }
        .padding(.horizontal, c ? 34 : 16)
        .animation(reduceMotion ? .easeOut(duration: 0.2) : .spring(response: 0.4, dampingFraction: 0.84), value: c)
    }

    // MARK: Abas

    private func tabs(compact: Bool, height: CGFloat) -> some View {
        let itemW = barWidth > 0 ? (barWidth - inset * 2) / CGFloat(items.count) : 0
        let lensH = height - inset * 2
        return ZStack(alignment: .leading) {
            // lente: pílula de vidro claro atrás da aba acesa; cresce e acompanha o dedo ao arrastar
            if itemW > 0 {
                let centerX = lensCenter(itemW: itemW)
                Capsule()
                    .fill(Color.white.opacity(dragging ? 0.2 : 0.14))
                    .overlay(
                        Capsule().strokeBorder(
                            LinearGradient(colors: [Color.white.opacity(dragging ? 0.45 : 0.22), Color.white.opacity(0.04)],
                                           startPoint: .top, endPoint: .bottom),
                            lineWidth: 0.8)
                    )
                    .shadow(color: .black.opacity(dragging ? 0.22 : 0), radius: 10, y: 4)
                    .frame(width: itemW * (dragging ? 1.14 : 1), height: lensH * (dragging ? 1.16 : 1))
                    .position(x: centerX, y: height / 2)
                    .allowsHitTesting(false)
            }
            HStack(spacing: 0) {
                ForEach(Array(items.enumerated()), id: \.element.id) { i, item in
                    tabCell(item, index: i, compact: compact, height: lensH)
                }
            }
            .padding(inset)
        }
        .frame(height: height)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { barWidth = $0 }
        .contentShape(Capsule())
        .gesture(
            DragGesture(minimumDistance: 0, coordinateSpace: .local)
                .onChanged { v in
                    let i = index(at: v.location.x, itemW: itemW)
                    if touchX == nil {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) { touchX = v.location.x; hovered = i }
                    } else {
                        if !dragging && abs(v.translation.width) > 6 {
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) { dragging = true }
                        }
                        withAnimation(.interactiveSpring(response: 0.22, dampingFraction: 0.86)) { touchX = v.location.x }
                        if hovered != i { hovered = i }
                    }
                }
                .onEnded { v in
                    let i = index(at: v.location.x, itemW: itemW)
                    select(i)
                    withAnimation(.spring(response: 0.36, dampingFraction: 0.74)) {
                        touchX = nil
                        dragging = false
                        hovered = nil
                    }
                }
        )
        .sensoryFeedback(.selection, trigger: hovered) { _, novo in novo != nil && dragging }
        .glass(Capsule(), interactive: true)
    }

    private func tabCell(_ item: TabItem, index i: Int, compact: Bool, height: CGFloat) -> some View {
        let lit = litIndex == i
        return VStack(spacing: 3) {
            // vazado; aceso fica cheio e branco (troca com um pulinho suave)
            ZStack {
                Glyph(symbol: "ic-\(item.symbol)", size: compact ? 21 : 23)
                    .opacity(lit ? 0 : 1)
                    .scaleEffect(lit ? 0.8 : 1)
                Glyph(symbol: "ic-\(item.symbol)-fill", size: compact ? 21 : 23)
                    .opacity(lit ? 1 : 0)
                    .scaleEffect(lit ? 1 : 0.8)
            }
            .frame(height: 24)
            .scaleEffect(dragging && hovered == i ? 1.12 : 1)
            if !compact {
                Text(item.title)
                    .font(.app(10, .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .transition(.opacity.combined(with: .scale(scale: 0.8, anchor: .top)))
            }
        }
        .foregroundStyle(lit ? Color.white : Color.white.opacity(0.75))
        .frame(maxWidth: .infinity)
        .frame(height: height)
        .animation(.spring(response: 0.3, dampingFraction: 0.78), value: lit)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(item.title)
        .accessibilityAddTraits(nav.tab == item.tab ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("tab-\(item.title)")
        .accessibilityAction { select(i) }
    }

    private func lensCenter(itemW: CGFloat) -> CGFloat {
        let minX = inset + itemW / 2
        let maxX = barWidth - inset - itemW / 2
        if let x = touchX, dragging { return min(max(x, minX), maxX) }
        return inset + itemW * (CGFloat(litIndex) + 0.5)
    }

    private func index(at x: CGFloat, itemW: CGFloat) -> Int {
        guard itemW > 0 else { return selectedIndex }
        return min(max(Int((x - inset) / itemW), 0), items.count - 1)
    }

    private func select(_ i: Int) {
        let tab = items[i].tab
        guard nav.tab != tab else { return }
        withAnimation(.spring(response: 0.34, dampingFraction: 0.82)) {
            nav.tab = tab
            nav.barCompact = false
        }
    }

    // MARK: Botão de lançar

    private func plus(size: CGFloat, compact: Bool) -> some View {
        Button { nav.openLaunch(.out) } label: {
            Glyph(symbol: "ic-plus", size: compact ? 20 : 23)
                .foregroundStyle(.white)
                .frame(width: size, height: size)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .glass(Circle(), interactive: true)
        .sensoryFeedback(.impact(weight: .medium, intensity: 0.7), trigger: nav.launch != nil) { _, aberto in aberto }
        .accessibilityLabel("Lançar")
        .accessibilityIdentifier("tab-Lançar")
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
    func underGlassTabBar() -> some View { modifier(UnderGlassTabBar()) }
}

/// Reserva embaixo o espaço da barra de abas; durante a busca (barra escondida) libera,
/// para o campo de busca encostar no teclado
private struct UnderGlassTabBar: ViewModifier {
    @Environment(Nav.self) private var nav
    func body(content: Content) -> some View {
        content
            .toolbar(.hidden, for: .tabBar)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                Color.clear.frame(height: nav.searchActive ? 0 : GlassTabBar.fullHeight + 6).allowsHitTesting(false)
            }
    }
}
