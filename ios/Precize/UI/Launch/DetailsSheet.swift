import SwiftUI

/// "Mais detalhes" do lançamento: data, forma de pagamento, parcelas, pago, repetir, observação e área
struct DetailsSheet: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Bindable var draft: LaunchDraft

    init(draft: LaunchDraft) {
        self.draft = draft
    }

    private var isCredit: Bool {
        draft.met == "Crédito" || draft.met == "Credit" || store.config.cartoes.contains { $0.nome == draft.met }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    dateSection
                    methodSection
                    if isCredit && draft.kind == .out {
                        parcelasSection
                            .transition(.opacity.combined(with: .move(edge: .top)))
                    }
                    togglesSection
                    obsSection
                    areaSection
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 30)
                .animation(Theme.spring, value: isCredit)
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("Mais detalhes")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button { dismiss() } label: {
                        Image(systemName: "checkmark")
                    }
                    .accessibilityLabel("Pronto")
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .onChange(of: draft.met) { _, _ in
            if !isCredit { draft.parcelas = 1 }
        }
        .sensoryFeedback(.selection, trigger: draft.met)
        .sensoryFeedback(.selection, trigger: draft.parcelas)
    }

    // MARK: data

    private var dateBinding: Binding<Date> {
        Binding(get: { Clock.parse(draft.d) }, set: { draft.d = Clock.ymd($0) })
    }

    private var ontem: String {
        Clock.ymd(Clock.cal.date(byAdding: .day, value: -1, to: Date()) ?? Date())
    }

    private var dateSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            DetailsTitle(text: "Data")
            HStack(spacing: 8) {
                Chip(text: "Hoje", selected: draft.d == Clock.today()) { draft.d = Clock.today() }
                Chip(text: "Ontem", selected: draft.d == ontem) { draft.d = ontem }
                Spacer(minLength: 4)
                DatePicker("Data", selection: dateBinding, displayedComponents: .date)
                    .labelsHidden()
                    .datePickerStyle(.compact)
                    .tint(Theme.green)
                    .environment(\.locale, Locale(identifier: "pt_BR"))
            }
        }
    }

    // MARK: pagamento

    private var methodSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            DetailsTitle(text: draft.kind == .in ? "Recebido por" : "Forma de pagamento")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(store.config.metodos, id: \.self) { m in
                        Button {
                            withAnimation(Theme.snappy) { draft.met = m }
                        } label: {
                            DetailsMethodChip(met: m, cards: store.config.cartoes, on: draft.met == m)
                        }
                        .buttonStyle(.press)
                    }
                }
                .padding(.vertical, 2)
            }
            .scrollClipDisabled()
        }
    }

    // MARK: parcelas

    private var parcelasSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            DetailsTitle(text: "Parcelas")
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(draft.parcelas <= 1 ? "À vista" : "\(draft.parcelas)x")
                        .font(.mont(17, .semibold)).tracking(-0.34)
                        .foregroundStyle(.white)
                        .contentTransition(.numericText())
                    if draft.parcelas > 1 && draft.cents > 0 {
                        Text("de \(Fmt.money(draft.cents / draft.parcelas)) por mês")
                            .font(.mont(13)).tracking(-0.26)
                            .foregroundStyle(Theme.text2)
                            .contentTransition(.numericText())
                    }
                }
                Spacer()
                Stepper("Parcelas", value: $draft.parcelas, in: 1...24)
                    .labelsHidden()
            }
            .padding(.horizontal, 16)
            .frame(height: 64)
            .surface(18, fill: Theme.s2)
        }
    }

    // MARK: pago e repetir

    private var togglesSection: some View {
        VStack(spacing: 0) {
            Toggle(isOn: $draft.paid) {
                DetailsToggleLabel(symbol: "checkmark.circle.fill", color: Theme.green,
                                   title: draft.kind == .in ? "Já recebi" : "Já foi pago",
                                   subtitle: draft.paid ? "Conta no saldo agora" : "Fica como pendente")
            }
            .tint(Theme.green)
            .padding(.vertical, 10)
            Divider2(inset: 46)
            Toggle(isOn: $draft.repetir) {
                DetailsToggleLabel(symbol: "repeat", color: Theme.blue,
                                   title: "Repetir todo mês",
                                   subtitle: "Vira conta fixa a partir do mês que vem")
            }
            .tint(Theme.green)
            .padding(.vertical, 10)
        }
        .padding(.horizontal, 16)
        .surface(18, fill: Theme.s2)
    }

    // MARK: observação

    private var obsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            DetailsTitle(text: "Observação")
            TextField("", text: $draft.obs, prompt: Text("Algum detalhe para lembrar depois").foregroundStyle(Theme.text3), axis: .vertical)
                .lineLimit(1...4)
                .font(.mont(16)).tracking(-0.32)
                .foregroundStyle(.white)
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
                .surface(18, fill: Theme.s2)
        }
    }

    // MARK: área

    private var areaSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            DetailsTitle(text: "Esse lançamento é")
            SegmentedPill(options: [("pessoal", "Pessoal"), ("foto", "Trabalho")], selection: $draft.area)
        }
    }
}

private struct DetailsTitle: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.mont(14, .semibold)).tracking(-0.28)
            .foregroundStyle(Theme.text2)
            .padding(.leading, 4)
    }
}

private struct DetailsMethodChip: View {
    let met: String
    let cards: [Card]
    let on: Bool

    var body: some View {
        HStack(spacing: 8) {
            MetIcon(met: met, cards: cards, size: 24)
            Text(met)
                .font(.mont(14, .semibold)).tracking(-0.28)
                .foregroundStyle(on ? Color.black : .white)
                .lineLimit(1)
        }
        .padding(.leading, 6)
        .padding(.trailing, 14)
        .frame(height: 40)
        .background(Capsule().fill(on ? AnyShapeStyle(Color.white) : AnyShapeStyle(Theme.s2)))
        .overlay(Capsule().strokeBorder(on ? Color.clear : Theme.line, lineWidth: 0.8))
        .contentShape(Capsule())
    }
}

private struct DetailsToggleLabel: View {
    let symbol: String
    let color: Color
    let title: String
    let subtitle: String

    var body: some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(color)
                .overlay(
                    Image(systemName: symbol)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.white)
                )
                .frame(width: 32, height: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.mont(16, .medium)).tracking(-0.32)
                    .foregroundStyle(.white)
                Text(subtitle)
                    .font(.mont(12.5)).tracking(-0.25)
                    .foregroundStyle(Theme.text2)
            }
        }
    }
}
