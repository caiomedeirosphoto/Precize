import SwiftUI

/// Tela "Registrado": anel que se desenha com mola, check desenhado logo depois, pulso leve,
/// estouro curto de partículas, valor contando e as opções de lançar outro ou desfazer.
/// Fecha sozinha em ~1,4 s se a pessoa não tocar em nada.
struct LaunchDone: View {
    let outcome: LaunchOutcome
    let onAnother: () -> Void
    let onUndo: () -> Void
    let onClose: () -> Void
    /// onde estava o logo na tela de lançar (ele voa daí até o centro, cresce e vira o check)
    var heroFrom: CGRect = .zero

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var ring = false
    @State private var check = false
    @State private var ripple = false
    @State private var burst = false
    @State private var pop = 0
    @State private var touched = false
    @State private var showText = false
    @State private var shownCents = 0

    // logo "herói": voa até o centro girando, encolhe um tiquinho e estoura no check
    @State private var badgeCenter: CGPoint = .zero
    @State private var heroReady = false
    @State private var heroIn = false
    @State private var heroSquash = false
    @State private var heroPop = false
    @State private var flashOpacity = 0.0
    @State private var flashScale: CGFloat = 0.3
    @State private var popTick = 0

    private let heroSize: CGFloat = 118
    private var usesHero: Bool { !reduceMotion && heroFrom != .zero }
    /// o EmblemView mede 1,9× o logo (por causa do halo)
    private var heroStartScale: CGFloat { max(0.3, (heroFrom.width / 1.9) / heroSize) }
    private var heroStartOffset: CGSize {
        guard badgeCenter != .zero else { return .zero }
        return CGSize(width: heroFrom.midX - badgeCenter.x, height: heroFrom.midY - badgeCenter.y)
    }

    init(outcome: LaunchOutcome, onAnother: @escaping () -> Void, onUndo: @escaping () -> Void, onClose: @escaping () -> Void,
         heroFrom: CGRect = .zero) {
        self.outcome = outcome
        self.onAnother = onAnother
        self.onUndo = onUndo
        self.onClose = onClose
        self.heroFrom = heroFrom
    }

    var body: some View {
        VStack(spacing: 0) {
            topBar
                .padding(.horizontal, 16)
                .padding(.top, 6)
            Spacer(minLength: 10)
            badge
            texts
                .padding(.top, 28)
                .opacity(showText ? 1 : 0)
                .offset(y: showText ? 0 : 12)
            Spacer(minLength: 10)
            buttons
                .padding(.horizontal, Theme.pad)
                .padding(.bottom, 8)
                .opacity(showText ? 1 : 0)
                .offset(y: showText ? 0 : 10)
        }
        .contentShape(Rectangle())
        .simultaneousGesture(TapGesture().onEnded { touched = true })
        .simultaneousGesture(DragGesture(minimumDistance: 8).onChanged { _ in touched = true })
        .sensoryFeedback(.success, trigger: check)
        .sensoryFeedback(.impact(weight: .medium, intensity: 0.8), trigger: popTick)
        .task { await run() }
    }

    // MARK: sequência

    private func run() async {
        if usesHero {
            await heroSequence()
        } else if reduceMotion {
            withAnimation(.easeOut(duration: 0.25)) {
                ring = true
                check = true
                showText = true
                shownCents = outcome.total
            }
        } else {
            // 1) anel se desenha com mola
            withAnimation(.spring(response: 0.55, dampingFraction: 0.9)) { ring = true }
            withAnimation(Theme.spring.delay(0.16)) { showText = true }
            withAnimation(.spring(response: 0.6, dampingFraction: 0.9).delay(0.12)) { shownCents = outcome.total }
            // 2) check desenhado depois, com pulso e estouro de partículas
            try? await Task.sleep(for: .milliseconds(300))
            withAnimation(.easeOut(duration: 0.26)) { check = true }
            withAnimation(.easeOut(duration: 0.8)) { ripple = true }
            pop += 1
            burst = true
        }
        // fecha sozinha ~1,4 s depois de aparecer (exceto na captura "registrado")
        try? await Task.sleep(for: .milliseconds(reduceMotion ? 1400 : 1100))
        burst = false
        guard !Task.isCancelled else { return }
        if !touched && !(Demo.isOn && Demo.screen == "registrado") { onClose() }
    }

    /// Logo vem para o meio girando, cresce, dá uma encolhidinha e "pum": vira o check
    private func heroSequence() async {
        // espera a tela medir onde fica o centro
        for _ in 0..<8 where badgeCenter == .zero { try? await Task.sleep(for: .milliseconds(16)) }
        heroReady = true
        try? await Task.sleep(for: .milliseconds(16))
        withAnimation(.spring(response: 0.46, dampingFraction: 0.8)) { heroIn = true }
        try? await Task.sleep(for: .milliseconds(390))
        withAnimation(.easeInOut(duration: 0.09)) { heroSquash = true }
        try? await Task.sleep(for: .milliseconds(90))
        // pum
        popTick += 1
        withAnimation(.easeOut(duration: 0.3)) { heroPop = true }
        flashScale = 0.35
        flashOpacity = 0.9
        withAnimation(.easeOut(duration: 0.5)) {
            flashScale = 2.4
            flashOpacity = 0
        }
        pop += 1
        burst = true
        withAnimation(.spring(response: 0.5, dampingFraction: 0.82)) { ring = true }
        withAnimation(Theme.spring.delay(0.1)) { showText = true }
        withAnimation(.spring(response: 0.6, dampingFraction: 0.9).delay(0.1)) { shownCents = outcome.total }
        try? await Task.sleep(for: .milliseconds(130))
        withAnimation(.easeOut(duration: 0.24)) { check = true }
        withAnimation(.easeOut(duration: 0.8)) { ripple = true }
    }

    // MARK: partes

    private var topBar: some View {
        HStack {
            GlassIconButton(symbol: "xmark", label: "Fechar") {
                touched = true
                onClose()
            }
            Spacer()
            HStack(spacing: 7) {
                Image(systemName: "checkmark.icloud")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.green)
                Text("Salvo")
                    .font(.app(14, .semibold)).tracking(-0.14)
                    .foregroundStyle(.white)
            }
            .padding(.horizontal, 14)
            .frame(height: 36)
            .surfacePill(fill: Theme.s2)
            .opacity(showText ? 1 : 0)
        }
    }

    private var badge: some View {
        ZStack {
            // halo bem discreto
            Circle()
                .fill(RadialGradient(colors: [Theme.green.opacity(0.16), Theme.green.opacity(0)], center: .center, startRadius: 0, endRadius: 120))
                .frame(width: 240, height: 240)
                .opacity(ring ? 1 : 0)
            // onda que sai uma vez
            Circle()
                .stroke(Theme.green.opacity(0.5), lineWidth: 1.5)
                .frame(width: 136, height: 136)
                .scaleEffect(ripple ? 1.6 : 1)
                .opacity(ripple ? 0 : (check ? 0.8 : 0))
            if burst {
                LaunchDoneBurst()
            }
            Circle()
                .fill(Theme.green.opacity(0.10))
                .frame(width: 136, height: 136)
                .scaleEffect(ring ? 1 : 0.6)
                .opacity(ring ? 1 : 0)
            Circle()
                .trim(from: 0, to: ring ? 1 : 0)
                .stroke(Theme.green, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .frame(width: 136, height: 136)
            LaunchDoneCheck()
                .trim(from: 0, to: check ? 1 : 0)
                .stroke(Color.white, style: StrokeStyle(lineWidth: 8, lineCap: .round, lineJoin: .round))
                .frame(width: 136, height: 136)
            // clarão do estouro
            Circle()
                .fill(RadialGradient(colors: [Color.white.opacity(0.9), Theme.green.opacity(0.35), Theme.green.opacity(0)],
                                     center: .center, startRadius: 0, endRadius: 80))
                .frame(width: 160, height: 160)
                .scaleEffect(flashScale)
                .opacity(flashOpacity)
                .blendMode(.plusLighter)
                .allowsHitTesting(false)
            if usesHero {
                Image("Emblem")
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .frame(width: heroSize, height: heroSize)
                    .shadow(color: Theme.green.opacity(heroIn ? 0.5 : 0.2), radius: heroIn ? 26 : 12)
                    .rotation3DEffect(.degrees(heroIn ? 360 : 0), axis: (x: 0, y: 1, z: 0), perspective: 0.5)
                    .scaleEffect(heroPop ? 1.9 : (heroSquash ? 0.92 : (heroIn ? 1.14 : heroStartScale)))
                    .offset(heroIn ? .zero : heroStartOffset)
                    .blur(radius: heroPop ? 10 : 0)
                    .opacity(heroReady ? (heroPop ? 0 : 1) : 0)
            }
        }
        .onGeometryChange(for: CGPoint.self) { g in
            let f = g.frame(in: .global)
            return CGPoint(x: f.midX, y: f.midY)
        } action: { badgeCenter = $0 }
        .keyframeAnimator(initialValue: CGFloat(1), trigger: pop) { content, s in
            content.scaleEffect(s)
        } keyframes: { _ in
            KeyframeTrack {
                SpringKeyframe(1.08, duration: 0.14, spring: .snappy)
                SpringKeyframe(1.0, duration: 0.5, spring: .bouncy)
            }
        }
        .accessibilityHidden(true)
    }

    private var texts: some View {
        VStack(spacing: 10) {
            Text(outcome.kind == .out ? "Gasto registrado" : "Entrada registrada")
                .font(.app(17, .semibold)).tracking(-0.17)
                .foregroundStyle(Theme.text2)
            AmountText(cents: shownCents, size: 46, color: outcome.kind == .in ? Theme.green : .white)
                .frame(height: 54)
                .padding(.horizontal, 30)
                .accessibilityLabel(Fmt.money(outcome.total))
            HStack(spacing: 8) {
                CatIcon(cat: outcome.cat, size: 26)
                Text(subtitle)
                    .font(.app(15, .medium)).tracking(-0.15)
                    .foregroundStyle(Theme.text2)
                    .lineLimit(1)
            }
            .padding(.leading, 5)
            .padding(.trailing, 14)
            .frame(height: 36)
            .surfacePill(fill: Theme.s2)
            .padding(.horizontal, 30)
            if outcome.parcelas > 1 {
                Text("Em \(outcome.parcelas)x — a primeira entra neste mês")
                    .font(.app(13, .medium))
                    .foregroundStyle(Theme.text3)
            }
            if outcome.fixedId != nil {
                Label("Vira conta fixa a partir do mês que vem", systemImage: "repeat")
                    .font(.app(13, .medium))
                    .foregroundStyle(Theme.text3)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var subtitle: String {
        outcome.desc == outcome.cat ? outcome.cat : "\(outcome.desc) · \(outcome.cat)"
    }

    private var buttons: some View {
        HStack(spacing: 10) {
            Button {
                touched = true
                onUndo()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.uturn.backward")
                        .font(.system(size: 15, weight: .semibold))
                    Text("Desfazer")
                        .font(.app(16, .semibold)).tracking(-0.16)
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 56)
                .surfacePill(fill: Theme.s2)
                .contentShape(Capsule())
            }
            .buttonStyle(.press)
            .frame(maxWidth: 150)

            PrimaryButton(title: "Lançar outro", symbol: "plus") {
                touched = true
                onAnother()
            }
        }
    }
}

/// O "check" desenhado à mão
private struct LaunchDoneCheck: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX + r.width * 0.30, y: r.minY + r.height * 0.52))
        p.addLine(to: CGPoint(x: r.minX + r.width * 0.45, y: r.minY + r.height * 0.66))
        p.addLine(to: CGPoint(x: r.minX + r.width * 0.71, y: r.minY + r.height * 0.38))
        return p
    }
}

/// Estouro curto de partículas (≈0,8 s) que sai do anel e some
private struct LaunchDoneBurst: View {
    @State private var go = false
    @State private var fade = false

    private static let count = 14

    var body: some View {
        ZStack {
            ForEach(0..<LaunchDoneBurst.count, id: \.self) { i in
                let a = Double(i) / Double(LaunchDoneBurst.count) * 2 * .pi + (i % 2 == 0 ? 0.12 : -0.08)
                let far: Double = 112 + Double((i * 37) % 30)
                let near: Double = 70
                let d = go ? far : near
                Circle()
                    .fill(i % 3 == 0 ? Theme.green2 : Color.white)
                    .frame(width: i % 2 == 0 ? 5 : 3.5, height: i % 2 == 0 ? 5 : 3.5)
                    .scaleEffect(go ? 0.4 : 1)
                    .offset(x: cos(a) * d, y: sin(a) * d)
                    .opacity(fade ? 0 : 0.9)
            }
        }
        .allowsHitTesting(false)
        .onAppear {
            withAnimation(.easeOut(duration: 0.8)) { go = true }
            withAnimation(.easeIn(duration: 0.8)) { fade = true }
        }
    }
}
