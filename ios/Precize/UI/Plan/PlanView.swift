import SwiftUI

// MARK: - Planejar (aba)

struct PlanView: View {
    @Environment(Store.self) private var store
    @Environment(Nav.self) private var nav
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var sheet: PlanSheet?

    init() {}

    var body: some View {
        @Bindable var nav = nav
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    ScreenHeader(title: "Planejar") {
                        GlassIconButton(symbol: "ic-plus", label: addLabel) { add() }
                    }
                    // segmentado nativo do iOS 26 (lente de Liquid Glass do sistema)
                    Picker("Seção", selection: $nav.planSection) {
                        ForEach(PlanSection.allCases, id: \.self) { s in
                            Text(s.rawValue).tag(s)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .controlSize(.large)
                    .sensoryFeedback(.selection, trigger: nav.planSection)
                    // a seção nova surge por cima da antiga (que some rápido): nada empurra nem pula
                    ZStack(alignment: .top) {
                        PlanSectionContent(section: nav.planSection, sheet: $sheet)
                            .id(nav.planSection)
                            .transition(reduceMotion ? AnyTransition.opacity
                                        : AnyTransition.asymmetric(insertion: .opacity.combined(with: .offset(y: 8)),
                                                                   removal: .opacity.animation(.easeOut(duration: 0.12))))
                    }
                }
                .padding(.horizontal, Theme.pad)
                .padding(.bottom, 32)
                .animation(Theme.spring, value: nav.planSection)
            }
            .scrollIndicators(.hidden)
            .reportsTabScroll()
            .topFade()
            .background { ScreenBackground() }
            .toolbar(.hidden, for: .navigationBar)
            .sheet(item: $sheet) { s in
                PlanSheetHost(sheet: s).glassSheetContent()
            }
        }
    }

    private func add() {
        switch nav.planSection {
        case .limites: sheet = .budget(nil)
        case .cartoes: sheet = .card(nil)
        case .fixas: sheet = .fixed(nil)
        case .metas: sheet = .goal(nil)
        }
    }

    private var addLabel: String {
        switch nav.planSection {
        case .limites: return "Novo limite"
        case .cartoes: return "Novo cartão"
        case .fixas: return "Nova conta fixa"
        case .metas: return "Nova meta"
        }
    }
}

// MARK: - Folhas

private enum PlanSheet: Identifiable {
    case budget(String?)
    case card(Card?)
    case fixed(Fixed?)
    case goal(Goal?)
    case deposit(Goal)

    var id: String {
        switch self {
        case .budget(let c): return "b-" + (c ?? "novo")
        case .card(let c): return "c-" + (c?.id ?? "novo")
        case .fixed(let f): return "f-" + (f?.id ?? "novo")
        case .goal(let g): return "g-" + (g?.id ?? "novo")
        case .deposit(let g): return "d-" + g.id
        }
    }
}

private struct PlanSheetHost: View {
    @Environment(Store.self) private var store
    let sheet: PlanSheet

    var body: some View {
        switch sheet {
        case .budget(let c):
            PlanBudgetSheet(cat: c, atual: c.flatMap { store.config.budgets[$0] })
        case .card(let c):
            PlanCardSheet(card: c)
        case .fixed(let f):
            PlanFixedSheet(fixed: f, defaultCat: store.config.cats(.out).first ?? "Moradia")
        case .goal(let g):
            PlanGoalSheet(goal: g)
        case .deposit(let g):
            PlanDepositSheet(goal: g)
        }
    }
}

private struct PlanSectionContent: View {
    let section: PlanSection
    @Binding var sheet: PlanSheet?

    var body: some View {
        switch section {
        case .limites: PlanLimitsSection(sheet: $sheet)
        case .cartoes: PlanCardsSection(sheet: $sheet)
        case .fixas: PlanFixedSection(sheet: $sheet)
        case .metas: PlanGoalsSection(sheet: $sheet)
        }
    }
}

// MARK: - Ajudantes

private let planCardColors = ["#8B5CF6", "#3B82F6", "#06B6D4", "#12A150", "#F59E0B", "#EF4444", "#EC4899", "#64748B"]

/// Centavos para o campo de texto: 90000 -> "900", 12345 -> "123,45"
private func planInput(_ c: Int) -> String {
    let s = String(format: "%.2f", Double(c) / 100).replacingOccurrences(of: ".", with: ",")
    return s.hasSuffix(",00") ? String(s.dropLast(3)) : s
}

private func planTrim(_ s: String) -> String {
    s.trimmingCharacters(in: .whitespacesAndNewlines)
}

private func planRatioColor(_ r: Double) -> Color {
    r > 1 ? Theme.red : (r > 0.8 ? Theme.yellow : Theme.green)
}

private func planHaptic(_ type: UINotificationFeedbackGenerator.FeedbackType = .success) {
    let on = UserDefaults.standard.object(forKey: "pref.haptics") as? Bool ?? true
    if on { UINotificationFeedbackGenerator().notificationOccurred(type) }
}

/// "2027-03" -> "mar/2027"
private func planPrazoLabel(_ prazo: String) -> String? {
    let p = prazo.prefix(7).split(separator: "-").compactMap { Int($0) }
    guard p.count == 2, (1...12).contains(p[1]) else { return nil }
    return Fmt.monthShort[p[1] - 1] + "/\(p[0])"
}

/// Meses entre dois "YYYY-MM" (b - a)
private func planMonthsBetween(_ a: String, _ b: String) -> Int? {
    let x = a.prefix(7).split(separator: "-").compactMap { Int($0) }
    let y = b.prefix(7).split(separator: "-").compactMap { Int($0) }
    guard x.count == 2, y.count == 2 else { return nil }
    return (y[0] * 12 + y[1]) - (x[0] * 12 + x[1])
}

/// Quanto guardar por mês para bater a meta no prazo
private func planPorMes(_ g: Goal) -> Int? {
    let falta = g.alvo - g.guardado
    guard falta > 0, let n = planMonthsBetween(Clock.ymNow(), g.prazo), n >= 0 else { return nil }
    return Int((Double(falta) / Double(max(1, n))).rounded(.up))
}

private func planGoalHint(_ g: Goal) -> String {
    if g.alvo > 0 && g.guardado >= g.alvo { return "Meta batida" }
    let falta = max(0, g.alvo - g.guardado)
    guard let label = planPrazoLabel(g.prazo), let n = planMonthsBetween(Clock.ymNow(), g.prazo) else {
        return "Faltam \(Fmt.money0(falta))"
    }
    if n < 0 { return "Prazo passou · faltam \(Fmt.money0(falta))" }
    if let pm = planPorMes(g) { return "Até \(label) · \(Fmt.money0(pm)) por mês" }
    return "Até \(label)"
}

@MainActor
private func planSpentByCat(_ store: Store, _ ym: String) -> [String: Int] {
    var o: [String: Int] = [:]
    for c in store.porCategoria(ym, .out) { o[c.cat, default: 0] += c.v }
    return o
}

private func planFatura(_ card: Card, _ list: [Entry]) -> Int {
    list.filter { $0.met == card.nome || (!card.id.isEmpty && $0.cartaoId == card.id) }.reduce(0) { $0 + $1.v }
}

private struct PlanEmptyCard: View {
    let symbol: String
    let title: String
    let message: String
    let button: String
    let action: () -> Void

    var body: some View {
        VStack(spacing: 4) {
            EmptyState(symbol: symbol, title: title, message: message)
            PlanGlassButton(title: button, symbol: "plus", size: .large, action: action)
                .padding(.bottom, 22)
        }
        .frame(maxWidth: .infinity)
        .surface()
    }
}

/// Botão nativo de vidro do iOS 26: principal verde (`.glassProminent`) ou secundário
/// neutro (`.glass`). O sistema anima o toque (afunda e brilha); o iPhone dá um toque leve.
private struct PlanGlassButton: View {
    let title: String
    var symbol: String? = nil
    var prominent: Bool = true
    var size: ControlSize = .regular
    let action: () -> Void
    @State private var taps = 0

    var body: some View {
        Group {
            if prominent {
                Button(action: tap) { content(.black) }
                    .buttonStyle(.glassProminent)
                    .tint(Theme.green)
            } else {
                Button(action: tap) { content(.white) }
                    .buttonStyle(.glass)
            }
        }
        .buttonBorderShape(.capsule)
        .controlSize(size)
        .accessibilityLabel(title)
        .sensoryFeedback(.impact(flexibility: .soft, intensity: 0.55), trigger: taps)
    }

    private func tap() {
        taps += 1
        action()
    }

    private func content(_ color: Color) -> some View {
        let big = size == .large
        return HStack(spacing: 6) {
            if let symbol {
                Image(systemName: symbol).font(.system(size: big ? 15 : 13, weight: .bold))
            }
            Text(title)
                .font(.app(big ? 16 : 14, .semibold)).tracking(big ? -0.16 : -0.14)
                .lineLimit(1)
        }
        .foregroundStyle(color)
        .padding(.horizontal, big ? 6 : 2)
    }
}

private struct PlanStatCell: View {
    let label: String
    let value: String
    let color: Color

    var body: some View {
        VStack(spacing: 4) {
            Text(label)
                .font(.app(12, .medium))
                .foregroundStyle(Theme.text2)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(value)
                .font(.app(17, .bold)).tracking(-0.17)
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .contentTransition(.numericText())
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 6)
    }
}

private struct PlanStatDivider: View {
    var body: some View {
        Rectangle().fill(Theme.line).frame(width: 0.6, height: 36)
    }
}

/// Ação de apagar de uma edição (vai no menu "…" da barra da folha)
private struct PlanDelete {
    let menuTitle: String
    let question: String
    let message: String
    var confirmTitle = "Apagar"
    let action: () -> Void
}

/// Barra nativa das folhas: ✕ à esquerda, ✓ verde em vidro à direita e,
/// nas edições, o menu "…" com apagar (o balão de confirmação nasce dele).
/// O sistema desenha os botões em Liquid Glass; sem fundo ou moldura própria.
private struct PlanSheetToolbar: ToolbarContent {
    let canSave: Bool
    let onClose: () -> Void
    let onSave: () -> Void
    var delete: PlanDelete? = nil

    var body: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Button(action: onClose) { Image(systemName: "xmark") }
                .accessibilityLabel("Fechar")
        }
        if let delete {
            ToolbarItem(placement: .topBarTrailing) {
                PlanDeleteMenu(delete: delete)
            }
            ToolbarSpacer(.fixed, placement: .topBarTrailing)
        }
        ToolbarItem(placement: .topBarTrailing) {
            Button(action: onSave) { Image(systemName: "checkmark") }
                .buttonStyle(.glassProminent)
                .tint(Theme.green)
                .disabled(!canSave)
                .accessibilityLabel("Salvar")
        }
    }
}

/// Menu "…" nativo de vidro com a ação destrutiva e a confirmação presa a ele
private struct PlanDeleteMenu: View {
    let delete: PlanDelete
    @State private var confirm = false

    var body: some View {
        Menu {
            Button(role: .destructive) { confirm = true } label: {
                Label(delete.menuTitle, systemImage: "trash")
            }
        } label: {
            Image(systemName: "ellipsis")
        }
        .accessibilityLabel("Mais opções")
        .confirmDialog(delete.question, isPresented: $confirm, message: delete.message,
                       confirmTitle: delete.confirmTitle, action: delete.action)
    }
}

private extension View {
    /// Linha de Form dentro de folha: branco translúcido para o vidro aparecer por trás
    func planRow() -> some View {
        listRowBackground(Color.white.opacity(0.07))
    }

    /// Form dentro de folha de vidro: sem fundo próprio, teclado some ao rolar
    func planSheetForm() -> some View {
        scrollContentBackground(.hidden)
            .scrollDismissesKeyboard(.interactively)
    }
}

// MARK: - Apagar (usado pelas folhas e pelo menu de segurar)

@MainActor
private func planRemoveBudget(_ cat: String, store: Store, nav: Nav) {
    guard let antes = store.config.budgets[cat] else { return }
    let s = store
    store.editConfig(["budgets"]) { $0.setBudget(cat, nil) }
    planHaptic(.warning)
    nav.show("Limite de \(cat) removido", symbol: "trash.fill", tint: Theme.red, action: {
        s.editConfig(["budgets"]) { c in
            guard c.budgets[cat] == nil else { return }
            c.setBudget(cat, antes)
        }
    })
}

@MainActor
private func planRemoveCard(_ o: Card, store: Store, nav: Nav) {
    let pos = store.config.cartoes.firstIndex(where: { $0.id == o.id }) ?? 0
    let s = store
    // apaga só este item sobre a versão mais nova (não desfaz o que veio da web no meio)
    store.editConfig(["cartoes"]) { c in c.setCartoes(c.cartoes.filter { $0.id != o.id }) }
    planHaptic(.warning)
    nav.show("Cartão apagado", symbol: "trash.fill", tint: Theme.red, action: {
        s.editConfig(["cartoes"]) { c in
            var l = c.cartoes
            guard !l.contains(where: { $0.id == o.id }) else { return }
            l.insert(o, at: min(pos, l.count))
            c.setCartoes(l)
        }
    })
}

@MainActor
private func planRemoveFixed(_ o: Fixed, store: Store, nav: Nav) {
    let pos = store.config.fixos.firstIndex(where: { $0.id == o.id }) ?? 0
    let s = store
    store.editConfig(["fixos"]) { c in c.setFixos(c.fixos.filter { $0.id != o.id }) }
    planHaptic(.warning)
    nav.show(o.kind == .in ? "Entrada fixa removida" : "Conta fixa removida", symbol: "trash.fill", tint: Theme.red, action: {
        s.editConfig(["fixos"]) { c in
            var l = c.fixos
            guard !l.contains(where: { $0.id == o.id }) else { return }
            l.insert(o, at: min(pos, l.count))
            c.setFixos(l)
        }
    })
}

@MainActor
private func planRemoveGoal(_ o: Goal, store: Store, nav: Nav) {
    let pos = store.config.metas.firstIndex(where: { $0.id == o.id }) ?? 0
    let s = store
    store.editConfig(["metas"]) { c in c.setMetas(c.metas.filter { $0.id != o.id }) }
    planHaptic(.warning)
    nav.show("Meta excluída", symbol: "trash.fill", tint: Theme.red, action: {
        s.editConfig(["metas"]) { c in
            var l = c.metas
            guard !l.contains(where: { $0.id == o.id }) else { return }
            l.insert(o, at: min(pos, l.count))
            c.setMetas(l)
        }
    })
}

// MARK: - Limites

private struct PlanLimitsSection: View {
    @Environment(Store.self) private var store
    @Environment(Nav.self) private var nav
    @Binding var sheet: PlanSheet?

    var body: some View {
        let ym = Clock.ymNow()
        let gastos = planSpentByCat(store, ym)
        let budgets = store.config.budgets
        let cats = orderedCats(budgets)
        let total = budgets.values.reduce(0, +)
        let gasto = cats.reduce(0) { $0 + (gastos[$1] ?? 0) }
        let estourados = cats.filter { (gastos[$0] ?? 0) > (budgets[$0] ?? 0) }.count
        VStack(spacing: 12) {
            if cats.isEmpty {
                PlanEmptyCard(symbol: "gauge.with.dots.needle.33percent", title: "Nenhum limite ainda",
                              message: "Defina quanto quer gastar por categoria e acompanhe o mês sem susto.",
                              button: "Criar limite") { sheet = .budget(nil) }
            } else {
                PlanLimitsSummary(ym: ym, total: total, gasto: gasto, estourados: estourados)
                ForEach(cats, id: \.self) { cat in
                    Button { sheet = .budget(cat) } label: {
                        PlanLimitRow(cat: cat, limit: budgets[cat] ?? 0, spent: gastos[cat] ?? 0)
                    }
                    .buttonStyle(.pressSoft)
                    .contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
                    // segurar: menu nativo de vidro
                    .contextMenu {
                        Button { sheet = .budget(cat) } label: { Label("Editar limite", systemImage: "pencil") }
                        Button(role: .destructive) {
                            planRemoveBudget(cat, store: store, nav: nav)
                        } label: { Label("Remover limite", systemImage: "trash") }
                    }
                }
            }
            PlanLimitSuggestions(ym: ym, budgets: budgets, sheet: $sheet)
        }
    }

    private func orderedCats(_ budgets: [String: Int]) -> [String] {
        let ordem = store.config.cats(.out)
        var out = ordem.filter { budgets[$0] != nil }
        let resto = budgets.keys.filter { !ordem.contains($0) }.sorted()
        out.append(contentsOf: resto)
        return out
    }
}

private struct PlanLimitsSummary: View {
    let ym: String
    let total: Int
    let gasto: Int
    let estourados: Int

    var body: some View {
        let ratio = total > 0 ? Double(gasto) / Double(total) : 0
        let livre = total - gasto
        HStack(spacing: 18) {
            ZStack {
                Ring(value: ratio, color: planRatioColor(ratio), lineWidth: 10)
                    .frame(width: 86, height: 86)
                VStack(spacing: 0) {
                    Text(String(Int((ratio * 100).rounded())) + "%")
                        .font(.app(20, .bold)).tracking(-0.4)
                        .contentTransition(.numericText())
                    Text("usado").font(.app(11, .medium)).foregroundStyle(Theme.text2)
                }
                .foregroundStyle(.white)
            }
            VStack(alignment: .leading, spacing: 5) {
                Text(livre >= 0 ? "Ainda pode gastar em \(Fmt.monthTitle(ym).lowercased())" : "Passou do total em \(Fmt.monthTitle(ym).lowercased())")
                    .font(.app(13, .medium))
                    .foregroundStyle(Theme.text2)
                    .lineLimit(2)
                AmountText(cents: abs(livre), size: 28, color: livre >= 0 ? .white : Theme.red)
                Text("\(Fmt.money0(gasto)) de \(Fmt.money0(total))")
                    .font(.app(13, .medium))
                    .foregroundStyle(Theme.text3)
                if estourados > 0 {
                    Label(estourados == 1 ? "1 categoria passou do limite" : "\(estourados) categorias passaram do limite",
                          systemImage: "exclamationmark.triangle")
                        .font(.app(12, .semibold))
                        .foregroundStyle(Theme.red)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(18)
        .surface()
    }
}

private struct PlanLimitRow: View {
    let cat: String
    let limit: Int
    let spent: Int

    var body: some View {
        let ratio = limit > 0 ? Double(spent) / Double(limit) : 0
        let rest = limit - spent
        HStack(spacing: 14) {
            CatIcon(cat: cat, size: 42)
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    Text(cat)
                        .font(.app(16, .semibold)).tracking(-0.16)
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Spacer(minLength: 8)
                    Text("\(Fmt.money0(spent)) de \(Fmt.money0(limit))")
                        .font(.app(13, .medium))
                        .foregroundStyle(Theme.text2)
                        .lineLimit(1)
                }
                ProgressBar(value: ratio, color: planRatioColor(ratio))
                Text(rest >= 0 ? "Faltam \(Fmt.money(rest))" : "Passou \(Fmt.money(-rest))")
                    .font(.app(12, .medium))
                    .foregroundStyle(rest >= 0 ? Theme.text3 : Theme.red)
            }
        }
        .padding(14)
        .surface()
        .contentShape(Rectangle())
    }
}

private struct PlanLimitSuggestions: View {
    @Environment(Store.self) private var store
    let ym: String
    let budgets: [String: Int]
    @Binding var sheet: PlanSheet?

    var body: some View {
        let sem = Array(store.porCategoria(ym, .out).filter { budgets[$0.cat] == nil }.prefix(3))
        if !sem.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader(title: "Sem limite")
                    .padding(.top, 10)
                ForEach(sem) { c in
                    HStack(spacing: 12) {
                        Button { sheet = .budget(c.cat) } label: {
                            HStack(spacing: 12) {
                                CatIcon(cat: c.cat, size: 34)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(c.cat).font(.app(15, .semibold)).tracking(-0.15).foregroundStyle(.white)
                                    Text("\(Fmt.money0(c.v)) gastos este mês")
                                        .font(.app(12))
                                        .foregroundStyle(Theme.text2)
                                }
                                Spacer(minLength: 8)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.pressSoft)
                        // botão nativo de vidro (anima e vibra de leve)
                        PlanGlassButton(title: "Definir", prominent: false) { sheet = .budget(c.cat) }
                            .accessibilityLabel("Definir limite de \(c.cat)")
                    }
                    .padding(12)
                    .surface()
                }
            }
        }
    }
}

private struct PlanCatChoice: View {
    let cat: String
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                NeutralIcon(symbol: Cats.style(cat).symbol, size: 36, filled: selected)
                Text(cat)
                    .font(.app(12, .medium))
                    .foregroundStyle(selected ? .white : Theme.text2)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .padding(.horizontal, 4)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.white.opacity(selected ? 0.1 : 0.04)))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Color.white.opacity(selected ? 0.5 : 0), lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
    }
}

private struct PlanBudgetSheet: View {
    @State private var inicial: String?
    private var assinatura: String { "\(cat ?? "")|\(valor)" }
    @Environment(Store.self) private var store
    @Environment(Nav.self) private var nav
    @Environment(\.dismiss) private var dismiss
    @State private var cat: String?
    @State private var valor: String
    private let editing: Bool

    init(cat: String?, atual: Int?) {
        editing = atual != nil
        _cat = State(initialValue: cat)
        _valor = State(initialValue: atual.map { planInput($0) } ?? "")
    }

    var body: some View {
        NavigationStack {
            Form {
                categorySection
                Section {
                    TextField("R$ 0,00", text: $valor)
                        .keyboardType(.decimalPad)
                        .font(.app(28, .bold)).tracking(-0.56)
                        .planRow()
                } header: {
                    Text("Limite por mês")
                } footer: {
                    Text(footerText)
                }
            }
            .planSheetForm()
            .navigationTitle(editing ? "Editar limite" : "Novo limite")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                PlanSheetToolbar(canSave: valido, onClose: { dismiss() }, onSave: { save(Fmt.parse(valor)) },
                                 delete: editing ? PlanDelete(menuTitle: "Remover limite", question: "Remover este limite?",
                                                              message: "Os gastos da categoria continuam no extrato.",
                                                              confirmTitle: "Remover", action: { remove() }) : nil)
            }
        }
        // folha nativa de vidro: abre na metade e sobe para a tela toda
        .presentationDetents([.medium, .tall])
        .presentationDragIndicator(.visible)
        // com algo digitado, um toque fora não descarta: fecha só pelo X ou pelo ✓
        .interactiveDismissDisabled(inicial != nil && assinatura != inicial)
        .onAppear { if inicial == nil { inicial = assinatura } }
    }

    @ViewBuilder
    private var categorySection: some View {
        if editing, let c = cat {
            Section {
                HStack(spacing: 12) {
                    CatIcon(cat: c, size: 34)
                    Text(c).font(.app(17, .semibold)).tracking(-0.17)
                }
                .planRow()
            } header: {
                Text("Categoria")
            }
        } else {
            Section {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 92), spacing: 10)], spacing: 10) {
                    ForEach(disponiveis, id: \.self) { c in
                        PlanCatChoice(cat: c, selected: cat == c) {
                            withAnimation(Theme.snappy) { cat = c }
                        }
                    }
                }
                .padding(.vertical, 6)
                .planRow()
            } header: {
                Text("Categoria")
            }
        }
    }

    private var disponiveis: [String] {
        let b = store.config.budgets
        var l = store.config.cats(.out).filter { b[$0] == nil }
        if let c = cat, !l.contains(c) { l.insert(c, at: 0) }
        return l
    }

    private var valido: Bool { cat != nil && (Fmt.parse(valor) ?? 0) > 0 }

    private var footerText: String {
        guard let c = cat else { return "Escolha uma categoria e quanto quer gastar nela por mês." }
        let g = planSpentByCat(store, Clock.ymNow())[c] ?? 0
        return "Gasto em \(c) este mês: \(Fmt.money(g))"
    }

    private func save(_ v: Int?) {
        guard let c = cat, let v, v > 0 else { return }
        store.editConfig(["budgets"]) { $0.setBudget(c, v) }
        planHaptic()
        nav.show("Limite de \(c) salvo", symbol: "checkmark.circle.fill")
        dismiss()
    }

    private func remove() {
        guard let c = cat else { return }
        planRemoveBudget(c, store: store, nav: nav)
        dismiss()
    }
}

// MARK: - Cartões

private struct PlanCardsSection: View {
    @Environment(Store.self) private var store
    @Environment(Nav.self) private var nav
    @Binding var sheet: PlanSheet?
    @State private var apagando: Card?

    var body: some View {
        let cards = store.config.cartoes
        let doMes = store.live(Clock.ymNow()).filter { $0.kind == .out }
        VStack(spacing: 16) {
            if cards.isEmpty {
                PlanEmptyCard(symbol: "creditcard", title: "Nenhum cartão",
                              message: "Cadastre seus cartões para acompanhar a fatura aberta, o limite e as datas de fechamento e vencimento.",
                              button: "Adicionar cartão") { sheet = .card(nil) }
            } else {
                PlanCardsSummary(total: cards.reduce(0) { $0 + planFatura($1, doMes) }, limite: cards.reduce(0) { $0 + $1.limite })
                ForEach(cards) { card in
                    Button { sheet = .card(card) } label: {
                        PlanCreditCard(card: card, fatura: planFatura(card, doMes))
                    }
                    .buttonStyle(.pressSoft)
                    .contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
                    .contextMenu {
                        Button { sheet = .card(card) } label: { Label("Editar cartão", systemImage: "pencil") }
                        Button(role: .destructive) {
                            apagando = card
                        } label: { Label("Apagar cartão", systemImage: "trash") }
                    }
                    .confirmDialog("Apagar este cartão?",
                                   isPresented: Binding(get: { apagando?.id == card.id }, set: { if !$0 { apagando = nil } }),
                                   message: "Os lançamentos continuam no extrato.") {
                        planRemoveCard(card, store: store, nav: nav)
                    }
                }
            }
        }
    }
}

private struct PlanCardsSummary: View {
    let total: Int
    let limite: Int

    var body: some View {
        HStack(spacing: 0) {
            PlanStatCell(label: "Nas faturas", value: Fmt.money0(total), color: .white)
            PlanStatDivider()
            PlanStatCell(label: "Limite total", value: Fmt.money0(limite), color: Theme.text2)
            PlanStatDivider()
            PlanStatCell(label: "Livre", value: Fmt.money0(max(0, limite - total)), color: .white)
        }
        .padding(.vertical, 16)
        .surface()
    }
}

private struct PlanCreditCard: View {
    let card: Card
    let fatura: Int

    var body: some View {
        let base = Color(hex: card.cor)
        let uso = card.limite > 0 ? Double(fatura) / Double(card.limite) : 0
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center) {
                Text(card.nome)
                    .font(.app(19, .bold)).tracking(-0.19)
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Spacer()
                Image(systemName: "wave.3.right")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.8))
            }
            PlanCardChip().padding(.top, 14)
            Spacer(minLength: 14)
            Text("Fatura aberta")
                .font(.app(12, .medium))
                .foregroundStyle(.white.opacity(0.75))
            AmountText(cents: fatura, size: 30)
            ProgressBar(value: uso, color: .white, height: 6)
                .padding(.top, 10)
            HStack {
                Text("Fecha dia \(card.fech) · Vence dia \(card.venc)")
                Spacer(minLength: 8)
                Text(card.limite > 0 ? "Livre \(Fmt.money0(max(0, card.limite - fatura)))" : "Sem limite")
            }
            .font(.app(12, .medium))
            .foregroundStyle(.white.opacity(0.82))
            .lineLimit(1)
            .minimumScaleFactor(0.75)
            .padding(.top, 8)
        }
        .padding(20)
        .frame(maxWidth: .infinity, minHeight: 214, alignment: .topLeading)
        .background { PlanCardBackground(base: base) }
        .clipShape(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: Theme.radius, style: .continuous)
                .strokeBorder(LinearGradient(colors: [.white.opacity(0.22), .white.opacity(0.04)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 0.8)
        )
        .contentShape(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
    }
}

private struct PlanCardBackground: View {
    let base: Color

    var body: some View {
        ZStack {
            Theme.s1
            LinearGradient(colors: [base.opacity(0.92), base.opacity(0.62), Color.black.opacity(0.82)], startPoint: .topLeading, endPoint: .bottomTrailing)
            Circle()
                .fill(Color.white.opacity(0.05))
                .frame(width: 260, height: 260)
                .offset(x: 150, y: -120)
            LinearGradient(colors: [Color.white.opacity(0.07), .clear], startPoint: .top, endPoint: .center)
        }
    }
}

private struct PlanCardChip: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 7, style: .continuous)
            .fill(LinearGradient(colors: [Color.white.opacity(0.55), Color.white.opacity(0.28)], startPoint: .topLeading, endPoint: .bottomTrailing))
            .frame(width: 44, height: 32)
            .overlay {
                VStack(spacing: 6) {
                    ForEach(0..<3, id: \.self) { _ in
                        Rectangle().fill(Color.black.opacity(0.18)).frame(height: 1)
                    }
                }
                .padding(.horizontal, 6)
            }
            .overlay {
                Rectangle().fill(Color.black.opacity(0.18)).frame(width: 1).padding(.vertical, 5)
            }
    }
}

private struct PlanCardSheet: View {
    @State private var inicial: String?
    private var assinatura: String { "\(nome)|\(cor)|\(limite)|\(fech)|\(venc)" }
    @Environment(Store.self) private var store
    @Environment(Nav.self) private var nav
    @Environment(\.dismiss) private var dismiss
    @State private var nome: String
    @State private var cor: String
    @State private var limite: String
    @State private var fech: Int
    @State private var venc: Int
    private let original: Card?

    init(card: Card?) {
        original = card
        _nome = State(initialValue: card?.nome ?? "")
        _cor = State(initialValue: card?.cor ?? planCardColors[0])
        _limite = State(initialValue: card.flatMap { $0.limite > 0 ? planInput($0.limite) : nil } ?? "")
        _fech = State(initialValue: min(31, max(1, card?.fech ?? 1)))
        _venc = State(initialValue: min(31, max(1, card?.venc ?? 10)))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    PlanCreditCard(card: preview, fatura: 0)
                        .padding(.vertical, 4)
                        .animation(Theme.spring, value: cor)
                }
                .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0))
                .listRowBackground(Color.clear)

                Section {
                    TextField("Nome, como Nubank", text: $nome)
                        .planRow()
                    colorRow
                        .planRow()
                } header: {
                    Text("Cartão")
                }
                Section {
                    TextField("R$ 0,00", text: $limite)
                        .keyboardType(.decimalPad)
                        .planRow()
                } header: {
                    Text("Limite")
                }
                Section {
                    Picker("Fecha no dia", selection: $fech) {
                        ForEach(1...31, id: \.self) { d in Text("\(d)").tag(d) }
                    }
                    .pickerStyle(.menu)
                    .planRow()
                    .sensoryFeedback(.selection, trigger: fech)
                    Picker("Vence no dia", selection: $venc) {
                        ForEach(1...31, id: \.self) { d in Text("\(d)").tag(d) }
                    }
                    .pickerStyle(.menu)
                    .planRow()
                    .sensoryFeedback(.selection, trigger: venc)
                } header: {
                    Text("Datas da fatura")
                }
            }
            .planSheetForm()
            .navigationTitle(original == nil ? "Novo cartão" : "Editar cartão")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                PlanSheetToolbar(canSave: !planTrim(nome).isEmpty, onClose: { dismiss() }, onSave: { save() },
                                 delete: original == nil ? nil : PlanDelete(menuTitle: "Apagar cartão", question: "Apagar este cartão?",
                                                                            message: "Os lançamentos continuam no extrato.",
                                                                            action: { delete() }))
            }
        }
        // vidro: abre mostrando o cartão e os campos principais, sobe para a tela toda
        .presentationDetents([.fraction(0.78), .tall])
        .presentationDragIndicator(.visible)
        // com algo digitado, um toque fora não descarta: fecha só pelo X ou pelo ✓
        .interactiveDismissDisabled(inicial != nil && assinatura != inicial)
        .onAppear { if inicial == nil { inicial = assinatura } }
    }

    private var preview: Card {
        Card(raw: [
            "id": .string(original?.id ?? "preview"),
            "nome": .string(planTrim(nome).isEmpty ? "Novo cartão" : planTrim(nome)),
            "cor": .string(cor),
            "limite": .int(Int64(Fmt.parse(limite) ?? 0)),
            "fech": .int(Int64(fech)),
            "venc": .int(Int64(venc))
        ])
    }

    private var colorRow: some View {
        HStack(spacing: 0) {
            ForEach(planCardColors, id: \.self) { c in
                Button {
                    withAnimation(Theme.snappy) { cor = c }
                } label: {
                    Circle()
                        .fill(Color(hex: c))
                        .frame(width: 28, height: 28)
                        .overlay(Circle().strokeBorder(Color.white, lineWidth: cor == c ? 2.5 : 0))
                        .padding(3)
                        .overlay(Circle().strokeBorder(Color(hex: c).opacity(cor == c ? 0.8 : 0), lineWidth: 1.5))
                        .frame(maxWidth: .infinity)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.press)
                .accessibilityLabel("Cor \(c)")
            }
        }
        .padding(.vertical, 4)
    }

    private func save() {
        let n = planTrim(nome)
        guard !n.isEmpty else { return }
        let lim = Fmt.parse(limite) ?? 0
        var lista = store.config.cartoes
        if let o = original, let i = lista.firstIndex(where: { $0.id == o.id }) {
            lista[i].nome = n
            lista[i].cor = cor
            lista[i].limite = lim
            lista[i].fech = fech
            lista[i].venc = venc
        } else {
            lista.append(Card.new(nome: n, cor: cor, limite: lim, fech: fech, venc: venc))
        }
        store.editConfig(["cartoes"]) { $0.setCartoes(lista) }
        planHaptic()
        nav.show(original == nil ? "Cartão adicionado" : "Cartão salvo", symbol: "creditcard.fill")
        dismiss()
    }

    private func delete() {
        guard let o = original else { return }
        planRemoveCard(o, store: store, nav: nav)
        dismiss()
    }
}

// MARK: - Contas fixas

private struct PlanFixedSection: View {
    @Environment(Store.self) private var store
    @Environment(Nav.self) private var nav
    @Binding var sheet: PlanSheet?

    var body: some View {
        let fixos = store.config.fixos.sorted { $0.dia == $1.dia ? $0.nome < $1.nome : $0.dia < $1.dia }
        let mes = store.live(Clock.ymNow())
        VStack(spacing: 14) {
            PlanFixedSummary(fixos: fixos)
            PlanAutoToggle()
            if fixos.isEmpty {
                PlanEmptyCard(symbol: "calendar.badge.clock", title: "Nenhuma conta fixa",
                              message: "Aluguel, internet, salário… cadastre o que se repete todo mês e o Precize lança para você.",
                              button: "Adicionar conta fixa") { sheet = .fixed(nil) }
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(fixos.enumerated()), id: \.element.id) { i, f in
                        if i > 0 { Divider2(inset: 56) }
                        Button { sheet = .fixed(f) } label: {
                            PlanFixedRow(f: f, lancado: mes.first(where: { $0.fx == f.id }))
                        }
                        .buttonStyle(.pressSoft)
                        .contextMenu {
                            Button { sheet = .fixed(f) } label: { Label("Editar", systemImage: "pencil") }
                            Button(role: .destructive) {
                                planRemoveFixed(f, store: store, nav: nav)
                            } label: { Label("Apagar", systemImage: "trash") }
                        }
                    }
                }
                .padding(.horizontal, 14)
                .surface()
            }
        }
    }
}

private struct PlanFixedSummary: View {
    let fixos: [Fixed]

    var body: some View {
        let sai = fixos.filter { $0.kind == .out }.reduce(0) { $0 + $1.v }
        let entra = fixos.filter { $0.kind == .in }.reduce(0) { $0 + $1.v }
        HStack(spacing: 0) {
            PlanStatCell(label: "Saem todo mês", value: Fmt.money0(sai), color: .white)
            PlanStatDivider()
            PlanStatCell(label: "Entram todo mês", value: Fmt.money0(entra), color: Theme.green)
            PlanStatDivider()
            PlanStatCell(label: "Sobra fixa", value: Fmt.money0(entra - sai), color: entra - sai >= 0 ? .white : Theme.red)
        }
        .padding(.vertical, 16)
        .surface()
    }
}

private struct PlanAutoToggle: View {
    @Environment(Store.self) private var store

    var body: some View {
        let s = store
        Toggle(isOn: Binding(get: { s.config.autoFixos }, set: { v in
            s.editConfig(["autoFixos"]) { $0.raw["autoFixos"] = .bool(v) }
        })) {
            HStack(spacing: 12) {
                NeutralIcon(symbol: "calendar.badge.clock", size: 34)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Lançar sozinhas no começo do mês")
                        .font(.app(15, .semibold)).tracking(-0.15)
                        .foregroundStyle(.white)
                        .lineLimit(2)
                    Text("Entram como pendentes, uma vez por mês.")
                        .font(.app(12))
                        .foregroundStyle(Theme.text2)
                }
            }
        }
        .tint(Theme.green)
        .padding(14)
        .surface()
        .sensoryFeedback(.selection, trigger: s.config.autoFixos)
    }
}

private struct PlanFixedRow: View {
    let f: Fixed
    let lancado: Entry?

    var body: some View {
        HStack(spacing: 14) {
            CatIcon(cat: f.cat, size: 42)
            VStack(alignment: .leading, spacing: 3) {
                Text(f.nome)
                    .font(.app(16, .semibold)).tracking(-0.16)
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Text(sub)
                    .font(.app(13))
                    .foregroundStyle(Theme.text2)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 4) {
                Text(valor)
                    .font(.app(16, .semibold)).tracking(-0.16)
                    .foregroundStyle(f.kind == .in ? Theme.green : .white)
                PlanFixedStatus(f: f, e: lancado)
            }
        }
        .padding(.vertical, 12)
        .contentShape(Rectangle())
    }

    private var sub: String {
        "Todo dia \(f.dia)" + (f.varia ? " · valor varia" : "") + (f.met.isEmpty ? "" : " · \(f.met)")
    }

    private var valor: String {
        if f.varia && f.v == 0 { return "Varia" }
        return (f.kind == .in ? "+" : "−") + Fmt.money(f.v)
    }
}

private struct PlanFixedStatus: View {
    let f: Fixed
    let e: Entry?

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: symbol).font(.system(size: 10, weight: .bold))
            Text(text)
        }
        .font(.app(11, .semibold))
        .foregroundStyle(color)
    }

    private var text: String {
        guard let e else { return "Não lançada" }
        if e.paid { return f.kind == .in ? "Recebida" : "Paga" }
        return f.kind == .in ? "A receber" : "A pagar"
    }
    private var symbol: String {
        guard let e else { return "circle.dashed" }
        return e.paid ? "checkmark.circle" : "clock"
    }
    private var color: Color {
        guard let e else { return Theme.text3 }
        return e.paid ? Theme.text2 : Theme.yellow
    }
}

private struct PlanFixedSheet: View {
    @State private var inicial: String?
    private var assinatura: String { "\(kind)|\(nome)|\(valor)|\(dia)|\(cat)|\(varia)" }
    @Environment(Store.self) private var store
    @Environment(Nav.self) private var nav
    @Environment(\.dismiss) private var dismiss
    @State private var kind: Kind
    @State private var nome: String
    @State private var valor: String
    @State private var dia: Int
    @State private var cat: String
    @State private var varia: Bool
    private let original: Fixed?

    init(fixed: Fixed?, defaultCat: String) {
        original = fixed
        _kind = State(initialValue: fixed?.kind ?? .out)
        _nome = State(initialValue: fixed?.nome ?? "")
        _valor = State(initialValue: fixed.flatMap { $0.v > 0 ? planInput($0.v) : nil } ?? "")
        _dia = State(initialValue: min(31, max(1, fixed?.dia ?? 10)))
        _cat = State(initialValue: fixed?.cat ?? defaultCat)
        _varia = State(initialValue: fixed?.varia ?? false)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    // segmentado nativo do sistema (vidro, segue o ajuste de transparência)
                    Picker("Tipo", selection: $kind) {
                        Text("Saída").tag(Kind.out)
                        Text("Entrada").tag(Kind.in)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                }
                Section {
                    TextField(kind == .in ? "Nome, como Salário" : "Nome, como Aluguel ou Internet", text: $nome)
                        .planRow()
                    TextField(varia ? "Valor de sempre (opcional)" : "Valor", text: $valor)
                        .keyboardType(.decimalPad)
                        .planRow()
                    Toggle("O valor muda todo mês", isOn: $varia.animation(Theme.snappy))
                        .planRow()
                        .sensoryFeedback(.selection, trigger: varia)
                } header: {
                    Text(kind == .in ? "Entrada fixa" : "Conta fixa")
                }
                Section {
                    Picker(kind == .in ? "Dia do recebimento" : "Dia do vencimento", selection: $dia) {
                        ForEach(1...31, id: \.self) { d in Text("\(d)").tag(d) }
                    }
                    .pickerStyle(.menu)
                    .planRow()
                    .sensoryFeedback(.selection, trigger: dia)
                    Picker("Categoria", selection: $cat) {
                        ForEach(cats, id: \.self) { c in
                            Label(c, systemImage: Cats.outline(Cats.style(c).symbol)).tag(c)
                        }
                    }
                    .pickerStyle(.menu)
                    .planRow()
                    .sensoryFeedback(.selection, trigger: cat)
                } header: {
                    Text("Quando e onde")
                } footer: {
                    Text(original == nil ? "Começa a entrar sozinha a partir do mês que vem, como pendente." : "As mudanças valem para os próximos meses.")
                }
            }
            .planSheetForm()
            .navigationTitle(original == nil ? (kind == .in ? "Nova entrada fixa" : "Nova conta fixa")
                                             : (kind == .in ? "Editar entrada fixa" : "Editar conta fixa"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                PlanSheetToolbar(canSave: valido, onClose: { dismiss() }, onSave: { save() },
                                 delete: original == nil ? nil : PlanDelete(menuTitle: kind == .in ? "Apagar entrada fixa" : "Apagar conta fixa",
                                                                            question: kind == .in ? "Apagar esta entrada fixa?" : "Apagar esta conta fixa?",
                                                                            message: "O que já foi lançado continua no extrato.",
                                                                            action: { delete() }))
            }
            .onChange(of: kind) {
                if !cats.contains(cat) { cat = cats.first ?? cat }
            }
            .sensoryFeedback(.selection, trigger: kind)
        }
        .presentationDetents([.medium, .tall])
        .presentationDragIndicator(.visible)
        // com algo digitado, um toque fora não descarta: fecha só pelo X ou pelo ✓
        .interactiveDismissDisabled(inicial != nil && assinatura != inicial)
        .onAppear { if inicial == nil { inicial = assinatura } }
    }

    private var cats: [String] {
        var l = store.config.cats(kind)
        if !l.contains(cat), original?.cat == cat, original?.kind == kind { l.insert(cat, at: 0) }
        return l
    }

    private var valido: Bool {
        !planTrim(nome).isEmpty && (varia || (Fmt.parse(valor) ?? 0) > 0)
    }

    private func save() {
        let n = planTrim(nome)
        guard valido else { return }
        let v = Fmt.parse(valor) ?? 0
        var lista = store.config.fixos
        if let o = original, let i = lista.firstIndex(where: { $0.id == o.id }) {
            lista[i].nome = n
            lista[i].v = v
            lista[i].dia = dia
            lista[i].kind = kind
            lista[i].cat = cat
            lista[i].varia = varia
        } else {
            lista.append(Fixed.new(nome: n, v: v, dia: dia, kind: kind, cat: cat, varia: varia))
        }
        store.editConfig(["fixos"]) { $0.setFixos(lista) }
        planHaptic()
        nav.show(original == nil ? (kind == .in ? "Entrada fixa criada" : "Conta fixa criada") : "Conta fixa salva", symbol: "calendar.badge.checkmark")
        dismiss()
    }

    private func delete() {
        guard let o = original else { return }
        planRemoveFixed(o, store: store, nav: nav)
        dismiss()
    }
}

// MARK: - Metas

private struct PlanGoalsSection: View {
    @Environment(Store.self) private var store
    @Environment(Nav.self) private var nav
    @Binding var sheet: PlanSheet?
    @State private var apagando: Goal?

    var body: some View {
        let metas = store.config.metas
        VStack(spacing: 14) {
            if metas.isEmpty {
                PlanEmptyCard(symbol: "flag.checkered", title: "Nenhuma meta ainda",
                              message: "Uma viagem, a reserva de emergência, um equipamento novo… crie uma meta e acompanhe quanto falta.",
                              button: "Criar meta") { sheet = .goal(nil) }
            } else {
                PlanGoalsSummary(metas: metas)
                ForEach(metas) { g in
                    PlanGoalCard(goal: g, onOpen: { sheet = .goal(g) }, onDeposit: { sheet = .deposit(g) })
                        .contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
                        .contextMenu {
                            Button { sheet = .deposit(g) } label: { Label("Guardar dinheiro", systemImage: "plus.circle") }
                            Button { sheet = .goal(g) } label: { Label("Editar meta", systemImage: "pencil") }
                            Button(role: .destructive) {
                                apagando = g
                            } label: { Label("Apagar meta", systemImage: "trash") }
                        }
                        .confirmDialog("Apagar esta meta?",
                                       isPresented: Binding(get: { apagando?.id == g.id }, set: { if !$0 { apagando = nil } }),
                                       message: "Dá para desfazer logo em seguida.") {
                            planRemoveGoal(g, store: store, nav: nav)
                        }
                }
            }
        }
    }
}

private struct PlanGoalsSummary: View {
    let metas: [Goal]

    var body: some View {
        let guardado = metas.reduce(0) { $0 + $1.guardado }
        let alvo = metas.reduce(0) { $0 + $1.alvo }
        let ratio = alvo > 0 ? Double(guardado) / Double(alvo) : 0
        let batidas = metas.filter { $0.alvo > 0 && $0.guardado >= $0.alvo }.count
        VStack(alignment: .leading, spacing: 10) {
            Text("Você já guardou")
                .font(.app(13, .medium))
                .foregroundStyle(Theme.text2)
            AmountText(cents: guardado, size: 34)
            ProgressBar(value: ratio, color: Theme.green, height: 8)
            HStack {
                Text(String(Int((ratio * 100).rounded())) + "% de " + Fmt.money0(alvo))
                Spacer()
                Text(batidas == 0 ? "\(metas.count) \(metas.count == 1 ? "meta" : "metas")" : "\(batidas) de \(metas.count) batidas")
            }
            .font(.app(12, .medium))
            .foregroundStyle(Theme.text3)
        }
        .padding(18)
        .surface()
    }
}

private struct PlanGoalCard: View {
    let goal: Goal
    let onOpen: () -> Void
    let onDeposit: () -> Void

    var body: some View {
        let batida = goal.progresso >= 1
        let pct = Int((min(1, goal.progresso) * 100).rounded())
        VStack(alignment: .leading, spacing: 14) {
            Button(action: onOpen) {
                HStack(spacing: 16) {
                    ZStack {
                        Ring(value: goal.progresso, color: Theme.green, lineWidth: 8)
                            .frame(width: 64, height: 64)
                        if batida {
                            Image(systemName: "checkmark")
                                .font(.system(size: 20, weight: .bold))
                                .foregroundStyle(Theme.green)
                                .transition(.scale(scale: 0.5).combined(with: .opacity))
                        } else {
                            Text("\(pct)%")
                                .font(.app(15, .bold)).tracking(-0.15)
                                .foregroundStyle(.white)
                                .contentTransition(.numericText(value: Double(pct)))
                        }
                    }
                    .animation(Theme.spring, value: pct)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(goal.nome)
                            .font(.app(17, .semibold)).tracking(-0.17)
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        Text("\(Fmt.money0(goal.guardado)) de \(Fmt.money0(goal.alvo))")
                            .font(.app(14, .medium)).tracking(-0.14)
                            .foregroundStyle(Theme.text2)
                            .contentTransition(.numericText(value: Double(goal.guardado)))
                            .animation(Theme.spring, value: goal.guardado)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Theme.text3)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.pressSoft)

            HStack(spacing: 10) {
                Text(planGoalHint(goal))
                    .font(.app(13, .medium))
                    .foregroundStyle(batida ? Theme.green : Theme.text2)
                    .lineLimit(2)
                Spacer(minLength: 8)
                PlanGlassButton(title: "Guardar", symbol: "plus", action: onDeposit)
                    .accessibilityLabel("Guardar em \(goal.nome)")
            }
        }
        .padding(16)
        .surface()
    }
}

private struct PlanGoalSheet: View {
    @State private var inicial: String?
    private var assinatura: String { "\(nome)|\(alvo)|\(guardado)|\(temPrazo)|\(prazo.timeIntervalSince1970)" }
    @Environment(Store.self) private var store
    @Environment(Nav.self) private var nav
    @Environment(\.dismiss) private var dismiss
    @State private var nome: String
    @State private var alvo: String
    @State private var guardado: String
    @State private var temPrazo: Bool
    @State private var prazo: Date
    private let original: Goal?

    init(goal: Goal?) {
        original = goal
        _nome = State(initialValue: goal?.nome ?? "")
        _alvo = State(initialValue: goal.flatMap { $0.alvo > 0 ? planInput($0.alvo) : nil } ?? "")
        _guardado = State(initialValue: goal.flatMap { $0.guardado > 0 ? planInput($0.guardado) : nil } ?? "")
        let p = goal?.prazo ?? ""
        let tem = planPrazoLabel(p) != nil
        _temPrazo = State(initialValue: tem)
        let padrao = Clock.cal.date(byAdding: .month, value: 6, to: Date()) ?? Date()
        _prazo = State(initialValue: tem ? Clock.parse(String(p.prefix(7)) + "-01") : padrao)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Nome, como Viagem ou Reserva", text: $nome)
                        .planRow()
                    TextField("Quanto quer juntar", text: $alvo)
                        .keyboardType(.decimalPad)
                        .planRow()
                    TextField("Já guardado (opcional)", text: $guardado)
                        .keyboardType(.decimalPad)
                        .planRow()
                } header: {
                    Text("Meta")
                }
                Section {
                    Toggle("Tem prazo", isOn: $temPrazo.animation(Theme.snappy))
                        .planRow()
                        .sensoryFeedback(.selection, trigger: temPrazo)
                    if temPrazo {
                        DatePicker("Até", selection: $prazo, displayedComponents: .date)
                            .tint(Theme.green)
                            .environment(\.locale, Locale(identifier: "pt_BR"))
                            .planRow()
                            .sensoryFeedback(.selection, trigger: prazo)
                    }
                } footer: {
                    Text(hint)
                }
            }
            .planSheetForm()
            .navigationTitle(original == nil ? "Nova meta" : "Editar meta")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                PlanSheetToolbar(canSave: valido, onClose: { dismiss() }, onSave: { save() },
                                 delete: original == nil ? nil : PlanDelete(menuTitle: "Apagar meta", question: "Apagar esta meta?",
                                                                            message: "Dá para desfazer logo em seguida.",
                                                                            action: { delete() }))
            }
        }
        .presentationDetents([.medium, .tall])
        .presentationDragIndicator(.visible)
        // com algo digitado, um toque fora não descarta: fecha só pelo X ou pelo ✓
        .interactiveDismissDisabled(inicial != nil && assinatura != inicial)
        .onAppear { if inicial == nil { inicial = assinatura } }
    }

    private var prazoString: String { temPrazo ? String(Clock.ymd(prazo).prefix(7)) : "" }

    private var valido: Bool { !planTrim(nome).isEmpty && (Fmt.parse(alvo) ?? 0) > 0 }

    private var hint: String {
        let a = Fmt.parse(alvo) ?? 0
        let g = Fmt.parse(guardado) ?? 0
        guard a > 0 else { return "Defina quanto quer juntar." }
        if g >= a { return "Essa meta já está batida." }
        let draft = Goal.new(nome: nome, alvo: a, guardado: g, prazo: prazoString)
        if let pm = planPorMes(draft), let label = planPrazoLabel(prazoString) {
            return "Guardando \(Fmt.money0(pm)) por mês você chega lá até \(label)."
        }
        return "Faltam \(Fmt.money0(a - g))."
    }

    private func save() {
        guard valido else { return }
        let n = planTrim(nome)
        let a = Fmt.parse(alvo) ?? 0
        let g = Fmt.parse(guardado) ?? 0
        var lista = store.config.metas
        if let o = original, let i = lista.firstIndex(where: { $0.id == o.id }) {
            lista[i].nome = n
            lista[i].alvo = a
            lista[i].guardado = g
            lista[i].prazo = prazoString
        } else {
            lista.append(Goal.new(nome: n, alvo: a, guardado: g, prazo: prazoString))
        }
        store.editConfig(["metas"]) { $0.setMetas(lista) }
        planHaptic()
        nav.show(original == nil ? "Meta criada" : "Meta salva", symbol: "flag.checkered")
        dismiss()
    }

    private func delete() {
        guard let o = original else { return }
        planRemoveGoal(o, store: store, nav: nav)
        dismiss()
    }
}

private struct PlanDepositSheet: View {
    @State private var inicial: String?
    private var assinatura: String { salvo == nil ? valor : "" }
    @Environment(Store.self) private var store
    @Environment(Nav.self) private var nav
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var valor = ""
    @State private var retirar = false
    /// valor que o anel mostra depois de salvar (anima até lá antes de fechar)
    @State private var salvo: Int?
    @State private var sucesso = 0
    private let goal: Goal

    init(goal: Goal) {
        self.goal = goal
    }

    var body: some View {
        // o anel mostra o que já está guardado e anda até o novo valor ao salvar
        let mostrado = salvo ?? atual.guardado
        let prog = atual.alvo > 0 ? Double(mostrado) / Double(atual.alvo) : 0
        let pct = Int((min(1, prog) * 100).rounded())
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 16) {
                        ZStack {
                            Ring(value: prog, color: Theme.green, lineWidth: 7)
                                .frame(width: 54, height: 54)
                            Text("\(pct)%")
                                .font(.app(13, .bold))
                                .contentTransition(.numericText(value: Double(pct)))
                        }
                        VStack(alignment: .leading, spacing: 3) {
                            Text(atual.nome).font(.app(17, .semibold)).tracking(-0.17)
                            Text("\(Fmt.money0(mostrado)) de \(Fmt.money0(atual.alvo))")
                                .font(.app(14)).tracking(-0.14)
                                .foregroundStyle(Theme.text2)
                                .contentTransition(.numericText(value: Double(mostrado)))
                        }
                    }
                    .padding(.vertical, 4)
                    .animation(Theme.spring, value: mostrado)
                    .planRow()
                }
                Section {
                    Picker("Ação", selection: $retirar) {
                        Text("Guardar").tag(false)
                        Text("Retirar").tag(true)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                }
                Section {
                    TextField("R$ 0,00", text: $valor)
                        .keyboardType(.decimalPad)
                        .font(.app(28, .bold)).tracking(-0.56)
                        .planRow()
                } header: {
                    Text(retirar ? "Quanto vai retirar" : "Quanto vai guardar")
                } footer: {
                    Text(rodape)
                }
            }
            .planSheetForm()
            .navigationTitle(retirar ? "Retirar da meta" : "Guardar dinheiro")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                PlanSheetToolbar(canSave: (Fmt.parse(valor) ?? 0) > 0 && salvo == nil, onClose: { dismiss() }, onSave: { save() })
            }
            .sensoryFeedback(.selection, trigger: retirar)
        }
        .presentationDetents([.medium, .tall])
        .presentationDragIndicator(.visible)
        // com algo digitado, um toque fora não descarta: fecha só pelo X ou pelo ✓
        .interactiveDismissDisabled(inicial != nil && assinatura != inicial)
        .onAppear { if inicial == nil { inicial = assinatura } }
        .sensoryFeedback(.success, trigger: sucesso)
    }

    /// A meta como está agora (pode ter mudado em outro aparelho)
    private var atual: Goal {
        store.config.metas.first(where: { $0.id == goal.id }) ?? goal
    }

    /// Quanto vai ficar guardado com o valor digitado
    private var previa: Int {
        let v = Fmt.parse(valor) ?? 0
        guard v > 0 else { return atual.guardado }
        return retirar ? max(0, atual.guardado - v) : atual.guardado + v
    }

    private var rodape: String {
        let v = Fmt.parse(valor) ?? 0
        guard v > 0 else { return "O valor entra só na meta. Se quiser, lance também no extrato." }
        return "Vai ficar com \(Fmt.money(previa)) guardados."
    }

    private func save() {
        guard salvo == nil, let v = Fmt.parse(valor), v > 0 else { return }
        var lista = store.config.metas
        guard let i = lista.firstIndex(where: { $0.id == goal.id }) else { dismiss(); return }
        let antes = lista[i].guardado
        lista[i].guardado = retirar ? max(0, antes - v) : antes + v
        let novo = lista[i].guardado
        let batida = !retirar && lista[i].alvo > 0 && antes < lista[i].alvo && novo >= lista[i].alvo
        store.editConfig(["metas"]) { $0.setMetas(lista) }
        // o anel anda até o novo valor, o iPhone dá o toque de sucesso e a folha fecha em seguida
        salvo = novo
        if UserDefaults.standard.object(forKey: "pref.haptics") as? Bool ?? true { sucesso += 1 }
        if batida {
            nav.show("Meta batida! Parabéns", symbol: "trophy.fill")
        } else {
            nav.show(retirar ? "Retirado de \(goal.nome)" : "Guardado em \(goal.nome)", symbol: "checkmark.circle.fill")
        }
        let fechar = dismiss
        let espera: UInt64 = reduceMotion ? 150_000_000 : 520_000_000
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: espera)
            fechar()
        }
    }
}
