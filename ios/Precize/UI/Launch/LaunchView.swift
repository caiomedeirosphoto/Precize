import SwiftUI
import Observation

// MARK: - Rascunho do lançamento

/// Tudo o que a pessoa está preenchendo na tela Lançar (compartilhado com "Mais detalhes")
@MainActor @Observable
final class LaunchDraft {
    var kind: Kind
    var cents: Int = 0
    var desc: String = ""
    var cat: String? = nil
    var met: String
    var d: String
    var paid: Bool = true
    var parcelas: Int = 1
    var repetir: Bool = false
    var obs: String = ""
    var area: String = "pessoal"

    init(kind: Kind, met: String) {
        self.kind = kind
        self.met = met
        self.d = Clock.today()
    }

    /// Limpa para lançar outro (mantém o tipo e a forma de pagamento)
    func resetForAnother() {
        cents = 0
        desc = ""
        cat = nil
        obs = ""
        parcelas = 1
        repetir = false
        paid = true
        d = Clock.today()
    }
}

/// O que acabou de ser lançado (para mostrar "Registrado" e permitir desfazer)
struct LaunchOutcome: Equatable {
    var entries: [Entry]
    var kind: Kind
    var total: Int
    var desc: String
    var cat: String
    var parcelas: Int
    var fixedId: String?
}

// MARK: - Tela Lançar

struct LaunchView: View {
    @Environment(Store.self) private var store
    @Environment(Nav.self) private var nav
    @Environment(\.dismiss) private var dismiss

    @State private var draft: LaunchDraft
    @State private var showCats = false
    @State private var showDetails = false
    @State private var outcome: LaunchOutcome? = nil
    @State private var shakes: CGFloat = 0
    @State private var errorTick = 0
    /// cada dígito ou troca Saída/Entrada faz o logo dar um pulinho
    @State private var bump = 0
    @State private var didSetup = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// fechando: o logo desce girando antes da tela sair
    @State private var leaving = false
    /// onde o logo está na tela (para ele "voar" até o centro ao lançar)
    @State private var emblemFrame: CGRect = .zero
    @FocusState private var descFocused: Bool

    init(kind: Kind) {
        _draft = State(initialValue: LaunchDraft(kind: kind, met: "Pix"))
    }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                ScreenBackground()
                form(height: geo.size.height)
                    .opacity(outcome == nil ? 1 : 0)
                    .scaleEffect(outcome == nil ? 1 : 0.94)
                    .allowsHitTesting(outcome == nil)
                if let o = outcome {
                    LaunchDone(
                        outcome: o,
                        onAnother: { another() },
                        onUndo: { undoNow(o) },
                        onClose: { finish(o) },
                        heroFrom: emblemFrame
                    )
                    .transition(.opacity)
                }
            }
        }
        .preferredColorScheme(.dark)
        .sheet(isPresented: $showCats) {
            CategoryPicker(kind: draft.kind, selected: draft.cat) { c in
                withAnimation(Theme.snappy) { draft.cat = c }
            }
            .glassSheetContent()
        }
        .sheet(isPresented: $showDetails) {
            DetailsSheet(draft: draft).glassSheetContent()
        }
        .sensoryFeedback(.error, trigger: errorTick)
        .sensoryFeedback(.selection, trigger: draft.cat)
        .onAppear { setup() }
        .onChange(of: draft.kind) { _, novo in
            bump += 1
            if let c = draft.cat, !store.config.cats(novo).contains(c) {
                withAnimation(Theme.snappy) { draft.cat = nil }
            }
        }
    }

    // MARK: layout

    private func form(height h: CGFloat) -> some View {
        let compact = h < 700
        let keyH: CGFloat = compact ? 46 : 54
        let keypadH = keyH * 4 + 24
        let embH: CGFloat = max(56, min(140, h - 440 - keypadH))

        return VStack(spacing: 0) {
            topBar
                .padding(.horizontal, 16)
                .padding(.top, 6)
            if !descFocused {
                emblem(embH)
                    .transition(.opacity.combined(with: .scale(scale: 0.8)))
            }
            kindPill
                .padding(.top, descFocused ? 12 : 0)
            amountBlock
                .padding(.top, 12)
            if !descFocused {
                infoLine
                    .padding(.top, 6)
                    .transition(.opacity)
            }
            descField
                .padding(.top, 14)
            if descFocused {
                suggestionsRow
                    .padding(.top, 10)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
            categoryRow
                .padding(.top, 10)
            Spacer(minLength: 8)
            if !descFocused {
                Keypad(keyHeight: keyH) { key in apply(key) }
                    .padding(.horizontal, 14)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
            cta
                .padding(.top, 10)
                .padding(.horizontal, 20)
                .padding(.bottom, 8)
        }
        .animation(Theme.spring, value: descFocused)
    }

    private var topBar: some View {
        HStack {
            GlassIconButton(symbol: "xmark", label: "Fechar") { close() }
            Spacer()
            GlassIconButton(symbol: "ic-filtro", label: "Mais detalhes") { openDetails() }
        }
    }

    private func emblem(_ size: CGFloat) -> some View {
        ZStack {
            // some enquanto a tela de "registrado" aparece: nada animando escondido (bateria)
            if outcome == nil {
                Particles(count: 24, spread: size * 0.95)
                    .frame(width: size * 2.6, height: size * 1.5)
                    .opacity(leaving ? 0 : 1)
                    .animation(.easeOut(duration: 0.2), value: leaving)
                EmblemView(size: size * 0.82, pulse: bump, leaving: leaving)
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { emblemFrame = $0 }
            }
        }
        .frame(height: size)
        .frame(maxWidth: .infinity)
    }

    private var kindPill: some View {
        SegmentedPill(options: [(Kind.out, "Saída"), (Kind.in, "Entrada")], selection: $draft.kind)
            .frame(width: 236)
    }

    private var amountBlock: some View {
        VStack(spacing: 6) {
            Text(draft.kind == .out ? "QUANTO FOI?" : "QUANTO ENTROU?")
                .font(.app(12, .semibold))
                .tracking(1.2)
                .foregroundStyle(Theme.text3)
                .contentTransition(.interpolate)
            AmountText(cents: draft.cents, size: 58, color: amountColor)
                .frame(height: 66)
                .padding(.horizontal, 24)
                .modifier(LaunchShakeEffect(animatableData: shakes))
                .accessibilityLabel("Valor \(Fmt.money(draft.cents))")
        }
    }

    private var amountColor: Color {
        if draft.cents == 0 { return Theme.text3 }
        return draft.kind == .in ? Theme.green : .white
    }

    private var dateLabel: String {
        let s = Fmt.day(draft.d)
        return s.count > 8 ? Fmt.dayShort(draft.d) : s
    }

    private var metLabel: String {
        let m = draft.met.isEmpty ? "Forma de pagamento" : draft.met
        return draft.parcelas > 1 ? "\(m) \(draft.parcelas)x" : m
    }

    /// "📅 Hoje · ⚡ Pix · Pago ⌄": ícones discretos e o status em verde (pendente em amarelo)
    private var infoLine: some View {
        Button { openDetails() } label: {
            HStack(spacing: 6) {
                Glyph(symbol: "ic-fixas", size: 15)
                Text(dateLabel)
                dot
                Image(systemName: Methods.symbol(draft.met))
                    .font(.system(size: 12, weight: .semibold))
                    .contentTransition(.symbolEffect(.replace))
                Text(metLabel)
                dot
                Text(paidLabel)
                    .foregroundStyle(draft.paid ? Theme.green : Theme.yellow)
                Image(systemName: "chevron.down")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(Theme.text3)
            }
            .font(.app(14, .medium)).tracking(-0.14)
            .foregroundStyle(Theme.text2)
            .lineLimit(1)
            .minimumScaleFactor(0.85)
            .contentTransition(.interpolate)
            .padding(.horizontal, 16)
            .frame(height: 34)
            .surfacePill(fill: Theme.s2)
            .contentShape(Capsule())
        }
        .buttonStyle(.press)
        .animation(Theme.snappy, value: draft.paid)
        .accessibilityLabel("\(dateLabel), \(metLabel), \(paidLabel). Mais detalhes")
    }

    private var paidLabel: String {
        if draft.kind == .in { return draft.paid ? "Recebido" : "A receber" }
        return draft.paid ? "Pago" : "Pendente"
    }

    private var dot: some View {
        Circle().fill(Theme.text3).frame(width: 3, height: 3)
    }

    private var descField: some View {
        HStack(spacing: 10) {
            Image(systemName: "text.bubble")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(Theme.text2)
            TextField("", text: $draft.desc, prompt: Text("O que foi? Ex.: almoço").foregroundStyle(Theme.text3))
                .focused($descFocused)
                .submitLabel(.done)
                .onSubmit { descFocused = false }
                .font(.app(17)).tracking(-0.17)
                .foregroundStyle(.white)
                .textInputAutocapitalization(.sentences)
            if !draft.desc.isEmpty {
                Button { draft.desc = "" } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(Theme.text3)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Limpar")
            }
        }
        .padding(.leading, 18)
        .padding(.trailing, 14)
        .frame(height: 50)
        .background(
            Capsule()
                .fill(descFocused ? Theme.s3 : Theme.s2)
                .overlay(Capsule().strokeBorder(descFocused ? Color.white.opacity(0.16) : Theme.line, lineWidth: 0.6))
        )
        .contentShape(Capsule())
        .animation(Theme.snappy, value: descFocused)
        .padding(.horizontal, 20)
    }

    private var suggestions: [String] {
        let s = store.sugestoes(draft.kind, cat: draft.cat)
        if !s.isEmpty { return s }
        return store.sugestoes(draft.kind, cat: nil)
    }

    @ViewBuilder private var suggestionsRow: some View {
        let list = suggestions
        if !list.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(list, id: \.self) { s in
                        Chip(text: s, selected: draft.desc == s) {
                            draft.desc = s
                            descFocused = false
                        }
                    }
                }
                .padding(.horizontal, 20)
            }
            .scrollClipDisabled()
        }
    }

    private var categoryRow: some View {
        Button { openCats() } label: {
            HStack(spacing: 12) {
                categoryIcon
                Text(draft.cat ?? "Escolha a categoria")
                    .font(.app(16, .semibold)).tracking(-0.16)
                    .foregroundStyle(draft.cat == nil ? Theme.text2 : .white)
                    .lineLimit(1)
                    .contentTransition(.interpolate)
                Spacer(minLength: 6)
                if draft.cat != nil {
                    Text("Trocar")
                        .font(.app(14, .medium)).tracking(-0.14)
                        .foregroundStyle(Theme.text3)
                        .transition(.opacity)
                }
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.text3)
            }
            .padding(.leading, 8)
            .padding(.trailing, 18)
            .frame(height: 52)
            .surfacePill(fill: Theme.s2)
            .contentShape(Capsule())
        }
        .buttonStyle(.pressSoft)
        .padding(.horizontal, 20)
        .accessibilityLabel(draft.cat.map { "Categoria: \($0)" } ?? "Escolha a categoria")
    }

    @ViewBuilder private var categoryIcon: some View {
        if let c = draft.cat {
            CatIcon(cat: c, size: 36)
                .id(c)
                .transition(.scale(scale: 0.6).combined(with: .opacity))
        } else {
            Circle()
                .strokeBorder(Theme.text3, style: StrokeStyle(lineWidth: 1.2, dash: [4, 3]))
                .frame(width: 36, height: 36)
                .overlay(
                    Image(systemName: "square.grid.2x2")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Theme.text2)
                )
                .transition(.scale(scale: 0.6).combined(with: .opacity))
        }
    }

    private var ctaTitle: String {
        if draft.cat == nil { return "Escolha a categoria" }
        return draft.kind == .out ? "Lançar gasto" : "Lançar entrada"
    }

    private var cta: some View {
        PrimaryButton(title: ctaTitle, symbol: draft.cat == nil ? "square.grid.2x2.fill" : "checkmark") {
            ctaTap()
        }
    }

    // MARK: ações

    private func setup() {
        guard !didSetup else { return }
        didSetup = true
        let mets = store.config.metodos
        if !mets.contains(draft.met), let first = mets.first { draft.met = first }
        guard Demo.isOn, ["lancar", "lancar2", "cats", "detalhes", "registrado"].contains(Demo.screen) else { return }
        draft.cents = 3890
        draft.desc = "Almoço"
        switch Demo.screen {
        case "lancar2":
            draft.cat = "Alimentação"
        case "cats":
            Task {
                try? await Task.sleep(for: .milliseconds(450))
                showCats = true
            }
        case "detalhes":
            draft.cat = "Alimentação"
            Task {
                try? await Task.sleep(for: .milliseconds(450))
                showDetails = true
            }
        case "registrado":
            draft.cat = "Alimentação"
            let e = Entry.new(kind: .out, v: 3890, desc: "Almoço", cat: "Alimentação", met: draft.met, paid: true, d: Clock.today())
            outcome = LaunchOutcome(entries: [e], kind: .out, total: 3890, desc: "Almoço", cat: "Alimentação", parcelas: 1, fixedId: nil)
        default:
            break
        }
    }

    private func apply(_ k: KeypadKey) {
        var c = draft.cents
        let digits = c == 0 ? 0 : String(c).count
        switch k {
        case .digit(let d):
            guard digits < 11 else { errorTick += 1; return }
            c = c * 10 + d
        case .doubleZero:
            guard c > 0 else { return }
            guard digits <= 9 else { errorTick += 1; return }
            c = c * 100
        case .back:
            c = c / 10
        case .clear:
            c = 0
        }
        let subiu = c > draft.cents
        withAnimation(Theme.snappy) { draft.cents = c }
        if subiu { bump += 1 }
    }

    private func openCats() {
        descFocused = false
        showCats = true
    }

    private func openDetails() {
        descFocused = false
        showDetails = true
    }

    private func ctaTap() {
        if draft.cents <= 0 {
            errorTick += 1
            withAnimation(.linear(duration: 0.42)) { shakes += 1 }
            return
        }
        if draft.cat == nil {
            openCats()
            return
        }
        submit()
    }

    private var isCredit: Bool {
        draft.met == "Crédito" || draft.met == "Credit" || store.config.cartoes.contains { $0.nome == draft.met }
    }

    private func submit() {
        guard let cat = draft.cat, draft.cents > 0 else { return }
        descFocused = false
        let texto = draft.desc.trimmingCharacters(in: .whitespacesAndNewlines)
        let desc = texto.isEmpty ? cat : texto
        let cardId = store.config.cartoes.first { $0.nome == draft.met }?.id
        let base = Entry.new(kind: draft.kind, v: draft.cents, desc: desc, cat: cat, met: draft.met, paid: draft.paid,
                             d: draft.d, area: draft.area, obs: draft.obs.trimmingCharacters(in: .whitespacesAndNewlines), cartao: cardId)
        let n = (isCredit && draft.parcelas > 1) ? min(24, draft.parcelas) : 1
        var criados: [Entry] = []
        if n > 1 {
            criados = store.addParcelado(base, parcelas: n)
        } else {
            store.add(base)
            criados = [base]
        }
        var fixedId: String? = nil
        if draft.repetir {
            let dia = Int(draft.d.suffix(2)) ?? 1
            let f = Fixed.new(nome: desc, v: draft.cents, dia: dia, kind: draft.kind, cat: cat, varia: false)
            fixedId = f.id
            store.editConfig(["fixos"]) { cfg in
                cfg.setFixos(cfg.fixos + [f])
            }
        }
        withAnimation(Theme.spring) {
            outcome = LaunchOutcome(entries: criados, kind: draft.kind, total: draft.cents, desc: desc, cat: cat, parcelas: n, fixedId: fixedId)
        }
    }

    private func undoAction(for o: LaunchOutcome) -> () -> Void {
        let store = self.store
        return {
            for e in o.entries { store.remove(e) }
            if let fid = o.fixedId {
                store.editConfig(["fixos"]) { cfg in
                    cfg.setFixos(cfg.fixos.filter { $0.id != fid })
                }
            }
        }
    }

    private func undoNow(_ o: LaunchOutcome) {
        undoAction(for: o)()
        dismiss()
        nav.show("Lançamento desfeito", symbol: "arrow.uturn.backward.circle.fill", tint: Theme.yellow)
    }

    /// Fecha a tela e deixa o aviso com "Desfazer" no app
    private func finish(_ o: LaunchOutcome) {
        let undo = undoAction(for: o)
        let texto = (o.kind == .out ? "Saída de " : "Entrada de ") + Fmt.money(o.total)
        dismiss()
        nav.show(texto, action: undo)
    }

    /// Fechar: o logo desce girando e a tela sai logo em seguida (sem atrasar o uso)
    private func close() {
        guard !leaving else { return }
        if reduceMotion { dismiss(); return }
        withAnimation(.easeIn(duration: 0.24)) { leaving = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) { dismiss() }
    }

    private func another() {
        withAnimation(Theme.spring) {
            outcome = nil
            draft.resetForAnother()
        }
    }
}

// MARK: - Tremidinha do valor quando falta digitar

private struct LaunchShakeEffect: GeometryEffect {
    var travel: CGFloat = 10
    var animatableData: CGFloat

    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: travel * sin(animatableData * .pi * 4), y: 0))
    }
}
