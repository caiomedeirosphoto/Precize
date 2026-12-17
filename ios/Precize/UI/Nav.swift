import SwiftUI
import Observation
import UIKit

enum AppTab: Hashable {
    case home, extrato, relatorios, planejar, add
}

struct LaunchRequest: Identifiable, Equatable {
    let id = UUID()
    var kind: Kind
}

struct Toast: Identifiable, Equatable {
    let id = UUID()
    var text: String
    var symbol: String = "checkmark.circle.fill"
    var tint: Color = Theme.green
    var actionLabel: String = "Desfazer"
    var action: (() -> Void)? = nil
    static func == (a: Toast, b: Toast) -> Bool { a.id == b.id }
}

/// Estado de navegação do app inteiro (abas, telas abertas e avisos)
@MainActor @Observable
final class Nav {
    var tab: AppTab = .home {
        // guardada no mesmo instante da troca (e não num onChange, que chega um quadro depois):
        // assim a aba que sai nunca some antes da nova cobrir a tela
        didSet { if oldValue != tab { leavingTab = oldValue } }
    }
    /// aba que está saindo; fica inteira por baixo enquanto a nova aparece
    var leavingTab: AppTab?
    /// busca do Extrato aberta (campo embaixo, sobre o teclado): a barra de abas sai de cena
    var searchActive = false
    /// barra de abas menor enquanto a pessoa rola para baixo (volta ao puxar para cima)
    var barCompact = false
    var launch: LaunchRequest?
    var editing: Entry?
    var showProfile = false
    var showSaldo = false
    /// de onde a folha "cresce" (transição de zoom a partir do toque)
    var zoomSource = ""
    var saldoSource = ""
    var toast: Toast?
    var extratoYM = Clock.ymNow()
    var relatoriosYM = Clock.ymNow()
    var planSection: PlanSection = .limites
    var extratoFilter: StatementFilter = .tudo

    @ObservationIgnored private var toastTask: Task<Void, Never>?

    /// Abre o lançamento crescendo a partir do item tocado
    func open(_ e: Entry, from source: String = "") {
        zoomSource = source
        editing = e
    }

    func openSaldo(from source: String = "") {
        saldoSource = source
        showSaldo = true
    }

    func openLaunch(_ k: Kind = .out) {
        launch = LaunchRequest(kind: k)
    }

    func show(_ text: String, symbol: String = "checkmark.circle.fill", tint: Color = Theme.green, actionLabel: String = "Desfazer", action: (() -> Void)? = nil) {
        withAnimation(Theme.bouncy) {
            toast = Toast(text: text, symbol: symbol, tint: tint, actionLabel: actionLabel, action: action)
        }
        toastTask?.cancel()
        // com VoiceOver o aviso fica o dobro do tempo (HIG: nada que some rápido demais)
        let base: UInt64 = action == nil ? 2_400_000_000 : 4_500_000_000
        let espera = UIAccessibility.isVoiceOverRunning ? base * 2 : base
        toastTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: espera)
            guard !Task.isCancelled else { return }
            withAnimation(Theme.spring) { self?.toast = nil }
        }
    }

    func hideToast() {
        toastTask?.cancel()
        withAnimation(Theme.spring) { toast = nil }
    }
}

enum PlanSection: String, CaseIterable, Hashable {
    case limites = "Limites", cartoes = "Cartões", fixas = "Fixas", metas = "Metas"
}

enum StatementFilter: String, CaseIterable, Hashable {
    case tudo = "Tudo", saidas = "Saídas", entradas = "Entradas", pendentes = "Pendentes"
}

/// Nome mostrado no app (guardado só neste iPhone)
enum Profile {
    private static let ligacoes: Set<String> = ["da", "de", "do", "das", "dos", "e", "di", "du", "van", "von"]

    /// Nome para a saudação: primeiro nome, e o segundo junto só se couber sem ficar comprido
    static func short(_ nome: String) -> String {
        let partes = nome.split(whereSeparator: { $0 == " " }).map(String.init)
        guard let primeiro = partes.first else { return "" }
        let curto = primeiro.count > 14 ? String(primeiro.prefix(14)) : primeiro
        if partes.count > 1 {
            let segundo = partes[1]
            if !ligacoes.contains(segundo.lowercased()), curto.count + 1 + segundo.count <= 16 {
                return curto + " " + segundo
            }
        }
        return curto
    }

    /// Nome completo para o perfil; sem nome escolhido, mostra um convite
    static func full(_ nome: String) -> String { nome.isEmpty ? "Seu nome" : nome }

    /// Letra do avatar
    static func initial(_ nome: String, email: String) -> String {
        if let c = nome.first { return String(c).uppercased() }
        return email.first.map { String($0).uppercased() } ?? "P"
    }
}

// MARK: - Zoom a partir do toque (a folha cresce do elemento tocado)

extension EnvironmentValues {
    @Entry var zoomNS: Namespace.ID? = nil
}

private struct ZoomSourceModifier: ViewModifier {
    @Environment(\.zoomNS) private var ns
    let id: String
    func body(content: Content) -> some View {
        if let ns { content.matchedTransitionSource(id: id, in: ns) } else { content }
    }
}

extension View {
    /// Marca este elemento como origem do zoom
    func zoomSource(_ id: String) -> some View { modifier(ZoomSourceModifier(id: id)) }

    /// Aplica o zoom na folha quando ela veio de um elemento marcado
    @ViewBuilder
    func zoomTransition(_ id: String, in ns: Namespace.ID) -> some View {
        if id.isEmpty { self } else { navigationTransition(.zoom(sourceID: id, in: ns)) }
    }
}
