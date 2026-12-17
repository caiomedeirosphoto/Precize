import SwiftUI
import UniformTypeIdentifiers

// MARK: - Perfil

struct ProfileView: View {
    @Environment(Store.self) private var store
    @Environment(Nav.self) private var nav
    @Environment(\.dismiss) private var dismiss
    @AppStorage("pref.haptics") private var haptics: Bool = true
    @State private var nome: String = Profile.name
    @State private var editingName = false
    @State private var nameDraft = ""
    @State private var confirmSignOut = false

    init() {}

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    header
                    contaGroup
                    financasGroup
                    appGroup
                    dadosGroup
                    sairGroup
                    footer
                }
                .padding(.horizontal, Theme.pad)
                .padding(.bottom, 36)
            }
            .scrollIndicators(.hidden)
            .background { ScreenBackground() }
            .navigationTitle("Perfil")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark").font(.system(size: 15, weight: .semibold))
                    }
                    .accessibilityLabel("Fechar")
                }
            }
            .alert("Como quer ser chamado?", isPresented: $editingName) {
                TextField("Seu nome", text: $nameDraft)
                    .textInputAutocapitalization(.words)
                Button("Cancelar", role: .cancel) {}
                Button("Salvar") { saveName() }
            } message: {
                Text("Esse nome aparece só neste iPhone.")
            }
            .confirmationDialog("Sair da conta?", isPresented: $confirmSignOut, titleVisibility: .visible) {
                Button("Sair", role: .destructive) { signOut() }
                Button("Cancelar", role: .cancel) {}
            } message: {
                Text("Seus dados continuam guardados na nuvem. É só entrar de novo para ver tudo.")
            }
        }
        .tint(Theme.green)
    }

    // MARK: Partes

    private var email: String { store.session?.email ?? "" }
    private var displayName: String { nome.isEmpty ? Profile.display(email: email) : nome }

    private var header: some View {
        VStack(spacing: 10) {
            Avatar(name: displayName, size: 92)
                .shadow(color: Theme.green.opacity(0.25), radius: 20)
                .padding(.top, 10)
            Button {
                nameDraft = nome.isEmpty ? displayName : nome
                editingName = true
            } label: {
                HStack(spacing: 7) {
                    Text(displayName)
                        .font(.mont(26, .bold)).tracking(-0.78)
                        .lineLimit(1)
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
                    .font(.mont(15)).tracking(-0.3)
                    .foregroundStyle(Theme.text2)
                    .lineLimit(1)
            }
            HStack(spacing: 6) {
                Circle().fill(statusColor).frame(width: 7, height: 7)
                Text(statusShort)
            }
            .font(.mont(12, .semibold)).tracking(-0.24)
            .foregroundStyle(Theme.text2)
            .padding(.horizontal, 12)
            .frame(height: 28)
            .tonal(Capsule(), statusColor, 0.12)
            .padding(.top, 2)
        }
        .frame(maxWidth: .infinity)
    }

    private var contaGroup: some View {
        ProfileGroup(title: "Conta") {
            Button {
                nameDraft = nome.isEmpty ? displayName : nome
                editingName = true
            } label: {
                SettingRow(symbol: "person.fill", color: Theme.blue, title: "Nome", value: displayName)
            }
            .buttonStyle(.plain)
            Divider2(inset: 46)
            SettingRow(symbol: "envelope.fill", color: Color(hex: "#5856D6"), title: "E-mail", value: email, chevron: false)
        }
    }

    private var financasGroup: some View {
        ProfileGroup(title: "Finanças") {
            Button { openSaldo() } label: {
                SettingRow(symbol: "building.columns.fill", color: Theme.greenDeep, title: "Saldo da conta",
                           value: store.saldoHoje.map { Fmt.money($0) } ?? "Informar")
            }
            .buttonStyle(.plain)
            Divider2(inset: 46)
            NavigationLink {
                CategoryEditor(kind: .out)
            } label: {
                SettingRow(symbol: "square.grid.2x2.fill", color: Color(hex: "#FF4D6D"), title: "Categorias de saída",
                           value: "\(store.config.cats(.out).count)")
            }
            .buttonStyle(.plain)
            Divider2(inset: 46)
            NavigationLink {
                CategoryEditor(kind: .in)
            } label: {
                SettingRow(symbol: "arrow.down.circle.fill", color: Theme.green, title: "Categorias de entrada",
                           value: "\(store.config.cats(.in).count)")
            }
            .buttonStyle(.plain)
            Divider2(inset: 46)
            NavigationLink {
                ProfileMethodsEditor()
            } label: {
                SettingRow(symbol: "creditcard.fill", color: Color(hex: "#3B9BFF"), title: "Formas de pagamento",
                           value: "\(store.config.mets.count)")
            }
            .buttonStyle(.plain)
        }
    }

    private var appGroup: some View {
        ProfileGroup(title: "App") {
            HStack(spacing: 14) {
                ProfileIconBox(symbol: "iphone.radiowaves.left.and.right", color: Color(hex: "#FF9F0A"))
                Toggle("Vibração", isOn: $haptics)
                    .font(.mont(16, .medium)).tracking(-0.32)
                    .foregroundStyle(.white)
                    .tint(Theme.green)
            }
            .frame(minHeight: 54)
            .sensoryFeedback(.selection, trigger: haptics)
            Divider2(inset: 46)
            NavigationLink {
                ProfileAboutView()
            } label: {
                SettingRow(symbol: "info.circle.fill", color: Color(hex: "#636366"), title: "Sobre o Precize", value: ProfileAboutView.versionText)
            }
            .buttonStyle(.plain)
        }
    }

    private var dadosGroup: some View {
        ProfileGroup(title: "Seus dados") {
            ProfileSyncRow()
            Divider2(inset: 46)
            NavigationLink {
                ProfileTrashView()
            } label: {
                SettingRow(symbol: "trash.fill", color: Color(hex: "#8E8E93"), title: "Lixeira",
                           value: store.lixeira.isEmpty ? "Vazia" : "\(store.lixeira.count)")
            }
            .buttonStyle(.plain)
            Divider2(inset: 46)
            ShareLink(item: ProfileCSVExport(entries: store.allLive),
                      preview: SharePreview("Lançamentos do Precize", image: Image(systemName: "tablecells"))) {
                SettingRow(symbol: "tablecells.fill", color: Color(hex: "#34C759"), title: "Exportar planilha", value: "CSV")
            }
            .buttonStyle(.plain)
        }
    }

    private var sairGroup: some View {
        RowGroup {
            Button { confirmSignOut = true } label: {
                SettingRow(symbol: "rectangle.portrait.and.arrow.right", color: Theme.red.opacity(0.9), title: "Sair da conta", chevron: false, destructive: true)
            }
            .buttonStyle(.plain)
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
                .font(.mont(12, .medium)).tracking(-0.24)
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

    private func saveName() {
        let n = nameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        Profile.name = n
        withAnimation(Theme.snappy) { nome = n }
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

private struct ProfileGroup<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title.uppercased())
                .font(.mont(12, .semibold))
                .tracking(0.4)
                .foregroundStyle(Theme.text3)
                .padding(.leading, 16)
            RowGroup { content }
        }
    }
}

private struct ProfileIconBox: View {
    let symbol: String
    let color: Color

    var body: some View {
        RoundedRectangle(cornerRadius: 9, style: .continuous)
            .fill(color)
            .overlay(Image(systemName: symbol).font(.system(size: 15, weight: .semibold)).foregroundStyle(.white))
            .frame(width: 32, height: 32)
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
            ProfileIconBox(symbol: "arrow.triangle.2.circlepath", color: Theme.greenDeep)
            VStack(alignment: .leading, spacing: 2) {
                Text("Sincronização")
                    .font(.mont(16, .medium)).tracking(-0.32)
                    .foregroundStyle(.white)
                Text(detail)
                    .font(.mont(13)).tracking(-0.26)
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
                            .font(.mont(14, .semibold)).tracking(-0.28)
                            .foregroundStyle(Theme.green)
                    }
                }
                .padding(.horizontal, 12)
                .frame(minWidth: 44, minHeight: 34)
                .tonal(Capsule(), Theme.green, 0.12)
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
                        Text(m).font(.mont(16, .medium)).tracking(-0.32)
                    }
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
            } header: {
                Text("Adicionar")
            }
        }
        .scrollContentBackground(.hidden)
        .background { ScreenBackground() }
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

private struct ProfileTrashView: View {
    @Environment(Store.self) private var store
    @Environment(Nav.self) private var nav

    var body: some View {
        let itens = store.lixeira
        ScrollView {
            LazyVStack(spacing: 10) {
                if itens.isEmpty {
                    EmptyState(symbol: "trash", title: "Lixeira vazia", message: "Os lançamentos que você apagar aparecem aqui e dá para trazer de volta.")
                        .surface()
                } else {
                    Text("Toque na seta para trazer um lançamento de volta.")
                        .font(.mont(13)).tracking(-0.26)
                        .foregroundStyle(Theme.text2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 4)
                        .padding(.bottom, 2)
                    ForEach(itens) { e in
                        HStack(spacing: 10) {
                            EntryRow(e: e, showDate: true, cards: store.config.cartoes)
                            Button { restore(e) } label: {
                                Image(systemName: "arrow.uturn.backward")
                                    .font(.system(size: 15, weight: .bold))
                                    .foregroundStyle(Theme.green)
                                    .frame(width: 40, height: 40)
                                    .tonal(Circle(), Theme.green, 0.12)
                                    .contentShape(Circle())
                            }
                            .buttonStyle(.press)
                            .accessibilityLabel("Restaurar")
                        }
                        .padding(.horizontal, 14)
                        .surface(20)
                        .transition(.asymmetric(insertion: .opacity, removal: .scale(scale: 0.92).combined(with: .opacity)))
                    }
                }
            }
            .padding(Theme.pad)
            .animation(Theme.spring, value: itens.map(\.id))
        }
        .scrollIndicators(.hidden)
        .background { ScreenBackground() }
        .navigationTitle("Lixeira")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func restore(_ e: Entry) {
        store.restore(e)
        if UserDefaults.standard.object(forKey: "pref.haptics") as? Bool ?? true {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        }
        nav.show("Lançamento restaurado", symbol: "arrow.uturn.backward.circle.fill")
    }
}

// MARK: - Sobre

private struct ProfileAboutView: View {
    static var versionText: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "2.0"
        let b = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(v) (\(b))"
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                ZStack {
                    Particles(count: 34, spread: 110)
                        .frame(height: 220)
                    EmblemView(size: 130)
                }
                .frame(height: 220)
                .padding(.top, 10)
                Text("Precize")
                    .font(.mont(32, .bold)).tracking(-0.96)
                    .foregroundStyle(.white)
                Text("Versão \(ProfileAboutView.versionText)")
                    .font(.mont(14, .medium)).tracking(-0.28)
                    .foregroundStyle(Theme.text2)
                VStack(alignment: .leading, spacing: 12) {
                    Text("Seu dinheiro, claro e no controle.")
                        .font(.mont(17, .semibold)).tracking(-0.34)
                        .foregroundStyle(.white)
                    Text("Lance o que entra e o que sai em segundos, acompanhe o saldo de verdade, os limites, os cartões e as metas.")
                    Text("Seus dados ficam na sua conta e sincronizam com o Precize na web. Tudo o que você fizer aqui aparece lá, e vice-versa.")
                }
                .font(.mont(15)).tracking(-0.3)
                .foregroundStyle(Theme.text2)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(18)
                .surface()
            }
            .padding(.horizontal, Theme.pad)
            .padding(.bottom, 30)
        }
        .scrollIndicators(.hidden)
        .background { ScreenBackground() }
        .navigationTitle("Sobre")
        .navigationBarTitleDisplayMode(.inline)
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
