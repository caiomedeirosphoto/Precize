import SwiftUI

// MARK: - Emblema 3D do Precize

struct EmblemView: View {
    var size: CGFloat = 150
    var glow = true
    var animate = true
    @State private var t = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            if glow {
                Circle()
                    .fill(RadialGradient(colors: [Theme.green.opacity(0.55), Theme.green.opacity(0.0)], center: .center, startRadius: 0, endRadius: size * 0.75))
                    .frame(width: size * 1.6, height: size * 1.6)
                    .blur(radius: 20)
                    .scaleEffect(t ? 1.06 : 0.94)
                    .opacity(t ? 0.95 : 0.7)
            }
            Image("Emblem")
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .frame(width: size, height: size)
                .shadow(color: Theme.green.opacity(glow ? 0.55 : 0), radius: 18)
                .shadow(color: .black.opacity(0.5), radius: 16, y: 18)
                .rotation3DEffect(.degrees(t ? -14 : -22), axis: (x: 0.2, y: 1, z: 0), perspective: 0.6)
                .offset(y: t ? -4 : 4)
        }
        .onAppear {
            guard animate, !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 3.2).repeatForever(autoreverses: true)) { t = true }
        }
        .accessibilityHidden(true)
    }
}

/// Partículas verdes brilhando em volta do emblema
struct Particles: View {
    var count = 46
    var spread: CGFloat = 150
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion)) { tl in
            Canvas { ctx, size in
                let t = tl.date.timeIntervalSinceReferenceDate
                let c = CGPoint(x: size.width / 2, y: size.height / 2)
                for i in 0..<count {
                    let seed = Double(i) * 12.9898
                    let a = (seed.truncatingRemainder(dividingBy: 6.283)) + t * (0.05 + Double(i % 5) * 0.012)
                    let r = spread * (0.35 + (sin(seed) * 0.5 + 0.5) * 0.85)
                    let x = c.x + cos(a) * r * 1.25
                    let y = c.y + sin(a) * r * 0.8 + sin(t * 0.8 + seed) * 6
                    let s = 1.2 + Double(i % 4) * 0.7
                    let o = 0.25 + 0.75 * (sin(t * 1.6 + seed) * 0.5 + 0.5)
                    ctx.opacity = o
                    ctx.fill(Path(ellipseIn: CGRect(x: x, y: y, width: s, height: s)), with: .color(Theme.green2))
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
