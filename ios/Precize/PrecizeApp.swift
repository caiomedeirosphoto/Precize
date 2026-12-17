import SwiftUI

@main
struct PrecizeApp: App {
    @State private var store = Store(demo: Demo.isOn)
    @State private var nav = Nav()


    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .environment(nav)
                .preferredColorScheme(.dark)
                .font(.app(16))
                .tint(Theme.green)
                .toggleStyle(SoftToggleStyle())
                .task {
                    await store.bootstrap()
                    if Demo.isOn && Demo.screen == "login" { store.session = nil }
                }
        }
    }
}
