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
        .sensoryFeedback(.impact(weight: .light, intensity: 0.75), trigger: taps)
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
                .contentShape(Rectangle())
        }
        .buttonStyle(KeypadKeyStyle())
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
                .font(.system(size: 28, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(.white)
        case .doubleZero:
            Text("00")
                .font(.system(size: 26, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(.white)
        case .back, .clear:
            Image(systemName: "delete.left")
                .font(.system(size: 22, weight: .medium))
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

/// Tecla com brilho suave ao tocar
private struct KeypadKeyStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Color.white.opacity(configuration.isPressed ? 0.16 : 0.045))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(Color.white.opacity(configuration.isPressed ? 0.12 : 0.05), lineWidth: 0.6)
            )
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .animation(.spring(response: 0.18, dampingFraction: 0.68), value: configuration.isPressed)
    }
}
