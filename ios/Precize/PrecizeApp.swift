import SwiftUI

@main
struct PrecizeApp: App {
    @State private var store = Store(demo: Demo.isOn)
    @State private var nav = Nav()

    init() { Mont.applyAppearance() }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .environment(nav)
                .preferredColorScheme(.dark)
                .font(.mont(16))
                .tint(Theme.green)
                .task {
                    await store.bootstrap()
                    if Demo.isOn && Demo.screen == "login" { store.session = nil }
                }
        }
    }
}
