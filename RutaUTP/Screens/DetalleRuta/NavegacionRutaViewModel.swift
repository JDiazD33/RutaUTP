// NavegacionRutaViewModel.swift
// Estado de la navegación sobre el recorrido de una línea: avance, paradero
// de bajada elegido y avisos de llegada.

import Foundation
import Combine
import CoreLocation

// MARK: - ViewModel
@MainActor
final class NavegacionRutaViewModel: ObservableObject {

    enum Estado: Equatable {
        case vistaPrevia
        case enSalida
        case esperandoGPS
        case sinRecorrido
        case sinPermiso
        case enRuta
        case fueraDeRuta(metros: Double)
        case cercaDestino
        /// El avance superó el paradero elegido sin detenerse cerca de él.
        case destinoPasado
        case finalizado
    }

    /// Paradero situado sobre el recorrido, en orden de viaje.
    struct ParadaEnRuta: Identifiable, Equatable {
        /// Posición en el orden de viaje. Un recorrido circular repite
        /// paraderos, así que el `id` del feed no basta para distinguirlos.
        let id: Int
        let paradero: ParaderoGTFS
        /// Avance 0...1 del recorrido en el que se encuentra.
        let fraccion: Double
    }

    enum Velocidad: Double, CaseIterable {
        case media = 0.5, normal = 1, triple = 3, quintuple = 5, decuple = 10, veinte = 20

        var texto: String {
            (self == .media ? FormatoNumero.decimal(rawValue) : String(Int(rawValue))) + "×"
        }
    }

    // Publicados para la UI
    @Published private(set) var estado: Estado = .vistaPrevia
    @Published private(set) var progreso: Double = 0
    @Published private(set) var distanciaRestanteM: Double = 0
    @Published private(set) var paraderoSiguiente: ParaderoGTFS?
    @Published private(set) var paraderosRestantes: Int = 0
    @Published private(set) var posicion: CLLocationCoordinate2D?
    /// Una referencia imprecisa solo adelanta la cámara. No cambia el avance.
    @Published private(set) var referenciaGPS: CLLocationCoordinate2D?
    @Published private(set) var gpsAutorizado = false
    @Published private(set) var precisionReducida = false
    @Published private(set) var heading: Double = 0
    @Published private(set) var paraderoCercano: ParaderoGTFS?
    @Published private(set) var distanciaParaderoM: Double?
    @Published private(set) var haEntradoEnRuta = false
    /// Paraderos sobre el recorrido, listos para elegir dónde bajar.
    @Published private(set) var paradas: [ParadaEnRuta] = []
    /// Paradero donde la persona quiere bajar. `nil`: el final de la línea.
    @Published private(set) var destino: ParadaEnRuta?
    @Published private(set) var modoDemo = false
    @Published private(set) var demoPausada = false
    @Published private var esperaSalida: TimeInterval = 0
    @Published var velocidadDemo: Velocidad = .quintuple
    @Published private(set) var preparandoParaderos = false

    var enVistaPrevia: Bool { estado == .vistaPrevia || estado == .sinRecorrido }
    var usaGPS: Bool { !enVistaPrevia && !modoDemo }
    var segundosParaSalir: Int { Int(ceil(esperaSalida)) }

    let ruta: RutaOpcion
    let shape: [CLLocationCoordinate2D]
    let distanciaTotalM: Double

    private let locationService: LocationServiceProtocol
    private var ultimaLectura: CLLocation?
    private var locationTask: Task<Void, Never>?
    private var demoTask: Task<Void, Never>?
    private var actividadVisual = true
    @Published private(set) var ajustandoDemo = false
    /// Avance en el que la persona entró al recorrido: desde ahí se mide su viaje.
    private var fraccionSubida: Double?
    private let distanciasAcumuladas: [Double]

    init(ruta: RutaOpcion, locationService: LocationServiceProtocol) {
        self.ruta = ruta
        self.locationService = locationService
        // Conservar cada esquina para que el micro no atraviese manzanas.
        shape = ruta.shape
        distanciasAcumuladas = RecorridoVigente.acumuladas(ruta.shape)
        distanciaTotalM = distanciasAcumuladas.last ?? 0
        distanciaRestanteM = distanciaTotalM
        guard shape.count >= 2, distanciaTotalM > 0 else {
            estado = .sinRecorrido
            return
        }
        preparandoParaderos = !ruta.paraderos.isEmpty
        heading = rumboEnFraccion(0)
    }

    /// Hay un viaje en marcha que se perdería al cerrar la pantalla.
    var viajeEnCurso: Bool { usaGPS && haEntradoEnRuta && estado != .finalizado }

    /// Proyecta cada paradero sobre el trazado (fracción 0...1).
    ///
    /// Se ejecuta fuera del hilo principal para no bloquear la aparición de la
    /// pantalla. El orden del feed distingue dos pasadas por la misma avenida.
    func prepararParaderos() async {
        guard preparandoParaderos else { return }
        let trazado = shape
        let paraderos = ruta.paraderos
        let acumuladas = distanciasAcumuladas
        let avances = await Task.detached(priority: .userInitiated) {
            RecorridoVigente.avances(de: paraderos, en: trazado, acumuladas: acumuladas)
        }.value
        guard !Task.isCancelled else { return }
        paradas = zip(paraderos, avances).enumerated().map { indice, parada in
            ParadaEnRuta(id: indice, paradero: parada.0, fraccion: parada.1 / distanciaTotalM)
        }.sorted { $0.fraccion < $1.fraccion }
        preparandoParaderos = false
        actualizarParaderos()
    }

    // MARK: - Paradero de bajada

    /// Avance del recorrido en el que termina el viaje de la persona.
    private var fraccionDestino: Double { destino?.fraccion ?? 1 }

    /// Nombre del paradero donde termina el viaje.
    var nombreDestino: String { destino?.paradero.nombreVisible ?? ruta.paradaFinVisible }

    /// Punto del mapa donde termina el viaje.
    var coordenadaDestino: CLLocationCoordinate2D? {
        guard shape.count >= 2 else { return nil }
        return destino == nil ? shape.last : coordenadaEnFraccion(fraccionDestino)
    }

    /// Solo las lecturas reales necesitan tolerancia al ruido del GPS.
    private var limitePasado: Double { progreso + (usaGPS && haEntradoEnRuta ? 0.001 : 0) }

    /// Un paradero que ya quedó atrás no se puede elegir para bajar.
    func yaPaso(_ parada: ParadaEnRuta) -> Bool {
        haEntradoEnRuta && parada.fraccion <= limitePasado
    }

    /// Cambia el paradero de bajada. `nil` vuelve al final de la línea.
    func elegirDestino(_ parada: ParadaEnRuta?) {
        if let parada, yaPaso(parada) || parada.fraccion == 0 { return }
        destino = parada
        actualizarRestante()
        actualizarParaderos()
        guard !enVistaPrevia, estado != .enSalida, estado != .sinPermiso, estado != .esperandoGPS else { return }
        // Una llegada o un aviso anteriores ya no corresponden al nuevo destino.
        if case .fueraDeRuta = estado { return }
        estado = distanciaRestanteM < 180 ? .cercaDestino : .enRuta
        if modoDemo { reanudarDemo() }
    }

    private func actualizarRestante() {
        distanciaRestanteM = max(0, distanciaTotalM * (fraccionDestino - progreso))
    }

    /// Las paradas ya están ordenadas. Buscar los extremos evita recorrer
    /// la lista completa en cada fotograma del viaje.
    private func primeraParada(despuesDe fraccion: Double) -> Int {
        var inicio = 0, fin = paradas.count
        while inicio < fin {
            let medio = (inicio + fin) / 2
            if paradas[medio].fraccion <= fraccion { inicio = medio + 1 } else { fin = medio }
        }
        return inicio
    }

    private func actualizarParaderos() {
        let inicio = primeraParada(despuesDe: limitePasado)
        let fin = destino == nil ? paradas.count : primeraParada(despuesDe: fraccionDestino)
        let cantidad = max(0, fin - inicio)
        let siguiente = cantidad > 0 ? paradas[inicio].paradero : destino?.paradero ?? paradas.last?.paradero
        if paraderosRestantes != cantidad { paraderosRestantes = cantidad }
        if paraderoSiguiente != siguiente { paraderoSiguiente = siguiente }
    }

    /// Avance 0...1 del viaje de la persona, desde donde subió hasta donde baja.
    var progresoViaje: Double {
        guard haEntradoEnRuta else { return 0 }
        let inicio = min(fraccionSubida ?? 0, progreso)
        let tramo = fraccionDestino - inicio
        guard tramo > 0 else { return estado == .finalizado ? 1 : 0 }
        return max(0, min(1, (progreso - inicio) / tramo))
    }

    // MARK: - Ciclo de vida
    func iniciarGPS() {
        guard estado != .sinRecorrido else { return }
        terminar()
        reiniciarProgreso()
        modoDemo = false
        conectarGPS()
    }

    /// Al volver de Ajustes solo se reactiva el GPS si la persona lo eligió.
    func actualizarPermisoGPS() {
        guard usaGPS, estado != .finalizado else { return }
        if locationService.authorizationStatus.isDenied || (locationService as? LocationService)?.precisionReducida == true {
            if locationService.authorizationStatus != .notDetermined { mostrarFaltaPermiso() }
        } else if estado == .sinPermiso || locationTask == nil {
            conectarGPS()
        }
    }

    private func mostrarFaltaPermiso() {
        locationTask?.cancel()
        locationTask = nil
        gpsAutorizado = false
        posicion = nil
        ultimaLectura = nil
        referenciaGPS = nil
        precisionReducida = locationService.authorizationStatus.isAuthorized
            && (locationService as? LocationService)?.precisionReducida == true
        estado = .sinPermiso
    }

    private func conectarGPS() {
        estado = .esperandoGPS
        if locationService.authorizationStatus != .notDetermined {
            comenzarLecturas()
            return
        }
        locationTask = Task { @MainActor [weak self] in
            guard let self else { return }
            _ = await self.locationService.requestPermission()
            guard !Task.isCancelled else { return }
            self.comenzarLecturas()
        }
    }

    private func comenzarLecturas() {
        guard locationService.authorizationStatus.isAuthorized,
              (locationService as? LocationService)?.precisionReducida != true else {
            mostrarFaltaPermiso()
            return
        }
        precisionReducida = false
        gpsAutorizado = true
        let lecturas = locationService.currentLocation(requirement: .navigation)
        locationService.startUpdating()
        if let previa = (locationService as? LocationService)?.lastKnownLocation {
            recibirGPS(previa)
        }
        locationTask = Task { @MainActor [weak self] in
            for await lectura in lecturas {
                guard !Task.isCancelled, let self else { return }
                self.recibirGPS(lectura)
            }
            if !Task.isCancelled { self?.actualizarPermisoGPS() }
        }
    }

    /// Se acepta la primera lectura válida del servicio o del propio mapa.
    /// El resto del viaje usa solo el servicio. Su caché y el stream pueden
    /// entregar el mismo punto al registrarse y al arrancar el gestor.
    func recibirGPS(_ lectura: CLLocation) {
        guard gpsAutorizado, usaGPS, estado != .finalizado,
              locationService.authorizationStatus.isAuthorized else { return }
        if let ultimaLectura {
            if lectura.timestamp < ultimaLectura.timestamp { return }
            if lectura.timestamp == ultimaLectura.timestamp,
               lectura.horizontalAccuracy >= ultimaLectura.horizontalAccuracy { return }
        }
        let ahora = Date()
        guard UbicacionPuntual.esValida(lectura, ahora: ahora, antiguedadMaxima: 30, precisionMaxima: 65) else {
            if posicion == nil, referenciaGPS == nil,
               UbicacionPuntual.esValida(lectura, ahora: ahora, antiguedadMaxima: 30, precisionMaxima: 250) {
                referenciaGPS = lectura.coordinate
            }
            return
        }
        ultimaLectura = lectura
        procesar(coordenada: lectura.coordinate, rumbo: lectura.course)
    }

    func volverAlInicio() {
        terminar()
        modoDemo = false
        reiniciarProgreso()
    }

    func terminar() {
        locationTask?.cancel()
        locationTask = nil
        gpsAutorizado = false
        referenciaGPS = nil
        ultimaLectura = nil
        detenerDemo()
    }

    // MARK: - Procesamiento de fixes
    private func procesar(coordenada: CLLocationCoordinate2D, rumbo: Double) {
        guard estado != .finalizado else { return }
        guard let match = PolylineMatching.match(point: coordenada, on: shape,
                                                 thresholdMeters: 60) else { return }

        posicion = coordenada
        heading = rumbo
        // Una proyección lejana no representa avance ni llegada. Solo
        // en ese caso hace falta calcular el paradero más cercano.
        guard match.isOnRoute else {
            var distancia = Double.infinity
            var cercano: ParaderoGTFS?
            for parada in ruta.paraderos {
                let metros = PolylineMatching.distanceMeters(coordenada, parada.coordinate)
                if metros < distancia {
                    distancia = metros
                    cercano = parada
                }
            }
            paraderoCercano = cercano
            distanciaParaderoM = cercano == nil ? nil : distancia
            estado = .fueraDeRuta(metros: match.distanceToRoute)
            return
        }
        haEntradoEnRuta = true
        // Medir el GPS con las mismas distancias acumuladas que la bajada.
        let indice = match.segmentIndex
        let metros = distanciasAcumuladas[indice] + PolylineMatching.distanceMeters(shape[indice], match.snapped)
        let nuevo = min(1, metros / distanciaTotalM)
        if fraccionSubida == nil { fraccionSubida = nuevo }

        // Anti-jitter: el progreso no retrocede por pequeños saltos de GPS;
        // sí se recalcula si el usuario "re-embarca" mucho más atrás.
        if nuevo >= progreso || (progreso - nuevo) > 0.03 {
            progreso = nuevo
        }

        if let subida = fraccionSubida, progreso < subida { fraccionSubida = progreso }

        actualizarRestante()
        actualizarParaderos()

        let distanciaFinal = coordenadaDestino.map {
            PolylineMatching.distanceMeters(coordenada, $0)
        } ?? .infinity
        if distanciaRestanteM <= 25 && distanciaFinal <= 35 {
            estado = .finalizado
        } else if destino != nil, (progreso - fraccionDestino) * distanciaTotalM > 60 {
            // Con el final de la línea no puede ocurrir: el avance termina ahí.
            estado = .destinoPasado
        } else if distanciaRestanteM < 180 {
            estado = .cercaDestino
        } else {
            estado = .enRuta
        }
    }

    var minutosRestantes: Int {
        estado == .finalizado
            ? 0 : max(1, Int(ceil(Double(ruta.duracionMin) * max(0, fraccionDestino - progreso))))
    }

    var distanciaRestanteTexto: String {
        distanciaRestanteM >= 1000
            ? FormatoNumero.decimal(distanciaRestanteM / 1000) + " km"
            : "\(Int(distanciaRestanteM)) m"
    }

    var distanciaProximoParaderoTexto: String? {
        let indice = primeraParada(despuesDe: limitePasado)
        guard indice < paradas.count, paradas[indice].fraccion <= fraccionDestino else { return nil }
        let metros = max(0, (paradas[indice].fraccion - progreso) * distanciaTotalM)
        return metros >= 1000 ? FormatoNumero.decimal(metros / 1000) + " km" : "\(Int(metros)) m"
    }

    private func reiniciarProgreso() {
        progreso = 0
        posicion = nil
        haEntradoEnRuta = false
        fraccionSubida = nil
        actualizarRestante()
        actualizarParaderos()
        paraderoCercano = nil
        distanciaParaderoM = nil
        heading = rumboEnFraccion(0)
        esperaSalida = 0
        demoPausada = false
        ajustandoDemo = false
        estado = distanciaTotalM > 0 ? .vistaPrevia : .sinRecorrido
    }

    // MARK: - Modo demo
    /// 1× equivale a la duración programada de la línea. Si el feed no
    /// informa un horario, se usa el mismo estimado de 6 m/s que en Tracking.
    private var duracionBase: Double {
        ruta.duracionMin > 0 ? Double(ruta.duracionMin) * 60 : distanciaTotalM / 6
    }

    var segundosDemoRestantes: Int {
        Int(ceil(esperaSalida + max(0, fraccionDestino - progreso) * duracionBase / velocidadDemo.rawValue))
    }

    func iniciarDemo() {
        guard distanciaTotalM > 0 else { return }
        terminar()
        reiniciarProgreso()
        modoDemo = true
        haEntradoEnRuta = true
        fraccionSubida = 0
        // Solo al iniciar o repetir, nunca al pasar de nuevo por el origen.
        esperaSalida = 2
        situarDemo(en: 0)
        reanudarDemo()
    }

    func alternarPausa() {
        guard modoDemo, estado != .finalizado else { return }
        demoPausada.toggle()
        if demoPausada { detenerDemo() } else { reanudarDemo() }
    }

    /// Arrastrar la barra conserva la pausa manual. La alerta de llegada
    /// solo se presenta al soltarla, aunque el dedo pase por el extremo.
    func ajustarDemo(_ ajustando: Bool) {
        guard modoDemo else { return }
        ajustandoDemo = ajustando
        if ajustando {
            detenerDemo()
        } else {
            situarDemo(en: progreso)
            reanudarDemo()
        }
    }

    func buscarEnDemo(_ valor: Double) {
        guard modoDemo, valor.isFinite else { return }
        if valor > 0 { esperaSalida = 0 }
        situarDemo(en: valor * fraccionDestino)
    }

    /// Pausa la demo sin reiniciar el recorrido ni detener el GPS real.
    func actualizarActividadVisual(_ activa: Bool) {
        actividadVisual = activa
        if activa { reanudarDemo() } else { detenerDemo() }
    }

    private func reanudarDemo() {
        guard actividadVisual, modoDemo, !demoPausada, !ajustandoDemo,
              estado != .finalizado, demoTask == nil else { return }
        // Una sola tarea que duerme entre pasos. Antes era un `Timer` que
        // creaba un `Task` nuevo por tick — doce por segundo — solo para saltar
        // al hilo principal.
        demoTask = Task { @MainActor [weak self] in
            var anterior = ProcessInfo.processInfo.systemUptime
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(100))
                guard !Task.isCancelled, let self else { return }
                let ahora = ProcessInfo.processInfo.systemUptime
                var segundos = min(ahora - anterior, 0.5)
                anterior = ahora
                // La cuenta atrás sigue el reloj real y se congela con la
                // misma tarea que el viaje al pausar, buscar o salir de la app.
                if self.esperaSalida > 0 {
                    let espera = min(segundos, self.esperaSalida)
                    self.esperaSalida -= espera
                    segundos -= espera
                    if self.esperaSalida > 0 { continue }
                }
                self.situarDemo(en: self.progreso + segundos * self.velocidadDemo.rawValue / self.duracionBase)
            }
        }
    }

    /// La simulación conoce su avance exacto. Proyectarla como una lectura
    /// GPS haría que saltara de tramo en los cruces y en rutas circulares.
    private func situarDemo(en fraccion: Double) {
        progreso = min(fraccionDestino, max(0, fraccion))
        posicion = coordenadaEnFraccion(progreso)
        heading = rumboEnFraccion(progreso)
        actualizarRestante()
        actualizarParaderos()
        if esperaSalida > 0 {
            estado = .enSalida
        } else if progreso >= fraccionDestino && !ajustandoDemo {
            estado = .finalizado
            detenerDemo()
        } else {
            let nuevo: Estado = distanciaRestanteM < 180 ? .cercaDestino : .enRuta
            if estado != nuevo { estado = nuevo }
        }
    }

    private func rumboEnFraccion(_ fraccion: Double) -> Double {
        guard distanciaTotalM > 0 else { return 0 }
        let paso = 10 / distanciaTotalM
        let fin = min(1, fraccion + paso)
        return PolylineMatching.headingDegrees(from: coordenadaEnFraccion(max(0, fin - paso)),
                                               to: coordenadaEnFraccion(fin), movingForward: true)
    }

    private func detenerDemo() {
        demoTask?.cancel()
        demoTask = nil
    }

    private func coordenadaEnFraccion(_ fraccion: Double) -> CLLocationCoordinate2D {
        guard shape.count >= 2 else { return ruta.shape.first ?? CLLocationCoordinate2D() }
        // La salida coincide exactamente con el marcador fijo del mapa.
        if fraccion <= 0 { return shape[0] }
        let objetivo = max(0, min(1, fraccion)) * (distanciasAcumuladas.last ?? 0)
        // Búsqueda binaria del segmento que contiene la distancia objetivo
        var bajo = 0, alto = distanciasAcumuladas.count - 1
        while bajo < alto - 1 {
            let medio = (bajo + alto) / 2
            if distanciasAcumuladas[medio] <= objetivo { bajo = medio } else { alto = medio }
        }
        let longitudSeg = distanciasAcumuladas[alto] - distanciasAcumuladas[bajo]
        let t = longitudSeg > 0 ? (objetivo - distanciasAcumuladas[bajo]) / longitudSeg : 0
        let a = shape[bajo], b = shape[alto]
        return CLLocationCoordinate2D(
            latitude: a.latitude + (b.latitude - a.latitude) * t,
            longitude: a.longitude + (b.longitude - a.longitude) * t
        )
    }
}
