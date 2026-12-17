import XCTest

/// Usa o app de verdade no simulador: toca nas abas, lança um gasto pelo teclado e confere o extrato.
/// Roda em modo demonstração (dados de exemplo, sem internet e sem tocar na conta real).
final class PrecizeFlowTests: XCTestCase {
    private var app: XCUIApplication!
    private var n = 0

    private var dir: URL {
        URL(fileURLWithPath: ProcessInfo.processInfo.environment["SHOT_DIR"] ?? NSTemporaryDirectory())
    }

    override func setUp() {
        continueAfterFailure = true
        app = XCUIApplication()
        app.launchArguments = ["-demo", "1", "-screen", "none"]
        app.launch()
    }

    private func shot(_ name: String) {
        n += 1
        let png = XCUIScreen.main.screenshot().pngRepresentation
        try? png.write(to: dir.appendingPathComponent(String(format: "ui%02d-%@.png", n, name)))
    }

    private func pause(_ s: Double = 0.9) { Thread.sleep(forTimeInterval: s) }

    private func tapTab(_ label: String, file: StaticString = #filePath, line: UInt = #line) {
        // barra própria de vidro: cada aba tem o identificador "tab-<nome>"
        let b = app.buttons["tab-\(label)"].firstMatch
        if b.waitForExistence(timeout: 3) && b.isHittable { b.tap(); return }
        XCTFail("Aba \(label) não encontrada", file: file, line: line)
    }

    private func tapButton(_ label: String, timeout: Double = 3, file: StaticString = #filePath, line: UInt = #line) {
        let b = app.buttons[label].firstMatch
        if b.waitForExistence(timeout: timeout) && b.isHittable { b.tap(); return }
        let t = app.staticTexts[label].firstMatch
        if t.waitForExistence(timeout: 1) { t.tap(); return }
        XCTFail("Botão \(label) não encontrado", file: file, line: line)
    }

    func testFluxoCompleto() {
        XCTAssertTrue(app.staticTexts["Saldo em conta"].waitForExistence(timeout: 10), "Início não abriu")
        pause(1.2)
        shot("inicio")

        app.swipeUp(); pause(); shot("inicio-rolado")
        app.swipeDown(); pause(); shot("inicio-voltou")

        tapTab("Extrato"); pause(); shot("extrato")
        app.swipeUp(); pause(); shot("extrato-rolado")
        app.swipeDown(); pause(); shot("extrato-voltou")
        tapTab("Relatórios"); pause(); shot("relatorios")
        tapButton("Mês a mês"); pause(); shot("rel-mes")
        tapButton("Calendário"); pause(); shot("rel-calendario")
        tapButton("Pagamentos"); pause(); shot("rel-pagamentos")
        tapTab("Planejar"); pause(); shot("planejar")
        tapButton("Cartões"); pause(); shot("cartoes")
        tapButton("Fixas"); pause(); shot("fixas")
        tapButton("Metas"); pause(); shot("metas")
        tapTab("Início"); pause()

        // lançar um gasto de R$ 45,90 em Mercado
        tapTab("Lançar")
        XCTAssertTrue(app.staticTexts["QUANTO FOI?"].waitForExistence(timeout: 5), "Tela de lançar não abriu")
        pause(0.6)
        for k in ["4", "5", "9", "0"] { tapButton(k) }
        pause(0.4); shot("lancar-valor")
        tapButton("Escolha a categoria")
        pause(1.0); shot("lancar-categorias")
        tapButton("Mercado")
        pause(0.8); shot("lancar-pronto")
        tapButton("Lançar gasto")
        pause(0.5); shot("registrado")
        // fecha sozinho e volta para o Início com o aviso
        XCTAssertTrue(app.staticTexts["Saldo em conta"].waitForExistence(timeout: 6), "Não voltou para o Início depois de lançar")
        pause(0.4); shot("aviso-depois-de-lancar")

        // o lançamento novo precisa estar no extrato
        tapTab("Extrato"); pause()
        let tem4590 = NSPredicate(format: "label CONTAINS %@", "45,90")
        var novo = app.buttons.matching(tem4590).firstMatch
        if !novo.waitForExistence(timeout: 4) {
            novo = app.buttons.containing(tem4590).firstMatch
            if !novo.waitForExistence(timeout: 2) { novo = app.staticTexts.matching(tem4590).firstMatch }
        }
        XCTAssertTrue(novo.waitForExistence(timeout: 2), "O gasto novo não apareceu no Extrato")
        if novo.exists {
            novo.tap(); pause(1.0); shot("editar-lancamento")
            // Saída vermelha / Entrada verde no seletor e no valor (volta para Saída: sem mudança)
            tapButton("Entrada"); pause(0.7); shot("editar-entrada")
            tapButton("Saída"); pause(0.5)
            // puxar para baixo fecha de vez (sem ficar preso na metade)
            app.swipeDown(velocity: .fast); pause(0.8)
            if app.buttons["Fechar"].firstMatch.exists { app.swipeDown(velocity: .fast); pause(0.8) }
        }

        // busca do extrato: campo embaixo, sobre o teclado; barra de abas some e volta
        let busca = app.buttons["Buscar"].firstMatch
        let tocavel = expectation(for: NSPredicate(format: "isHittable == true"), evaluatedWith: busca)
        wait(for: [tocavel], timeout: 8)
        if busca.exists && busca.isHittable {
            busca.tap(); pause(0.8)
            app.typeText("merc"); pause(0.8); shot("busca")
            app.typeText("\n"); pause(0.9); shot("busca-aplicada")
            // a barra de abas precisa voltar quando o teclado desce
            let inicio = app.buttons["tab-Início"].firstMatch
            XCTAssertTrue(inicio.waitForExistence(timeout: 6), "A barra de abas não voltou depois da busca")
        }

        // perfil
        tapTab("Início"); pause(0.6)
        tapButton("Perfil"); pause(1.0); shot("perfil")
        // folha puxada para cima: precisa continuar de vidro (sem o cinza opaco)
        app.swipeUp(velocity: .slow); pause(1.0); shot("perfil-alto")
        let cats = app.buttons["perfil-cats-out"].firstMatch
        if cats.waitForExistence(timeout: 2) { cats.tap(); pause(1.0); shot("perfil-categorias") }
        for _ in 0..<3 { app.swipeDown(velocity: .fast); pause(0.6) }

        // saldo
        let card = app.buttons["saldo-card"].firstMatch
        if card.waitForExistence(timeout: 3) { card.tap() } else { tapButton("Saldo em conta") }
        pause(1.2); shot("saldo")
    }
}
