import SwiftUI

/// Tela "Registrado": anel desenhando, check, valor e as opções de lançar outro ou desfazer.
/// Fecha sozinha em ~1,6 s se a pessoa não tocar em nada.
struct LaunchDone: View {
    let outcome: LaunchOutcome
    let onAnother: () -> Void
    let onUndo: () -> Void
    let onClose: () -> Void

    @State private var drawn = false
    @State private var ripple = false
    @State private var touched = false
    @State private var showText = false

    init(outcome: LaunchOutcome, onAnother: @escaping () -> Void, onUndo: @escaping () -> Void, onClose: @escaping () -> Void) {
        self.outcome = outcome
        self.onAnother = onAnother
        self.onUndo = onUndo
        self.onClose = onClose
    }

    var body: some View {
        VStack(spacing: 0) {
            topBar
                .padding(.horizontal, 16)
                .padding(.top, 6)
            Spacer(minLength: 10)
            badge
            texts
                .padding(.top, 26)
                .opacity(showText ? 1 : 0)
                .offset(y: showText ? 0 : 14)
            Spacer(minLength: 10)
            buttons
                .padding(.horizontal, 20)
                .padding(.bottom, 8)
                .opacity(showText ? 1 : 0)
        }
        .contentShape(Rectangle())
        .simultaneousGesture(TapGesture().onEnded { touched = true })
        .simultaneousGesture(DragGesture(minimumDistance: 8).onChanged { _ in touched = true })
        .task {
            withAnimation(.easeOut(duration: 0.55)) { drawn = true }
            withAnimation(.easeOut(duration: 0.9)) { ripple = true }
            withAnimation(Theme.spring.delay(0.18)) { showText = true }
            try? await Task.sleep(for: .milliseconds(1400))
            if !touched && !(Demo.isOn && Demo.screen == "registrado") { onClose() }
        }
    }

    private var topBar: some View {
        HStack {
            GlassIconButton(symbol: "xmark", label: "Fechar") {
                touched = true
                onClose()
            }
            Spacer()
            HStack(spacing: 7) {
                Image(systemName: "checkmark.icloud.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.green)
                Text("Salvo")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white)
            }
            .padding(.horizontal, 14)
            .frame(height: 36)
            .tonal(Capsule(), Theme.green, 0.14)
            .opacity(showText ? 1 : 0)
        }
    }

    private var badge: some View {
        ZStack {
            Circle()
                .fill(RadialGradient(colors: [Theme.green.opacity(0.45), Theme.green.opacity(0)], center: .center, startRadius: 0, endRadius: 120))
                .frame(width: 240, height: 240)
                .blur(radius: 10)
            Circle()
                .stroke(Theme.green.opacity(0.7), lineWidth: 2)
                .frame(width: 136, height: 136)
                .scaleEffect(ripple ? 1.55 : 0.8)
                .opacity(ripple ? 0 : 0.9)
            Circle()
                .fill(Theme.green.opacity(0.12))
                .frame(width: 136, height: 136)
            Circle()
                .trim(from: 0, to: drawn ? 1 : 0)
                .stroke(Theme.greenGradient, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .frame(width: 136, height: 136)
            LaunchDoneCheck()
                .trim(from: 0, to: drawn ? 1 : 0)
                .stroke(Color.white, style: StrokeStyle(lineWidth: 8, lineCap: .round, lineJoin: .round))
                .frame(width: 136, height: 136)
                .animation(.easeOut(duration: 0.32).delay(0.38), value: drawn)
                .shadow(color: Theme.green.opacity(0.6), radius: 8)
        }
        .accessibilityHidden(true)
    }

    private var texts: some View {
        VStack(spacing: 10) {
            Text(outcome.kind == .out ? "Gasto registrado" : "Entrada registrada")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Theme.text2)
            AmountText(cents: outcome.total, size: 46, color: outcome.kind == .in ? Theme.green : .white)
                .frame(height: 54)
                .padding(.horizontal, 30)
            HStack(spacing: 8) {
                CatIcon(cat: outcome.cat, size: 24)
                Text(subtitle)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(Theme.text2)
                    .lineLimit(1)
            }
            .padding(.horizontal, 30)
            if outcome.parcelas > 1 {
                Text("Em \(outcome.parcelas)x — a primeira entra neste mês")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Theme.text3)
            }
            if outcome.fixedId != nil {
                Label("Vira conta fixa a partir do mês que vem", systemImage: "repeat")
                    .font(.system(size: 13, weight: .medium))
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
                        .font(.system(size: 15, weight: .bold))
                    Text("Desfazer")
                        .font(.system(size: 16, weight: .semibold))
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 56)
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .glassCapsule(interactive: true)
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
