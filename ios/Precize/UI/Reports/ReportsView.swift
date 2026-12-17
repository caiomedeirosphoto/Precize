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
    @State private var section: RptSection = RptSection.initial

    var body: some View {
        @Bindable var nav = nav
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    MonthSwitcher(ym: $nav.relatoriosYM)
                        .padding(.top, 4)
                    SegmentedPill(options: RptSection.allCases.map { ($0, $0.rawValue) }, selection: $section)
                    sectionContent
                }
                .padding(.horizontal, Theme.pad)
                .padding(.bottom, 24)
                .animation(Theme.spring, value: section)
            }
            .scrollIndicators(.hidden)
            .background(ScreenBackground())
            .navigationTitle("Relatórios")
            .navigationBarTitleDisplayMode(.large)
            .shrinkingNavBar()
            .refreshable { await store.pull() }
        }
    }

    @ViewBuilder
    private var sectionContent: some View {
        switch section {
        case .categorias:
            RptCategoriesSection(ym: nav.relatoriosYM)
                .transition(.opacity.combined(with: .scale(scale: 0.98)))
        case .mesAMes:
            RptMonthlySection(ym: nav.relatoriosYM)
                .transition(.opacity.combined(with: .scale(scale: 0.98)))
        case .calendario:
            RptCalendarSection(ym: nav.relatoriosYM)
                .transition(.opacity.combined(with: .scale(scale: 0.98)))
        case .pagamentos:
            RptPaymentsSection(ym: nav.relatoriosYM)
                .transition(.opacity.combined(with: .scale(scale: 0.98)))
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
            SegmentedPill(options: [(Kind.out, "Saídas"), (Kind.in, "Entradas")], selection: $kind, height: 36)
                .frame(maxWidth: 240)
            if totals.isEmpty {
                EmptyState(symbol: "chart.pie", title: kind == .out ? "Nenhum gasto neste mês" : "Nenhuma entrada neste mês",
                           message: "Os lançamentos de \(Fmt.monthTitle(ym).lowercased()) aparecem aqui, separados por categoria.")
                    .surface(22)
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
            }
        }
        .sensoryFeedback(.selection, trigger: lockedCat)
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

            centerLabel
                .frame(width: 150)
                .onTapGesture {
                    withAnimation(Theme.snappy) { lockedCat = nil }
                }
        }
        .padding(.vertical, 20)
        .padding(.horizontal, 16)
        .surface(26)
    }

    @ViewBuilder
    private var centerLabel: some View {
        if let c = lockedCat, let t = totals.first(where: { $0.cat == c }) {
            VStack(spacing: 4) {
                CatIcon(cat: c, size: 30)
                Text(c)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.text2)
                    .lineLimit(1)
                Text(Fmt.money(t.v))
                    .font(.system(size: 18, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .contentTransition(.numericText(value: Double(t.v)))
                Text(rptPercent(t.v, total))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Cats.color(c))
            }
            .transition(.opacity.combined(with: .scale(scale: 0.9)))
        } else {
            VStack(spacing: 4) {
                Text(kind == .out ? "Total gasto" : "Total recebido")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.text2)
                AmountText(cents: total, size: 26, color: kind == .in ? Theme.green : .white)
                Text("\(totals.count) \(totals.count == 1 ? "categoria" : "categorias")")
                    .font(.system(size: 12, weight: .medium))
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
        .surface(22)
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
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Spacer(minLength: 6)
                    Text(Fmt.money(item.v))
                        .font(.system(size: 15, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(.white)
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
                    .font(.system(size: 12, weight: .medium))
                } else {
                    HStack(spacing: 10) {
                        ProgressBar(value: share, color: Cats.color(item.cat), height: 6)
                        Text(rptPercent(item.v, total))
                            .font(.system(size: 12, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(Theme.text2)
                            .frame(width: 40, alignment: .trailing)
                    }
                    Text("\(item.n) \(item.n == 1 ? "lançamento" : "lançamentos")")
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.text3)
                }
            }
        }
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Cats.color(item.cat).opacity(selected ? 0.12 : 0))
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
                    RptLegendDot(color: Theme.red, title: "Saiu")
                    Spacer()
                    Text("Últimos 6 meses")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Theme.text3)
                }
                chart
            }
            .padding(18)
            .surface(26)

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
            .surface(22)
        }
    }

    private var chart: some View {
        Chart(bars) { b in
            BarMark(x: .value("Mês", b.label), y: .value("Valor", b.v), width: .ratio(0.7))
                .position(by: .value("Tipo", b.tipo))
                .foregroundStyle(b.tipo == "Entrou" ? Theme.green : Theme.red.opacity(0.9))
                .cornerRadius(5)
        }
        .chartLegend(.hidden)
        .chartYAxis {
            AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { value in
                AxisGridLine().foregroundStyle(Color.white.opacity(0.08))
                AxisValueLabel {
                    if let d = value.as(Double.self) {
                        Text(Fmt.short(Int(d * 100)))
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(Theme.text3)
                    }
                }
            }
        }
        .chartXAxis {
            AxisMarks { _ in
                AxisValueLabel()
                    .font(.system(size: 12, weight: .semibold))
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
                .font(.system(size: 13, weight: .semibold))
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
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Theme.text2)
            Text(value)
                .font(.system(size: 18, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .surface(20)
    }
}

private struct RptMonthLine: View {
    let row: RptMonthRow
    let current: Bool
    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(Fmt.monthTitle(row.id))
                    .font(.system(size: 16, weight: current ? .bold : .semibold))
                    .foregroundStyle(.white)
                Text("Entrou \(Fmt.money0(row.entrou)) · Saiu \(Fmt.money0(row.saiu))")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.text2)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            Spacer(minLength: 8)
            Text((row.net > 0 ? "+" : (row.net < 0 ? "−" : "")) + Fmt.money(abs(row.net)))
                .font(.system(size: 15, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(row.net >= 0 ? Theme.green : Theme.red)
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
                            .font(.system(size: 12, weight: .semibold))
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
                    RptLegendDot(color: Theme.red, title: "Mais gasto")
                    RptLegendDot(color: Theme.green, title: "Mais entrou")
                    Spacer()
                }
                .padding(.top, 4)
            }
            .padding(14)
            .surface(26)
            .sensoryFeedback(.selection, trigger: selectedDay)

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
                        value: Fmt.money0(maxOut), color: maxOut > 0 ? Theme.red : .white)
        }
    }

    private func dayList(_ d: String) -> some View {
        let lista = store.live(ym).filter { $0.d == d }
        return VStack(alignment: .leading, spacing: 8) {
            Text(Fmt.day(d))
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.text2)
                .padding(.horizontal, 6)
            if lista.isEmpty {
                EmptyState(symbol: "calendar", title: "Nada nesse dia", message: "Nenhum lançamento em \(Fmt.dayShort(d)).")
                    .surface(22)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(lista.enumerated()), id: \.element.id) { i, e in
                        if i > 0 { Divider2() }
                        Button { nav.open(e) } label: {
                            EntryRow(e: e, cards: store.config.cartoes)
                        }
                        .buttonStyle(.pressSoft)
                    }
                }
                .padding(.horizontal, 14)
                .surface(22)
            }
        }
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
        let tint: Color = ganhou ? Theme.green : Theme.red
        let forca: Double = ganhou ? 0.32 : (out > 0 ? 0.12 + 0.55 * ratio : 0)
        let vazio = out == 0 && inn == 0
        VStack(spacing: 2) {
            Text("\(day)")
                .font(.system(size: 14, weight: today ? .bold : .semibold))
                .foregroundStyle(today ? Theme.green2 : .white)
            Text(vazio ? " " : (ganhou ? "+" + rptCompact(inn) : rptCompact(out)))
                .font(.system(size: 9.5, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(.white.opacity(0.75))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 50)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(vazio ? Theme.s2 : tint.opacity(forca))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(selected ? Color.white : (today ? Theme.green : Theme.line), lineWidth: selected ? 1.6 : (today ? 1.2 : 0.6))
        )
        .scaleEffect(selected ? 1.06 : 1)
        .animation(Theme.snappy, value: selected)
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
        let cards = store.config.cartoes
        var m: [String: (Int, Int)] = [:]
        for e in store.live(ym) where e.kind == .out {
            let k = e.met.isEmpty ? "Sem forma" : e.met
            let c = m[k] ?? (0, 0)
            m[k] = (c.0 + e.v, c.1 + 1)
        }
        return m.map { k, v in
            RptMethodTotal(id: k, v: v.0, n: v.1, color: rptMethodColor(k, cards))
        }
        .sorted { $0.v > $1.v }
    }

    var body: some View {
        let its = items
        let total = its.reduce(0) { $0 + $1.v }
        let cards = store.config.cartoes
        VStack(spacing: 18) {
            if its.isEmpty {
                EmptyState(symbol: "creditcard", title: "Nenhum gasto neste mês", message: "Aqui você vê quanto saiu por Pix, débito, crédito e por cartão.")
                    .surface(22)
            } else {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Total gasto")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Theme.text2)
                    AmountText(cents: total, size: 34)
                    RptStackedBar(items: its, total: total)
                        .frame(height: 14)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(18)
                .surface(26)

                VStack(spacing: 0) {
                    ForEach(Array(its.enumerated()), id: \.element.id) { i, it in
                        if i > 0 { Divider2(inset: 50) }
                        RptMethodRow(item: it, total: total, cards: cards)
                    }
                }
                .padding(.horizontal, 14)
                .surface(22)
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
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Spacer(minLength: 6)
                    Text(Fmt.money(item.v))
                        .font(.system(size: 15, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                }
                HStack(spacing: 10) {
                    ProgressBar(value: share, color: item.color, height: 6)
                    Text(rptPercent(item.v, total))
                        .font(.system(size: 12, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(Theme.text2)
                        .frame(width: 40, alignment: .trailing)
                }
                Text("\(item.n) \(item.n == 1 ? "lançamento" : "lançamentos")")
                    .font(.system(size: 12))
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

private func rptMethodColor(_ met: String, _ cards: [Card]) -> Color {
    if let c = cards.first(where: { $0.nome == met }) { return Color(hex: c.cor) }
    switch met {
    case "Pix": return Color(hex: "#22C3B5")
    case "Débito", "Debit": return Color(hex: "#5B7CFA")
    case "Crédito", "Credit": return Color(hex: "#9B6BFF")
    case "Dinheiro", "Cash": return Color(hex: "#2FD889")
    case "Boleto", "Check": return Color(hex: "#F5B83D")
    case "Transferência", "Transfer": return Color(hex: "#3B9BFF")
    default: return Color(hex: "#8E8E93")
    }
}
