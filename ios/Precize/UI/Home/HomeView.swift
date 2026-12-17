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
                        RecentSection()
                        MonthSpendCard()
                        UpcomingSection()
                        // âncora do fim da tela (a seção "Próximos" pode não existir)
                        Color.clear.frame(height: 1).id("fim")
                    }
                    .padding(.horizontal, Theme.pad)
                    .padding(.top, 6)
                    .padding(.bottom, 28)
                }
                .scrollIndicators(.hidden)
                .reportsTabScroll()
                .topFade()
                .refreshable { await store.pull() }
                .onAppear {
                    if Demo.isOn && Demo.screen == "home2" {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                            withAnimation(.smooth(duration: 0.6)) { proxy.scrollTo("fim", anchor: .bottom) }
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

/// Mostra se está tudo salvo na nuvem. Sem girar: pulsa de leve enquanto sincroniza
/// e troca para o "check" com um único pulinho quando termina. Toque força sincronizar.
struct SyncBadge: View {
    @Environment(Store.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var done = 0
    @State private var taps = 0

    private var syncing: Bool { store.status == .syncing }

    private var symbol: String {
        switch store.status {
        case .syncing: return "icloud"
        case .offline: return "icloud.slash"
        case .error: return "exclamationmark.icloud"
        case .idle: return store.pendingCount > 0 ? "icloud.and.arrow.up" : "checkmark.icloud"
        }
    }

    private var color: Color {
        switch store.status {
        case .syncing: return Theme.text2
        case .offline: return Theme.yellow
        case .error: return Theme.red
        case .idle: return store.pendingCount > 0 ? Theme.text2 : .white
        }
    }

    private var statusText: String {
        switch store.status {
        case .syncing: return "Sincronizando"
        case .offline: return "Sem internet"
        case .error: return "Erro ao sincronizar"
        case .idle: return store.pendingCount > 0 ? "Alterações aguardando envio" : "Tudo salvo na nuvem"
        }
    }

    var body: some View {
        Button {
            taps += 1
            Task { await store.pull() }
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(color)
                .contentTransition(.symbolEffect(.replace))
                .symbolEffect(.pulse, isActive: syncing && !reduceMotion)
                .symbolEffect(.bounce, value: done)
                .animation(.smooth(duration: 0.3), value: symbol)
                .frame(width: 44, height: 44)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .glassCircle(interactive: true)
        // o vidro já reage ao toque; o tátil leve confirma que o pedido foi feito
        .sensoryFeedback(.impact(flexibility: .soft, intensity: 0.55), trigger: taps)
        .onChange(of: store.status) { antes, agora in
            if antes == .syncing && agora == .idle && !reduceMotion { done += 1 }
        }
        .accessibilityLabel("Sincronizar")
        .accessibilityValue(statusText)
    }
}

// MARK: - Título de seção

/// Título de seção do Início com o atalho em pílula de vidro nativa (brilha e cresce no toque,
/// como os botões do sistema). O tátil vem da troca de aba (RootView), um só por toque.
private struct HomeSectionHeader: View {
    let title: String
    let action: String
    let onAction: () -> Void

    var body: some View {
        HStack(alignment: .center) {
            Text(title)
                .font(.app(20, .bold)).tracking(-0.4)
                .foregroundStyle(.white)
                .lineLimit(1)
            Spacer(minLength: 8)
            Button(action: onAction) {
                HStack(spacing: 4) {
                    Text(action)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .bold))
                }
                .font(.app(14, .semibold)).tracking(-0.14)
                .foregroundStyle(Color.white.opacity(0.85))
            }
            .buttonStyle(.glass)
            .buttonBorderShape(.capsule)
            .controlSize(.small)
            .accessibilityLabel(action)
        }
        .padding(.leading, 4)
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
                    Label {
                        Text("Saldo em conta").foregroundStyle(Color.white.opacity(0.75))
                    } icon: {
                        Image(systemName: "wallet.bifold").foregroundStyle(.white)
                    }
                    .font(.app(14, .semibold)).tracking(-0.14)
                    Spacer()
                    Text(Fmt.monthTitle(ym))
                        .font(.app(12, .semibold))
                        .foregroundStyle(Theme.text2)
                        .padding(.horizontal, 10)
                        .frame(height: 24)
                        .background(Capsule().fill(Color.white.opacity(0.09)))
                }
                AmountText(cents: t.saldo, size: 46, color: t.saldo < 0 ? Theme.red : .white)
                    .padding(.top, 12)
                    .animation(Theme.spring, value: t.saldo)
                Text(subtitle(t))
                    .font(.app(13, .medium))
                    .foregroundStyle(Theme.text2)
                    .padding(.top, 4)
                HStack(spacing: 10) {
                    BalanceStat(title: "Entrou", value: t.entrou, symbol: "ic-entrada", tint: Theme.green)
                    BalanceStat(title: "Saiu", value: t.saiu, symbol: "ic-saida", tint: Theme.red)
                }
                .padding(.top, 18)
            }
            .padding(20)
            .background(BalanceBackground())
            .contentShape(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
        }
        .buttonStyle(.pressSoft)
        .zoomSource("saldo-card")
        .accessibilityHint("Toque para ajustar o saldo")
        .accessibilityIdentifier("saldo-card")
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
    let tint: Color

    var body: some View {
        HStack(spacing: 10) {
            TintIcon(symbol: symbol, size: 32, color: tint)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.app(12, .medium)).foregroundStyle(Theme.text2)
                Text(Fmt.money0(value))
                    .font(.app(16, .semibold)).tracking(-0.16)
                    .foregroundStyle(.white)
                    .contentTransition(.numericText(value: Double(value)))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            Spacer(minLength: 0)
        }
        .padding(.leading, 8)
        .padding(.trailing, 14)
        .padding(.vertical, 8)
        .surfacePill(fill: Color.black.opacity(0.28))
    }
}

/// Fundo do cartão de saldo: a "carteira" verde da marca, mais suave e parada (sem custo de bateria)
private struct BalanceBackground: View {
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Theme.radius, style: .continuous)
        MeshGradient(
            width: 3, height: 3,
            points: [
                [0, 0], [0.5, 0], [1, 0],
                [0, 0.5], [0.55, 0.42], [1, 0.5],
                [0, 1], [0.5, 1], [1, 1]
            ],
            colors: [
                Color(hex: "#141A18"), Color(hex: "#13201A"), Color(hex: "#1A4A33"),
                Color(hex: "#111513"), Color(hex: "#132C21"), Color(hex: "#123323"),
                Color(hex: "#0E1110"), Color(hex: "#0F1513"), Color(hex: "#11231A")
            ]
        )
        .clipShape(shape)
        .overlay(
            shape.strokeBorder(
                LinearGradient(colors: [Theme.green.opacity(0.28), Color.white.opacity(0.05)],
                               startPoint: .topTrailing, endPoint: .bottomLeading),
                lineWidth: 0.7
            )
        )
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
        let qtd = cats.reduce(0) { $0 + $1.n }
        VStack(alignment: .leading, spacing: 12) {
            HomeSectionHeader(title: "Gastos de \(Fmt.monthNames[(Int(ym.suffix(2)) ?? 1) - 1])", action: "Relatório") {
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
                        Text("\(qtd) \(qtd == 1 ? "lançamento" : "lançamentos")")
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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false

    var body: some View {
        let parts = Array(cats.prefix(7))
        GeometryReader { g in
            let livre = g.size.width - CGFloat(max(0, parts.count - 1) * 3)
            HStack(spacing: 3) {
                ForEach(parts) { c in
                    Capsule()
                        .fill(Cats.color(c.cat))
                        .frame(width: max(4, livre * CGFloat(c.v) / CGFloat(max(1, total))))
                }
            }
            .frame(width: g.size.width, alignment: .leading)
            // revela da esquerda para a direita sem achatar as pontas arredondadas
            .mask(alignment: .leading) {
                Capsule().frame(width: shown ? g.size.width : 10)
            }
        }
        .frame(height: 10)
        .clipShape(Capsule())
        .onAppear {
            guard !shown else { return }
            if reduceMotion { shown = true } else { withAnimation(Theme.spring.delay(0.08)) { shown = true } }
        }
        .accessibilityHidden(true)
    }
}

private struct CatSpendRow: View {
    let c: CatTotal
    let total: Int
    let limite: Int?

    var body: some View {
        HStack(spacing: 12) {
            CatIcon(cat: c.cat, size: 36)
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
                    HStack(spacing: 6) {
                        Circle().fill(Cats.color(c.cat)).frame(width: 6, height: 6)
                        Text("\(Int((Double(c.v) / Double(max(1, total)) * 100).rounded()))% dos gastos · \(c.n) \(c.n == 1 ? "lançamento" : "lançamentos")")
                            .font(.app(12, .medium))
                            .foregroundStyle(Theme.text2)
                    }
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
                HomeSectionHeader(title: "Próximos", action: "Ver tudo") {
                    nav.extratoFilter = .pendentes
                    nav.tab = .extrato
                }
                ScrollView(.horizontal) {
                    LazyHStack(spacing: 12) {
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
        let hoje = Clock.today()
        let atrasado = e.d < hoje
        let ehHoje = e.d == hoje
        // cor só quando pede atenção: atrasado (vermelho) ou hoje (amarelo); o resto fica neutro
        let destaque: Color? = atrasado ? Theme.red : (ehHoje ? Theme.yellow : nil)
        Button { nav.open(e, from: "up-\(e.id)") } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    CatIcon(cat: e.cat, size: 34)
                    Spacer()
                    Text(quando(hoje))
                        .font(.app(11, .semibold))
                        .foregroundStyle(destaque ?? Theme.text2)
                        .padding(.horizontal, 9)
                        .frame(height: 22)
                        .background(Capsule().fill((destaque ?? Color.white).opacity(destaque == nil ? 0.07 : 0.14)))
                }
                Text(e.desc.isEmpty ? e.cat : e.desc)
                    .font(.app(15, .semibold)).tracking(-0.15)
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Text((e.kind == .in ? "+" : "") + Fmt.money(e.v))
                    .font(.app(17, .semibold)).tracking(-0.17)
                    .foregroundStyle(e.kind == .in ? Theme.green : .white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .padding(16)
            .frame(width: 168, alignment: .leading)
            .surface()
            .contentShape(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
        }
        .buttonStyle(.press)
        .zoomSource("up-\(e.id)")
        .contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
        .contextMenu {
            Button {
                store.togglePaid(e)
                nav.show(e.kind == .in ? "Marcado como recebido" : "Marcado como pago", symbol: "checkmark.circle.fill")
            } label: {
                Label(e.kind == .in ? "Recebi" : "Paguei", systemImage: "checkmark.circle")
            }
            Button { nav.open(e, from: "up-\(e.id)") } label: { Label("Editar", systemImage: "pencil") }
        }
    }

    private func quando(_ hoje: String) -> String {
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
        let itens = store.recentes(5)
        VStack(alignment: .leading, spacing: 12) {
            HomeSectionHeader(title: "Últimos lançamentos", action: "Extrato") {
                nav.extratoFilter = .tudo
                nav.extratoYM = Clock.ymNow()
                nav.tab = .extrato
            }
            if itens.isEmpty {
                EmptyState(symbol: "list.bullet.rectangle", title: "Nada lançado ainda", message: "O que você lançar aparece aqui.")
                    .surface()
            } else {
                // linhas ocupam a largura do cartão: o "segurar" levanta a linha inteira, com folga nas bordas
                VStack(spacing: 0) {
                    ForEach(Array(itens.enumerated()), id: \.element.id) { i, e in
                        if i == 0 || itens[i - 1].d != e.d {
                            Text(Fmt.day(e.d))
                                .font(.app(12, .semibold))
                                .foregroundStyle(Theme.text3)
                                .textCase(.uppercase)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.top, i == 0 ? 14 : 10)
                                .padding(.bottom, 2)
                                .padding(.horizontal, 16)
                        }
                        Button { nav.open(e, from: "rec-\(e.id)") } label: {
                            EntryRow(e: e, cards: store.config.cartoes)
                                .padding(.horizontal, 16)
                        }
                        .buttonStyle(.pressSoft)
                        .zoomSource("rec-\(e.id)")
                        .contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: 22, style: .continuous))
                        // segurar: menu nativo de vidro com as ações rápidas
                        .contextMenu {
                            Button {
                                store.togglePaid(e)
                                if e.paid {
                                    nav.show("Marcado como pendente", symbol: "clock.fill", tint: Theme.yellow)
                                } else {
                                    nav.show(e.kind == .in ? "Marcado como recebido" : "Marcado como pago", symbol: "checkmark.circle.fill")
                                }
                            } label: {
                                Label(e.paid ? "Marcar como pendente" : (e.kind == .in ? "Marcar como recebido" : "Marcar como pago"),
                                      systemImage: e.paid ? "clock" : "checkmark.circle")
                            }
                            Button { nav.open(e, from: "rec-\(e.id)") } label: { Label("Editar", systemImage: "pencil") }
                            Button(role: .destructive) {
                                let atual = store.find(e.id) ?? e
                                store.delete(atual)
                                nav.show("Lançamento apagado", symbol: "trash.fill", tint: Theme.red) { store.restore(atual) }
                            } label: { Label("Apagar", systemImage: "trash") }
                        }
                        if i < itens.count - 1 && itens[i + 1].d == e.d {
                            Divider2(inset: 72).padding(.trailing, 16)
                        }
                    }
                }
                .padding(.bottom, 4)
                .surface()
            }
        }
    }
}
