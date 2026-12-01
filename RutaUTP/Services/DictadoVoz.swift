//
//  DictadoVoz.swift
//  RutaUTP
//
//  Dictado por voz para la descripción de un reporte. El micrófono escucha
//  solo mientras la persona lo pide y el texto aparece en el campo en vivo.
//
//  - Usa el reconocimiento del propio iPhone cuando el idioma lo permite:
//    así el audio no sale del dispositivo.
//  - Idioma: el de la app. Si iOS no ofrece español de Perú, elige una
//    variante latinoamericana antes que la de España.
//  - Se detiene al tocar de nuevo, tras unos segundos de silencio, al llegar
//    al límite de caracteres, al tocar el campo para escribir, al salir de la
//    pantalla o al pasar la app a segundo plano.
//  - Al terminar deja la sesión de audio como estaba.
//

import Foundation
import AVFoundation
import Speech

@MainActor
final class DictadoVozModel: ObservableObject {

    enum Estado: Equatable {
        case inactivo
        /// Pidiendo permisos o encendiendo el micrófono.
        case preparando
        case escuchando
    }

    @Published private(set) var estado: Estado = .inactivo
    /// Último problema, listo para mostrar. Se limpia al volver a intentar.
    @Published private(set) var aviso: String?

    var escuchando: Bool { estado == .escuchando }

    /// Sin texto nuevo durante este tiempo, el dictado se detiene solo.
    private static let esperaSilencio: Duration = .seconds(8)

    private let motor = AVAudioEngine()
    private var solicitud: SFSpeechAudioBufferRecognitionRequest?
    private var tarea: SFSpeechRecognitionTask?
    private var capturaInstalada = false
    private var sesionAudioPrevia: (categoria: AVAudioSession.Category,
                                    modo: AVAudioSession.Mode,
                                    opciones: AVAudioSession.CategoryOptions)?
    private var preparacion: Task<Void, Never>?
    private var silencio: Task<Void, Never>?
    /// Texto que ya había en el campo: lo dictado se añade al final.
    private var textoBase = ""
    private var limite = 0
    private var huboTexto = false
    private var alTranscribir: ((String) -> Void)?
    /// Identifica la escucha en curso para descartar resultados tardíos.
    private var escucha = 0

    func alternar(texto: String, limite: Int, alTranscribir: @escaping (String) -> Void) {
        if estado == .inactivo {
            iniciar(texto: texto, limite: limite, alTranscribir: alTranscribir)
        } else {
            detener()
        }
    }

    func iniciar(texto: String, limite: Int, alTranscribir: @escaping (String) -> Void) {
        guard estado == .inactivo else { return }
        aviso = nil
        guard texto.count < limite else {
            aviso = L.t("La descripción ya llegó al límite de caracteres.",
                        "The description has already reached the character limit.")
            return
        }
        escucha += 1
        let actual = escucha
        estado = .preparando
        textoBase = texto
        self.limite = limite
        self.alTranscribir = alTranscribir
        huboTexto = false
        preparacion = Task { [weak self] in
            let permitido = await Self.pedirPermisos()
            guard let self, !Task.isCancelled, self.escucha == actual, self.estado == .preparando else { return }
            guard permitido else {
                self.terminar(aviso: L.t("Permite el micrófono y el reconocimiento de voz en Ajustes para dictar.",
                                         "Allow the microphone and speech recognition in Settings to dictate."))
                return
            }
            self.empezarEscucha(actual)
        }
    }

    /// Deja de escuchar. Lo ya dictado se queda en el campo.
    func detener() {
        guard estado != .inactivo else { return }
        terminar(aviso: nil)
    }

    // MARK: - Escucha

    private func empezarEscucha(_ actual: Int) {
        let noDisponible = L.t("El dictado no está disponible ahora. Inténtalo más tarde o escribe la descripción.",
                               "Dictation isn't available right now. Try again later or type the description.")
        guard let reconocedor = Self.reconocedor(), reconocedor.isAvailable else {
            terminar(aviso: noDisponible)
            return
        }
        let audio = AVAudioSession.sharedInstance()
        sesionAudioPrevia = (audio.category, audio.mode, audio.categoryOptions)
        do {
            try audio.setCategory(.record, mode: .measurement, options: .duckOthers)
            try audio.setActive(true, options: .notifyOthersOnDeactivation)
        } catch {
            terminar(aviso: noDisponible)
            return
        }

        let solicitud = SFSpeechAudioBufferRecognitionRequest()
        solicitud.shouldReportPartialResults = true
        solicitud.addsPunctuation = true
        if reconocedor.supportsOnDeviceRecognition {
            solicitud.requiresOnDeviceRecognition = true
        }

        let entrada = motor.inputNode
        let formato = entrada.outputFormat(forBus: 0)
        guard formato.sampleRate > 0, formato.channelCount > 0 else {
            terminar(aviso: noDisponible)
            return
        }
        Self.instalarCaptura(en: entrada, formato: formato, solicitud: solicitud)
        capturaInstalada = true
        motor.prepare()
        do {
            try motor.start()
        } catch {
            terminar(aviso: noDisponible)
            return
        }

        self.solicitud = solicitud
        tarea = Self.reconocer(con: reconocedor, solicitud: solicitud) { [weak self] texto, final, fallo in
            self?.recibir(texto: texto, final: final, fallo: fallo, escucha: actual)
        }
        estado = .escuchando
        AppHaptics.impact(.light)
        reiniciarEsperaSilencio(actual)
    }

    private func recibir(texto: String?, final: Bool, fallo: Bool, escucha actual: Int) {
        guard escucha == actual, estado == .escuchando else { return }
        if let texto, !texto.isEmpty {
            huboTexto = true
            let completo = componer(texto)
            if completo.count >= limite {
                alTranscribir?(String(completo.prefix(limite)))
                terminar(aviso: L.t("Llegaste al límite de caracteres.", "You reached the character limit."))
                return
            }
            alTranscribir?(completo)
            reiniciarEsperaSilencio(actual)
        }
        if final || fallo {
            terminar(aviso: huboTexto ? nil
                     : L.t("No se entendió el audio. Vuelve a intentarlo.",
                           "The audio wasn't clear. Try again."))
        }
    }

    /// Añade lo dictado a lo que ya estaba escrito.
    private func componer(_ transcripcion: String) -> String {
        guard let ultimo = textoBase.last else { return transcripcion }
        return textoBase + (ultimo.isWhitespace ? "" : " ") + transcripcion
    }

    private func reiniciarEsperaSilencio(_ actual: Int) {
        silencio?.cancel()
        silencio = Task { [weak self] in
            try? await Task.sleep(for: Self.esperaSilencio)
            guard let self, !Task.isCancelled, self.escucha == actual, self.estado == .escuchando else { return }
            self.detener()
        }
    }

    private func terminar(aviso nuevo: String?) {
        let estabaEscuchando = estado == .escuchando
        escucha += 1
        preparacion?.cancel()
        preparacion = nil
        silencio?.cancel()
        silencio = nil
        if motor.isRunning { motor.stop() }
        if capturaInstalada {
            motor.inputNode.removeTap(onBus: 0)
            capturaInstalada = false
        }
        solicitud?.endAudio()
        tarea?.cancel()
        solicitud = nil
        tarea = nil
        alTranscribir = nil
        restaurarSesionAudio()
        estado = .inactivo
        aviso = nuevo
        if estabaEscuchando { AppHaptics.impact(.light) }
    }

    private func restaurarSesionAudio() {
        guard let previa = sesionAudioPrevia else { return }
        sesionAudioPrevia = nil
        let audio = AVAudioSession.sharedInstance()
        // Desactivar devuelve el volumen a la música de otras apps.
        try? audio.setActive(false, options: .notifyOthersOnDeactivation)
        try? audio.setCategory(previa.categoria, mode: previa.modo, options: previa.opciones)
    }

    // MARK: - Sistema

    /// Pide, si hace falta, el reconocimiento de voz y el micrófono.
    nonisolated private static func pedirPermisos() async -> Bool {
        let voz: SFSpeechRecognizerAuthorizationStatus = await withCheckedContinuation { continuacion in
            SFSpeechRecognizer.requestAuthorization { continuacion.resume(returning: $0) }
        }
        guard voz == .authorized else { return false }
        return await AVAudioApplication.requestRecordPermission()
    }

    /// Reconocedor en el idioma de la app.
    private static func reconocedor() -> SFSpeechRecognizer? {
        let deseado = IdiomaManager.shared.idioma.locale
        let idioma = deseado.language.languageCode?.identifier
        let candidatos = SFSpeechRecognizer.supportedLocales()
            .filter { $0.language.languageCode?.identifier == idioma }
            .sorted { $0.identifier < $1.identifier }
        // Español de Perú; si no está, otra variante latinoamericana.
        let regiones = [deseado.region?.identifier].compactMap { $0 }
            + (idioma == "es" ? ["419", "US", "MX", "CO", "CL"] : [])
        let elegido = regiones.lazy
            .compactMap { region in candidatos.first { $0.region?.identifier == region } }
            .first ?? candidatos.first
        return elegido.flatMap { SFSpeechRecognizer(locale: $0) } ?? SFSpeechRecognizer()
    }

    /// Fuera del actor principal: el audio llega por un hilo propio.
    nonisolated private static func instalarCaptura(en entrada: AVAudioInputNode, formato: AVAudioFormat,
                                                     solicitud: SFSpeechAudioBufferRecognitionRequest) {
        entrada.installTap(onBus: 0, bufferSize: 1024, format: formato) { buffer, _ in
            solicitud.append(buffer)
        }
    }

    nonisolated private static func reconocer(
        con reconocedor: SFSpeechRecognizer,
        solicitud: SFSpeechAudioBufferRecognitionRequest,
        alRecibir: @escaping @Sendable @MainActor (String?, Bool, Bool) -> Void
    ) -> SFSpeechRecognitionTask {
        reconocedor.recognitionTask(with: solicitud) { resultado, error in
            let texto = resultado?.bestTranscription.formattedString
            let final = resultado?.isFinal ?? false
            let fallo = error != nil
            Task { @MainActor in alRecibir(texto, final, fallo) }
        }
    }
}
