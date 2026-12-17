import SwiftUI
import UniformTypeIdentifiers

// MARK: - Perfil

/// Perfil em folha nativa de vidro líquido: abre um pouco acima da metade (cabeçalho e conta à vista)
/// e sobe para a tela toda ao rolar ou ao entrar numa tela interna.
struct ProfileView: View {
    @Environment(Store.self) private var store
    @Environment(Nav.self) private var nav
    @Environment(\.dismiss) private var dismiss
    @AppStorage("pref.haptics") private var haptics: Bool = true
    @State private var editingName = false
    @State private var nameDraft = ""
    @State private var confirmSignOut = false
    @State private var detent: PresentationDetent = ProfileView.compact

    /// Altura inicial: mostra o cabeçalho inteiro e o grupo Conta, deixando o vidro aparecer
    static let compact: PresentationDetent = .fraction(0.64)

    init() {}

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 22) {
                    header
                    contaGroup
                    financasGroup
                    appGroup
                    dadosGroup
                    sairGroup
                    footer
                }
                .padding(.horizontal, Theme.pad)
                .padding(.top, 4)
                .padding(.bottom, 36)
            }
            .scrollIndicators(.hidden)
            .navigationTitle("Perfil")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                        .accessibilityLabel("Fechar")
                }
            }
            .alert("Como quer ser chamado?", isPresented: $editingName) {
                TextField("Seu nome", text: $nameDraft)
                    .textInputAutocapitalization(.words)
                Button("Cancelar", role: .cancel) {}
                Button("Salvar") { saveName() }
            } message: {
                Text("Aparece no Início e também no Precize da web.")
            }
        }
        // folha nativa de vidro (sem fundo próprio): segue o ajuste de transparência do sistema
        .presentationDetents([ProfileView.compact, .tall], selection: $detent)
        .presentationDragIndicator(.visible)
        .tint(Theme.green)
    }

    // MARK: Partes

    private var email: String { store.session?.email ?? "" }
    private var displayName: String { Profile.full(store.accountName) }

    private var header: some View {
        VStack(spacing: 8) {
            Avatar(name: Profile.initial(store.accountName, email: email), size: 84)
                .contentTransition(.opacity)
                .padding(.top, 6)
                .padding(.bottom, 2)
            Button { startEditingName() } label: {
                HStack(spacing: 7) {
                    Text(displayName)
                        .font(.app(24, .bold)).tracking(-0.48)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .contentTransition(.interpolate)
                    Image(systemName: "pencil")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Theme.text3)
                }
                .foregroundStyle(.white)
            }
            .buttonStyle(.press)
            .accessibilityLabel("Editar nome")
            if !email.isEmpty {
                Text(email)
                    .font(.app(15)).tracking(-0.15)
                    .foregroundStyle(Theme.text2)
                    .lineLimit(1)
            }
            HStack(spacing: 7) {
                Circle().fill(statusColor).frame(width: 7, height: 7)
                Text(statusShort)
                    .contentTransition(.interpolate)
            }
            .font(.app(13, .semibold))
            .foregroundStyle(Theme.text2)
            .padding(.horizontal, 14)
            .frame(height: 30)
            .sheetPill()
            .padding(.top, 4)
            .animation(Theme.snappy, value: statusShort)
            .accessibilityElement(children: .combine)
        }
        .frame(maxWidth: .infinity)
    }

    private var contaGroup: some View {
        ProfileGroup(title: "Conta") {
            Button { startEditingName() } label: {
                SettingRow(symbol: "person", title: "Nome", value: displayName)
            }
            .buttonStyle(ProfileRowStyle())
            ProfileDivider()
            SettingRow(symbol: "envelope", title: "E-mail", value: email, chevron: false)
                .padding(.horizontal, 16)
        }
    }

    private var financasGroup: some View {
        ProfileGroup(title: "Finanças") {
            Button { openSaldo() } label: {
                SettingRow(symbol: "building.columns", title: "Saldo da conta",
                           value: store.saldoHoje.map { Fmt.money($0) } ?? "Informar")
            }
            .buttonStyle(ProfileRowStyle())
            ProfileDivider()
            NavigationLink {
                CategoryEditor(kind: .out).onAppear { expand() }
            } label: {
                SettingRow(symbol: "arrow.up.right", title: "Categorias de saída",
                           value: "\(store.config.cats(.out).count)")
            }
            .buttonStyle(ProfileRowStyle())
            .accessibilityIdentifier("perfil-cats-out")
            ProfileDivider()
            NavigationLink {
                CategoryEditor(kind: .in).onAppear { expand() }
            } label: {
                SettingRow(symbol: "arrow.down.left", title: "Categorias de entrada",
                           value: "\(store.config.cats(.in).count)")
            }
            .buttonStyle(ProfileRowStyle())
            ProfileDivider()
            NavigationLink {
                ProfileMethodsEditor().onAppear { expand() }
            } label: {
                SettingRow(symbol: "creditcard", title: "Formas de pagamento",
                           value: "\(store.config.mets.count)")
            }
            .buttonStyle(ProfileRowStyle())
        }
    }

    private var appGroup: some View {
        ProfileGroup(title: "App") {
            HStack(spacing: 14) {
                NeutralIcon(symbol: "iphone.radiowaves.left.and.right", size: 34)
                Toggle("Vibração", isOn: $haptics)
                    .font(.app(16, .medium)).tracking(-0.16)
                    .foregroundStyle(.white)
                    .tint(Theme.green)
            }
            .frame(minHeight: 54)
            .padding(.horizontal, 16)
            .sensoryFeedback(.selection, trigger: haptics)
            ProfileDivider()
            NavigationLink {
                ProfileAboutView().onAppear { expand() }
            } label: {
                SettingRow(symbol: "info.circle", title: "Sobre o Precize", value: ProfileAboutView.versionText)
            }
            .buttonStyle(ProfileRowStyle())
        }
    }

    private var dadosGroup: some View {
        ProfileGroup(title: "Seus dados") {
            ProfileSyncRow()
                .padding(.horizontal, 16)
            ProfileDivider()
            NavigationLink {
                ProfileTrashView().onAppear { expand() }
            } label: {
                SettingRow(symbol: "trash", title: "Lixeira",
                           value: store.lixeira.isEmpty ? "Vazia" : "\(store.lixeira.count)")
            }
            .buttonStyle(ProfileRowStyle())
            ProfileDivider()
            ShareLink(item: ProfileCSVExport(entries: store.allLive),
                      preview: SharePreview("Lançamentos do Precize", image: Image(systemName: "tablecells"))) {
                SettingRow(symbol: "square.and.arrow.up", title: "Exportar planilha", value: "CSV")
            }
            .buttonStyle(ProfileRowStyle())
        }
    }

    private var sairGroup: some View {
        ProfileGroup(title: nil) {
            Button { confirmSignOut = true } label: {
                SettingRow(symbol: "rectangle.portrait.and.arrow.right", title: "Sair da conta", chevron: false, destructive: true)
            }
            .buttonStyle(ProfileRowStyle())
            // diálogo nativo de vidro: o balão nasce do próprio botão
            .confirmDialog("Sair da conta?", isPresented: $confirmSignOut,
                           message: "Seus dados continuam na nuvem. É só entrar de novo.",
                           confirmTitle: "Sair", symbol: "rectangle.portrait.and.arrow.right") { signOut() }
        }
    }

    private var footer: some View {
        VStack(spacing: 6) {
            Image("Logo")
                .resizable()
                .scaledToFit()
                .frame(width: 26, height: 26)
                .opacity(0.7)
            Text("Precize \(ProfileAboutView.versionText)")
                .font(.app(12, .medium))
                .foregroundStyle(Theme.text3)
        }
        .padding(.top, 4)
    }

    // MARK: Estado da nuvem

    private var statusShort: String {
        switch store.status {
        case .syncing: return "Sincronizando…"
        case .offline: return "Sem internet"
        case .error: return "Nuvem com problema"
        case .idle: return store.pendingCount > 0 ? "Enviando alterações" : "Sincronizado"
        }
    }

    private var statusColor: Color {
        switch store.status {
        case .syncing: return Theme.yellow
        case .offline: return Theme.text3
        case .error: return Theme.red
        case .idle: return store.pendingCount > 0 ? Theme.yellow : Theme.green
        }
    }

    // MARK: Ações

    private func startEditingName() {
        nameDraft = store.accountName
        editingName = true
    }

    /// Telas internas (listas) abrem com a folha na altura toda
    private func expand() {
        guard detent != .tall else { return }
        withAnimation(Theme.spring) { detent = .tall }
    }

    private func saveName() {
        let n = nameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        withAnimation(Theme.snappy) { store.setName(n) }
    }

    private func openSaldo() {
        let n = nav
        dismiss()
        Task {
            try? await Task.sleep(nanoseconds: 550_000_000)
            n.openSaldo()
        }
    }

    private func signOut() {
        let s = store
        dismiss()
        Task { await s.signOut() }
    }
}

// MARK: - Peças do perfil

/// Grupo estilo Ajustes dentro da folha de vidro: branco translúcido (o vidro aparece por trás).
/// As linhas cuidam do próprio recuo lateral para o realce do toque ir de ponta a ponta.
private struct ProfileGroup<Content: View>: View {
    let title: String?
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let title {
                Text(title)
                    .font(.app(14, .semibold)).tracking(-0.14)
                    .foregroundStyle(Theme.text2)
                    .padding(.leading, 16)
                    .accessibilityAddTraits(.isHeader)
            }
            VStack(spacing: 0) { content }
                .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
                .sheetSurface()
        }
    }
}

/// Divisória alinhada ao texto das linhas (16 de recuo + ícone 34 + espaço 14), até a borda direita como no iOS
private struct ProfileDivider: View {
    var body: some View {
        Rectangle()
            .fill(Color.white.opacity(0.09))
            .frame(height: 0.5)
            .padding(.leading, 64)
    }
}

/// Toque em linha do jeito do iOS: realce translúcido de ponta a ponta, sem encolher
private struct ProfileRowStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.horizontal, 16)
            .background(Color.white.opacity(configuration.isPressed ? 0.08 : 0))
            .contentShape(Rectangle())
            .animation(.easeOut(duration: configuration.isPressed ? 0.08 : 0.28), value: configuration.isPressed)
    }
}

private struct ProfileSyncRow: View {
    @Environment(Store.self) private var store

    private static let rel: RelativeDateTimeFormatter = {
        let f = RelativeDateTimeFormatter()
        f.locale = Locale(identifier: "pt_BR")
        f.unitsStyle = .full
        return f
    }()

    var body: some View {
        HStack(spacing: 14) {
            NeutralIcon(symbol: "arrow.triangle.2.circlepath", size: 34)
            VStack(alignment: .leading, spacing: 2) {
                Text("Sincronização")
                    .font(.app(16, .medium)).tracking(-0.16)
                    .foregroundStyle(.white)
                Text(detail)
                    .font(.app(13))
                    .foregroundStyle(detailColor)
                    .lineLimit(2)
            }
            Spacer(minLength: 8)
            Button {
                let s = store
                Task { await s.pull() }
            } label: {
                ZStack {
                    if store.status == .syncing {
                        ProgressView().controlSize(.small).tint(.white)
                    } else {
                        Text("Sincronizar")
                            .font(.app(14, .semibold)).tracking(-0.14)
                            .foregroundStyle(.white)
                    }
                }
                .padding(.horizontal, 14)
                .frame(minWidth: 44, minHeight: 34)
                .background(Capsule().fill(Color.white.opacity(0.1)))
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.08), lineWidth: 0.6))
                .contentShape(Capsule())
            }
            .buttonStyle(.press)
            .disabled(store.status == .syncing)
            .accessibilityLabel("Sincronizar agora")
        }
        .frame(minHeight: 62)
        .animation(Theme.snappy, value: store.status)
    }

    private var detail: String {
        switch store.status {
        case .syncing: return "Sincronizando…"
        case .offline: return "Sem internet. Tudo fica salvo neste iPhone e vai quando voltar."
        case .error(let m): return m
        case .idle:
            let n = store.pendingCount
            if n > 0 { return n == 1 ? "1 alteração esperando envio" : "\(n) alterações esperando envio" }
            if let d = store.lastSync { return "Atualizado " + ProfileSyncRow.rel.localizedString(for: d, relativeTo: Date()) }
            return "Conectado à sua conta"
        }
    }

    private var detailColor: Color {
        switch store.status {
        case .error: return Theme.red
        case .offline: return Theme.yellow
        default: return Theme.text2
        }
    }
}

/// Fundo das linhas de List/Form dentro da folha de vidro (nunca cinza opaco)
private let profileListRow = Color.white.opacity(0.07)

// MARK: - Formas de pagamento

private struct ProfileMethodsEditor: View {
    @Environment(Store.self) private var store
    @Environment(Nav.self) private var nav
    @State private var novo = ""

    var body: some View {
        let mets = store.config.mets
        List {
            Section {
                ForEach(mets, id: \.self) { m in
                    HStack(spacing: 12) {
                        MetIcon(met: m, size: 30)
                        Text(m).font(.app(16, .medium)).tracking(-0.16)
                    }
                    .listRowBackground(profileListRow)
                }
                .onDelete { idx in
                    var l = mets
                    l.remove(atOffsets: idx)
                    save(l)
                }
                .onMove { from, to in
                    var l = mets
                    l.move(fromOffsets: from, toOffset: to)
                    save(l)
                }
            } header: {
                Text("Suas formas")
            } footer: {
                Text("Os cartões cadastrados em Planejar aparecem como opção automaticamente.")
            }
            Section {
                HStack {
                    TextField("Nova forma, como Vale-refeição", text: $novo)
                        .submitLabel(.done)
                        .onSubmit { add() }
                    Button("Adicionar") { add() }
                        .disabled(novo.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                .listRowBackground(profileListRow)
            } header: {
                Text("Adicionar")
            }
        }
        .scrollContentBackground(.hidden)
        .navigationTitle("Formas de pagamento")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { EditButton() }
        .tint(Theme.green)
    }

    private func add() {
        let n = novo.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !n.isEmpty else { return }
        var l = store.config.mets
        guard !l.contains(where: { $0.caseInsensitiveCompare(n) == .orderedSame }) else {
            nav.show("\(n) já está na lista", symbol: "exclamationmark.circle.fill", tint: Theme.yellow)
            return
        }
        l.append(n)
        save(l)
        withAnimation(Theme.snappy) { novo = "" }
    }

    private func save(_ list: [String]) {
        store.editConfig(["mets"]) { $0.raw["mets"] = .array(list.map(JSON.string)) }
    }
}

// MARK: - Lixeira

/// Lista nativa: deslizar para a direita (ou tocar na seta) traz o lançamento de volta
private struct ProfileTrashView: View {
    @Environment(Store.self) private var store
    @Environment(Nav.self) private var nav

    var body: some View {
        let itens = store.lixeira
        List {
            if itens.isEmpty {
                Section {
                    EmptyState(symbol: "trash", title: "Lixeira vazia", message: "Os lançamentos que você apagar aparecem aqui e dá para trazer de volta.")
                        .listRowBackground(profileListRow)
                }
            } else {
                Section {
                    ForEach(itens) { e in
                        HStack(spacing: 10) {
                            EntryRow(e: e, showDate: true, cards: store.config.cartoes)
                            Button { restore(e) } label: {
                                Image(systemName: "arrow.uturn.backward")
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .frame(width: 38, height: 38)
                                    .background(Circle().fill(Color.white.opacity(0.1)))
                                    .overlay(Circle().strokeBorder(Color.white.opacity(0.08), lineWidth: 0.6))
                                    .contentShape(Circle())
                            }
                            .buttonStyle(.press)
                            .accessibilityLabel("Restaurar")
                        }
                        .listRowBackground(profileListRow)
                        .swipeActions(edge: .leading, allowsFullSwipe: true) {
                            Button { restore(e) } label: {
                                Label("Restaurar", systemImage: "arrow.uturn.backward")
                            }
                            .tint(Theme.green)
                        }
                    }
                } header: {
                    Text("Toque na seta para trazer um lançamento de volta.")
                }
            }
        }
        .scrollContentBackground(.hidden)
        .animation(Theme.spring, value: itens.map(\.id))
        .navigationTitle("Lixeira")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func restore(_ e: Entry) {
        withAnimation(Theme.spring) { store.restore(e) }
        if UserDefaults.standard.object(forKey: "pref.haptics") as? Bool ?? true {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        }
        nav.show("Lançamento restaurado", symbol: "arrow.uturn.backward.circle.fill")
    }
}

// MARK: - Sobre

private struct ProfileAboutView: View {
    @Environment(\.scenePhase) private var phase
    /// partículas só rodam com a tela visível e o app ativo
    @State private var visible = false

    static var versionText: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "2.0"
        let b = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(v) (\(b))"
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                ZStack {
                    if visible && phase == .active && !ProcessInfo.processInfo.isLowPowerModeEnabled {
                        Particles(count: 24, spread: 110)
                            .frame(height: 220)
                            .transition(.opacity)
                    }
                    EmblemView(size: 130)
                }
                .frame(height: 220)
                .padding(.top, 10)
                Text("Precize")
                    .font(.app(32, .bold)).tracking(-0.64)
                    .foregroundStyle(.white)
                Text("Versão \(ProfileAboutView.versionText)")
                    .font(.app(14, .medium)).tracking(-0.14)
                    .foregroundStyle(Theme.text2)
                VStack(alignment: .leading, spacing: 12) {
                    Text("Seu dinheiro, claro e no controle.")
                        .font(.app(17, .semibold)).tracking(-0.17)
                        .foregroundStyle(.white)
                    Text("Lance o que entra e o que sai em segundos, acompanhe o saldo de verdade, os limites, os cartões e as metas.")
                    Text("Seus dados ficam na sua conta e sincronizam com o Precize na web. Tudo o que você fizer aqui aparece lá, e vice-versa.")
                }
                .font(.app(15)).tracking(-0.15)
                .foregroundStyle(Theme.text2)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(18)
                .sheetSurface()
            }
            .padding(.horizontal, Theme.pad)
            .padding(.bottom, 30)
        }
        .scrollIndicators(.hidden)
        .navigationTitle("Sobre")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { withAnimation(.easeOut(duration: 0.4)) { visible = true } }
        .onDisappear { visible = false }
    }
}

// MARK: - Exportar planilha

private struct ProfileCSVExport: Transferable {
    let entries: [Entry]

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .commaSeparatedText) { item in
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("Precize-lancamentos.csv")
            try Data(item.csv().utf8).write(to: url, options: .atomic)
            return SentTransferredFile(url)
        }
    }

    func csv() -> String {
        var linhas = ["Data;Tipo;Descrição;Categoria;Forma de pagamento;Valor;Situação"]
        let ordenados = entries.sorted { $0.d == $1.d ? $0.ts < $1.ts : $0.d < $1.d }
        for e in ordenados {
            let tipo = e.kind == .in ? "Entrada" : "Saída"
            let valor = String(format: "%.2f", Double(e.signed) / 100).replacingOccurrences(of: ".", with: ",")
            let situacao = e.paid ? (e.kind == .in ? "Recebido" : "Pago") : (e.kind == .in ? "A receber" : "A pagar")
            let campos = [e.d, tipo, e.desc.isEmpty ? e.cat : e.desc, e.cat, e.met, valor, situacao]
            linhas.append(campos.map(ProfileCSVExport.campo).joined(separator: ";"))
        }
        return "\u{FEFF}" + linhas.joined(separator: "\n") + "\n"
    }

    private static func campo(_ s: String) -> String {
        if s.contains(";") || s.contains("\"") || s.contains("\n") {
            return "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        return s
    }
}
