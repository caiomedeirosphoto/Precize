import SwiftUI

// MARK: - Entrar

private enum LoginMode: Hashable {
    case entrar, criar
}

struct LoginView: View {
    @Environment(Store.self) private var store
    @State private var mode: LoginMode = .entrar
    @State private var email = ""
    @State private var senha = ""
    @State private var loading = false
    @State private var erro: String?
    @State private var aviso: String?
    @State private var falhas = 0
    @State private var appeared = false

    init() {}

    var body: some View {
        ZStack {
            ScreenBackground()
            ScrollView {
                VStack(spacing: 0) {
                    hero
                    form
                        .padding(.top, 28)
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 40)
                .frame(maxWidth: 520)
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
            .scrollIndicators(.hidden)
        }
        .sensoryFeedback(.error, trigger: falhas)
        .onAppear {
            withAnimation(.spring(response: 0.7, dampingFraction: 0.85).delay(0.05)) { appeared = true }
        }
    }

    private var hero: some View {
        VStack(spacing: 0) {
            ZStack {
                Particles(count: 40, spread: 125)
                    .frame(height: 250)
                EmblemView(size: 150)
            }
            .frame(height: 250)
            .padding(.top, 24)
            .scaleEffect(appeared ? 1 : 0.86)
            .opacity(appeared ? 1 : 0)
            Text("Precize")
                .font(.system(size: 40, weight: .bold))
                .tracking(-0.6)
                .foregroundStyle(.white)
                .padding(.top, 4)
            Text("Seu dinheiro, claro e no controle.")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(Theme.text2)
                .padding(.top, 6)
        }
        .offset(y: appeared ? 0 : 14)
    }

    private var form: some View {
        VStack(spacing: 12) {
            SegmentedPill(options: [(LoginMode.entrar, "Entrar"), (LoginMode.criar, "Criar conta")], selection: $mode)
                .padding(.bottom, 4)
            GlassField(placeholder: "E-mail", text: $email, symbol: "envelope.fill", keyboard: .emailAddress)
                .textContentType(.username)
            GlassField(placeholder: mode == .criar ? "Crie uma senha (6 ou mais)" : "Senha", text: $senha, symbol: "lock.fill", secure: true)
                .textContentType(mode == .criar ? UITextContentType.newPassword : UITextContentType.password)
                .onSubmit { submit() }
            messages
            ZStack {
                PrimaryButton(title: loading ? " " : (mode == .entrar ? "Entrar" : "Criar conta"),
                              symbol: loading ? nil : (mode == .entrar ? "arrow.right" : "person.crop.circle.badge.plus"),
                              enabled: podeEnviar || loading) {
                    if !loading { submit() }
                }
                if loading {
                    ProgressView()
                        .tint(.black)
                        .allowsHitTesting(false)
                }
            }
            .padding(.top, 6)
            if mode == .entrar {
                Button("Esqueci minha senha") { reset() }
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.green)
                    .buttonStyle(.press)
                    .padding(.top, 6)
                    .disabled(loading)
            }
            Text("Use a mesma conta do Precize na web.")
                .font(.system(size: 13))
                .foregroundStyle(Theme.text3)
                .multilineTextAlignment(.center)
                .padding(.top, 10)
        }
        .opacity(appeared ? 1 : 0)
        .offset(y: appeared ? 0 : 24)
        .animation(Theme.snappy, value: mode)
        .animation(Theme.snappy, value: erro)
        .animation(Theme.snappy, value: aviso)
        .animation(Theme.snappy, value: loading)
        .onChange(of: mode) {
            erro = nil
            aviso = nil
        }
    }

    @ViewBuilder
    private var messages: some View {
        if let erro {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "exclamationmark.circle.fill")
                Text(erro).frame(maxWidth: .infinity, alignment: .leading)
            }
            .font(.system(size: 14, weight: .medium))
            .foregroundStyle(Theme.red)
            .padding(.horizontal, 6)
            .transition(.opacity.combined(with: .move(edge: .top)))
        }
        if let aviso {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "envelope.badge.fill")
                Text(aviso).frame(maxWidth: .infinity, alignment: .leading)
            }
            .font(.system(size: 14, weight: .medium))
            .foregroundStyle(Theme.green)
            .padding(.horizontal, 6)
            .transition(.opacity.combined(with: .move(edge: .top)))
        }
    }

    private var emailLimpo: String { email.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var podeEnviar: Bool { !emailLimpo.isEmpty && !senha.isEmpty }

    // MARK: Ações

    private func submit() {
        guard !loading else { return }
        let e = emailLimpo
        guard !e.isEmpty else { falhar("Digite o seu e-mail."); return }
        guard !senha.isEmpty else { falhar("Digite a senha."); return }
        if mode == .criar && senha.count < 6 { falhar("A senha precisa ter pelo menos 6 caracteres."); return }
        erro = nil
        aviso = nil
        loading = true
        let criar = mode == .criar
        let s = senha
        Task {
            do {
                try await store.signIn(email: e, password: s, create: criar)
                senha = ""
            } catch {
                falhar(LoginView.mensagem(error))
            }
            loading = false
        }
    }

    private func reset() {
        let e = emailLimpo
        guard !e.isEmpty else { falhar("Digite o seu e-mail para receber o link de nova senha."); return }
        erro = nil
        aviso = nil
        loading = true
        Task {
            do {
                try await AuthClient.shared.sendReset(email: e)
                aviso = "Enviamos um link para \(e). Confira sua caixa de entrada."
            } catch {
                falhar(LoginView.mensagem(error))
            }
            loading = false
        }
    }

    private func falhar(_ m: String) {
        erro = m
        falhas += 1
    }

    private static func mensagem(_ error: Error) -> String {
        if let n = error as? NetError {
            switch n {
            case .offline:
                return "Sem internet. Tente de novo quando estiver conectado."
            case .auth(let code):
                switch code {
                case "INVALID_LOGIN_CREDENTIALS", "INVALID_PASSWORD", "EMAIL_NOT_FOUND":
                    return "E-mail ou senha incorretos."
                case "EMAIL_EXISTS":
                    return "Já existe uma conta com esse e-mail. Toque em Entrar."
                case "WEAK_PASSWORD":
                    return "A senha precisa ter pelo menos 6 caracteres."
                case "INVALID_EMAIL", "MISSING_EMAIL":
                    return "Confira o e-mail, parece que tem algo errado."
                case "MISSING_PASSWORD":
                    return "Digite a senha."
                case "TOO_MANY_ATTEMPTS_TRY_LATER":
                    return "Muitas tentativas seguidas. Espere um pouco e tente de novo."
                case "USER_DISABLED":
                    return "Esta conta foi desativada."
                case "OPERATION_NOT_ALLOWED":
                    return "O login por e-mail não está ligado no Firebase."
                default:
                    break
                }
            default:
                break
            }
        }
        return "Não deu para entrar agora. Tente de novo."
    }
}
