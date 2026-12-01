import Combine
import CoreLocation
import Foundation

/// Las credenciales viven solo durante este viaje. El destinatario recibe únicamente la de lectura.
@MainActor
final class UbicacionEnVivo: ObservableObject {
    struct Sesion: Decodable {
        let reader: String
        fileprivate let writer: String
        let expires: TimeInterval
        var fin: Date { Date(timeIntervalSince1970: expires) }
    }

    @Published private(set) var sesion: Sesion?
    @Published private(set) var iniciando = false
    @Published private(set) var sinConexion = false
    @Published private(set) var puntoEnviado: CLLocation?
    @Published var aviso: String?

    let origen: URL?
    private let gps: LocationServiceProtocol
    private lazy var red = URLSession(configuration: .ephemeral, delegate: SinRedirecciones(), delegateQueue: nil)
    private var intento = UUID()
    private var lectura: Task<Void, Never>?
    private var envio: Task<Void, Never>?
    private var vencimiento: Task<Void, Never>?
    private var permiso: AnyCancellable?
    private var ultimoPunto: CLLocation?

    init(gps: LocationServiceProtocol) {
        self.gps = gps
        let valor = Bundle.main.object(forInfoDictionaryKey: "RutaUbicacionURL") as? String
        if let url = valor.flatMap(URL.init(string:)), url.scheme == "https", url.host?.isEmpty == false,
           url.user == nil, url.password == nil, url.query == nil, url.fragment == nil,
           url.path.isEmpty || url.path == "/" {
            origen = url
        } else {
            origen = nil
        }
    }

    var enlace: URL? {
        guard let origen, let sesion, sesion.fin > Date() else { return nil }
        var partes = URLComponents(url: origen.appendingPathComponent("ubicacion"), resolvingAgainstBaseURL: false)
        partes?.fragment = sesion.reader
        return partes?.url
    }

    func iniciar(minutos: Int, puntoInicial: CLLocation?) async -> URL? {
        guard let origen, !Task.isCancelled, !iniciando, sesion == nil,
              gps.authorizationStatus.isAuthorized else { return nil }
        let id = UUID()
        intento = id
        iniciando = true
        aviso = nil
        defer { if intento == id { iniciando = false } }
        do {
            try await esperarServicio(origen: origen, intento: id)
            guard intento == id, !Task.isCancelled, gps.authorizationStatus.isAuthorized else { return nil }
            // La lectura que se mostró al abrir la hoja puede haber caducado durante el arranque.
            let ubicacionReciente: CLLocation?
            if let puntoInicial, UbicacionPuntual.esValida(puntoInicial, ahora: Date(), precisionMaxima: 5000) {
                ubicacionReciente = puntoInicial
            } else {
                ubicacionReciente = await UbicacionPuntual.obtener(desde: gps, precisionMaxima: 5000)
            }
            guard intento == id, !Task.isCancelled, gps.authorizationStatus.isAuthorized else { return nil }
            guard let punto = ubicacionReciente else {
                aviso = L.t("Aún no hay una ubicación reciente.", "A recent location is not available yet.")
                return nil
            }
            var datos = Self.datos(punto)
            datos["duration"] = minutos * 60
            let respuesta = try await solicitar("POST", datos: datos)
            let nueva = try JSONDecoder().decode(Sesion.self, from: respuesta)
            guard intento == id, !Task.isCancelled, gps.authorizationStatus.isAuthorized,
                  nueva.fin > Date() else {
                revocar(nueva)
                return nil
            }
            sesion = nueva
            puntoEnviado = punto
            ultimoPunto = punto
            gps.permitirSegundoPlanoAlCompartir(true)
            let stream = gps.currentLocation(requirement: .mapDisplay)
            gps.startUpdating()
            lectura = Task { [weak self] in
                for await lugar in stream {
                    guard let self, !Task.isCancelled, intento == id else { return }
                    if UbicacionPuntual.esValida(lugar, ahora: Date(), precisionMaxima: 5000),
                       lugar.timestamp >= (ultimoPunto?.timestamp ?? .distantPast) {
                        ultimoPunto = lugar
                    }
                }
            }
            permiso = gps.authorizationPublisher.sink { [weak self] estado in
                if !estado.isAuthorized { self?.detener() }
            }
            envio = Task { [weak self] in
                while !Task.isCancelled {
                    do { try await Task.sleep(for: .seconds(10)) } catch { return }
                    guard let self, intento == id else { return }
                    await actualizar(nueva, id: id)
                }
            }
            vencimiento = Task { [weak self] in
                do { try await Task.sleep(for: .seconds(max(0, nueva.fin.timeIntervalSinceNow))) } catch { return }
                if self?.intento == id { self?.detener() }
            }
            return enlace
        } catch {
            if intento == id && !Task.isCancelled {
                aviso = L.t("No se pudo crear el enlace. Revisa tu conexión y vuelve a intentar.",
                            "Couldn’t create the link. Check your connection and try again.")
            }
            return nil
        }
    }

    func detener() {
        intento = UUID()
        lectura?.cancel()
        envio?.cancel()
        vencimiento?.cancel()
        permiso?.cancel()
        let anterior = sesion
        sesion = nil
        ultimoPunto = nil
        puntoEnviado = nil
        iniciando = false
        sinConexion = false
        aviso = nil
        if let anterior {
            gps.permitirSegundoPlanoAlCompartir(false)
            revocar(anterior)
        }
    }

    private func actualizar(_ actual: Sesion, id: UUID) async {
        guard actual.fin > Date(), gps.authorizationStatus.isAuthorized else { detener(); return }
        var datos: [String: Any] = [:]
        let punto = ultimoPunto
        if let punto, UbicacionPuntual.esValida(punto, ahora: Date(), precisionMaxima: 5000) {
            datos = Self.datos(punto)
        }
        do {
            _ = try await solicitar("PUT", clave: actual.writer, datos: datos)
            if intento == id {
                if !datos.isEmpty, punto?.timestamp != puntoEnviado?.timestamp { puntoEnviado = punto }
                if sinConexion { sinConexion = false }
            }
        } catch let error as ErrorHTTP where error.codigo == 410 {
            if intento == id {
                detener()
                aviso = L.t("Este enlace ha finalizado.", "This link has ended.")
            }
        } catch {
            if intento == id && !sinConexion { sinConexion = true }
        }
    }

    private func revocar(_ sesion: Sesion) {
        Task {
            // El GPS ya está detenido. Reintentar el borrado si se perdió la conexión al bajar.
            for pausa in [0, 3, 12] {
                if pausa > 0 { try? await Task.sleep(for: .seconds(pausa)) }
                do {
                    _ = try await solicitar("DELETE", clave: sesion.writer)
                    return
                } catch let error as ErrorHTTP where error.codigo == 410 { return }
                catch { continue }
            }
        }
    }

    /// El GET sin credenciales devuelve 410 en JSON cuando la API está lista.
    /// Esperar con una lectura permite reintentar sin enviar coordenadas ni duplicar el POST.
    private func esperarServicio(origen: URL, intento id: UUID) async throws {
        let reloj = ContinuousClock()
        let limite = reloj.now.advanced(by: .seconds(90))
        var req = URLRequest(url: origen.appendingPathComponent("api/ubicacion"))
        req.cachePolicy = .reloadIgnoringLocalCacheData
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        while reloj.now < limite {
            try Task.checkCancellation()
            guard intento == id, gps.authorizationStatus.isAuthorized else { throw CancellationError() }
            let restante = reloj.now.duration(to: limite)
            req.timeoutInterval = min(12, max(1, Double(restante.components.seconds)))
            do {
                let (_, respuesta) = try await red.data(for: req)
                guard let http = respuesta as? HTTPURLResponse else { throw URLError(.badServerResponse) }
                if http.statusCode == 410 && http.mimeType == "application/json" { return }
                // Mientras inicia, el alojamiento puede responder con una página de espera.
                let paginaDeEspera = (200..<300).contains(http.statusCode) && http.mimeType == "text/html"
                guard paginaDeEspera || [408, 502, 503, 504].contains(http.statusCode) else {
                    throw ErrorHTTP(codigo: http.statusCode)
                }
            } catch let error as URLError where error.code == .timedOut || error.code == .networkConnectionLost {
                // Durante el arranque puede agotarse el plazo de una consulta individual.
            }
            try await reloj.sleep(until: min(limite, reloj.now.advanced(by: .seconds(2))))
        }
        throw URLError(.timedOut)
    }

    private struct ErrorHTTP: Error { let codigo: Int }

    private func solicitar(_ metodo: String, clave: String? = nil, datos: [String: Any]? = nil) async throws -> Data {
        guard let origen else { throw URLError(.badURL) }
        var req = URLRequest(url: origen.appendingPathComponent("api/ubicacion"))
        req.httpMethod = metodo
        req.timeoutInterval = 8
        req.cachePolicy = .reloadIgnoringLocalCacheData
        if let clave { req.setValue("Bearer " + clave, forHTTPHeaderField: "Authorization") }
        if let datos {
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try JSONSerialization.data(withJSONObject: datos)
        }
        let (data, respuesta) = try await red.data(for: req)
        let codigo = (respuesta as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(codigo) else { throw ErrorHTTP(codigo: codigo) }
        return data
    }

    private static func datos(_ lugar: CLLocation) -> [String: Any] {
        ["latitude": lugar.coordinate.latitude, "longitude": lugar.coordinate.longitude,
         "accuracy": lugar.horizontalAccuracy, "timestamp": lugar.timestamp.timeIntervalSince1970]
    }
}

/// Una redirección nunca debe reenviar una posición o su credencial a otro host.
private final class SinRedirecciones: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}
