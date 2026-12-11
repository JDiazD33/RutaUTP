import XCTest
import UIKit

/// Toca los controles reales y comprueba el modelo confirmado por RealityKit,
/// no solo el texto de la opcion que SwiftUI tiene seleccionada.
final class Transportes3DUITests: XCTestCase {
    @MainActor
    func testLasSeisCombinacionesCarganAlPrimerToque() {
        let app = abrirApp()
        abrirGaleria(app)
        for (tipo, variante) in [("Micro", "Detallado"), ("Combi", "Detallado"),
                                 ("Colectivo", "Detallado"), ("Colectivo", "Original"),
                                 ("Combi", "Original"), ("Micro", "Original")] {
            elegirTipo(tipo, en: app)
            elegirVariante(variante, en: app)
            esperarModelo(tipo, variante, en: app)
            captura(modelo(app), nombre: tipo + "-" + variante)
        }
    }

    @MainActor
    func testCambiosRepetidosYCierreDuranteLaCargaConservanLaUltimaOpcion() {
        let app = abrirApp()
        abrirGaleria(app)
        elegirVariante("Original", en: app)
        esperarModelo("Micro", "Original", en: app)
        for tipo in ["Combi", "Colectivo", "Micro", "Colectivo", "Combi", "Micro"] {
            elegirTipo(tipo, en: app)
            elegirVariante("Detallado", en: app)
            elegirVariante("Original", en: app)
            elegirVariante("Detallado", en: app)
            esperarModelo(tipo, "Detallado", en: app)
        }
        elegirTipo("Colectivo", en: app)
        elegirVariante("Original", en: app)
        elegirVariante("Detallado", en: app)
        app.buttons["Cerrar"].tap()
        abrirGaleria(app)
        esperarModelo("Micro", "Detallado", en: app)
        XCUIDevice.shared.press(.home)
        app.activate()
        esperarModelo("Micro", "Detallado", en: app)
        captura(modelo(app), nombre: "Ultima-opcion-tras-reabrir")
    }

    @MainActor
    func testGiroZoomYRestablecerRespondenConCambiosEnElModelo() {
        let app = abrirApp()
        abrirGaleria(app)
        elegirVariante("Detallado", en: app)
        esperarModelo("Micro", "Detallado", en: app)
        for accion in ["izquierda", "derecha", "acercar", "alejar"] {
            comprobarCambioVisual(accion, en: app)
        }
        app.buttons["transportes3d.control.izquierda"].tap()
        app.buttons["transportes3d.control.acercar"].tap()
        comprobarCambioVisual("restablecer", en: app)
    }

    @MainActor
    private func abrirApp() -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--pantalla", "rutas", "--idioma", "es"]
        app.launch()
        return app
    }

    @MainActor
    private func abrirGaleria(_ app: XCUIApplication) {
        let abrir = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Transportes en 3D")).firstMatch
        XCTAssertTrue(abrir.waitForExistence(timeout: 15))
        abrir.tap()
        XCTAssertTrue(app.descendants(matching: .any)["transportes3d.tipo"].firstMatch.waitForExistence(timeout: 5))
    }

    @MainActor
    private func elegirTipo(_ tipo: String, en app: XCUIApplication) {
        let boton = app.buttons["transportes3d.tipo." + tipo.lowercased()]
        XCTAssertTrue(boton.waitForExistence(timeout: 5))
        XCTAssertTrue(boton.isHittable)
        boton.tap()
        XCTAssertTrue(boton.isSelected)
    }

    @MainActor
    private func elegirVariante(_ variante: String, en app: XCUIApplication) {
        let boton = app.buttons["transportes3d.variante." + variante.lowercased()]
        XCTAssertTrue(boton.waitForExistence(timeout: 5))
        XCTAssertTrue(boton.isHittable)
        boton.tap()
        XCTAssertTrue(boton.isSelected)
    }

    @MainActor
    private func modelo(_ app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)["transportes3d.modelo"].firstMatch
    }

    @MainActor
    private func esperarModelo(_ tipo: String, _ variante: String, en app: XCUIApplication) {
        let listo = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            self.modelo(app).value as? String == tipo + ", " + variante
                && app.buttons["transportes3d.control.restablecer"].isEnabled
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [listo], timeout: 30), .completed,
                       "Debe cargar \(tipo) \(variante) sin necesitar otro toque.\n\(app.debugDescription)")
        for accion in ["izquierda", "derecha", "acercar", "alejar", "restablecer"] {
            let boton = app.buttons["transportes3d.control." + accion]
            XCTAssertTrue(boton.isEnabled && boton.isHittable, accion)
        }
    }

    @MainActor
    private func comprobarCambioVisual(_ accion: String, en app: XCUIApplication) {
        // El giro y el zoom mueven el vehículo dentro de un visor fijo.
        // Durante el gesto XCTest puede perder el elemento de RealityKit.
        // Medir siempre la misma región y confirmar que sigue mostrando el mismo modelo.
        let visor = modelo(app)
        guard visor.waitForExistence(timeout: 15),
              let referencia = try? visor.snapshot(), !referencia.frame.isEmpty,
              let identificacion = referencia.value as? String,
              let pantalla = try? app.snapshot().frame, !pantalla.isEmpty,
              pantalla.contains(referencia.frame) else {
            return XCTFail("No se pudo medir el visor antes de \(accion)")
        }
        let marco = referencia.frame
        guard let inicial = imagenDelVisor(marco, en: pantalla) else {
            return XCTFail("No se pudo capturar el visor antes de \(accion)")
        }
        let anterior = pixeles(inicial)
        app.buttons["transportes3d.control." + accion].tap()
        let cambio = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            guard let visible = try? visor.snapshot(), visible.frame == marco,
                  visible.value as? String == identificacion,
                  let imagen = self.imagenDelVisor(marco, en: pantalla) else { return false }
            let actual = self.pixeles(imagen)
            let diferencia = zip(anterior, actual).reduce(0) { $0 + abs(Int($1.0) - Int($1.1)) }
            return Double(diferencia) / Double(max(actual.count, 1)) > 1.0
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [cambio], timeout: 15), .completed,
                       "\(accion) debe cambiar la imagen del vehiculo")
        let adjunto = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        adjunto.name = "Control-" + accion
        adjunto.lifetime = .keepAlways
        add(adjunto)
    }

    @MainActor
    private func imagenDelVisor(_ marco: CGRect, en pantalla: CGRect) -> UIImage? {
        guard let imagen = XCUIScreen.main.screenshot().image.cgImage else { return nil }
        let escala = CGAffineTransform(scaleX: CGFloat(imagen.width) / pantalla.width,
                                       y: CGFloat(imagen.height) / pantalla.height)
        let region = marco.offsetBy(dx: -pantalla.minX, dy: -pantalla.minY).applying(escala).integral
        guard let recorte = imagen.cropping(to: region) else { return nil }
        return UIImage(cgImage: recorte)
    }

    @MainActor
    private func pixeles(_ imagen: UIImage) -> [UInt8] {
        var datos = [UInt8](repeating: 0, count: 32 * 32 * 4)
        datos.withUnsafeMutableBytes { buffer in
            let contexto = CGContext(data: buffer.baseAddress, width: 32, height: 32,
                                     bitsPerComponent: 8, bytesPerRow: 32 * 4,
                                     space: CGColorSpaceCreateDeviceRGB(),
                                     bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            contexto.draw(imagen.cgImage!, in: CGRect(x: 0, y: 0, width: 32, height: 32))
        }
        return datos
    }

    @MainActor
    private func captura(_ elemento: XCUIElement, nombre: String) {
        let adjunto = XCTAttachment(screenshot: elemento.screenshot())
        adjunto.name = nombre
        adjunto.lifetime = .keepAlways
        add(adjunto)
    }
}
