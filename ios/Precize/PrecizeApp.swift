import SwiftUI

@main
struct PrecizeApp: App {
    var body: some Scene {
        WindowGroup {
            ZStack {
                Color(red: 6/255, green: 8/255, blue: 10/255).ignoresSafeArea()
                VStack(spacing: 16) {
                    Image("Emblem").resizable().frame(width: 160, height: 160)
                    Text("Precize").font(.largeTitle.bold()).foregroundStyle(.white)
                }
            }
        }
    }
}
