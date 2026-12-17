import SwiftUI

/// "Mais detalhes" do lançamento: leitura e ação rápidas.
/// Quando · forma de pagamento · parcelas (crédito) · status · repetir · área · observação.
struct DetailsSheet: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Bindable var draft: LaunchDraft

    @State private var showCalendar = false
    @State private var cancelado = false
    /// Como estava ao abrir: o X desfaz o que mudou aqui; o ✓ (ou arrastar para baixo) mantém
    @State private var snapshot: DetailsSnapshot
    @FocusState private var obsFocused: Bool

    init(draft: LaunchDraft) {
        self.draft = draft
        _snapshot = State(initialValue: DetailsSnapshot(draft))
    }

    private var isCredit: Bool {
        draft.met == "Crédito" || draft.met == "Credit" || store.config.cartoes.contains { $0.nome == draft.met }
    }

    private var showParcelas: Bool { isCredit && draft.kind == .out }

    private var motion: Animation { reduceMotion ? .easeInOut(duration: 0.2) : Theme.spring }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    section("Quando") { whenBlock }
                    section(draft.kind == .in ? "Recebido por" : "Forma de pagamento") { methodGrid }
                    if showParcelas {
                        section("Parcelas") { parcelasRow }
                            .transition(.opacity.combined(with: .scale(scale: 0.97, anchor: .top)))
                    }
                    section("Status") { statusBlock }
                    repeatBlock
                    section("Esse lançamento é") {
                        DetailsSegmented(options: [("pessoal", "Pessoal"), ("foto", "Trabalho")], selection: $draft.area)
                    }
                    section("Observação") { obsField }
                }
                .padding(.horizontal, Theme.pad)
                .padding(.top, 6)
                .padding(.bottom, 34)
                .animation(motion, value: showParcelas)
                .animation(motion, value: showCalendar)
                .animation(motion, value: draft.repetir)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("Mais detalhes")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { cancel() } label: {
                        Image(systemName: "xmark")
                    }
                    .accessibilityLabel("Cancelar")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { dismiss() } label: {
                        Image(systemName: "checkmark")
                    }
                    .buttonStyle(.glassProminent)
                    .tint(Theme.green)
                    .accessibilityLabel("Pronto")
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("OK") { obsFocused = false }
                        .fontWeight(.semibold)
                }
            }
        }
        // folha nativa de vidro: abre na metade e sobe para a tela toda
        .presentationDetents([.medium, .tall])
        .presentationDragIndicator(.visible)
        .onChange(of: draft.met) { _, _ in
            if !isCredit { draft.parcelas = 1 }
        }
        .sensoryFeedback(.selection, trigger: draft.met)
        .sensoryFeedback(.selection, trigger: draft.parcelas)
        .sensoryFeedback(.selection, trigger: draft.d)
        .sensoryFeedback(.selection, trigger: draft.repetir)
        // desfaz só depois que a folha saiu: sem rajada de vibrações nem campos pulando na saída
        .onDisappear { if cancelado { snapshot.restore(into: draft) } }
    }

    private func cancel() {
        obsFocused = false
        cancelado = true
        dismiss()
    }

    // MARK: seção

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.app(13, .semibold))
                .foregroundStyle(Theme.text2)
                .padding(.leading, 6)
                .accessibilityAddTraits(.isHeader)
            content()
        }
    }

    // MARK: quando

    private var ontem: String {
        Clock.ymd(Clock.cal.date(byAdding: .day, value: -1, to: Date()) ?? Date())
    }

    private var isToday: Bool { draft.d == Clock.today() }
    private var isYesterday: Bool { draft.d == ontem }
    private var isOther: Bool { !isToday && !isYesterday }

    private var dateBinding: Binding<Date> {
        Binding(
            get: { Clock.parse(draft.d) },
            set: { novo in
                draft.d = Clock.ymd(novo)
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(260))
                    withAnimation(motion) { showCalendar = false }
                }
            }
        )
    }

    private var whenBlock: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                DetailsPill(text: "Hoje", on: isToday && !showCalendar) {
                    withAnimation(motion) {
                        draft.d = Clock.today()
                        showCalendar = false
                    }
                }
                DetailsPill(text: "Ontem", on: isYesterday && !showCalendar) {
                    withAnimation(motion) {
                        draft.d = ontem
                        showCalendar = false
                    }
                }
                DetailsPill(text: isOther ? Fmt.dayShort(draft.d) : "Outra data",
                            symbol: "calendar",
                            on: isOther || showCalendar) {
                    withAnimation(motion) { showCalendar.toggle() }
                }
                .accessibilityHint("Abre o calendário")
            }
            if showCalendar {
                DatePicker("Data", selection: dateBinding, displayedComponents: .date)
                    .datePickerStyle(.graphical)
                    .labelsHidden()
                    .tint(Theme.green)
                    .environment(\.locale, Locale(identifier: "pt_BR"))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .sheetSurface()
                    .transition(.opacity.combined(with: .scale(scale: 0.94, anchor: .top)))
            }
        }
    }

    // MARK: forma de pagamento

    private var methodGrid: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
            ForEach(store.config.metodos, id: \.self) { m in
                let card = store.config.cartoes.first { $0.nome == m }
                DetailsPill(text: m,
                            symbol: card != nil ? "creditcard" : Methods.symbol(m),
                            symbolTint: card.map { Color(hex: $0.cor) },
                            on: draft.met == m,
                            compact: true) {
                    withAnimation(Theme.snappy) { draft.met = m }
                }
            }
        }
    }

    // MARK: parcelas

    private var parcelasText: String {
        let n = draft.parcelas
        if n <= 1 { return "À vista" }
        if draft.cents <= 0 { return "\(n)x" }
        return "\(n)x de \(Fmt.money(draft.cents / n))"
    }

    private var parcelasRow: some View {
        HStack(spacing: 10) {
            Text(parcelasText)
                .font(.app(16, .semibold)).tracking(-0.16)
                .foregroundStyle(.white)
                .monospacedDigit()
                .contentTransition(.numericText(value: Double(draft.parcelas)))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.leading, 18)
            Spacer(minLength: 6)
            DetailsStepButton(symbol: "minus", label: "Menos parcelas", enabled: draft.parcelas > 1) {
                withAnimation(Theme.snappy) { draft.parcelas = max(1, draft.parcelas - 1) }
            }
            DetailsStepButton(symbol: "plus", label: "Mais parcelas", enabled: draft.parcelas < 24) {
                withAnimation(Theme.snappy) { draft.parcelas = min(24, draft.parcelas + 1) }
            }
            .padding(.trailing, 7)
        }
        .frame(height: 54)
        .sheetPill()
        .accessibilityElement(children: .contain)
    }

    // MARK: status

    private var statusBlock: some View {
        VStack(alignment: .leading, spacing: 8) {
            DetailsSegmented(options: statusOptions, selection: $draft.paid)
            HStack(spacing: 6) {
                if !draft.paid {
                    Circle().fill(Theme.yellow).frame(width: 6, height: 6)
                        .transition(.scale.combined(with: .opacity))
                }
                Text(statusHint)
                    .font(.app(13))
                    .foregroundStyle(Theme.text3)
                    .contentTransition(.interpolate)
            }
            .padding(.leading, 6)
            .animation(Theme.snappy, value: draft.paid)
        }
    }

    private var statusOptions: [(Bool, String)] {
        draft.kind == .in ? [(true, "Recebido"), (false, "A receber")] : [(true, "Pago"), (false, "Pendente")]
    }

    private var statusHint: String {
        if draft.paid { return draft.kind == .in ? "Já entrou no saldo" : "Já sai do saldo agora" }
        return draft.kind == .in ? "Fica em “A receber” até você marcar" : "Fica em “A pagar” até você marcar"
    }

    // MARK: repetir

    private var repeatBlock: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle(isOn: $draft.repetir) {
                HStack(spacing: 10) {
                    Image(systemName: "repeat")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(draft.repetir ? .white : Theme.text2)
                        .frame(width: 22)
                    Text("Repetir todo mês")
                        .font(.app(16, .medium)).tracking(-0.16)
                        .foregroundStyle(.white)
                }
            }
            .tint(Theme.green)
            .padding(.leading, 16)
            .padding(.trailing, 14)
            .frame(height: 54)
            .sheetPill()
            if draft.repetir {
                Text("Vira conta fixa a partir do mês que vem")
                    .font(.app(13))
                    .foregroundStyle(Theme.text3)
                    .padding(.leading, 6)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
    }

    // MARK: observação

    private var obsField: some View {
        TextField("", text: $draft.obs, prompt: Text("Algum detalhe para lembrar depois").foregroundStyle(Theme.text3), axis: .vertical)
            .focused($obsFocused)
            .lineLimit(1...4)
            .font(.app(16)).tracking(-0.16)
            .foregroundStyle(.white)
            .padding(.horizontal, 18)
            .padding(.vertical, 15)
            .background(
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .fill(Color.white.opacity(obsFocused ? 0.11 : 0.07))
                    .overlay(
                        RoundedRectangle(cornerRadius: 26, style: .continuous)
                            .strokeBorder(Color.white.opacity(obsFocused ? 0.18 : 0.07), lineWidth: 0.6)
                    )
            )
            .animation(Theme.snappy, value: obsFocused)
    }
}

// MARK: - Peças

/// Pílula de escolha: neutra; selecionada fica branca com texto preto e ícone preenchido
private struct DetailsPill: View {
    let text: String
    var symbol: String? = nil
    var symbolTint: Color? = nil
    let on: Bool
    var compact = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: compact ? 6 : 7) {
                if let symbol {
                    Image(systemName: Cats.outline(symbol))
                        .symbolVariant(on ? .fill : .none)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(on ? Color.black : (symbolTint ?? Theme.text2))
                        .contentTransition(.symbolEffect(.replace))
                }
                Text(text)
                    .font(.app(14, .semibold)).tracking(-0.14)
                    .foregroundStyle(on ? Color.black : .white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
                    .contentTransition(.interpolate)
            }
            .padding(.horizontal, compact ? 8 : 12)
            .frame(maxWidth: .infinity)
            .frame(height: compact ? 44 : 42)
            .background(
                Capsule()
                    .fill(Color.white.opacity(on ? 1 : 0.08))
                    .overlay(Capsule().strokeBorder(Color.white.opacity(on ? 0 : 0.07), lineWidth: 0.6))
            )
            .contentShape(Capsule())
        }
        .buttonStyle(.press)
        .animation(Theme.snappy, value: on)
        .accessibilityLabel(text)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// Botão redondo de − / + das parcelas
private struct DetailsStepButton: View {
    let symbol: String
    let label: String
    let enabled: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(enabled ? .white : Theme.text3)
                .frame(width: 40, height: 40)
                .background(Circle().fill(Color.white.opacity(enabled ? 0.12 : 0.06)))
                .contentShape(Circle())
        }
        .buttonStyle(.press)
        .disabled(!enabled)
        .accessibilityLabel(label)
    }
}

/// Segmentado para dentro da folha de vidro: trilho translúcido, opção escolhida em pílula branca deslizando
private struct DetailsSegmented<T: Hashable>: View {
    let options: [(T, String)]
    @Binding var selection: T
    @Namespace private var ns

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options.indices, id: \.self) { i in
                let value = options[i].0
                let label = options[i].1
                let on = value == selection
                Button {
                    withAnimation(Theme.snappy) { selection = value }
                } label: {
                    Text(label)
                        .font(.app(14, .semibold)).tracking(-0.14)
                        .foregroundStyle(on ? Color.black : Theme.text2)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .padding(.horizontal, 10)
                        .frame(maxWidth: .infinity)
                        .frame(height: 36)
                        .background {
                            if on { Capsule().fill(Color.white).matchedGeometryEffect(id: "seg", in: ns) }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(label)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(4)
        .sheetPill()
        .sensoryFeedback(.selection, trigger: selection)
    }
}

/// Valores da folha ao abrir (para o X desfazer)
@MainActor
private struct DetailsSnapshot {
    let d: String
    let met: String
    let parcelas: Int
    let paid: Bool
    let repetir: Bool
    let area: String
    let obs: String

    init(_ x: LaunchDraft) {
        d = x.d
        met = x.met
        parcelas = x.parcelas
        paid = x.paid
        repetir = x.repetir
        area = x.area
        obs = x.obs
    }

    func restore(into x: LaunchDraft) {
        x.d = d
        x.met = met
        x.parcelas = parcelas
        x.paid = paid
        x.repetir = repetir
        x.area = area
        x.obs = obs
    }
}
