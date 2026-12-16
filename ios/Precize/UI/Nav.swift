import SwiftUI
import Observation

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
    var toast: Toast?
    var extratoYM = Clock.ymNow()
    var relatoriosYM = Clock.ymNow()
    var planSection: PlanSection = .limites
    var extratoFilter: StatementFilter = .tudo

    @ObservationIgnored private var toastTask: Task<Void, Never>?

    func openLaunch(_ k: Kind = .out) {
        launch = LaunchRequest(kind: k)
    }

    func show(_ text: String, symbol: String = "checkmark.circle.fill", tint: Color = Theme.green, actionLabel: String = "Desfazer", action: (() -> Void)? = nil) {
        withAnimation(Theme.bouncy) {
            toast = Toast(text: text, symbol: symbol, tint: tint, actionLabel: actionLabel, action: action)
        }
        toastTask?.cancel()
        let espera: UInt64 = action == nil ? 2_400_000_000 : 4_500_000_000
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
