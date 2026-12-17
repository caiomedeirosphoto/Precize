import SwiftUI
import UIKit

/// Conferir o saldo com o banco: o app passa a acompanhar a partir do valor real
struct SaldoSheet: View {
    @Environment(Store.self) private var store
    @Environment(Nav.self) private var nav
    @Environment(\.dismiss) private var dismiss
    @State private var texto = ""
    @State private var preparado = false
    @FocusState private var foco: Bool

    private var valor: Int? { Fmt.parse(texto) }
    private var esperado: Int? { store.saldoHoje }
    private var diferenca: Int? {
        guard let v = valor, let e = esperado else { return nil }
        return v - e
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text("Abra o app do banco e veja quanto você tem agora. O Precize usa esse valor para acompanhar o seu saldo daqui pra frente.")
                        .font(.app(15)).tracking(-0.15)
                        .foregroundStyle(Theme.text2)
                        .fixedSize(horizontal: false, vertical: true)

                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 8) {
                            Image(systemName: "wallet.bifold")
                                .font(.system(size: 13, weight: .semibold))
                            Text("Saldo de hoje")
                                .font(.app(13, .semibold))
                        }
                        .foregroundStyle(Theme.text2)
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text("R$").font(.app(22, .semibold)).tracking(-0.44).foregroundStyle(Theme.text2)
                            TextField("0,00", text: $texto)
                                .keyboardType(.decimalPad)
                                .font(.app(40, .bold)).tracking(-0.8)
                                .foregroundStyle(.white)
                                .focused($foco)
                        }
                        if let e = esperado {
                            Text("O app calcula \(Fmt.money(e)) para hoje")
                                .font(.app(13, .medium))
                                .foregroundStyle(Theme.text3)
                        }
                    }
                    .padding(20)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .surface()
                    .contentShape(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
                    .onTapGesture { foco = true }

                    if let d = diferenca {
                        HStack(spacing: 12) {
                            NeutralIcon(symbol: d == 0 ? "checkmark" : "arrow.left.arrow.right",
                                        size: 34, tint: d == 0 ? Theme.green : Theme.yellow)
                            Text(d == 0 ? "Bateu certinho com o que o app tinha." :
                                    "A diferença é de \(Fmt.money(abs(d))) a \(d > 0 ? "mais" : "menos"). Ao salvar, dá para lançar um ajuste.")
                                .font(.app(14)).tracking(-0.14)
                                .foregroundStyle(.white)
                                .fixedSize(horizontal: false, vertical: true)
                                .contentTransition(.opacity)
                            Spacer(minLength: 0)
                        }
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .surface()
                        .transition(.opacity.combined(with: .scale(scale: 0.97, anchor: .top)))
                    } else if store.config.saldo == nil {
                        Text("Depois, é só voltar aqui de vez em quando para conferir se bate.")
                            .font(.app(13))
                            .foregroundStyle(Theme.text3)
                            .padding(.horizontal, 4)
                    }

                    PrimaryButton(title: "Salvar saldo", symbol: "checkmark", enabled: valor != nil) { salvar() }
                        .padding(.top, 4)

                    if store.config.saldo != nil {
                        Button(role: .destructive) {
                            store.editConfig(["saldo"]) { $0.setSaldo(nil) }
                            nav.show("Paramos de acompanhar o saldo", symbol: "info.circle.fill", tint: Theme.text2)
                            dismiss()
                        } label: {
                            Text("Parar de acompanhar o saldo")
                                .font(.app(15, .semibold)).tracking(-0.15)
                                .foregroundStyle(Theme.red)
                                .frame(maxWidth: .infinity)
                                .frame(height: 50)
                                .tonal(Capsule(), Theme.red, 0.1)
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.press)
                    }
                }
                .padding(Theme.pad)
                .animation(Theme.spring, value: diferenca)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .background(ScreenBackground())
            .navigationTitle(store.config.saldo == nil ? "Informar saldo" : "Conferir saldo")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                        .accessibilityLabel("Fechar")
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("OK") { foco = false }
                        .fontWeight(.semibold)
                }
            }
        }
        .onAppear {
            guard !preparado else { return }
            preparado = true
            if let e = esperado { texto = Fmt.money(e).replacingOccurrences(of: "R$ ", with: "").replacingOccurrences(of: "−", with: "-") }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { if !Demo.isOn { foco = true } }
        }
    }

    private func salvar() {
        guard let v = valor else { return }
        let tinha = esperado != nil
        let dif = store.informarSaldo(v)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        dismiss()
        if tinha && dif != 0 {
            nav.show("Saldo guardado. Diferença de \(Fmt.money(abs(dif)))", symbol: "checkmark.circle.fill", actionLabel: "Lançar ajuste") {
                store.lancarAjuste(dif)
                nav.show("Ajuste de \(Fmt.money(abs(dif))) lançado")
            }
        } else {
            nav.show("Saldo guardado")
        }
    }
}
