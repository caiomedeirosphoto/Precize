import SwiftUI

/// Aba Extrato: mês a mês, com totais, filtros, busca e lançamentos agrupados por dia
struct StatementView: View {
    @Environment(Store.self) private var store
    @Environment(Nav.self) private var nav
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var query = ""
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
                        if searching {
                            searchField
                                .transition(.move(edge: .top).combined(with: .opacity))
                        }
                    }
                    MonthSwitcher(ym: $nav.extratoYM)
                        .padding(.top, 2)
                    TotalsStrip(t: store.totals(nav.extratoYM), onSaldo: { nav.openSaldo() })
                    filterChips
                    listContent
                }
                .padding(.horizontal, Theme.pad)
                .padding(.bottom, 24)
                .animation(Theme.spring, value: nav.extratoFilter)
                .animation(Theme.spring, value: nav.extratoYM)
                .animation(Theme.spring, value: searching)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.immediately)
            .reportsTabScroll()
            .topFade()
            .background(ScreenBackground())
            .swipeContainer()
            .toolbar(.hidden, for: .navigationBar)
            .refreshable { await store.pull() }
            .sensoryFeedback(.impact(weight: .medium), trigger: hapticTick)
        }
    }

    // MARK: busca

    private func toggleSearch() {
        if searching {
            closeSearch()
        } else {
            withAnimation(reduceMotion ? Animation.easeOut(duration: 0.2) : Theme.spring) { searching = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { searchFocus = true }
        }
    }

    private func closeSearch() {
        searchFocus = false
        withAnimation(reduceMotion ? Animation.easeOut(duration: 0.2) : Theme.spring) {
            query = ""
            searching = false
        }
    }

    private var searchField: some View {
        HStack(spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.text2)
                TextField("", text: $query, prompt: Text("Buscar lançamentos").foregroundStyle(Theme.text3))
                    .font(.app(16)).tracking(-0.16)
                    .foregroundStyle(.white)
                    .focused($searchFocus)
                    .submitLabel(.search)
                    .autocorrectionDisabled()
                    .onSubmit { searchFocus = false }
                if !query.isEmpty {
                    Button {
                        withAnimation(Theme.snappy) { query = "" }
                        searchFocus = true
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 16, weight: .regular))
                            .foregroundStyle(Theme.text3)
                            .frame(width: 28, height: 28)
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Limpar busca")
                    .transition(.opacity.combined(with: .scale(scale: 0.8)))
                }
            }
            .padding(.leading, 16)
            .padding(.trailing, 10)
            .frame(height: 46)
            .surfacePill(fill: Theme.s2)
            .contentShape(Capsule())
            .onTapGesture { searchFocus = true }
            .animation(Theme.snappy, value: query.isEmpty)

            Button { closeSearch() } label: {
                Text("Cancelar")
                    .font(.app(16, .medium)).tracking(-0.16)
                    .foregroundStyle(.white)
                    .frame(height: 46)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.press)
        }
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

    private var filterChips: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(StatementFilter.allCases, id: \.self) { f in
                    Chip(text: chipText(f), selected: nav.extratoFilter == f) {
                        withAnimation(Theme.snappy) { nav.extratoFilter = f }
                    }
                }
            }
            .padding(.horizontal, 2)
        }
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
        .sensoryFeedback(.selection, trigger: nav.extratoFilter)
    }

    private func chipText(_ f: StatementFilter) -> String {
        if f == .pendentes {
            let n = store.live(nav.extratoYM).filter { !$0.paid }.count
            return n > 0 ? "Pendentes · \(n)" : "Pendentes"
        }
        return f.rawValue
    }

    // MARK: lista

    private var filtered: [Entry] {
        let q = query.trimmingCharacters(in: .whitespaces)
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
