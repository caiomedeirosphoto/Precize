import SwiftUI

// MARK: - Emblema 3D do Precize

/// Logo 3D vivo: flutua, balança em 3D (eixos com períodos diferentes), o brilho respira
/// e dá um pulinho quando `pulse` muda. Tudo em animações implícitas (Core Animation),
/// sem relógio por quadro. Pausa com Reduzir Movimento e com Modo de Pouca Energia.
struct EmblemView: View {
    var size: CGFloat = 150
    var glow = true
    var animate = true
    /// Mude este número para o logo dar um pulinho (ex.: a cada dígito digitado)
    var pulse: Int = 0
    /// some descendo e girando (ex.: ao fechar a tela de lançar)
    var leaving = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var floatUp = false
    @State private var swayY = false
    @State private var swayX = false
    @State private var breathe = false
    @State private var sheen = false
    @State private var started = false
    /// entrada: sobe girando em 3D até o lugar
    @State private var appeared = false

    private var still: Bool {
        !animate || reduceMotion || ProcessInfo.processInfo.isLowPowerModeEnabled
    }

    var body: some View {
        ZStack {
            if glow {
                // halo da marca, bem suave (gradiente já é macio, sem blur)
                Circle()
                    // halo macio: vários degraus de opacidade (sem borda dura, sem blur pesado)
                    .fill(RadialGradient(stops: [
                        .init(color: Theme.green.opacity(0.30), location: 0),
                        .init(color: Theme.green.opacity(0.19), location: 0.22),
                        .init(color: Theme.green.opacity(0.09), location: 0.46),
                        .init(color: Theme.green.opacity(0.03), location: 0.72),
                        .init(color: Theme.green.opacity(0), location: 1)
                    ], center: .center, startRadius: 0, endRadius: size * 0.95))
                    .frame(width: size * 1.9, height: size * 1.9)
                    .scaleEffect(breathe ? 1.04 : 0.96)
                    .opacity(appeared ? (breathe ? 1 : 0.82) : 0)
                    .scaleEffect(appeared && !leaving ? 1 : 0.5)
            }
            logo
                .shadow(color: .black.opacity(0.45), radius: 14, y: 14)
                .rotation3DEffect(.degrees(swayY ? 20 : -20), axis: (x: 0, y: 1, z: 0), perspective: 0.55)
                .rotation3DEffect(.degrees(swayX ? 6 : -6), axis: (x: 1, y: 0, z: 0), perspective: 0.55)
                .keyframeAnimator(initialValue: EmblemHop(), trigger: still ? 0 : pulse) { content, v in
                    content
                        .scaleEffect(v.scale)
                        .offset(y: v.lift)
                } keyframes: { _ in
                    KeyframeTrack(\.scale) {
                        SpringKeyframe(1.07, duration: 0.12, spring: .snappy)
                        SpringKeyframe(1.0, duration: 0.42, spring: .bouncy)
                    }
                    KeyframeTrack(\.lift) {
                        CubicKeyframe(-7, duration: 0.12)
                        SpringKeyframe(0, duration: 0.46, spring: .bouncy)
                    }
                }
                .offset(y: floatUp ? -5 : 5)
                // entrada (sobe girando) e saída (desce girando)
                .rotation3DEffect(.degrees(leaving ? 200 : (appeared ? 0 : -240)), axis: (x: 0, y: 1, z: 0), perspective: 0.5)
                .scaleEffect(leaving ? 0.45 : (appeared ? 1 : 0.4))
                .offset(y: leaving ? size * 0.75 : (appeared ? 0 : size * 0.6))
                .opacity(leaving ? 0 : (appeared ? 1 : 0))
        }
        .onAppear {
            if animate && !reduceMotion {
                withAnimation(.spring(response: 0.78, dampingFraction: 0.72).delay(0.06)) { appeared = true }
            } else {
                appeared = true
            }
            start()
        }
        .accessibilityHidden(true)
    }

    /// A imagem com um reflexo de luz que passa devagar (dá volume)
    private var logo: some View {
        Image("Emblem")
            .resizable()
            .interpolation(.high)
            .scaledToFit()
            .frame(width: size, height: size)
            .overlay {
                LinearGradient(colors: [.white.opacity(0), .white.opacity(0.22), .white.opacity(0)],
                               startPoint: .leading, endPoint: .trailing)
                    .frame(width: size * 0.7, height: size)
                    .rotationEffect(.degrees(18))
                    .offset(x: sheen ? size * 0.45 : -size * 0.45)
                    .blendMode(.plusLighter)
                    .mask {
                        Image("Emblem")
                            .resizable()
                            .scaledToFit()
                            .frame(width: size, height: size)
                    }
                    .allowsHitTesting(false)
                    .opacity(still ? 0 : 1)
            }
    }

    private func start() {
        guard !started, !still else { return }
        started = true
        // fora da transação de aparecer (senão a repetição "pega" o layout da tela);
        // períodos diferentes: o movimento nunca se repete igual
        Task { @MainActor in
            withAnimation(.easeInOut(duration: 2.8).repeatForever(autoreverses: true)) { floatUp = true }
            withAnimation(.easeInOut(duration: 4.6).repeatForever(autoreverses: true)) { swayY = true }
            withAnimation(.easeInOut(duration: 3.4).repeatForever(autoreverses: true)) { swayX = true }
            withAnimation(.easeInOut(duration: 2.2).repeatForever(autoreverses: true)) { breathe = true }
            withAnimation(.easeInOut(duration: 4.6).repeatForever(autoreverses: true)) { sheen = true }
        }
    }
}

/// Valores do pulinho do emblema
struct EmblemHop: Sendable {
    var scale: CGFloat = 1
    var lift: CGFloat = 0
}

/// Partículas discretas em volta do emblema (no máximo 24, até 30 quadros por segundo).
/// Paradas com Reduzir Movimento e com Modo de Pouca Energia.
struct Particles: View {
    var count = 24
    var spread: CGFloat = 150
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let n = min(count, 24)
        let paused = reduceMotion || ProcessInfo.processInfo.isLowPowerModeEnabled
        TimelineView(.animation(minimumInterval: 1 / 30, paused: paused)) { tl in
            Canvas { ctx, size in
                let t = tl.date.timeIntervalSinceReferenceDate
                let c = CGPoint(x: size.width / 2, y: size.height / 2)
                for i in 0..<n {
                    let seed = Double(i) * 12.9898
                    let a = seed.truncatingRemainder(dividingBy: 6.283) + t * (0.045 + Double(i % 5) * 0.01)
                    let r = spread * (0.38 + (sin(seed) * 0.5 + 0.5) * 0.8)
                    let x = c.x + cos(a) * r * 1.25
                    let y = c.y + sin(a) * r * 0.78 + sin(t * 0.7 + seed) * 5
                    let s = 1.1 + Double(i % 4) * 0.6
                    let o = 0.18 + 0.6 * (sin(t * 1.3 + seed) * 0.5 + 0.5)
                    ctx.opacity = o
                    let color: Color = i % 3 == 0 ? Theme.green2 : .white
                    ctx.fill(Path(ellipseIn: CGRect(x: x, y: y, width: s, height: s)), with: .color(color))
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
