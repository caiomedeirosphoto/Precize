import SwiftUI
import UIKit

/// Ajustar o saldo: abre já com o teclado, em vidro líquido nativo.
/// A diferença para o que o app tinha entra no histórico como "Ajuste de saldo".
struct SaldoSheet: View {
    @Environment(Store.self) private var store
    @Environment(Nav.self) private var nav
    @Environment(\.dismiss) private var dismiss
    @State private var texto = ""
    @State private var confirmarParar = false
    @FocusState private var foco: Bool
    /// Altura congelada ao salvar/parar: a folha não muda de tamanho enquanto desce
    @State private var alturaFixa: CGFloat?

    private var valor: Int? { Fmt.parse(texto) }
    private var esperado: Int? { store.saldoHoje }
    private var diferenca: Int? {
        guard let v = valor, let e = esperado else { return nil }
        return v - e
    }
    private var primeiraVez: Bool { esperado == nil }
    private var altura: CGFloat { alturaFixa ?? (primeiraVez ? 236 : 292) }

    var body: some View {
        NavigationStack {
            // tudo junto, logo abaixo do título: a folha é do tamanho do conteúdo e encosta no teclado
            VStack(spacing: 12) {
                amountField
                info
                if !primeiraVez {
                    Button { confirmarParar = true } label: {
                        Text("Parar de acompanhar o saldo")
                            .font(.app(13, .semibold))
                            .foregroundStyle(Theme.text3)
                            .padding(.horizontal, 12)
                            .frame(height: 32)
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.press)
                    .confirmDialog("Parar de acompanhar o saldo?", isPresented: $confirmarParar,
                                   message: "O Início volta a somar só o que entrou e saiu.", confirmTitle: "Parar",
                                   symbol: "wallet.bifold") {
                        alturaFixa = altura
                        store.editConfig(["saldo"]) { $0.setSaldo(nil) }
                        nav.show("Paramos de acompanhar o saldo", symbol: "info.circle.fill", tint: Theme.text2)
                        dismiss()
                    }
                }
            }
            .padding(.horizontal, Theme.pad)
            .padding(.top, 4)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .animation(Theme.spring, value: diferenca)
            .navigationTitle(primeiraVez ? "Informar saldo" : "Ajustar saldo")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                        .accessibilityLabel("Fechar")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { salvar() } label: { Image(systemName: "checkmark") }
                        .buttonStyle(.glassProminent)
                        .tint(Theme.green)
                        .disabled(valor == nil || diferenca == 0)
                        .accessibilityLabel(primeiraVez ? "Salvar saldo" : "Ajustar saldo")
                }
            }
            // pulinho tátil quando o valor digitado bate com o do app
            .sensoryFeedback(.selection, trigger: diferenca == 0) { _, igual in igual }
        }
        // folha compacta, do tamanho do conteúdo (sem o vão vazio no meio), já com o teclado numérico
        .presentationDetents([.height(altura)])
        .presentationDragIndicator(.visible)
        .onAppear {
            guard !Demo.isOn else { return }
            foco = true
            // garante o teclado mesmo se a folha ainda estiver subindo
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { foco = true }
        }
    }

    private var amountField: some View {
        VStack(spacing: 6) {
            Text(primeiraVez ? "Quanto tem na conta agora?" : "Saldo real da conta")
                .font(.app(13, .semibold))
                .foregroundStyle(Theme.text2)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("R$").font(.app(24, .semibold)).foregroundStyle(Theme.text2)
                TextField(esperado.map { Fmt.money($0).replacingOccurrences(of: "R$ ", with: "") } ?? "0,00", text: $texto)
                    .keyboardType(.decimalPad)
                    .font(.app(46, .bold)).tracking(-0.92)
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .fixedSize()
                    .focused($foco)
                    .accessibilityLabel("Saldo real da conta")
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
            .onTapGesture { foco = true }
        }
    }

    @ViewBuilder private var info: some View {
        if let e = esperado {
            if let d = diferenca {
                HStack(spacing: 8) {
                    Image(systemName: d == 0 ? "checkmark.circle.fill" : (d > 0 ? "arrow.down.left.circle.fill" : "arrow.up.right.circle.fill"))
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(d == 0 ? Theme.green : (d > 0 ? Theme.green : Theme.red))
                    Text(d == 0 ? "Igual ao que o app tem" :
                            "\(d > 0 ? "+" : "−")\(Fmt.money(abs(d))) entra no histórico como Ajuste de saldo")
                        .font(.app(13, .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .contentTransition(.interpolate)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .sheetPill()
                .transition(.opacity.combined(with: .scale(scale: 0.96)))
            } else {
                Text("O app tem \(Fmt.money(e)) agora. Digite o valor do banco.")
                    .font(.app(13, .medium))
                    .foregroundStyle(Theme.text3)
            }
        } else {
            Text("O Precize acompanha o saldo a partir desse valor.")
                .font(.app(13, .medium))
                .foregroundStyle(Theme.text3)
        }
    }

    private func salvar() {
        guard let v = valor else { return }
        let primeira = primeiraVez
        alturaFixa = altura
        let ajuste = store.ajustarSaldo(v)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        foco = false
        dismiss()
        if let a = ajuste {
            nav.show("Ajuste de \(a.kind == .in ? "+" : "−")\(Fmt.money(a.v)) lançado", symbol: "checkmark.circle.fill") {
                store.remove(a)
            }
        } else {
            nav.show(primeira ? "Saldo guardado" : "Saldo já estava certinho")
        }
    }
}
