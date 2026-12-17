import SwiftUI
import UIKit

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
    @State private var confirmDiscard = false
    @State private var tick = 0
    /// Já resolvido por um botão (salvar, descartar, apagar, duplicar): o fechar não salva de novo
    @State private var finished = false
    /// Altura da folha: abre na metade; depois de subir, puxar para baixo fecha direto (sem parar no meio)
    @State private var detent: PresentationDetent = .medium
    @State private var expanded = false
    @FocusState private var focus: EdtField?

    init(entry: Entry) {
        original = entry
        _draft = State(initialValue: entry)
        _amountText = State(initialValue: EntryDetailView.inputString(entry.v))
    }

    static func inputString(_ c: Int) -> String {
        String(format: "%d,%02d", c / 100, c % 100)
    }

    /// Só o que a pessoa realmente mudou (não depende de chaves vazias no registro)
    private var dirty: Bool {
        draft.kind != original.kind || draft.v != original.v || draft.desc != original.desc ||
        draft.cat != original.cat || draft.d != original.d || draft.met != original.met ||
        draft.paid != original.paid || draft.area != original.area || draft.obs != original.obs
    }

    private var detents: Set<PresentationDetent> {
        expanded ? [.tall] : [.medium, .tall]
    }

    private var amountColor: Color { draft.kind == .in ? Theme.inSoft : Theme.outSoft }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    header
                    // segmentado de vidro: vermelho suave na saída, verde suave na entrada
                    KindSwitch(kind: $draft.kind)
                    mainFields
                    extraFields
                    actions
                }
                .padding(.horizontal, Theme.pad)
                .padding(.top, 2)
                .padding(.bottom, 32)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("Lançamento")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { close() } label: { Image(systemName: "xmark") }
                        .accessibilityLabel("Fechar")
                        .confirmDialog("Descartar alterações?", isPresented: $confirmDiscard,
                                       message: "O que você mudou neste lançamento não será salvo.",
                                       confirmTitle: "Descartar", symbol: "xmark", action: { discard() })
                }
                ToolbarItem(placement: .topBarTrailing) {
                    // menu nativo de vidro: duplicar e apagar (a confirmação nasce dele)
                    Menu {
                        Button { duplicate() } label: { Label("Duplicar para hoje", systemImage: "plus.square.on.square") }
                        Button(role: .destructive) { confirmDelete = true } label: { Label("Apagar", systemImage: "trash") }
                    } label: {
                        Image(systemName: "ellipsis")
                    }
                    .accessibilityLabel("Mais opções")
                    .confirmDialog("Apagar este lançamento?", isPresented: $confirmDelete,
                                   message: "Dá para desfazer logo em seguida.",
                                   confirmTitle: "Apagar", action: { deleteEntry() })
                }
                ToolbarSpacer(.fixed, placement: .topBarTrailing)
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
            .onChange(of: draft.kind) { _, novo in
                // voltar ao tipo original devolve a categoria original (trocar e destrocar não muda nada)
                if novo == original.kind {
                    draft.cat = original.cat
                    return
                }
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
            .sensoryFeedback(.selection, trigger: draft.kind)
            .sensoryFeedback(.selection, trigger: draft.area)
            .sensoryFeedback(.impact(weight: .light), trigger: tick)
        }
        // folha nativa de vidro: abre na metade e sobe para a tela toda. Depois de subir,
        // a meia altura sai da lista: puxar pela barrinha fecha de uma vez, sem parar no meio.
        .presentationDetents(detents, selection: $detent)
        .presentationBackgroundInteraction(.disabled)
        .presentationDragIndicator(.visible)
        .onChange(of: detent) { _, d in
            if d == .tall && !expanded { expanded = true }
        }
        // fechar puxando para baixo guarda o que mudou (como no Notas), com "Desfazer" no aviso
        .onDisappear { commitOnClose() }
    }

    // MARK: cabeçalho

    /// O essencial cabe na folha em meia altura: ícone, valor, categoria, data e situação
    private var header: some View {
        VStack(spacing: 10) {
            SheetIcon(symbol: Cats.style(draft.cat).symbol, size: 58)
                .animation(Theme.bouncy, value: draft.cat)
            amountView
                .frame(height: 52)
            HStack(spacing: 6) {
                Text(draft.cat)
                    .foregroundStyle(Color.white.opacity(0.85))
                    .contentTransition(.interpolate)
                Text("·")
                Text(Fmt.day(draft.d))
                if !draft.paid {
                    Text("·")
                    Text(draft.kind == .in ? "A receber" : "A pagar").foregroundStyle(Theme.yellow)
                }
            }
            .font(.app(14, .medium)).tracking(-0.14)
            .foregroundStyle(Theme.text2)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .animation(Theme.snappy, value: draft.paid)
            .animation(Theme.snappy, value: draft.cat)
        }
    }

    @ViewBuilder
    private var amountView: some View {
        if editingAmount {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("R$")
                    .font(.app(20, .semibold)).tracking(-0.4)
                    .foregroundStyle(Theme.text2)
                TextField("0,00", text: $amountText)
                    .keyboardType(.decimalPad)
                    .font(.app(44, .bold)).tracking(-0.88)
                    .foregroundStyle(amountColor)
                    .animation(Theme.snappy, value: draft.kind)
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
                AmountText(cents: draft.v, size: 44, color: amountColor)
                    .animation(Theme.snappy, value: draft.kind)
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
        SheetGroup {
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
                        SheetIcon(symbol: Cats.style(draft.cat).symbol, size: 26)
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
                        if !draft.met.isEmpty { metIcon(draft.met) }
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
            SheetGroup {
                EdtRow(symbol: "person.crop.circle", title: "Conta") {
                    Picker("Conta", selection: $draft.area) {
                        Text("Pessoal").tag("pessoal")
                        Text("Trabalho").tag("foto")
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 180)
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
                    .font(.app(13, .semibold))
                    .foregroundStyle(Theme.text2)
                    .padding(.horizontal, 6)
                TextField("Anote algo sobre esse lançamento", text: $draft.obs, axis: .vertical)
                    .lineLimit(1...5)
                    .foregroundStyle(.white)
                    .focused($focus, equals: .obs)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 16)
                    .sheetSurface()
            }
        }
    }

    // MARK: ações

    private var actions: some View {
        VStack(spacing: 12) {
            if !original.ts.isEmpty, let d = Clock.date(original.ts) {
                Text("Lançado em \(d.formatted(.dateTime.day().month(.wide).year().hour().minute().locale(Locale(identifier: "pt_BR"))))")
                    .font(.app(12))
                    .foregroundStyle(Theme.text3)
                    .padding(.top, 4)
            }
        }
    }

    /// Ícone da forma de pagamento em vidro (cartão de crédito leva a cor do cartão)
    private func metIcon(_ m: String) -> some View {
        let card = store.config.cartoes.first { $0.nome == m }
        return SheetIcon(symbol: card != nil ? "creditcard" : Methods.symbol(m), size: 26,
                         tint: card.map { Color(hex: $0.cor) } ?? .white)
    }

    private func save() {
        if let c = Fmt.parse(amountText), c > 0, editingAmount { draft.v = c }
        guard draft.v > 0 else { return }
        focus = nil
        finished = true
        if dirty { commit() }
        dismiss()
    }

    /// X: sem mudanças fecha direto; com mudanças pergunta antes de descartar
    private func close() {
        focus = nil
        if dirty {
            confirmDiscard = true
        } else {
            finished = true
            dismiss()
        }
    }

    private func discard() {
        finished = true
        dismiss()
    }

    /// Folha fechada puxando para baixo (nenhum botão resolveu): guarda o que mudou
    private func commitOnClose() {
        guard !finished else { return }
        finished = true
        if let c = Fmt.parse(amountText), c > 0, editingAmount { draft.v = c }
        guard dirty, draft.v > 0, store.find(original.id) != nil else { return }
        commit()
    }

    /// Aplica a edição e mostra o aviso com "Desfazer" (volta ao que era antes)
    private func commit() {
        var e = draft
        if e.desc.trimmingCharacters(in: .whitespaces).isEmpty { e.desc = e.cat }
        store.applyEdit(original: original, edited: e)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        let antes = original
        let depois = e
        nav.show("Lançamento atualizado", symbol: "checkmark.circle.fill", action: {
            store.applyEdit(original: depois, edited: antes)
        })
    }

    private func duplicate() {
        let c = Entry.new(kind: draft.kind, v: draft.v, desc: draft.desc.isEmpty ? draft.cat : draft.desc, cat: draft.cat, met: draft.met,
                          paid: true, d: Clock.today(), area: draft.area, obs: draft.obs, cartao: draft.cartaoId)
        store.add(c)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        finished = true
        dismiss()
        nav.show("Duplicado para hoje", symbol: "plus.square.on.square.fill", action: {
            store.remove(c)
        })
    }

    private func deleteEntry() {
        let atual = store.find(original.id) ?? original
        store.delete(atual)
        tick += 1
        finished = true
        dismiss()
        nav.show("Lançamento apagado", symbol: "trash.fill", tint: Theme.red, action: {
            store.restore(atual)
        })
    }
}

/// Saída / Entrada em vidro líquido: a pílula selecionada desliza com mola e leva a cor
/// (vermelho suave na saída, verde suave na entrada); os textos ficam brancos nos dois.
private struct KindSwitch: View {
    @Binding var kind: Kind
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        // o vidro fica embaixo; os textos vêm por cima (sempre brancos e legíveis)
        GlassEffectContainer(spacing: 8) {
            // um só destaque de vidro que desliza (vermelho na saída, verde na entrada)
            Capsule()
                .fill(Color.clear)
                .glass(Capsule(), tint: (kind == .out ? Theme.outSoft : Theme.inSoft).opacity(0.55))
                .frame(width: 116, height: 36)
                .offset(x: kind == .out ? 0 : 116)
                .frame(maxWidth: .infinity, alignment: .leading)
                .allowsHitTesting(false)
        }
        .overlay {
            HStack(spacing: 0) {
                option(.out, "Saída", Theme.outSoft)
                option(.in, "Entrada", Theme.inSoft)
            }
        }
        .padding(4)
        .background(
            Capsule().fill(Color.white.opacity(0.07))
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.08), lineWidth: 0.6))
        )
        .frame(width: 240)
    }

    private func option(_ k: Kind, _ title: String, _ color: Color) -> some View {
        let on = kind == k
        return Button {
            guard kind != k else { return }
            withAnimation(reduceMotion ? .easeInOut(duration: 0.2) : Theme.spring) { kind = k }
        } label: {
            Text(title)
                .font(.app(15, .semibold)).tracking(-0.15)
                .foregroundStyle(Color.white.opacity(on ? 1 : 0.7))
                .lineLimit(1)
                .frame(maxWidth: .infinity)
                .frame(height: 36)
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(on ? .isSelected : [])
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
                .font(.app(16, .medium)).tracking(-0.16)
                .foregroundStyle(.white)
                .lineLimit(1)
                .layoutPriority(1)
            Spacer(minLength: 10)
            trailing
                .font(.app(16)).tracking(-0.16)
        }
        .frame(minHeight: 52)
        .contentShape(Rectangle())
    }
}

/// Grupo de linhas dentro da folha de vidro: branco translúcido (o vidro aparece por trás)
private struct SheetGroup<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View {
        VStack(spacing: 0) { content }
            .padding(.horizontal, 16)
            .sheetSurface()
    }
}

/// Ícone redondo translúcido para folhas de vidro (sem o círculo cinza opaco)
private struct SheetIcon: View {
    let symbol: String
    var size: CGFloat = 40
    var tint: Color = .white
    var body: some View {
        Circle()
            .fill(Color.white.opacity(0.1))
            .overlay(Circle().strokeBorder(Color.white.opacity(0.1), lineWidth: 0.6))
            .overlay(
                Image(systemName: Cats.outline(symbol))
                    .font(.system(size: size * 0.42, weight: .medium))
                    .foregroundStyle(tint.opacity(0.92))
                    .contentTransition(.symbolEffect(.replace))
            )
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}
