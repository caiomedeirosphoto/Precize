import SwiftUI

/// Aba Extrato: mês a mês, com totais, filtros, busca e lançamentos agrupados por dia
struct StatementView: View {
    @Environment(Store.self) private var store
    @Environment(Nav.self) private var nav
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var query = ""
    /// campo de busca embaixo (sobre o teclado) visível
    @State private var searching = false
    @State private var hapticTick = 0
    @FocusState private var searchFocus: Bool

    var body: some View {
        @Bindable var nav = nav
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 18) {
                    VStack(spacing: 12) {
                        ScreenHeader(title: "Extrato") {
                            HStack(spacing: 10) {
                                GlassIconButton(symbol: "ic-busca", label: "Buscar") { toggleSearch() }
                                filterMenu
                            }
                        }
                        if !searching && !trimmedQuery.isEmpty {
                            queryPill
                                .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.9, anchor: .topLeading)))
                        }
                    }
                    MonthSwitcher(ym: $nav.extratoYM)
                        .padding(.top, 2)
                    TotalsStrip(t: store.totals(nav.extratoYM), onSaldo: { nav.openSaldo() })
                    filterPicker
                    pendingSummary
                    listContent
                }
                .padding(.horizontal, Theme.pad)
                .padding(.bottom, 24)
                .animation(Theme.spring, value: nav.extratoFilter)
                .animation(Theme.spring, value: nav.extratoYM)
                .animation(searchAnimation, value: searching)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.immediately)
            .reportsTabScroll()
            .topFade()
            .background(ScreenBackground())
            .swipeContainer()
            // busca embaixo, presa ao teclado pelo próprio sistema (área segura de baixo), como Mail/Música
            // no iOS 26; a barra de abas sai de cena e libera o espaço
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if searching {
                    bottomSearchBar
                        .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .refreshable { await store.pull() }
            .sensoryFeedback(.impact(weight: .medium), trigger: hapticTick)
        }
        // teclado desceu (rolar, tecla Buscar, tocar fora): o campo some e a barra volta
        .onChange(of: searchFocus) { _, focado in
            if !focado && searching { endSearch(clear: false) }
        }
        // a raiz zera a busca ao trocar de aba: fecha o teclado junto
        .onChange(of: nav.searchActive) { _, ativo in
            if !ativo && searching {
                searchFocus = false
                withAnimation(searchAnimation) { searching = false }
            }
        }
        .onChange(of: nav.tab) { _, aba in
            if aba != .extrato && searching { endSearch(clear: false) }
        }
        .onDisappear {
            if searching { endSearch(clear: false) }
        }
    }

    // MARK: busca

    private var searchAnimation: Animation {
        reduceMotion ? Animation.easeOut(duration: 0.2) : Theme.spring
    }

    private var trimmedQuery: String { query.trimmingCharacters(in: .whitespaces) }

    private func toggleSearch() {
        if searching {
            endSearch(clear: false)
        } else {
            openSearch()
        }
    }

    private func openSearch() {
        withAnimation(searchAnimation) {
            searching = true
            nav.searchActive = true
        }
    }

    /// Fecha o campo; com `clear` (botão ✕) apaga o texto, senão o filtro da busca continua valendo
    private func endSearch(clear: Bool) {
        searchFocus = false
        withAnimation(searchAnimation) {
            if clear || trimmedQuery.isEmpty { query = "" }
            searching = false
            nav.searchActive = false
        }
    }

    private func clearQuery() {
        withAnimation(searchAnimation) { query = "" }
    }

    /// Campo de busca de vidro sobre o teclado, com o ✕ redondo ao lado
    private var bottomSearchBar: some View {
        GlassEffectContainer(spacing: 10) {
            HStack(spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Theme.text2)
                    TextField("", text: $query, prompt: Text("Buscar lançamentos").foregroundStyle(Theme.text3))
                        .font(.app(17)).tracking(-0.17)
                        .foregroundStyle(.white)
                        .focused($searchFocus)
                        .submitLabel(.search)
                        .autocorrectionDisabled()
                        // tecla Buscar: fecha o teclado e o campo; o filtro continua valendo
                        .onSubmit { endSearch(clear: false) }
                        // foco quando o campo já está na tela (não antes de ele existir)
                        .onAppear {
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { if searching { searchFocus = true } }
                        }
                        .accessibilityLabel("Buscar lançamentos")
                    if !query.isEmpty {
                        Button {
                            withAnimation(Theme.snappy) { query = "" }
                            searchFocus = true
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 17, weight: .regular))
                                .foregroundStyle(Theme.text3)
                                .frame(width: 32, height: 32)
                                .contentShape(Circle())
                        }
                        .buttonStyle(.pressSoft)
                        .accessibilityLabel("Limpar busca")
                        .transition(.opacity.combined(with: .scale(scale: 0.8)))
                    }
                }
                .padding(.leading, 16)
                .padding(.trailing, 8)
                .frame(height: 50)
                .contentShape(Capsule())
                .onTapGesture { searchFocus = true }
                .animation(Theme.snappy, value: query.isEmpty)
                .glassCapsule()

                Button { endSearch(clear: true) } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 50, height: 50)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .glassCircle(interactive: true)
                .accessibilityLabel("Fechar busca")
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 8)
    }

    /// Busca aplicada com o teclado fechado: pílula de vidro no alto (toque reabre, ✕ limpa)
    private var queryPill: some View {
        let n = filtered.count
        return HStack(spacing: 0) {
            Button { openSearch() } label: {
                HStack(spacing: 7) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Theme.text2)
                    Text("“\(trimmedQuery)”")
                        .font(.app(14, .semibold)).tracking(-0.14)
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text("\(n)")
                        .font(.app(13, .semibold))
                        .foregroundStyle(Theme.text3)
                        .contentTransition(.numericText(value: Double(n)))
                }
                .padding(.leading, 14)
                .padding(.trailing, 6)
                .frame(height: 38)
                .contentShape(Capsule())
            }
            .buttonStyle(.pressSoft)
            .accessibilityLabel("Busca: \(trimmedQuery), \(n) \(n == 1 ? "resultado" : "resultados")")
            .accessibilityHint("Toque para editar a busca")

            Button { clearQuery() } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Theme.text2)
                    .frame(width: 34, height: 38)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.pressSoft)
            .accessibilityLabel("Limpar busca")
        }
        .padding(.trailing, 4)
        .glassCapsule(interactive: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var filterMenu: some View {
        @Bindable var nav = nav
        let ativo = nav.extratoFilter != .tudo
        return Menu {
            Picker("Mostrar", selection: $nav.extratoFilter) {
                ForEach(StatementFilter.allCases, id: \.self) { f in
                    Text(f.rawValue).tag(f)
                }
            }
        } label: {
            Glyph(symbol: "ic-filtro", size: 21)
                .foregroundStyle(ativo ? Color.black : Color.white)
                .frame(width: 44, height: 44)
                .background(Circle().fill(ativo ? Color.white : Color.clear))
                .contentShape(Circle())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .glassCircle(interactive: true)
        .animation(Theme.snappy, value: ativo)
        .accessibilityLabel("Filtrar")
        .accessibilityValue(nav.extratoFilter.rawValue)
    }

    // MARK: filtros

    /// Segmentado nativo do sistema (thumb de vidro do iOS 26)
    private var filterPicker: some View {
        @Bindable var nav = nav
        return Picker("Mostrar", selection: $nav.extratoFilter) {
            ForEach(StatementFilter.allCases, id: \.self) { f in
                Text(f.rawValue).tag(f)
            }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .sensoryFeedback(.selection, trigger: nav.extratoFilter)
    }

    /// Em "Pendentes": quantos são e quanto falta pagar/receber (a contagem saiu do segmentado)
    @ViewBuilder
    private var pendingSummary: some View {
        if nav.extratoFilter == .pendentes {
            let lista = filtered
            if !lista.isEmpty {
                let aPagar = lista.reduce(0) { $0 + ($1.kind == .out ? $1.v : 0) }
                let aReceber = lista.reduce(0) { $0 + ($1.kind == .in ? $1.v : 0) }
                HStack(spacing: 8) {
                    Image(systemName: "clock")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Theme.yellow)
                    Text("\(lista.count) \(lista.count == 1 ? "pendente" : "pendentes")")
                        .font(.app(14, .semibold)).tracking(-0.14)
                        .foregroundStyle(.white)
                        .contentTransition(.numericText(value: Double(lista.count)))
                    Spacer(minLength: 8)
                    if aPagar > 0 {
                        Text("A pagar \(Fmt.money(aPagar))")
                            .font(.app(13, .medium))
                            .foregroundStyle(Theme.text2)
                    }
                    if aReceber > 0 {
                        Text("A receber \(Fmt.money(aReceber))")
                            .font(.app(13, .medium))
                            .foregroundStyle(Theme.text2)
                    }
                }
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.horizontal, 6)
                .transition(.opacity)
            }
        }
    }

    // MARK: lista

    private var filtered: [Entry] {
        let q = trimmedQuery
        let filtro = nav.extratoFilter
        return store.live(nav.extratoYM).filter { e in
            switch filtro {
            case .tudo: break
            case .saidas: if e.kind != .out { return false }
            case .entradas: if e.kind != .in { return false }
            case .pendentes: if e.paid { return false }
            }
            if q.isEmpty { return true }
            return e.desc.localizedStandardContains(q) || e.cat.localizedStandardContains(q) || e.met.localizedStandardContains(q)
        }
    }

    private var groups: [StmtDayGroup] {
        var out: [StmtDayGroup] = []
        for e in filtered {
            if let last = out.last, last.id == e.d {
                out[out.count - 1].entries.append(e)
            } else {
                out.append(StmtDayGroup(id: e.d, entries: [e]))
            }
        }
        return out
    }

    @ViewBuilder
    private var listContent: some View {
        let gs = groups
        if gs.isEmpty {
            emptyView
                .transition(.opacity)
        } else {
            ForEach(gs) { g in
                StmtDaySection(group: g, cards: store.config.cartoes,
                               onOpen: { e in nav.open(e, from: "ext-\(e.id)") },
                               onToggle: { e in togglePaid(e) },
                               onDelete: { e in delete(e) })
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        }
    }

    @ViewBuilder
    private var emptyView: some View {
        if !query.trimmingCharacters(in: .whitespaces).isEmpty {
            EmptyState(symbol: "magnifyingglass", title: "Nada encontrado", message: "Nenhum lançamento com “\(query)” em \(Fmt.monthTitle(nav.extratoYM).lowercased()).")
                .surface()
        } else if nav.extratoFilter != .tudo {
            EmptyState(symbol: "line.3.horizontal.decrease", title: "Nada com esse filtro", message: "Toque em Tudo para ver todos os lançamentos do mês.")
                .surface()
        } else {
            EmptyState(symbol: "tray", title: "Nada por aqui", message: "Nenhum lançamento em \(Fmt.monthTitle(nav.extratoYM).lowercased()). Toque no + para lançar.")
                .surface()
        }
    }

    // MARK: ações

    private func togglePaid(_ e: Entry) {
        store.togglePaid(e)
        hapticTick += 1
        let agoraPago = !e.paid
        if agoraPago {
            nav.show(e.kind == .in ? "Marcado como recebido" : "Marcado como pago", symbol: "checkmark.circle.fill")
        } else {
            nav.show("Marcado como pendente", symbol: "clock.fill", tint: Theme.yellow)
        }
    }

    private func delete(_ e: Entry) {
        let original = e
        withAnimation(Theme.spring) { store.delete(e) }
        hapticTick += 1
        nav.show("Lançamento apagado", symbol: "trash.fill", tint: Theme.red, action: {
            withAnimation(Theme.spring) { store.restore(original) }
        })
    }
}

// MARK: - Grupo de um dia

private struct StmtDayGroup: Identifiable {
    let id: String
    var entries: [Entry]
    var net: Int { entries.reduce(0) { $0 + $1.signed } }
}

private struct StmtDaySection: View {
    let group: StmtDayGroup
    let cards: [Card]
    let onOpen: (Entry) -> Void
    let onToggle: (Entry) -> Void
    let onDelete: (Entry) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            header
            VStack(spacing: 0) {
                ForEach(Array(group.entries.enumerated()), id: \.element.id) { i, e in
                    if i > 0 { Divider2(inset: 72).padding(.trailing, 16) }
                    // a linha ocupa a largura do cartão: deslizar e segurar pegam a linha inteira
                    Button { onOpen(e) } label: {
                        EntryRow(e: e, cards: cards)
                            .padding(.horizontal, 16)
                    }
                    .buttonStyle(.pressSoft)
                    .zoomSource("ext-\(e.id)")
                    .contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .swipeActions(edge: .leading, allowsFullSwipe: true) {
                        Button { onToggle(e) } label: {
                            Label(e.paid ? "Pendente" : "Pago", systemImage: e.paid ? "clock" : "checkmark.circle")
                        }
                        .tint(e.paid ? Theme.yellow : Theme.green)
                    }
                    .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                        Button(role: .destructive) { onDelete(e) } label: {
                            Label("Apagar", systemImage: "trash")
                        }
                    }
                    .contextMenu {
                        Button { onToggle(e) } label: {
                            Label(toggleTitle(e), systemImage: e.paid ? "clock" : "checkmark.circle")
                        }
                        Button { onOpen(e) } label: {
                            Label("Editar", systemImage: "pencil")
                        }
                        Button(role: .destructive) { onDelete(e) } label: {
                            Label("Apagar", systemImage: "trash")
                        }
                    }
                }
            }
            .surface()
        }
    }

    private var header: some View {
        let net = group.net
        return HStack {
            Text(Fmt.day(group.id))
                .font(.app(13, .semibold))
                .foregroundStyle(Theme.text2)
            Spacer()
            Text(net == 0 ? Fmt.money(0) : (net > 0 ? "+" : "−") + Fmt.money(abs(net)))
                .font(.app(13, .semibold))
                .foregroundStyle(net > 0 ? Theme.green : Theme.text2)
        }
        .padding(.horizontal, 6)
    }

    private func toggleTitle(_ e: Entry) -> String {
        if e.paid { return "Marcar como pendente" }
        return e.kind == .in ? "Marcar como recebido" : "Marcar como pago"
    }
}
