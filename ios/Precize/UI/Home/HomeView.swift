import SwiftUI

struct HomeView: View {
    @Environment(Store.self) private var store

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 26) {
                        HomeHeader()
                        BalanceCard()
                        QuickActions()
                        MonthSpendCard()
                        UpcomingSection()
                        RecentSection().id("recent")
                    }
                    .padding(.horizontal, Theme.pad)
                    .padding(.top, 6)
                    .padding(.bottom, 28)
                }
                .scrollIndicators(.hidden)
                .mask {
                    // o conteúdo some suavemente sob a barra de status em vez de bater no relógio
                    VStack(spacing: 0) {
                        LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .clear, location: 0.55), .init(color: .black, location: 1)],
                                       startPoint: .top, endPoint: .bottom)
                            .frame(height: 56)
                        Color.black
                    }
                    .ignoresSafeArea()
                }
                .refreshable { await store.pull() }
                .onAppear {
                    if Demo.isOn && Demo.screen == "home2" {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                            withAnimation(.smooth(duration: 0.6)) { proxy.scrollTo("recent", anchor: .bottom) }
                        }
                    }
                }
            }
            .background(ScreenBackground())
            .toolbar(.hidden, for: .navigationBar)
        }
    }
}

// MARK: - Cabeçalho

private struct HomeHeader: View {
    @Environment(Store.self) private var store
    @Environment(Nav.self) private var nav

    var body: some View {
        let nome = Profile.short(store.accountName)
        HStack(spacing: 12) {
            Button { nav.showProfile = true } label: {
                Avatar(name: Profile.initial(store.accountName, email: store.session?.email ?? ""), size: 44)
            }
            .buttonStyle(.press)
            .accessibilityLabel("Perfil")
            VStack(alignment: .leading, spacing: 1) {
                if nome.isEmpty {
                    Text(Fmt.greeting())
                        .font(.app(22, .bold)).tracking(-0.44)
                        .foregroundStyle(.white)
                } else {
                    Text(Fmt.greeting() + ",")
                        .font(.app(14, .medium)).tracking(-0.14)
                        .foregroundStyle(Theme.text2)
                    Text(nome)
                        .font(.app(22, .bold)).tracking(-0.44)
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .contentTransition(.opacity)
                }
            }
            .animation(Theme.snappy, value: nome)
            Spacer()
            SyncBadge()
        }
    }
}

/// Mostra se está tudo salvo na nuvem
struct SyncBadge: View {
    @Environment(Store.self) private var store

    private var symbol: String {
        switch store.status {
        case .syncing: return "arrow.triangle.2.circlepath"
        case .offline: return "wifi.slash"
        case .error: return "exclamationmark.icloud.fill"
        case .idle: return store.pendingCount > 0 ? "icloud.and.arrow.up" : "checkmark.icloud.fill"
        }
    }

    private var color: Color {
        switch store.status {
        case .syncing: return Theme.text2
        case .offline: return Theme.yellow
        case .error: return Theme.red
        case .idle: return store.pendingCount > 0 ? Theme.yellow : Theme.green
        }
    }

    var body: some View {
        Button { Task { await store.pull() } } label: {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(color)
                .symbolEffect(.rotate, isActive: store.status == .syncing)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 44, height: 44)
        }
        .buttonStyle(.plain)
        .glassCircle(interactive: true)
        .accessibilityLabel("Sincronizar")
    }
}

// MARK: - Saldo

private struct BalanceCard: View {
    @Environment(Store.self) private var store
    @Environment(Nav.self) private var nav

    var body: some View {
        let ym = Clock.ymNow()
        let t = store.totals(ym)
        Button { nav.openSaldo(from: "saldo-card") } label: {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Label("Saldo em conta", systemImage: "wallet.bifold.fill")
                        .font(.app(14, .semibold)).tracking(-0.14)
                        .foregroundStyle(Theme.text2)
                    Spacer()
                    Text(Fmt.monthTitle(ym))
                        .font(.app(12, .semibold))
                        .foregroundStyle(Theme.green2)
                        .padding(.horizontal, 10)
                        .frame(height: 24)
                        .background(Capsule().fill(Theme.green.opacity(0.14)))
                }
                AmountText(cents: t.saldo, size: 46, color: t.saldo < 0 ? Theme.red : .white)
                    .padding(.top, 12)
                    .animation(Theme.spring, value: t.saldo)
                Text(subtitle(t))
                    .font(.app(13, .medium))
                    .foregroundStyle(Theme.text2)
                    .padding(.top, 4)
                HStack(spacing: 10) {
                    BalanceStat(title: "Entrou", value: t.entrou, symbol: "arrow.down.left", color: Theme.green)
                    BalanceStat(title: "Saiu", value: t.saiu, symbol: "arrow.up.right", color: Theme.red)
                }
                .padding(.top, 18)
            }
            .padding(20)
            .background(BalanceBackground())
            .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 30, style: .continuous)
                    .strokeBorder(LinearGradient(colors: [.white.opacity(0.22), .white.opacity(0.04), Theme.green.opacity(0.25)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1)
            )
            .shadow(color: Theme.green.opacity(0.12), radius: 30, y: 12)
        }
        .buttonStyle(.pressSoft)
        .zoomSource("saldo-card")
        .accessibilityHint("Toque para conferir o saldo com o banco")
    }

    private func subtitle(_ t: Totals) -> String {
        var s: [String] = []
        if t.antes != 0 { s.append("\(t.antes > 0 ? "+" : "−")\(Fmt.money0(abs(t.antes))) de antes") }
        if t.aPagar > 0 { s.append("\(Fmt.money0(t.aPagar)) a pagar") }
        if t.aReceber > 0 { s.append("\(Fmt.money0(t.aReceber)) a receber") }
        return s.isEmpty ? "Toque para conferir com o banco" : s.joined(separator: " · ")
    }
}

private struct BalanceStat: View {
    let title: String
    let value: Int
    let symbol: String
    let color: Color

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(color)
                .frame(width: 30, height: 30)
                .background(Circle().fill(color.opacity(0.16)))
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.app(12, .medium)).foregroundStyle(Theme.text2)
                Text(Fmt.money0(value))
                    .font(.app(16, .bold)).tracking(-0.16)
                    .foregroundStyle(.white)
                    .contentTransition(.numericText(value: Double(value)))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.black.opacity(0.28)))
    }
}

/// Fundo vivo do cartão de saldo (malha de cores andando devagar)
private struct BalanceBackground: View {
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30)) { tl in
            let t = Float(tl.date.timeIntervalSinceReferenceDate)
            let a = 0.08 * sin(t * 0.35), b = 0.08 * cos(t * 0.27)
            MeshGradient(
                width: 3, height: 3,
                points: [
                    [0, 0], [0.5, 0], [1, 0],
                    [0, 0.5], [0.5 + a, 0.45 + b], [1, 0.5],
                    [0, 1], [0.5, 1], [1, 1]
                ],
                colors: [
                    Color(hex: "#121A17"), Color(hex: "#0F1A15"), Color(hex: "#1D5A3C"),
                    Color(hex: "#0C1110"), Color(hex: "#123526"), Color(hex: "#0F3A27"),
                    Color(hex: "#0A0D0C"), Color(hex: "#0C1311"), Color(hex: "#10241B")
                ]
            )
        }
    }
}

// MARK: - Atalhos

private struct QuickActions: View {
    @Environment(Nav.self) private var nav

    var body: some View {
        HStack(spacing: 0) {
            QuickButton(title: "Saída", symbol: "arrow.up.right", color: Theme.red) { nav.openLaunch(.out) }
            QuickButton(title: "Entrada", symbol: "arrow.down.left", color: Theme.green) { nav.openLaunch(.in) }
            QuickButton(title: "Saldo", symbol: "checkmark.seal.fill", color: Theme.blue) { nav.openSaldo() }
            QuickButton(title: "Fixas", symbol: "calendar", color: Theme.yellow) {
                nav.planSection = .fixas
                nav.tab = .planejar
            }
        }
    }
}

private struct QuickButton: View {
    let title: String
    let symbol: String
    let color: Color
    let action: () -> Void
    @State private var tap = 0

    var body: some View {
        Button {
            tap += 1
            action()
        } label: {
            VStack(spacing: 8) {
                Image(systemName: symbol)
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(color)
                    .frame(width: 58, height: 58)
                    .tonal(Circle(), color, 0.16)
                    .symbolEffect(.bounce, value: tap)
                Text(title)
                    .font(.app(13, .medium))
                    .foregroundStyle(Theme.text2)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.press)
        .sensoryFeedback(.impact(weight: .light), trigger: tap)
    }
}

// MARK: - Gastos do mês

private struct MonthSpendCard: View {
    @Environment(Store.self) private var store
    @Environment(Nav.self) private var nav

    var body: some View {
        let ym = Clock.ymNow()
        let cats = store.porCategoria(ym, .out)
        let total = cats.reduce(0) { $0 + $1.v }
        VStack(alignment: .leading, spacing: 14) {
            SectionHeader(title: "Gastos de \(Fmt.monthNames[(Int(ym.suffix(2)) ?? 1) - 1])", action: "Relatório") {
                nav.tab = .relatorios
            }
            if cats.isEmpty {
                EmptyState(symbol: "chart.pie", title: "Nenhum gasto ainda", message: "Toque no + para lançar o primeiro.")
                    .surface()
            } else {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(alignment: .firstTextBaseline) {
                        AmountText(cents: total, size: 30)
                        Spacer()
                        Text("\(cats.reduce(0) { $0 + $1.n }) lançamentos")
                            .font(.app(13, .medium))
                            .foregroundStyle(Theme.text2)
                    }
                    StackedBar(cats: cats, total: total)
                    VStack(spacing: 12) {
                        ForEach(Array(cats.prefix(4))) { c in
                            CatSpendRow(c: c, total: total, limite: store.config.budgets[c.cat])
                        }
                    }
                }
                .padding(18)
                .surface()
            }
        }
    }
}

private struct StackedBar: View {
    let cats: [CatTotal]
    let total: Int
    @State private var shown = false

    var body: some View {
        GeometryReader { g in
            HStack(spacing: 3) {
                ForEach(Array(cats.prefix(7))) { c in
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(Cats.color(c.cat))
                        .frame(width: max(4, (g.size.width - CGFloat(min(7, cats.count) * 3)) * CGFloat(c.v) / CGFloat(max(1, total))))
                }
            }
            .frame(width: g.size.width, alignment: .leading)
            .scaleEffect(x: shown ? 1 : 0.02, anchor: .leading)
        }
        .frame(height: 12)
        .clipShape(Capsule())
        .onAppear { withAnimation(.spring(response: 0.7, dampingFraction: 0.9).delay(0.1)) { shown = true } }
    }
}

private struct CatSpendRow: View {
    let c: CatTotal
    let total: Int
    let limite: Int?

    var body: some View {
        HStack(spacing: 12) {
            CatIcon(cat: c.cat, size: 34)
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text(c.cat).font(.app(15, .semibold)).tracking(-0.15).foregroundStyle(.white)
                    Spacer()
                    Text(Fmt.money(c.v)).font(.app(15, .semibold)).tracking(-0.15).foregroundStyle(.white)
                }
                if let limite, limite > 0 {
                    let p = Double(c.v) / Double(limite)
                    HStack(spacing: 8) {
                        ProgressBar(value: p, color: p > 1 ? Theme.red : (p > 0.8 ? Theme.yellow : Cats.color(c.cat)), height: 5)
                        Text("\(Int((p * 100).rounded()))% do limite")
                            .font(.app(11, .medium))
                            .foregroundStyle(p > 1 ? Theme.red : Theme.text2)
                            .fixedSize()
                    }
                } else {
                    Text("\(Int((Double(c.v) / Double(max(1, total)) * 100).rounded()))% dos gastos · \(c.n) \(c.n == 1 ? "lançamento" : "lançamentos")")
                        .font(.app(12, .medium))
                        .foregroundStyle(Theme.text2)
                }
            }
        }
    }
}

// MARK: - Próximos

private struct UpcomingSection: View {
    @Environment(Store.self) private var store
    @Environment(Nav.self) private var nav

    var body: some View {
        let lista = Array(store.proximos().prefix(10))
        if !lista.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(title: "Próximos", action: "Ver tudo") {
                    nav.extratoFilter = .pendentes
                    nav.tab = .extrato
                }
                ScrollView(.horizontal) {
                    HStack(spacing: 12) {
                        ForEach(lista) { e in
                            UpcomingCard(e: e)
                        }
                    }
                    .scrollTargetLayout()
                    .padding(.horizontal, Theme.pad)
                }
                .scrollTargetBehavior(.viewAligned)
                .scrollIndicators(.hidden)
                .padding(.horizontal, -Theme.pad)
            }
        }
    }
}

private struct UpcomingCard: View {
    let e: Entry
    @Environment(Store.self) private var store
    @Environment(Nav.self) private var nav

    var body: some View {
        Button { nav.open(e, from: "up-\(e.id)") } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    CatIcon(cat: e.cat, size: 34)
                    Spacer()
                    Text(quando)
                        .font(.app(11, .bold))
                        .foregroundStyle(atrasado ? Theme.red : Theme.yellow)
                        .padding(.horizontal, 8)
                        .frame(height: 22)
                        .background(Capsule().fill((atrasado ? Theme.red : Theme.yellow).opacity(0.14)))
                }
                Text(e.desc.isEmpty ? e.cat : e.desc)
                    .font(.app(15, .semibold)).tracking(-0.15)
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Text((e.kind == .in ? "+" : "") + Fmt.money(e.v))
                    .font(.app(17, .bold)).tracking(-0.17)
                    .foregroundStyle(e.kind == .in ? Theme.green : .white)
            }
            .padding(14)
            .frame(width: 168, alignment: .leading)
            .surface(22)
        }
        .buttonStyle(.press)
        .zoomSource("up-\(e.id)")
        .contextMenu {
            Button {
                store.togglePaid(e)
                nav.show(e.kind == .in ? "Marcado como recebido" : "Marcado como pago")
            } label: {
                Label(e.kind == .in ? "Recebi" : "Paguei", systemImage: "checkmark.circle")
            }
        }
    }

    private var atrasado: Bool { e.d < Clock.today() }
    private var quando: String {
        let hoje = Clock.today()
        if e.d == hoje { return "Hoje" }
        if e.d < hoje { return "Atrasado" }
        let dias = Clock.cal.dateComponents([.day], from: Clock.parse(hoje), to: Clock.parse(e.d)).day ?? 0
        return dias == 1 ? "Amanhã" : "Em \(dias) dias"
    }
}

// MARK: - Últimos lançamentos

private struct RecentSection: View {
    @Environment(Store.self) private var store
    @Environment(Nav.self) private var nav

    var body: some View {
        let itens = store.recentes(10)
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Últimos lançamentos", action: "Extrato") {
                nav.extratoFilter = .tudo
                nav.extratoYM = Clock.ymNow()
                nav.tab = .extrato
            }
            if itens.isEmpty {
                EmptyState(symbol: "list.bullet.rectangle", title: "Nada lançado ainda", message: "O que você lançar aparece aqui.")
                    .surface()
            } else {
                RowGroup {
                    ForEach(Array(itens.enumerated()), id: \.element.id) { i, e in
                        if i == 0 || itens[i - 1].d != e.d {
                            Text(Fmt.day(e.d))
                                .font(.app(12, .semibold))
                                .foregroundStyle(Theme.text3)
                                .textCase(.uppercase)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.top, i == 0 ? 14 : 10)
                                .padding(.bottom, 2)
                        }
                        Button { nav.open(e, from: "rec-\(e.id)") } label: {
                            EntryRow(e: e, cards: store.config.cartoes)
                        }
                        .buttonStyle(.pressSoft)
                        .zoomSource("rec-\(e.id)")
                        if i < itens.count - 1 && itens[i + 1].d == e.d { Divider2() }
                    }
                }
            }
        }
    }
}
