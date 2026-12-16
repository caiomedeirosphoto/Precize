import SwiftUI

@main
struct PrecizeApp: App {
    @State private var store = Store(demo: true)
    @State private var nav = Nav()
    var body: some Scene {
        WindowGroup {
            Gallery()
                .environment(store)
                .environment(nav)
                .preferredColorScheme(.dark)
                .task { await store.bootstrap() }
        }
    }
}

/// Vitrine temporária dos componentes (só para validar a compilação)
struct Gallery: View {
    @Environment(Store.self) private var store
    @State private var kind: Kind = .out
    @State private var ym = Clock.ymNow()
    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                EmblemView(size: 120)
                AmountText(cents: store.saldoAtual, size: 44)
                SegmentedPill(options: [(Kind.out, "Saída"), (Kind.in, "Entrada")], selection: $kind)
                MonthSwitcher(ym: $ym)
                TotalsStrip(t: store.totals(ym))
                RowGroup {
                    ForEach(store.recentes(6)) { e in
                        EntryRow(e: e)
                        Divider2()
                    }
                }
                HStack { Chip(text: "Tudo", selected: true) {}; Chip(text: "Saídas") {} }
                ProgressBar(value: 0.6)
                Ring(value: 0.7).frame(width: 60, height: 60)
                PrimaryButton(title: "Lançar gasto") {}
                GlassIconButton(symbol: "xmark") {}
                EmptyState(symbol: "tray", title: "Nada por aqui")
            }
            .padding(20)
        }
        .background(ScreenBackground())
    }
}
