import SwiftUI

/// Detalhe de um lançamento: ver, editar, duplicar ou apagar
struct EntryDetailView: View {
    @Environment(Store.self) private var store
    @Environment(Nav.self) private var nav
    @Environment(\.dismiss) private var dismiss

    private let original: Entry
    @State private var draft: Entry
    @State private var amountText: String
    @State private var editingAmount = false
    @State private var confirmDelete = false
    @State private var tick = 0
    @FocusState private var focus: EdtField?

    init(entry: Entry) {
        original = entry
        _draft = State(initialValue: entry)
        _amountText = State(initialValue: EntryDetailView.inputString(entry.v))
    }

    static func inputString(_ c: Int) -> String {
        String(format: "%d,%02d", c / 100, c % 100)
    }

    private var dirty: Bool { draft != original }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 22) {
                    header
                    SegmentedPill(options: [(Kind.out, "Saída"), (Kind.in, "Entrada")], selection: $draft.kind)
                        .frame(maxWidth: 260)
                    mainFields
                    extraFields
                    actions
                }
                .padding(.horizontal, Theme.pad)
                .padding(.top, 8)
                .padding(.bottom, 32)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .background(ScreenBackground(glow: draft.kind == .in ? Theme.green : Cats.color(draft.cat)))
            .navigationTitle("Lançamento")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                        .accessibilityLabel("Fechar")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { save() } label: { Image(systemName: "checkmark") }
                        .buttonStyle(.glassProminent)
                        .tint(Theme.green)
                        .disabled(draft.v <= 0)
                        .accessibilityLabel("Salvar")
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("OK") { focus = nil }
                        .fontWeight(.semibold)
                }
            }
            .confirmationDialog("Apagar este lançamento?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Apagar", role: .destructive) { deleteEntry() }
                Button("Cancelar", role: .cancel) {}
            } message: {
                Text("Ele vai para a lixeira e dá para desfazer logo em seguida.")
            }
            .onChange(of: draft.kind) { _, novo in
                let cats = store.config.cats(novo)
                if !cats.contains(draft.cat), let primeira = cats.first {
                    draft.cat = primeira
                }
            }
            .onChange(of: amountText) { _, txt in
                if let c = Fmt.parse(txt), c >= 0 { draft.v = c }
            }
            .onChange(of: focus) { _, f in
                if f != .amount && editingAmount {
                    withAnimation(Theme.snappy) { editingAmount = false }
                    amountText = EntryDetailView.inputString(draft.v)
                }
            }
            .sensoryFeedback(.selection, trigger: draft.cat)
            .sensoryFeedback(.impact(weight: .light), trigger: tick)
        }
        .presentationDetents([.large])
        .interactiveDismissDisabled(dirty)
        .presentationDragIndicator(.visible)
        .interactiveDismissDisabled(dirty)
    }

    // MARK: cabeçalho

    private var header: some View {
        VStack(spacing: 12) {
            CatIcon(cat: draft.cat, size: 66)
                .animation(Theme.bouncy, value: draft.cat)
            amountView
                .frame(height: 56)
            HStack(spacing: 6) {
                Text(Fmt.day(draft.d))
                if !draft.paid {
                    Text("·")
                    Text(draft.kind == .in ? "A receber" : "A pagar").foregroundStyle(Theme.yellow)
                }
            }
            .font(.system(size: 14, weight: .medium))
            .foregroundStyle(Theme.text2)
        }
        .padding(.top, 6)
    }

    @ViewBuilder
    private var amountView: some View {
        if editingAmount {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("R$")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(Theme.text2)
                TextField("0,00", text: $amountText)
                    .keyboardType(.decimalPad)
                    .font(.system(size: 44, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .fixedSize()
                    .focused($focus, equals: .amount)
                    .onAppear { focus = .amount }
            }
            .transition(.opacity.combined(with: .scale(scale: 0.96)))
        } else {
            Button {
                withAnimation(Theme.snappy) { editingAmount = true }
            } label: {
                AmountText(cents: draft.v, size: 44, color: draft.kind == .in ? Theme.green : .white)
            }
            .buttonStyle(.press)
            .accessibilityLabel("Valor \(Fmt.money(draft.v)). Toque para mudar")
            .transition(.opacity.combined(with: .scale(scale: 0.96)))
        }
    }

    // MARK: campos

    private var catOptions: [String] {
        var l = store.config.cats(draft.kind)
        if !draft.cat.isEmpty && !l.contains(draft.cat) { l.insert(draft.cat, at: 0) }
        return l
    }

    private var metOptions: [String] {
        var l = store.config.metodos
        if !draft.met.isEmpty && !l.contains(draft.met) { l.insert(draft.met, at: 0) }
        return l
    }

    private var dateBinding: Binding<Date> {
        Binding(get: { Clock.parse(draft.d) }, set: { draft.d = Clock.ymd($0) })
    }

    private var mainFields: some View {
        RowGroup {
            EdtRow(symbol: "text.alignleft", title: "Descrição") {
                TextField("O que foi?", text: $draft.desc)
                    .multilineTextAlignment(.trailing)
                    .foregroundStyle(.white)
                    .focused($focus, equals: .desc)
                    .submitLabel(.done)
            }
            Divider2(inset: 36)
            Menu {
                ForEach(catOptions, id: \.self) { c in
                    Button { draft.cat = c } label: {
                        Label(c, systemImage: Cats.style(c).symbol)
                    }
                }
            } label: {
                EdtRow(symbol: "square.grid.2x2", title: "Categoria") {
                    HStack(spacing: 8) {
                        CatIcon(cat: draft.cat, size: 26)
                        Text(draft.cat).foregroundStyle(.white).lineLimit(1)
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Theme.text3)
                    }
                }
            }
            Divider2(inset: 36)
            EdtRow(symbol: "calendar", title: "Data") {
                DatePicker("", selection: dateBinding, displayedComponents: .date)
                    .labelsHidden()
                    .datePickerStyle(.compact)
                    .tint(Theme.green)
                    .environment(\.locale, Locale(identifier: "pt_BR"))
            }
            Divider2(inset: 36)
            Menu {
                ForEach(metOptions, id: \.self) { m in
                    Button { draft.met = m } label: {
                        Label(m, systemImage: store.config.cartoes.contains(where: { $0.nome == m }) ? "creditcard.fill" : Methods.symbol(m))
                    }
                }
            } label: {
                EdtRow(symbol: "creditcard", title: "Pagamento") {
                    HStack(spacing: 8) {
                        if !draft.met.isEmpty { MetIcon(met: draft.met, cards: store.config.cartoes, size: 26) }
                        Text(draft.met.isEmpty ? "Escolher" : draft.met)
                            .foregroundStyle(draft.met.isEmpty ? Theme.text2 : .white)
                            .lineLimit(1)
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Theme.text3)
                    }
                }
            }
            Divider2(inset: 36)
            EdtRow(symbol: "checkmark.circle", title: draft.kind == .in ? "Já recebi" : "Já foi pago") {
                Toggle("", isOn: $draft.paid)
                    .labelsHidden()
                    .tint(Theme.green)
            }
        }
    }

    private var extraFields: some View {
        VStack(spacing: 14) {
            RowGroup {
                EdtRow(symbol: "person.crop.circle", title: "Conta") {
                    SegmentedPill(options: [("pessoal", "Pessoal"), ("foto", "Trabalho")], selection: $draft.area, height: 34)
                        .frame(width: 190)
                }
                if let n = draft.parcelaN, let t = draft.parcelaT {
                    Divider2(inset: 36)
                    EdtRow(symbol: "square.stack.3d.up", title: "Parcelado") {
                        Text("Parcela \(n) de \(t)")
                            .foregroundStyle(Theme.text2)
                    }
                }
                if draft.fx != nil {
                    Divider2(inset: 36)
                    EdtRow(symbol: "arrow.triangle.2.circlepath", title: "Conta fixa") {
                        Text("Lançada todo mês")
                            .foregroundStyle(Theme.text2)
                    }
                }
            }
            VStack(alignment: .leading, spacing: 8) {
                Text("Observação")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.text2)
                    .padding(.horizontal, 6)
                TextField("Anote algo sobre esse lançamento", text: $draft.obs, axis: .vertical)
                    .lineLimit(1...5)
                    .foregroundStyle(.white)
                    .focused($focus, equals: .obs)
                    .padding(16)
                    .surface(18)
            }
        }
    }

    // MARK: ações

    private var actions: some View {
        VStack(spacing: 12) {
            if dirty {
                PrimaryButton(title: "Salvar alterações", symbol: "checkmark", enabled: draft.v > 0) { save() }
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
            HStack(spacing: 12) {
                Button { duplicate() } label: {
                    Label("Duplicar", systemImage: "plus.square.on.square")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 50)
                        .tonal(Capsule(), .white, 0.08)
                        .contentShape(Capsule())
                }
                .buttonStyle(.press)

                Button { confirmDelete = true } label: {
                    Label("Apagar", systemImage: "trash")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Theme.red)
                        .frame(maxWidth: .infinity)
                        .frame(height: 50)
                        .tonal(Capsule(), Theme.red, 0.14)
                        .contentShape(Capsule())
                }
                .buttonStyle(.press)
            }
            if !original.ts.isEmpty, let d = Clock.date(original.ts) {
                Text("Lançado em \(d.formatted(.dateTime.day().month(.wide).year().hour().minute().locale(Locale(identifier: "pt_BR"))))")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.text3)
                    .padding(.top, 4)
            }
        }
        .animation(Theme.spring, value: dirty)
    }

    private func save() {
        if let c = Fmt.parse(amountText), c > 0, editingAmount { draft.v = c }
        guard draft.v > 0 else { return }
        focus = nil
        if dirty {
            var e = draft
            if e.desc.trimmingCharacters(in: .whitespaces).isEmpty { e.desc = e.cat }
            store.applyEdit(original: original, edited: e)
            tick += 1
            nav.show("Lançamento atualizado", symbol: "checkmark.circle.fill")
        }
        dismiss()
    }

    private func duplicate() {
        let c = Entry.new(kind: draft.kind, v: draft.v, desc: draft.desc.isEmpty ? draft.cat : draft.desc, cat: draft.cat, met: draft.met,
                          paid: true, d: Clock.today(), area: draft.area, obs: draft.obs, cartao: draft.cartaoId)
        store.add(c)
        tick += 1
        dismiss()
        nav.show("Duplicado para hoje", symbol: "plus.square.on.square.fill", action: {
            store.remove(c)
        })
    }

    private func deleteEntry() {
        let atual = store.find(original.id) ?? original
        store.delete(atual)
        tick += 1
        dismiss()
        nav.show("Lançamento apagado", symbol: "trash.fill", tint: Theme.red, action: {
            store.restore(atual)
        })
    }
}

private enum EdtField: Hashable {
    case amount, desc, obs
}

/// Linha de campo: ícone, título e o controle à direita
private struct EdtRow<Trailing: View>: View {
    let symbol: String
    let title: String
    @ViewBuilder let trailing: Trailing

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Theme.text2)
                .frame(width: 24)
            Text(title)
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(.white)
                .lineLimit(1)
                .layoutPriority(1)
            Spacer(minLength: 10)
            trailing
                .font(.system(size: 16))
        }
        .frame(minHeight: 52)
        .contentShape(Rectangle())
    }
}
