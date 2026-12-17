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
    var tab: AppTab = .home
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
    static var name: String {
        get {
            if let n = UserDefaults.standard.string(forKey: "perfil.nome"), !n.isEmpty { return n }
            return ""
        }
        set { UserDefaults.standard.set(newValue, forKey: "perfil.nome") }
    }
    static func display(email: String) -> String {
        if !name.isEmpty { return name }
        let base = email.split(separator: "@").first.map(String.init) ?? "Você"
        let limpo = base.split(whereSeparator: { ".-_0123456789".contains($0) }).first.map(String.init) ?? base
        return limpo.prefix(1).uppercased() + limpo.dropFirst()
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
