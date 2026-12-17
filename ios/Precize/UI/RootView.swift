import SwiftUI

/// Decide o que mostrar: abertura, login ou o app
struct RootView: View {
    @Environment(Store.self) private var store

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()
            if !store.ready {
                SplashView().transition(.opacity)
            } else if store.session == nil {
                LoginView().transition(.opacity.combined(with: .scale(scale: 1.04)))
            } else {
                MainTabs().transition(.opacity.combined(with: .scale(scale: 0.98)))
            }
        }
        .animation(.smooth(duration: 0.45), value: store.ready)
        .animation(.smooth(duration: 0.45), value: store.session == nil)
    }
}

struct SplashView: View {
    var body: some View {
        ZStack {
            ScreenBackground()
            EmblemView(size: 120, glow: true, animate: false)
        }
    }
}

/// As abas do app com a barra de vidro do iOS e o botão "+" separado
struct MainTabs: View {
    @Environment(Store.self) private var store
    @Environment(Nav.self) private var nav
    @Environment(\.scenePhase) private var phase
    @Namespace private var zoom

    private var selection: Binding<AppTab> {
        Binding(
            get: { nav.tab },
            set: { novo in
                if novo == .add { nav.openLaunch(.out) } else { nav.tab = novo }
            }
        )
    }

    /// iOS 27: o "+" vira a aba de destaque de verdade (separada à direita, com estilo próprio).
    /// No iOS 26 usa o lugar da busca, que fica no mesmo canto.
    private var addRole: TabRole {
        #if compiler(>=6.4)
        if #available(iOS 27, *) { return .prominent }
        #endif
        return .search
    }

    private func tabLabel(_ title: String, _ symbol: String, _ tab: AppTab) -> some View {
        Label(title, systemImage: symbol)
            .environment(\.symbolVariants, nav.tab == tab ? .fill : .none)
    }

    var body: some View {
        @Bindable var nav = nav
        TabView(selection: selection) {
            Tab(value: AppTab.home) { HomeView().tint(Theme.green) } label: { tabLabel("Início", "house", .home) }
            Tab(value: AppTab.extrato) { StatementView().tint(Theme.green) } label: { tabLabel("Extrato", "list.bullet.rectangle.portrait", .extrato) }
            Tab(value: AppTab.relatorios) { ReportsView().tint(Theme.green) } label: { tabLabel("Relatórios", "chart.pie", .relatorios) }
            Tab(value: AppTab.planejar) { PlanView().tint(Theme.green) } label: { tabLabel("Planejar", "target", .planejar) }
            Tab("Lançar", systemImage: "plus", value: AppTab.add, role: addRole) { Color.clear }
        }
        .environment(\.zoomNS, zoom)
        // aba escolhida em branco (ícone cheio); as outras com o ícone vazado
        .tint(.white)
        // a barra fica sempre inteira: sem encolher e demorar para voltar
        .tabBarMinimizeBehavior(.never)
        .sensoryFeedback(.selection, trigger: nav.tab)
        .fullScreenCover(item: $nav.launch) { req in
            LaunchView(kind: req.kind).tint(Theme.green).toggleStyle(SoftToggleStyle())
        }
        .sheet(item: $nav.editing) { e in
            EntryDetailView(entry: e)
                .tint(Theme.green)
                .toggleStyle(SoftToggleStyle())
                .zoomTransition(nav.zoomSource, in: zoom)
        }
        .sheet(isPresented: $nav.showProfile) {
            ProfileView().tint(Theme.green).toggleStyle(SoftToggleStyle())
        }
        .sheet(isPresented: $nav.showSaldo) {
            SaldoSheet()
                .tint(Theme.green)
                .presentationDetents([.medium, .large])
                .zoomTransition(nav.saldoSource, in: zoom)
        }
        .overlay(alignment: .top) { ToastView() }
        .onChange(of: phase) { _, p in
            if p == .active { Task { await store.pull() }; Task { await store.syncName() } }
            if p == .background { store.flushNow() }
        }
        .task {
            // sem "ouvinte" em tempo real pelo REST: confere a nuvem de tempos em tempos enquanto o app está aberto
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 60_000_000_000)
                if phase == .active { await store.pull(full: false) }
            }
        }
        .task { await DemoDirector.run(store: store, nav: nav) }
    }
}

/// Abre a tela pedida pelas capturas automáticas (-demo 1 -screen X)
enum DemoDirector {
    @MainActor
    static func run(store: Store, nav: Nav) async {
        guard Demo.isOn else { return }
        let s = Demo.screen
        try? await Task.sleep(nanoseconds: 350_000_000)
        switch s {
        case "extrato": nav.tab = .extrato
        case "entry":
            nav.tab = .extrato
            try? await Task.sleep(nanoseconds: 1_200_000_000)
            if let e = store.recentes(3).first { nav.open(e) }
        case "relatorios", "rel-mes", "rel-cal", "rel-pag": nav.tab = .relatorios
        case "planejar": nav.tab = .planejar; nav.planSection = .limites
        case "plan-cartoes": nav.tab = .planejar; nav.planSection = .cartoes
        case "plan-fixas": nav.tab = .planejar; nav.planSection = .fixas
        case "plan-metas": nav.tab = .planejar; nav.planSection = .metas
        case "perfil": nav.showProfile = true
        case "saldo": nav.openSaldo()
        case "lancar", "lancar2", "cats", "detalhes", "registrado": nav.openLaunch(.out)
        case "toast":
            nav.show("Saída de R$ 38,90", action: {})
        case "tour":
            let passos: [(Double, () -> Void)] = [
                (1.4, { nav.tab = .extrato }),
                (1.6, { nav.tab = .relatorios }),
                (1.6, { nav.tab = .planejar }),
                (1.6, { nav.tab = .home }),
                (1.2, { nav.openLaunch(.out) }),
                (2.6, { nav.launch = nil }),
                (1.4, { nav.showProfile = true }),
                (2.0, { nav.showProfile = false }),
                (1.2, { nav.show("Saída de R$ 38,90", action: {}) })
            ]
            for (espera, passo) in passos {
                try? await Task.sleep(nanoseconds: UInt64(espera * 1_000_000_000))
                withAnimation(Theme.spring) { passo() }
            }
        default: break
        }
    }
}

/// Aviso no topo (estilo ilha dinâmica), com "Desfazer" quando dá
struct ToastView: View {
    @Environment(Nav.self) private var nav
    @State private var drag: CGFloat = 0

    var body: some View {
        ZStack {
            if let t = nav.toast {
                HStack(spacing: 10) {
                    Image(systemName: t.symbol)
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(t.tint)
                        .symbolEffect(.bounce, value: t.id)
                    Text(t.text)
                        .font(.app(15, .semibold)).tracking(-0.15)
                        .foregroundStyle(.white)
                        .lineLimit(2)
                    if let action = t.action {
                        Spacer(minLength: 4)
                        Button {
                            action()
                            nav.hideToast()
                        } label: {
                            Text(t.actionLabel)
                                .font(.app(14, .bold)).tracking(-0.14)
                                .foregroundStyle(.black)
                                .padding(.horizontal, 12)
                                .frame(height: 30)
                                .background(Capsule().fill(Color.white))
                        }
                        .buttonStyle(.press)
                    }
                }
                .padding(.leading, 16)
                .padding(.trailing, t.action == nil ? 18 : 7)
                .frame(minHeight: 46)
                .glassCapsule()
                .padding(.horizontal, 16)
                .offset(y: min(0, drag))
                .gesture(
                    DragGesture()
                        .onChanged { drag = $0.translation.height }
                        .onEnded { v in
                            if v.translation.height < -20 { nav.hideToast() }
                            withAnimation(Theme.spring) { drag = 0 }
                        }
                )
                .transition(.move(edge: .top).combined(with: .opacity).combined(with: .scale(scale: 0.85, anchor: .top)))
                .id(t.id)
                .sensoryFeedback(.success, trigger: t.id)
            }
        }
        .padding(.top, 4)
        .animation(Theme.bouncy, value: nav.toast)
    }
}
