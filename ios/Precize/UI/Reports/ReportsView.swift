import SwiftUI
import Charts

private enum RptSection: String, CaseIterable, Hashable {
    case categorias = "Categorias", mesAMes = "Mês a mês", calendario = "Calendário", pagamentos = "Pagamentos"

    static var initial: RptSection {
        switch Demo.screen {
        case "rel-mes": return .mesAMes
        case "rel-cal": return .calendario
        case "rel-pag": return .pagamentos
        default: return .categorias
        }
    }
}

/// Aba Relatórios: categorias, mês a mês, calendário e formas de pagamento
struct ReportsView: View {
    @Environment(Store.self) private var store
    @Environment(Nav.self) private var nav
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var section: RptSection = RptSection.initial

    var body: some View {
        @Bindable var nav = nav
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    ScreenHeader(title: "Relatórios")
                    MonthSwitcher(ym: $nav.relatoriosYM)
                    // segmentado nativo do sistema (thumb de vidro do iOS 26)
                    Picker("Relatório", selection: $section) {
                        ForEach(RptSection.allCases, id: \.self) { s in
                            Text(s.rawValue).tag(s)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .sensoryFeedback(.selection, trigger: section)
                    // seções se sobrepõem na troca (a que sai não empurra a que entra)
                    ZStack(alignment: .top) {
                        sectionContent
                            .id(section)
                            .transition(sectionTransition)
                    }
                }
                .padding(.horizontal, Theme.pad)
                .padding(.bottom, 24)
                .animation(Theme.spring, value: section)
            }
            .scrollIndicators(.hidden)
            .reportsTabScroll()
            .topFade()
            .background(ScreenBackground())
            .toolbar(.hidden, for: .navigationBar)
            .refreshable { await store.pull() }
        }
    }

    /// Troca de seção: entra subindo de leve e some sem empurrar o resto (só esmaece com Reduzir Movimento)
    private var sectionTransition: AnyTransition {
        reduceMotion ? AnyTransition.opacity
            : AnyTransition.asymmetric(insertion: .opacity.combined(with: .offset(y: 8)),
                                       removal: AnyTransition.opacity.animation(.easeOut(duration: 0.12)))
    }

    @ViewBuilder
    private var sectionContent: some View {
        switch section {
        case .categorias: RptCategoriesSection(ym: nav.relatoriosYM)
        case .mesAMes: RptMonthlySection(ym: nav.relatoriosYM)
        case .calendario: RptCalendarSection(ym: nav.relatoriosYM)
        case .pagamentos: RptPaymentsSection(ym: nav.relatoriosYM)
        }
    }
}

// MARK: - Categorias (rosca)

private struct RptSlice: Identifiable {
    let id: String
    let cat: String
    let v: Int
    let color: Color
    let start: Double
    let end: Double
}

private struct RptCategoriesSection: View {
    @Environment(Store.self) private var store
    let ym: String
    @State private var kind: Kind = .out
    @State private var selectedAngle: Double?
    @State private var lockedCat: String?
    /// tátil só quando a escolha vem do gráfico (botões já vibram ao toque)
    @State private var chartTick = 0

    private var totals: [CatTotal] { store.porCategoria(ym, kind) }

    private var slices: [RptSlice] {
        var acc = 0.0
        return totals.map { t in
            let s = acc
            acc += Double(t.v)
            return RptSlice(id: t.cat, cat: t.cat, v: t.v, color: Cats.color(t.cat), start: s, end: acc)
        }
    }

    private var total: Int { totals.reduce(0) { $0 + $1.v } }

    private func cat(for angle: Double) -> String? {
        let ss = slices
        return ss.first { angle >= $0.start && angle < $0.end }?.cat ?? ss.last?.cat
    }

    var body: some View {
        VStack(spacing: 18) {
            Picker("Tipo", selection: $kind) {
                Text("Saídas").tag(Kind.out)
                Text("Entradas").tag(Kind.in)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(maxWidth: 240)
            .sensoryFeedback(.selection, trigger: kind)
            if totals.isEmpty {
                EmptyState(symbol: "chart.pie", title: kind == .out ? "Nenhum gasto neste mês" : "Nenhuma entrada neste mês",
                           message: "Os lançamentos de \(Fmt.monthTitle(ym).lowercased()) aparecem aqui, separados por categoria.")
                    .surface()
            } else {
                donutCard
                list
            }
        }
        .onChange(of: ym) { _, _ in
            lockedCat = nil
            selectedAngle = nil
        }
        .onChange(of: kind) { _, _ in
            lockedCat = nil
            selectedAngle = nil
        }
        .onChange(of: selectedAngle) { _, novo in
            guard let novo else { return }
            let c = cat(for: novo)
            if c != lockedCat {
                withAnimation(Theme.snappy) { lockedCat = c }
                chartTick += 1
            }
        }
        .sensoryFeedback(.selection, trigger: chartTick)
    }

    private var donutCard: some View {
        ZStack {
            Chart(slices) { s in
                SectorMark(angle: .value("Valor", Double(s.v)), innerRadius: .ratio(0.62), angularInset: 1.5)
                    .cornerRadius(5)
                    .foregroundStyle(s.color)
                    .opacity(lockedCat == nil || lockedCat == s.cat ? 1 : 0.3)
            }
            .chartLegend(.hidden)
            .chartAngleSelection(value: $selectedAngle)
            .frame(height: 250)
            .animation(Theme.spring, value: lockedCat)
            .animation(Theme.spring, value: kind)

            if lockedCat != nil {
                // toque no centro volta ao total
                Button {
                    withAnimation(Theme.snappy) { lockedCat = nil }
                } label: {
                    centerLabel
                        .frame(width: 150)
                        .contentShape(Circle())
                }
                .buttonStyle(.pressSoft)
                .accessibilityHint("Toque para ver o total")
            } else {
                centerLabel
                    .frame(width: 150)
                    .allowsHitTesting(false)
            }
        }
        .padding(.vertical, 20)
        .padding(.horizontal, 16)
        .surface()
    }

    @ViewBuilder
    private var centerLabel: some View {
        if let c = lockedCat, let t = totals.first(where: { $0.cat == c }) {
            VStack(spacing: 4) {
                CatIcon(cat: c, size: 30)
                Text(c)
                    .font(.app(13, .semibold))
                    .foregroundStyle(Theme.text2)
                    .lineLimit(1)
                Text(Fmt.money(t.v))
                    .font(.app(18, .bold)).tracking(-0.18)
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .contentTransition(.numericText(value: Double(t.v)))
                Text(rptPercent(t.v, total))
                    .font(.app(12, .semibold))
                    .foregroundStyle(Theme.text2)
            }
            .transition(.opacity.combined(with: .scale(scale: 0.9)))
        } else {
            VStack(spacing: 4) {
                Text(kind == .out ? "Total gasto" : "Total recebido")
                    .font(.app(13, .semibold))
                    .foregroundStyle(Theme.text2)
                AmountText(cents: total, size: 26, color: kind == .in ? Theme.green : .white)
                Text("\(totals.count) \(totals.count == 1 ? "categoria" : "categorias")")
                    .font(.app(12, .medium))
                    .foregroundStyle(Theme.text3)
            }
            .transition(.opacity.combined(with: .scale(scale: 0.9)))
        }
    }

    private var list: some View {
        let ts = totals
        let soma = total
        let budgets = store.config.budgets
        return VStack(spacing: 0) {
            ForEach(Array(ts.enumerated()), id: \.element.id) { i, t in
                if i > 0 { Divider2() }
                Button {
                    withAnimation(Theme.snappy) { lockedCat = lockedCat == t.cat ? nil : t.cat }
                } label: {
                    RptCategoryRow(item: t, total: soma, limit: kind == .out ? budgets[t.cat] : nil, selected: lockedCat == t.cat)
                }
                .buttonStyle(.pressSoft)
            }
        }
        .padding(.horizontal, 14)
        .surface()
    }
}

private struct RptCategoryRow: View {
    let item: CatTotal
    let total: Int
    let limit: Int?
    let selected: Bool

    var body: some View {
        let share = total > 0 ? Double(item.v) / Double(total) : 0
        HStack(spacing: 14) {
            CatIcon(cat: item.cat, size: 42)
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline) {
                    Text(item.cat)
                        .font(.app(16, .semibold)).tracking(-0.16)
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Spacer(minLength: 6)
                    Text(Fmt.money(item.v))
                        .font(.app(15, .semibold)).tracking(-0.15)
                        .foregroundStyle(.white)
                        .contentTransition(.numericText(value: Double(item.v)))
                }
                if let limit, limit > 0 {
                    let uso = Double(item.v) / Double(limit)
                    ProgressBar(value: uso, color: rptLimitColor(uso), height: 6)
                    HStack {
                        Text(uso >= 1 ? "\(Fmt.money(item.v - limit)) acima do limite" : "\(Fmt.money(limit - item.v)) livre")
                            .foregroundStyle(uso >= 1 ? Theme.red : Theme.text2)
                        Spacer()
                        Text("Limite \(Fmt.money0(limit))")
                            .foregroundStyle(Theme.text3)
                    }
                    .font(.app(12, .medium))
                } else {
                    HStack(spacing: 10) {
                        ProgressBar(value: share, color: Cats.color(item.cat), height: 6)
                        Text(rptPercent(item.v, total))
                            .font(.app(12, .semibold))
                            .foregroundStyle(Theme.text2)
                            .frame(width: 40, alignment: .trailing)
                    }
                    Text("\(item.n) \(item.n == 1 ? "lançamento" : "lançamentos")")
                        .font(.app(12))
                        .foregroundStyle(Theme.text3)
                }
            }
        }
        .padding(.vertical, 12)
        .background(
            // canto concêntrico com o cartão (28 − 6 de recuo)
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(Color.white.opacity(selected ? 0.06 : 0))
                .padding(.horizontal, -8)
        )
        .contentShape(Rectangle())
    }
}

// MARK: - Mês a mês (barras)

private struct RptBar: Identifiable {
    let id: String
    let label: String
    let tipo: String
    let v: Double
}

private struct RptMonthRow: Identifiable {
    let id: String
    let entrou: Int
    let saiu: Int
    var net: Int { entrou - saiu }
}

private struct RptMonthlySection: View {
    @Environment(Store.self) private var store
    let ym: String

    private var rows: [RptMonthRow] {
        store.serie(ate: ym, meses: 6).map { RptMonthRow(id: $0.ym, entrou: $0.entrou, saiu: $0.saiu) }
    }

    private var bars: [RptBar] {
        var out: [RptBar] = []
        for r in rows {
            let label = Fmt.monthShortTitle(r.id)
            out.append(RptBar(id: r.id + "-in", label: label, tipo: "Entrou", v: Double(r.entrou) / 100))
            out.append(RptBar(id: r.id + "-out", label: label, tipo: "Saiu", v: Double(r.saiu) / 100))
        }
        return out
    }

    var body: some View {
        let rs = rows
        let totalIn = rs.reduce(0) { $0 + $1.entrou }
        let totalOut = rs.reduce(0) { $0 + $1.saiu }
        VStack(spacing: 18) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 16) {
                    RptLegendDot(color: Theme.green, title: "Entrou")
                    RptLegendDot(color: rptSaiu, title: "Saiu")
                    Spacer()
                    Text("Últimos 6 meses")
                        .font(.app(12, .medium))
                        .foregroundStyle(Theme.text3)
                }
                chart
            }
            .padding(18)
            .surface()

            HStack(spacing: 12) {
                RptStatTile(title: "Média de entradas", value: Fmt.money0(totalIn / max(1, rs.count)), color: Theme.green)
                RptStatTile(title: "Média de saídas", value: Fmt.money0(totalOut / max(1, rs.count)), color: .white)
            }

            VStack(spacing: 0) {
                ForEach(Array(rs.reversed().enumerated()), id: \.element.id) { i, r in
                    if i > 0 { Divider2(inset: 0) }
                    RptMonthLine(row: r, current: r.id == ym)
                }
            }
            .padding(.horizontal, 16)
            .surface()
        }
    }

    private var chart: some View {
        Chart(bars) { b in
            BarMark(x: .value("Mês", b.label), y: .value("Valor", b.v), width: .ratio(0.7))
                .position(by: .value("Tipo", b.tipo))
                .foregroundStyle(b.tipo == "Entrou" ? Theme.green : rptSaiu)
                .cornerRadius(5)
        }
        .chartLegend(.hidden)
        .chartYAxis {
            AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { value in
                AxisGridLine().foregroundStyle(Color.white.opacity(0.08))
                AxisValueLabel {
                    if let d = value.as(Double.self) {
                        Text(Fmt.short(Int(d * 100)))
                            .font(.app(10, .medium))
                            .foregroundStyle(Theme.text3)
                    }
                }
            }
        }
        .chartXAxis {
            AxisMarks { _ in
                AxisValueLabel()
                    .font(.app(12, .semibold))
                    .foregroundStyle(Theme.text2)
            }
        }
        .frame(height: 220)
        .animation(Theme.spring, value: ym)
    }
}

private struct RptLegendDot: View {
    let color: Color
    let title: String
    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(title)
                .font(.app(13, .semibold))
                .foregroundStyle(Theme.text2)
        }
    }
}

private struct RptStatTile: View {
    let title: String
    let value: String
    let color: Color
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.app(12, .medium))
                .foregroundStyle(Theme.text2)
            Text(value)
                .font(.app(18, .bold)).tracking(-0.18)
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .contentTransition(.numericText())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .surface()
    }
}

private struct RptMonthLine: View {
    let row: RptMonthRow
    let current: Bool
    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(Fmt.monthTitle(row.id))
                    .font(.app(16, current ? .bold : .semibold)).tracking(-0.16)
                    .foregroundStyle(.white)
                Text("Entrou \(Fmt.money0(row.entrou)) · Saiu \(Fmt.money0(row.saiu))")
                    .font(.app(12))
                    .foregroundStyle(Theme.text2)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            Spacer(minLength: 8)
            Text((row.net > 0 ? "+" : (row.net < 0 ? "−" : "")) + Fmt.money(abs(row.net)))
                .font(.app(15, .semibold)).tracking(-0.15)
                .foregroundStyle(row.net >= 0 ? Theme.green : Theme.red)
                .contentTransition(.numericText(value: Double(row.net)))
        }
        .padding(.vertical, 13)
    }
}

// MARK: - Calendário

private struct RptDayStat {
    var out = 0
    var inn = 0
}

private struct RptCalendarSection: View {
    @Environment(Store.self) private var store
    @Environment(Nav.self) private var nav
    let ym: String
    @State private var selectedDay: String? = Demo.screen == "rel-cal" ? Clock.today() : nil

    private let weekLetters = ["D", "S", "T", "Q", "Q", "S", "S"]

    private var stats: [Int: RptDayStat] {
        var m: [Int: RptDayStat] = [:]
        for e in store.live(ym) {
            guard let dia = Int(e.d.suffix(2)) else { continue }
            var s = m[dia] ?? RptDayStat()
            if e.kind == .out { s.out += e.v } else { s.inn += e.v }
            m[dia] = s
        }
        return m
    }

    var body: some View {
        let st = stats
        let dias = Clock.lastDay(ym)
        let primeiro = Clock.cal.component(.weekday, from: Clock.parse(ym + "-01"))
        let vazios = max(0, primeiro - 1)
        let maxOut = st.values.map(\.out).max() ?? 0
        let hoje = Clock.today()
        VStack(spacing: 18) {
            VStack(spacing: 10) {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 7), spacing: 6) {
                    ForEach(0..<7, id: \.self) { i in
                        Text(weekLetters[i])
                            .font(.app(12, .semibold))
                            .foregroundStyle(Theme.text3)
                            .frame(maxWidth: .infinity)
                    }
                    ForEach(0..<(vazios + dias), id: \.self) { idx in
                        if idx < vazios {
                            Color.clear.frame(height: 50)
                        } else {
                            let dia = idx - vazios + 1
                            let ymd = ym + String(format: "-%02d", dia)
                            let s = st[dia] ?? RptDayStat()
                            Button {
                                withAnimation(Theme.snappy) { selectedDay = selectedDay == ymd ? nil : ymd }
                            } label: {
                                RptDayCell(day: dia, out: s.out, inn: s.inn, maxOut: maxOut, selected: selectedDay == ymd, today: ymd == hoje)
                            }
                            .buttonStyle(.press)
                        }
                    }
                }
                HStack(spacing: 14) {
                    RptLegendDot(color: .white.opacity(0.55), title: "Mais gasto")
                    RptLegendDot(color: Theme.green.opacity(0.7), title: "Mais entrou")
                    Spacer()
                }
                .padding(.top, 4)
            }
            .padding(14)
            .surface()

            summary(st, maxOut: maxOut)

            if let d = selectedDay, d.hasPrefix(ym) {
                dayList(d)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        }
        .onChange(of: ym) { _, _ in
            withAnimation(Theme.snappy) { selectedDay = nil }
        }
    }

    private func summary(_ st: [Int: RptDayStat], maxOut: Int) -> some View {
        let totalOut = st.values.reduce(0) { $0 + $1.out }
        let diasComGasto = st.values.filter { $0.out > 0 }.count
        let maior = st.max { $0.value.out < $1.value.out }
        return HStack(spacing: 12) {
            RptStatTile(title: "Média por dia com gasto", value: Fmt.money0(diasComGasto > 0 ? totalOut / diasComGasto : 0), color: .white)
            RptStatTile(title: maior.map { "Maior gasto: dia \($0.key)" } ?? "Maior gasto",
                        value: Fmt.money0(maxOut), color: .white)
        }
    }

    private func dayList(_ d: String) -> some View {
        let lista = store.live(ym).filter { $0.d == d }
        return VStack(alignment: .leading, spacing: 8) {
            Text(Fmt.day(d))
                .font(.app(13, .semibold))
                .foregroundStyle(Theme.text2)
                .padding(.horizontal, 6)
            if lista.isEmpty {
                EmptyState(symbol: "calendar", title: "Nada nesse dia", message: "Nenhum lançamento em \(Fmt.dayShort(d)).")
                    .surface()
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(lista.enumerated()), id: \.element.id) { i, e in
                        if i > 0 { Divider2(inset: 70).padding(.trailing, 14) }
                        Button { nav.open(e) } label: {
                            EntryRow(e: e, cards: store.config.cartoes)
                                .padding(.horizontal, 14)
                        }
                        .buttonStyle(.pressSoft)
                        .contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: 22, style: .continuous))
                        // segurar: as mesmas ações rápidas do Extrato, no menu nativo de vidro
                        .contextMenu {
                            Button { togglePaid(e) } label: {
                                Label(e.paid ? "Marcar como pendente" : (e.kind == .in ? "Marcar como recebido" : "Marcar como pago"),
                                      systemImage: e.paid ? "clock" : "checkmark.circle")
                            }
                            Button { nav.open(e) } label: { Label("Editar", systemImage: "pencil") }
                            Button(role: .destructive) { delete(e) } label: { Label("Apagar", systemImage: "trash") }
                        }
                    }
                }
                .surface()
            }
        }
    }
}

extension RptCalendarSection {
    fileprivate func togglePaid(_ e: Entry) {
        store.togglePaid(e)
        if e.paid {
            nav.show("Marcado como pendente", symbol: "clock.fill", tint: Theme.yellow)
        } else {
            nav.show(e.kind == .in ? "Marcado como recebido" : "Marcado como pago", symbol: "checkmark.circle.fill")
        }
    }

    fileprivate func delete(_ e: Entry) {
        let atual = store.find(e.id) ?? e
        withAnimation(Theme.spring) { store.delete(atual) }
        nav.show("Lançamento apagado", symbol: "trash.fill", tint: Theme.red, action: {
            withAnimation(Theme.spring) { store.restore(atual) }
        })
    }
}

private struct RptDayCell: View {
    let day: Int
    let out: Int
    let inn: Int
    let maxOut: Int
    let selected: Bool
    let today: Bool

    var body: some View {
        let ratio = maxOut > 0 ? Double(out) / Double(maxOut) : 0
        let ganhou = inn > out
        let vazio = out == 0 && inn == 0
        // gasto: branco mais forte quanto maior o gasto do dia; entrada: toque verde discreto
        let fundo: Color = selected ? .white
            : (vazio ? Color.white.opacity(0.03)
               : (ganhou ? Theme.green.opacity(0.16) : Color.white.opacity(0.07 + 0.28 * ratio)))
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        VStack(spacing: 2) {
            Text("\(day)")
                .font(.app(14, today ? .bold : .semibold)).tracking(-0.14)
                .foregroundStyle(selected ? Color.black : .white)
            Text(vazio ? " " : (ganhou ? "+" + rptCompact(inn) : rptCompact(out)))
                .font(.app(9.5, .semibold))
                .foregroundStyle(selected ? Color.black.opacity(0.6) : (ganhou ? Theme.green : Color.white.opacity(0.6)))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 50)
        .background(shape.fill(fundo))
        .overlay(
            shape.strokeBorder(today && !selected ? Color.white.opacity(0.9) : Color.clear, lineWidth: 1.4)
        )
        .contentShape(shape)
        .scaleEffect(selected ? 1.05 : 1)
        .animation(Theme.snappy, value: selected)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibility)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var accessibility: String {
        var t = "Dia \(day)" + (today ? ", hoje" : "")
        if out > 0 { t += ", saiu \(Fmt.money(out))" }
        if inn > 0 { t += ", entrou \(Fmt.money(inn))" }
        return t
    }
}

// MARK: - Formas de pagamento

private struct RptMethodTotal: Identifiable {
    let id: String
    let v: Int
    let n: Int
    let color: Color
}

private struct RptPaymentsSection: View {
    @Environment(Store.self) private var store
    let ym: String

    private var items: [RptMethodTotal] {
        var m: [String: (Int, Int)] = [:]
        for e in store.live(ym) where e.kind == .out {
            let k = e.met.isEmpty ? "Sem forma" : e.met
            let c = m[k] ?? (0, 0)
            m[k] = (c.0 + e.v, c.1 + 1)
        }
        let ordenados = m.sorted { $0.value.0 == $1.value.0 ? $0.key < $1.key : $0.value.0 > $1.value.0 }
        var usadas: Set<String> = []
        var lista: [RptMethodTotal] = []
        for item in ordenados {
            let hex = rptMethodHex(item.key, usadas: usadas)
            usadas.insert(hex)
            lista.append(RptMethodTotal(id: item.key, v: item.value.0, n: item.value.1, color: Color(hex: hex)))
        }
        return lista
    }

    var body: some View {
        let its = items
        let total = its.reduce(0) { $0 + $1.v }
        let cards = store.config.cartoes
        VStack(spacing: 18) {
            if its.isEmpty {
                EmptyState(symbol: "creditcard", title: "Nenhum gasto neste mês", message: "Aqui você vê quanto saiu por Pix, débito, crédito e por cartão.")
                    .surface()
            } else {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Total gasto")
                        .font(.app(13, .semibold))
                        .foregroundStyle(Theme.text2)
                    AmountText(cents: total, size: 34)
                    RptStackedBar(items: its, total: total)
                        .frame(height: 14)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(18)
                .surface()

                VStack(spacing: 0) {
                    ForEach(Array(its.enumerated()), id: \.element.id) { i, it in
                        if i > 0 { Divider2(inset: 50) }
                        RptMethodRow(item: it, total: total, cards: cards)
                    }
                }
                .padding(.horizontal, 14)
                .surface()
            }
        }
    }
}

private struct RptStackedBar: View {
    let items: [RptMethodTotal]
    let total: Int
    var body: some View {
        GeometryReader { g in
            HStack(spacing: 2) {
                ForEach(items) { it in
                    Rectangle()
                        .fill(it.color)
                        .frame(width: max(2, (g.size.width - CGFloat(max(0, items.count - 1)) * 2) * CGFloat(total > 0 ? Double(it.v) / Double(total) : 0)))
                }
            }
            .clipShape(Capsule())
        }
        .animation(Theme.spring, value: total)
    }
}

private struct RptMethodRow: View {
    let item: RptMethodTotal
    let total: Int
    let cards: [Card]
    var body: some View {
        let share = total > 0 ? Double(item.v) / Double(total) : 0
        HStack(spacing: 14) {
            MetIcon(met: item.id, cards: cards, size: 36)
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline) {
                    Text(item.id)
                        .font(.app(16, .semibold)).tracking(-0.16)
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Spacer(minLength: 6)
                    Text(Fmt.money(item.v))
                        .font(.app(15, .semibold)).tracking(-0.15)
                        .foregroundStyle(.white)
                        .contentTransition(.numericText(value: Double(item.v)))
                }
                HStack(spacing: 10) {
                    ProgressBar(value: share, color: item.color, height: 6)
                    Text(rptPercent(item.v, total))
                        .font(.app(12, .semibold))
                        .foregroundStyle(Theme.text2)
                        .frame(width: 40, alignment: .trailing)
                }
                Text("\(item.n) \(item.n == 1 ? "lançamento" : "lançamentos")")
                    .font(.app(12))
                    .foregroundStyle(Theme.text3)
            }
        }
        .padding(.vertical, 12)
    }
}

// MARK: - Ajudantes

private func rptPercent(_ v: Int, _ total: Int) -> String {
    guard total > 0 else { return "0%" }
    let p = Double(v) / Double(total) * 100
    if p > 0 && p < 1 { return "<1%" }
    return "\(Int(p.rounded()))%"
}

private func rptLimitColor(_ uso: Double) -> Color {
    uso >= 1 ? Theme.red : (uso >= 0.8 ? Theme.yellow : Theme.green)
}

/// Valor curtinho para caber no quadradinho do calendário: 38, 1,2k
private func rptCompact(_ c: Int) -> String {
    let v = Double(c) / 100
    if v >= 1000 {
        let s = String(format: "%.1f", v / 1000).replacingOccurrences(of: ".", with: ",").replacingOccurrences(of: ",0", with: "")
        return s + "k"
    }
    return "\(Int(v.rounded()))"
}

/// Tons suaves (mesma família das categorias) para as formas de pagamento
private let rptSoftPalette = ["#8FA2F7", "#7CCFB5", "#EDB47E", "#BC9BF2", "#EE8C86", "#85BDE3", "#DCC774", "#A9C68F", "#E9A1C0", "#9FAABA", "#8ACB9E", "#CFA58A"]

/// Cor de "Saiu" nos gráficos: branco suave (gasto não é vermelho)
private let rptSaiu = Color.white.opacity(0.35)

/// Cor estável por forma de pagamento (sempre a mesma no mesmo nome), sem repetir dentro do mês
private func rptMethodHex(_ met: String, usadas: Set<String>) -> String {
    let preferida: Int
    switch met {
    case "Pix": preferida = 1
    case "Débito", "Debit": preferida = 0
    case "Crédito", "Credit": preferida = 3
    case "Dinheiro", "Cash": preferida = 7
    case "Boleto", "Check": preferida = 6
    case "Transferência", "Transfer": preferida = 5
    case "Sem forma": preferida = 9
    default:
        var h: UInt32 = 5381
        for u in met.unicodeScalars { h = (h &* 33) ^ u.value }
        preferida = Int(h % UInt32(rptSoftPalette.count))
    }
    for i in 0..<rptSoftPalette.count {
        let hex = rptSoftPalette[(preferida + i) % rptSoftPalette.count]
        if !usadas.contains(hex) { return hex }
    }
    return rptSoftPalette[preferida]
}
