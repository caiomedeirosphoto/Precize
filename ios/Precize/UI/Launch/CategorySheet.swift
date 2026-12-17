import SwiftUI

// MARK: - Escolher categoria

struct CategoryPicker: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss

    let kind: Kind
    let selected: String?
    let onPick: (String) -> Void

    @State private var query = ""
    @State private var showNew = false
    @State private var newName = ""
    @State private var showEditor = false
    @State private var picked = 0

    init(kind: Kind, selected: String?, onPick: @escaping (String) -> Void) {
        self.kind = kind
        self.selected = selected
        self.onPick = onPick
    }

    private var all: [String] { store.config.cats(kind) }

    private var filtered: [String] {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return all }
        let fq = catPickerFold(q)
        return all.filter { catPickerFold($0).contains(fq) }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    if query.isEmpty {
                        topSection
                    }
                    gridSection
                    actionsRow
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 28)
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(kind == .out ? "Categoria do gasto" : "Categoria da entrada")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Buscar categoria")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                    }
                    .accessibilityLabel("Fechar")
                }
            }
            .navigationDestination(isPresented: $showEditor) {
                CategoryEditor(kind: kind)
            }
            .alert("Nova categoria", isPresented: $showNew) {
                TextField("Nome da categoria", text: $newName)
                Button("Cancelar", role: .cancel) { newName = "" }
                Button("Criar") { create(newName) }
            } message: {
                Text(kind == .out ? "Ela aparece na lista de gastos." : "Ela aparece na lista de entradas.")
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .sensoryFeedback(.selection, trigger: picked)
    }

    // MARK: partes

    private var topSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Mais usadas")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Theme.text2)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 14) {
                    ForEach(store.maisUsadas(kind), id: \.self) { c in
                        Button { pick(c) } label: {
                            CatPickerTopItem(cat: c, on: c == selected)
                        }
                        .buttonStyle(.press)
                    }
                }
                .padding(.vertical, 4)
            }
            .scrollClipDisabled()
        }
    }

    @ViewBuilder private var gridSection: some View {
        let list = filtered
        VStack(alignment: .leading, spacing: 12) {
            Text(query.isEmpty ? "Todas" : "Resultados")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Theme.text2)
            if list.isEmpty {
                Button { create(query) } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "plus.circle.fill")
                            .font(.system(size: 22))
                            .foregroundStyle(Theme.green)
                        Text("Criar \u{201C}\(query.trimmingCharacters(in: .whitespaces))\u{201D}")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(.white)
                        Spacer()
                    }
                    .padding(14)
                    .surface(16, fill: Theme.s2)
                }
                .buttonStyle(.pressSoft)
            } else {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                    ForEach(list, id: \.self) { c in
                        Button { pick(c) } label: {
                            CatPickerCell(cat: c, on: c == selected)
                        }
                        .buttonStyle(.pressSoft)
                    }
                }
            }
        }
    }

    private var actionsRow: some View {
        HStack(spacing: 10) {
            Button {
                newName = ""
                showNew = true
            } label: {
                Label("Nova categoria", systemImage: "plus")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 46)
                    .tonal(Capsule(), .white, 0.08)
                    .contentShape(Capsule())
            }
            .buttonStyle(.press)

            Button { showEditor = true } label: {
                Label("Organizar", systemImage: "arrow.up.arrow.down")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 46)
                    .tonal(Capsule(), .white, 0.08)
                    .contentShape(Capsule())
            }
            .buttonStyle(.press)
        }
    }

    // MARK: ações

    private func pick(_ c: String) {
        picked += 1
        onPick(c)
        dismiss()
    }

    private func create(_ raw: String) {
        let nome = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        newName = ""
        guard !nome.isEmpty else { return }
        if let existente = all.first(where: { catPickerFold($0) == catPickerFold(nome) }) {
            pick(existente)
            return
        }
        let k = kind
        store.editConfig(["cats"]) { cfg in
            var l = cfg.cats(k)
            l.append(nome)
            cfg.setCats(k, l)
        }
        pick(nome)
    }
}

private func catPickerFold(_ s: String) -> String {
    s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "pt_BR"))
}

private struct CatPickerTopItem: View {
    let cat: String
    let on: Bool

    var body: some View {
        VStack(spacing: 7) {
            CatIcon(cat: cat, size: 52)
                .overlay(
                    RoundedRectangle(cornerRadius: 52 * 0.3 + 4, style: .continuous)
                        .strokeBorder(on ? Color.white : Color.clear, lineWidth: 2)
                        .padding(-4)
                )
            Text(cat)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(on ? .white : Theme.text2)
                .lineLimit(1)
                .frame(width: 70)
        }
    }
}

private struct CatPickerCell: View {
    let cat: String
    let on: Bool

    var body: some View {
        HStack(spacing: 10) {
            CatIcon(cat: cat, size: 36)
            Text(cat)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 4)
            if on {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(Theme.green)
            }
        }
        .padding(.horizontal, 10)
        .frame(height: 56)
        .surface(16, fill: on ? Theme.s3 : Theme.s2)
        .contentShape(Rectangle())
    }
}

// MARK: - Organizar categorias

/// Reordenar, renomear, apagar e criar categorias. Precisa estar dentro de um NavigationStack.
struct CategoryEditor: View {
    @Environment(Store.self) private var store

    @State private var tipo: Kind
    @State private var list: [String] = []
    @State private var loaded = false
    @State private var renaming: String? = nil
    @State private var renameText = ""
    @State private var showAdd = false
    @State private var addText = ""
    @State private var changed = 0

    init(kind: Kind) {
        _tipo = State(initialValue: kind)
    }

    var body: some View {
        List {
            Section {
                SegmentedPill(options: [(Kind.out, "Saídas"), (Kind.in, "Entradas")], selection: $tipo)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
            }
            Section {
                ForEach(list, id: \.self) { c in
                    CatEditorRow(cat: c)
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            if list.count > 1 {
                                Button(role: .destructive) { remove(c) } label: {
                                    Label("Apagar", systemImage: "trash")
                                }
                            }
                            Button {
                                renameText = c
                                renaming = c
                            } label: {
                                Label("Renomear", systemImage: "pencil")
                            }
                            .tint(Theme.blue)
                        }
                        .listRowBackground(Theme.s1)
                }
                .onMove(perform: move)
            } footer: {
                Text("Toque em Editar e arraste para mudar a ordem. Deslize para renomear ou apagar. Os lançamentos que você já fez não mudam de categoria ao apagar.")
                    .foregroundStyle(Theme.text3)
            }
            Section {
                Button {
                    addText = ""
                    showAdd = true
                } label: {
                    Label("Nova categoria", systemImage: "plus.circle.fill")
                        .foregroundStyle(Theme.green)
                }
                .listRowBackground(Theme.s1)
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.bg.ignoresSafeArea())
        .navigationTitle("Categorias")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                EditButton()
            }
        }
        .onAppear {
            if !loaded {
                list = store.config.cats(tipo)
                loaded = true
            }
        }
        .onChange(of: tipo) { _, novo in
            withAnimation(Theme.snappy) { list = store.config.cats(novo) }
        }
        .onChange(of: store.config.cats(tipo)) { _, atual in
            // chegou mudança da nuvem (ou nossa): a lista da tela acompanha
            if atual != list { withAnimation(Theme.snappy) { list = atual } }
        }
        .alert("Nova categoria", isPresented: $showAdd) {
            TextField("Nome da categoria", text: $addText)
            Button("Cancelar", role: .cancel) { addText = "" }
            Button("Criar") { add(addText) }
        }
        .alert("Renomear categoria", isPresented: renameBinding) {
            TextField("Nome", text: $renameText)
            Button("Cancelar", role: .cancel) { renaming = nil }
            Button("Salvar") { applyRename() }
        } message: {
            Text("Os lançamentos, limites e contas fixas dessa categoria passam a usar o nome novo.")
        }
        .sensoryFeedback(.selection, trigger: changed)
    }

    private var renameBinding: Binding<Bool> {
        Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })
    }

    // MARK: ações

    private func save() {
        let k = tipo
        let was = store.config.cats(k)
        let l = list
        store.editConfig(["cats"]) { cfg in
            cfg.setCats(k, Merge.list(was: was, mine: l, theirs: cfg.cats(k)))
        }
        changed += 1
    }

    private func move(from: IndexSet, to: Int) {
        list.move(fromOffsets: from, toOffset: to)
        save()
    }

    private func remove(_ c: String) {
        guard list.count > 1 else { return }
        withAnimation(Theme.snappy) { list.removeAll { $0 == c } }
        save()
    }

    private func add(_ raw: String) {
        let nome = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        addText = ""
        guard !nome.isEmpty, !list.contains(where: { catPickerFold($0) == catPickerFold(nome) }) else { return }
        withAnimation(Theme.snappy) { list.append(nome) }
        save()
    }

    private func applyRename() {
        guard let old = renaming else { return }
        renaming = nil
        let novo = renameText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !novo.isEmpty, novo != old else { return }
        guard !list.contains(where: { $0 != old && catPickerFold($0) == catPickerFold(novo) }) else { return }
        guard let i = list.firstIndex(of: old) else { return }
        let was = store.config.cats(tipo)
        list[i] = novo
        let k = tipo
        let l = list
        store.editConfig(["cats", "budgets", "fixos"]) { cfg in
            cfg.setCats(k, Merge.list(was: was, mine: l, theirs: cfg.cats(k)))
            var b = cfg.raw["budgets"]?.object ?? [:]
            if let v = b[old] {
                b.removeValue(forKey: old)
                b[novo] = v
            }
            cfg.raw["budgets"] = .object(b)
            let fixos = cfg.fixos.map { f -> Fixed in
                var x = f
                if x.cat == old && x.kind == k { x.cat = novo }
                return x
            }
            cfg.setFixos(fixos)
        }
        // lançamentos dessa categoria passam a usar o nome novo
        let afetados = store.months.values.flatMap { $0 }.filter { $0.cat == old && $0.kind == k }
        for e in afetados {
            var x = e
            x.cat = novo
            store.update(x)
        }
        changed += 1
    }
}

private struct CatEditorRow: View {
    let cat: String

    var body: some View {
        HStack(spacing: 12) {
            CatIcon(cat: cat, size: 32)
            Text(cat)
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(.white)
            Spacer()
        }
        .padding(.vertical, 2)
    }
}
