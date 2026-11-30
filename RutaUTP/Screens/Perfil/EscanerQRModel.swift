// EscanerQRModel.swift
// Separado por responsabilidad; conserva el comportamiento existente.

import Foundation
import Combine
import AVFoundation
import CoreImage
import UIKit

// MARK: - Modelo

@MainActor
final class EscanerQRModel: ObservableObject {

    @Published private(set) var estado: EstadoCamaraQR = .comprobando
    @Published private(set) var resultado: ResultadoQR?
    @Published private(set) var pagoRealizado = false
    /// Constancia del último pago; mientras exista, tapa el lector.
    @Published private(set) var constancia: ConstanciaPago?
    @Published private(set) var linternaEncendida = false
    /// `true` si el dispositivo tiene linterna. Lo informa la propia cámara al
    /// configurarse, para no consultarlo después desde otro hilo.
    @Published private(set) var linternaDisponible = false
    /// Motivo por el que una foto elegida no sirvió (no tenía un QR).
    @Published private(set) var avisoFoto: String?

    let camara = CamaraQR()

    // El callback y los observadores de @Published pueden reentrar de forma
    // síncrona. La guarda se activa antes de cualquier publicación del pago.
    private var pagoEnCurso = false
    private var arranqueGuard = StartGuard()
    private var lecturasActivas = true
    /// Mientras se elige o se lee una foto, la cámara sigue encendida detrás
    /// de la hoja, pero sus lecturas se ignoran: un QR que pase por delante no
    /// se adelanta a la imagen elegida, y al volver la vista previa sigue viva
    /// y la linterna conserva su estado.
    private var eligiendoFoto = false
    private var leyendoFoto = false

    init() {
        let camara = camara
        camara.alLeer = { [weak self, weak camara] texto, captura in
            Task { @MainActor [weak self, weak camara] in
                guard let self, let camara, self.lecturasActivas,
                      !self.eligiendoFoto, !self.leyendoFoto,
                      camara.identidadDeCaptura == captura else { return }
                self.recibir(texto)
            }
        }
    }

    func comenzar() async {
        guard !Task.isCancelled else { return }
        let token = arranqueGuard.begin()
        lecturasActivas = true
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            break

        case .notDetermined:
            let concedido = await AVCaptureDevice.requestAccess(for: .video)
            guard !Task.isCancelled, arranqueGuard.isCurrent(token) else { return }

            guard concedido else {
                estado = .denegado
                return
            }

        default:
            estado = .denegado
            return
        }

        guard !Task.isCancelled, arranqueGuard.isCurrent(token) else { return }

        // (se pudo configurar, tiene linterna). El nombre no puede ser
        // `resultado`: ensombrecería la propiedad publicada del mismo nombre.
        let arranque = await withCheckedContinuation {
            (continuacion: CheckedContinuation<(Bool, Bool), Never>) in
            camara.preparar { hayLinterna in
                continuacion.resume(returning: (true, hayLinterna))
            } fallo: {
                continuacion.resume(returning: (false, false))
            }
        }

        guard !Task.isCancelled, arranqueGuard.isCurrent(token) else { return }
        estado = arranque.0 ? .listo : .sinCamara
        linternaDisponible = arranque.1

        if arranque.0, resultado == nil, lecturasActivas,
           !Task.isCancelled, arranqueGuard.isCurrent(token) { camara.arrancar() }
    }

    func detener() {
        arranqueGuard.invalidate()
        lecturasActivas = false
        camara.apagarLinterna()
        camara.detener()
        linternaEncendida = false
    }

    /// Deja el lector listo para otra lectura.
    func reanudar() {
        // No reemplazar una lectura mientras su callback está debitando.
        guard !pagoEnCurso else { return }
        // También proteger las publicaciones del reinicio: sus observadores
        // no deben cobrar una tarjeta que está siendo retirada.
        pagoEnCurso = true
        defer { pagoEnCurso = false }
        resultado = nil
        pagoRealizado = false
        constancia = nil
        avisoFoto = nil
        // Una lectura de ejemplo no configura ni autoriza la cámara.
        if estado == .listo, lecturasActivas { camara.arrancar() }
    }

    func puedePagar(_ lectura: ResultadoQR) -> Bool {
        resultado?.id == lectura.id && !pagoRealizado && !pagoEnCurso
            && lectura.importeParaPagoDemo != nil
    }

    /// nil no invoca el monedero. Un fallo conserva la lectura para reintento;
    /// solo un éxito la consume, sin deduplicar futuros viajes con el mismo QR.
    func pagar(_ lectura: ResultadoQR, onPagar: @MainActor (Double) -> Bool) -> Bool? {
        guard puedePagar(lectura) else { return nil }
        pagoEnCurso = true
        defer { pagoEnCurso = false }

        guard let importe = lectura.importeParaPagoDemo,
              let pagado = lectura.pagarDemo(onPagar: onPagar) else { return nil }
        if pagado, resultado?.id == lectura.id {
            pagoRealizado = true
            // Todavía dentro de la guarda: los observadores de la constancia
            // tampoco pueden reentrar ni reiniciar la lectura pagada.
            constancia = ConstanciaPago(importe: importe, fecha: Date(),
                                        cobrador: lectura.campos.titular,
                                        billetera: lectura.campos.billetera,
                                        operacion: ConstanciaPago.nuevaOperacion())
        }
        return pagado
    }

    func alternarLinterna() {
        guard lecturasActivas, estado == .listo else { return }
        let token = arranqueGuard.generation
        camara.alternarLinterna { [weak self] encendida in
            Task { @MainActor in
                guard let self, self.lecturasActivas,
                      self.arranqueGuard.isCurrent(token) else { return }
                self.linternaEncendida = encendida
                AppHaptics.selection()
            }
        }
    }

    /// Lectura de ejemplo, para poder probar el pago donde no hay cámara
    /// (el simulador) o cuando el permiso está denegado.
    func simularLectura(texto: String? = nil) {
        recibir(texto ?? PagoQR.cargaUtil(importe: nil))
    }

    // MARK: - Fotos

    /// Antes de abrir Fotos. Como «Ir a galería» en las apps de bancos: sirve
    /// para un QR que llegó como captura o que está guardado en el carrete.
    func empezarAElegirFoto() {
        guard resultado == nil else { return }
        avisoFoto = nil
        eligiendoFoto = true
    }

    /// Al cerrarse la hoja de Fotos, con o sin imagen. La imagen, si la hay,
    /// llega por `leerFoto(_:)`.
    func terminarDeElegirFoto() {
        eligiendoFoto = false
    }

    /// Busca un QR en la imagen elegida. Si lo encuentra, entra por el mismo
    /// camino que una lectura de la cámara.
    func leerFoto(_ imagen: UIImage) async {
        guard lecturasActivas, !leyendoFoto, resultado == nil else { return }
        leyendoFoto = true
        let texto = await Task.detached(priority: .userInitiated) {
            Self.textoQR(en: imagen)
        }.value
        leyendoFoto = false

        // El lector pudo cerrarse mientras se analizaba la imagen.
        guard lecturasActivas, resultado == nil else { return }
        guard let texto else {
            avisoFoto = L.t("No se encontró un QR en esa imagen.",
                            "No QR code was found in that image.")
            AppHaptics.warning()
            return
        }
        recibir(texto)
    }

    /// Primer QR con contenido de la imagen. Core Image lo resuelve igual en el
    /// dispositivo y en el simulador.
    nonisolated static func textoQR(en imagen: UIImage) -> String? {
        guard let ci = CIImage(image: imagen),
              let detector = CIDetector(ofType: CIDetectorTypeQRCode, context: nil,
                                        options: [CIDetectorAccuracy: CIDetectorAccuracyHigh])
        else { return nil }

        return detector.features(in: ci)
            .compactMap { ($0 as? CIQRCodeFeature)?.messageString }
            .first { !$0.isEmpty }
    }

    private func recibir(_ texto: String) {
        guard !pagoEnCurso, resultado == nil else { return }
        pagoEnCurso = true
        defer { pagoEnCurso = false }

        avisoFoto = nil
        resultado = ResultadoQR(texto: texto, campos: PagoQR.leer(texto))
        AppHaptics.success()

        camara.detener()
    }
}
