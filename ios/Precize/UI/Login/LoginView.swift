import SwiftUI

// MARK: - Entrar

private enum LoginMode: Hashable {
    case entrar, criar
}

private enum LoginField: Hashable {
    case email, senha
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
    @FocusState private var focus: LoginField?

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
            withAnimation(.spring(response: 0.55, dampingFraction: 0.86).delay(0.05)) { appeared = true }
        }
    }

    private var hero: some View {
        VStack(spacing: 0) {
            ZStack {
                if !ProcessInfo.processInfo.isLowPowerModeEnabled {
                    Particles(count: 40, spread: 125)
                        .frame(height: 250)
                }
                EmblemView(size: 150)
            }
            .frame(height: 250)
            .padding(.top, 24)
            .scaleEffect(appeared ? 1 : 0.86)
            .opacity(appeared ? 1 : 0)
            Text("Precize")
                .font(.app(40, .bold)).tracking(-0.8)
                .foregroundStyle(.white)
                .padding(.top, 4)
            Text("Seu dinheiro, claro e no controle.")
                .font(.app(16, .medium)).tracking(-0.16)
                .foregroundStyle(Theme.text2)
                .padding(.top, 6)
        }
        .offset(y: appeared ? 0 : 14)
    }

    private var form: some View {
        VStack(spacing: 12) {
            SegmentedPill(options: [(LoginMode.entrar, "Entrar"), (LoginMode.criar, "Criar conta")], selection: $mode)
                .padding(.bottom, 4)
            GlassField(placeholder: "E-mail", text: $email, symbol: "envelope", keyboard: .emailAddress)
                .textContentType(.username)
                .focused($focus, equals: .email)
                .submitLabel(.next)
                .onSubmit { focus = .senha }
                .disabled(loading)
            GlassField(placeholder: mode == .criar ? "Crie uma senha (6 ou mais)" : "Senha", text: $senha, symbol: "lock", secure: true)
                .textContentType(mode == .criar ? UITextContentType.newPassword : UITextContentType.password)
                .focused($focus, equals: .senha)
                .submitLabel(.go)
                .onSubmit { submit() }
                .disabled(loading)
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
                Button { reset() } label: {
                    Text("Esqueci minha senha")
                        .font(.app(15, .semibold)).tracking(-0.15)
                        .foregroundStyle(Theme.text2)
                        .padding(.horizontal, 16)
                        .frame(minHeight: 44)
                        .contentShape(Capsule())
                }
                .buttonStyle(.press)
                .padding(.top, 2)
                .disabled(loading)
            }
            Text("Use a mesma conta do Precize na web.")
                .font(.app(13))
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
            HStack(alignment: .firstTextBaseline, spacing: 7) {
                Image(systemName: "exclamationmark.circle")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.red)
                Text(erro)
                    .foregroundStyle(Theme.red.opacity(0.92))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .font(.app(14, .medium)).tracking(-0.14)
            .padding(.horizontal, 20)
            .padding(.top, 2)
            .transition(.opacity.combined(with: .offset(y: -6)))
            .accessibilityElement(children: .combine)
        }
        if let aviso {
            HStack(alignment: .firstTextBaseline, spacing: 7) {
                Image(systemName: "envelope.badge")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.green)
                Text(aviso)
                    .foregroundStyle(Theme.text2)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .font(.app(14, .medium)).tracking(-0.14)
            .padding(.horizontal, 20)
            .padding(.top, 2)
            .transition(.opacity.combined(with: .offset(y: -6)))
            .accessibilityElement(children: .combine)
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
        focus = nil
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
