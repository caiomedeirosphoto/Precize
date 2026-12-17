import SwiftUI

enum KeypadKey: Hashable {
    case digit(Int), doubleZero, back, clear
}

/// Teclado numérico próprio da tela Lançar (1–9, 00, 0, apagar)
struct Keypad: View {
    let keyHeight: CGFloat
    let onKey: (KeypadKey) -> Void
    @State private var taps = 0
    @State private var clears = 0

    init(keyHeight: CGFloat = 54, onKey: @escaping (KeypadKey) -> Void) {
        self.keyHeight = keyHeight
        self.onKey = onKey
    }

    private static let rows: [[KeypadKey]] = [
        [.digit(1), .digit(2), .digit(3)],
        [.digit(4), .digit(5), .digit(6)],
        [.digit(7), .digit(8), .digit(9)],
        [.doubleZero, .digit(0), .back]
    ]

    var body: some View {
        VStack(spacing: 8) {
            ForEach(0..<Keypad.rows.count, id: \.self) { r in
                HStack(spacing: 8) {
                    ForEach(Keypad.rows[r], id: \.self) { k in
                        key(k)
                    }
                }
            }
        }
        .sensoryFeedback(.impact(weight: .light, intensity: 0.55), trigger: taps)
        .sensoryFeedback(.impact(weight: .medium), trigger: clears)
    }

    private func key(_ k: KeypadKey) -> some View {
        Button {
            taps += 1
            onKey(k)
        } label: {
            label(k)
                .frame(maxWidth: .infinity)
                .frame(height: keyHeight)
                .contentShape(Capsule())
        }
        .buttonStyle(KeypadKeyStyle(subtle: k == .back || k == .doubleZero))
        .simultaneousGesture(
            LongPressGesture(minimumDuration: 0.45).onEnded { _ in
                if k == .back {
                    clears += 1
                    onKey(.clear)
                }
            }
        )
        .accessibilityLabel(accessibility(k))
    }

    @ViewBuilder private func label(_ k: KeypadKey) -> some View {
        switch k {
        case .digit(let d):
            Text("\(d)")
                .font(.app(28, .medium)).tracking(-0.56)
                .foregroundStyle(.white)
        case .doubleZero:
            Text("00")
                .font(.app(24, .medium)).tracking(-0.48)
                .foregroundStyle(.white)
        case .back, .clear:
            Image(systemName: "delete.left")
                .font(.system(size: 21, weight: .medium))
                .foregroundStyle(.white)
        }
    }

    private func accessibility(_ k: KeypadKey) -> String {
        switch k {
        case .digit(let d): return "\(d)"
        case .doubleZero: return "Dois zeros"
        case .back: return "Apagar. Segure para limpar tudo"
        case .clear: return "Limpar"
        }
    }
}

/// Tecla em pílula neutra: clareia e afunda com mola ao tocar
private struct KeypadKeyStyle: ButtonStyle {
    var subtle = false

    func makeBody(configuration: Configuration) -> some View {
        let p = configuration.isPressed
        configuration.label
            .scaleEffect(p ? 1.08 : 1)
            .background(
                Capsule()
                    .fill(Color.white.opacity(p ? 0.17 : (subtle ? 0.025 : 0.055)))
                    .overlay(Capsule().strokeBorder(Color.white.opacity(p ? 0.14 : 0.05), lineWidth: 0.6))
            )
            .scaleEffect(p ? 0.93 : 1)
            .animation(p ? .spring(response: 0.16, dampingFraction: 0.72) : .spring(response: 0.32, dampingFraction: 0.6),
                       value: p)
    }
}
