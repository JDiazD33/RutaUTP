//
//  MapaViewModel+Itinerario.swift
//  RutaUTP
//
//  Cálculo del itinerario hacia un destino, alternativas y limpieza.
//

import Foundation
import MapKit

extension MapaViewModel {

    // MARK: - Caminata + recorrido GTFS + caminata al destino
    func calcularRutaHacia(_ destinoCoord: CLLocationCoordinate2D) {
        routeTask?.cancel()
        let revision = UUID()
        routeRevision = revision
        itinerarioInstalado = nil
        caminataDirecta = nil
        alternativasItinerario = []
        rutasDestacadas = []
        catalogoAlternativas = nil
        seleccionandoAlternativa = nil
        mensajeAlternativa = nil
        routePolyline = nil
        etaMinutos = nil
        mensajeRuta = nil
        calculandoItinerario = false
        // A un paso basta la ubicación: ir a pie no depende del feed de micros,
        // ni siquiera mientras las rutas UTP están pendientes.
        let aPie = userRealCoordinate.map { CaminataDirecta.convieneCaminar(desde: $0, hasta: destinoCoord) } ?? false
        guard aPie || !TransporteApp.rutasUTPPendientes else {
            mensajeRuta = TransporteApp.mensajePendiente
            return
        }
        guard let origen = userRealCoordinate else {
            mensajeRuta = L.t("Necesitamos tu ubicación para encontrar dónde subir. Activa el GPS y permite el acceso a la ubicación.",
                              "We need your location to find a boarding stop. Enable GPS and allow location access.")
            return
        }

        calculandoItinerario = true
        let repositorioGTFS = repositorioGTFS
        routeTask = Task { @MainActor [weak self] in
            /// Caminata con un rodeo largo: queda de respuesta si ningún micro sirve.
            var caminataLarga: CaminataDirecta?
            if aPie, let self {
                let ruta = try? await self.routeService.calculateRoute(from: origen, to: destinoCoord,
                                                                       transportType: .walking)
                guard !Task.isCancelled, self.routeRevision == revision else { return }
                let caminata = CaminataDirecta(origen: origen, destino: destinoCoord, ruta: ruta)
                // Un río, una vía rápida o un muro largo pueden alargar mucho el
                // camino. Si supera la caminata aceptada hasta un paradero, se
                // comparan los micros como en cualquier otro destino.
                guard caminata.metros > Self.radioBusquedaRuta, !TransporteApp.rutasUTPPendientes else {
                    self.instalarCaminataDirecta(caminata)
                    return
                }
                caminataLarga = caminata
            }
            let catalog: GTFSRouteCatalog
            do {
                catalog = try await repositorioGTFS.cargarCatalogo(reintentar: true)
            } catch {
                guard !Task.isCancelled, let self, self.routeRevision == revision else { return }
                if let caminataLarga {
                    self.instalarCaminataDirecta(caminataLarga.sinMicroUtil())
                    return
                }
                self.mensajeRuta = ((error as? FalloCargaGTFS)
                    ?? FalloCargaGTFS(detalle: error.localizedDescription)).mensajeUsuario
                self.calculandoItinerario = false
                return
            }
            guard let self, !Task.isCancelled, self.routeRevision == revision else { return }
            defer {
                if self.routeRevision == revision { self.calculandoItinerario = false }
            }
            // Misma política del Tracking: hasta `radioBusquedaRuta` a pie en
            // cada extremo.
            var limite = Self.radioBusquedaRuta
            // Las líneas como van hoy: sin subir ni bajar en un tramo cerrado y
            // con el micro por la calle nueva de cada obra, cierre o desvío.
            let vigente = self.catalogoConCambios(para: catalog).catalogo
            var options = await TransitPlanner.shared.options(in: vigente, origin: origen,
                destination: destinoCoord, radius: limite)
            guard !Task.isCancelled, self.routeRevision == revision else { return }
            if options.alternatives.isEmpty {
                // Ningún micro pasa tan cerca de los dos extremos: buscar más
                // lejos para sugerir al menos dónde subir, dónde bajar y cuánto
                // caminar. El panel avisa de la caminata larga.
                limite = Self.radioSugerenciaRuta
                options = await TransitPlanner.shared.options(in: vigente, origin: origen,
                    destination: destinoCoord, radius: limite)
                guard !Task.isCancelled, self.routeRevision == revision else { return }
            }
            self.limiteCaminataAlternativas = limite
            self.catalogoAlternativas = vigente
            self.alternativasItinerario = options.alternatives
            self.rutasDestacadas = options.highlights
            // Tras la recomendada, por cercanía de la subida, pero primero las
            // opciones sensatas: el micro acerca al destino y no da una vuelta
            // mucho más larga que la más rápida. Antes se comprobaban las cuatro
            // subidas más cercanas aunque obligaran a caminar más que yendo a pie.
            let rapida = options.alternatives.map(\.estimatedJourneySeconds).min() ?? 0
            let nearest = options.alternatives.map { plan in
                (plan: plan,
                 sensata: plan.ahorraCaminata
                    && TransitItinerary.tiempoRazonable(plan.estimatedJourneySeconds, frente: rapida),
                 walk: plan.walkToBoardMeters, journey: plan.estimatedJourneySeconds, id: plan.optionID)
            }.sorted { lhs, rhs in
                if lhs.sensata != rhs.sensata { return lhs.sensata }
                if lhs.walk != rhs.walk { return lhs.walk < rhs.walk }
                if lhs.journey != rhs.journey { return lhs.journey < rhs.journey }
                return lhs.id.lexicographicallyPrecedes(rhs.id)
            }.map(\.plan)
            var checked = Set<[String]>()
            /// La comprobada con menos caminata real, por si ninguna cumple el límite.
            var sugerencia: (installed: InstalledTransitItinerary, caminata: Double)?
            // Si la subida más cercana no cumple Directions, reintentar por
            // cercanía; no saltar a la más rápida con una caminata mucho mayor.
            let recommended = options.highlights.filter { $0.categories.contains(.recommended) }.map(\.plan)
            for candidate in recommended + nearest {
                guard checked.insert(candidate.optionID).inserted else { continue }
                guard checked.count <= Self.opcionesComprobadas else { break }
                let plan = await candidate.withWalkingDirections(using: self.routeService)
                guard !Task.isCancelled, self.routeRevision == revision else { return }
                let installed = InstalledTransitItinerary(plan: plan)
                let metrics = installed.metrics
                guard metrics.walkToBoardMeters <= limite, metrics.walkToDestinationMeters <= limite,
                      metrics.walkingWithinTransferLimit else {
                    let caminata = metrics.walkToBoardMeters + metrics.transferWalkMeters
                        + metrics.walkToDestinationMeters
                    if metrics.walkingWithinTransferLimit, sugerencia.map({ caminata < $0.caminata }) ?? true {
                        sugerencia = (installed, caminata)
                    }
                    self.alternativasItinerario.removeAll { $0.optionID == candidate.optionID }
                    self.rutasDestacadas.removeAll { $0.plan.optionID == candidate.optionID }
                    continue
                }
                self.instalarRecomendada(installed)
                return
            }
            // Ninguna cumple el límite con la caminata real: mejor una sugerencia
            // con el paradero y la caminata a la vista que ninguna ruta, salvo
            // que ir a pie hasta el destino sea más corto.
            if let sugerencia, caminataLarga.map({ sugerencia.caminata < $0.metros }) ?? true {
                self.instalarRecomendada(sugerencia.installed)
                return
            }
            if let caminataLarga {
                self.instalarCaminataDirecta(caminataLarga.sinMicroUtil())
                return
            }
            if !self.alternativasItinerario.isEmpty {
                self.mensajeRuta = L.t("No pudimos confirmar la ruta recomendada. Revisa Otras rutas para elegir otra línea.",
                                      "We couldn't confirm the recommended route. Check Other routes to choose another line.")
            } else {
                self.mensajeRuta = L.f("No encontramos una ruta directa ni con un transbordo con paraderos a menos de {0} m de ambos extremos. Prueba otro destino.", "No direct or one-transfer route has stops within {0} m of both ends. Try another destination.", ["\(Int(limite))"])
            }
        }
    }

    /// Guía a pie: reemplaza a las opciones en micro y encuadra el camino.
    private func instalarCaminataDirecta(_ caminata: CaminataDirecta) {
        alternativasItinerario = []
        rutasDestacadas = []
        catalogoAlternativas = nil
        calculandoItinerario = false
        caminataDirecta = caminata
        routePolyline = MKPolyline(coordinates: caminata.coordenadas, count: caminata.coordenadas.count)
        etaMinutos = caminata.minutos
        mensajeRuta = nil
        itinerarioFocusTick += 1
    }

    /// Comprueba las caminatas de la línea elegida sin perder el plan anterior.
    /// Conserva los paraderos elegidos: una opción cercana no debe cambiar a
    /// otra subida más lejana al comprobar Directions.
    func seleccionarAlternativa(_ alternativa: TransitItinerary, diferir: Bool = false) {
        guard catalogoAlternativas != nil,
              let candidate = alternativasItinerario.first(where: { $0.optionID == alternativa.optionID }) else { return }
        if itinerario?.optionID == candidate.optionID {
            cancelarSeleccionAlternativa()
            return
        }
        routeTask?.cancel()
        let revision = UUID()
        routeRevision = revision
        seleccionandoAlternativa = candidate.optionID
        mensajeAlternativa = nil
        calculandoItinerario = true
        routeTask = Task { @MainActor [weak self] in
            // Una pasada rápida por varias tarjetas solo resuelve la última.
            if diferir {
                do { try await Task.sleep(for: .milliseconds(350)) } catch { return }
            }
            guard !Task.isCancelled else { return }
            guard let self, !Task.isCancelled, self.routeRevision == revision else { return }
            // El mismo límite de la búsqueda que dio la alternativa.
            let radio = self.limiteCaminataAlternativas
            defer {
                if self.routeRevision == revision {
                    self.calculandoItinerario = false
                    self.seleccionandoAlternativa = nil
                    self.routeTask = nil
                }
            }
            let plan = await candidate.withWalkingDirections(using: self.routeService)
            guard !Task.isCancelled, self.routeRevision == revision else { return }
            let installed = InstalledTransitItinerary(plan: plan)
            let metrics = installed.metrics
            guard metrics.walkToBoardMeters <= radio, metrics.walkToDestinationMeters <= radio,
                  metrics.walkingWithinTransferLimit else {
                self.mensajeAlternativa = L.t(
                    "La caminata de esta opción supera el límite permitido. Elige otra ruta.",
                    "This option's walking distance exceeds the allowed limit. Choose another route.")
                return
            }
            self.instalarItinerario(installed)
        }
    }

    func cancelarSeleccionAlternativa() {
        guard seleccionandoAlternativa != nil else { return }
        routeRevision = UUID()
        routeTask?.cancel()
        routeTask = nil
        seleccionandoAlternativa = nil
        calculandoItinerario = false
    }

    /// Instala la opción comprobada como recomendada si todavía no hay otra.
    private func instalarRecomendada(_ installed: InstalledTransitItinerary) {
        let plan = installed.plan
        if !rutasDestacadas.contains(where: { $0.categories.contains(.recommended) }) {
            let previous = categorias(de: plan)
            rutasDestacadas.removeAll { $0.plan.optionID == plan.optionID }
            let categories = TransitRouteCategory.allCases.filter {
                $0 == .recommended || $0 == .closestBoarding || previous.contains($0)
            }
            rutasDestacadas.insert(TransitRouteHighlight(plan: plan, categories: categories), at: 0)
            rutasDestacadas = Array(rutasDestacadas.prefix(3))
        }
        instalarItinerario(installed)
    }

    private func instalarItinerario(_ installed: InstalledTransitItinerary) {
        itinerarioInstalado = installed
        let plan = installed.plan
        if let index = alternativasItinerario.firstIndex(where: { $0.optionID == plan.optionID }) {
            alternativasItinerario[index] = plan
        } else {
            alternativasItinerario.append(plan)
        }
        if let index = rutasDestacadas.firstIndex(where: { $0.plan.optionID == plan.optionID }) {
            rutasDestacadas[index].plan = plan
        }
        let coordinates = plan.coordinates
        routePolyline = MKPolyline(coordinates: coordinates, count: coordinates.count)
        etaMinutos = max(1, Int(ceil((installed.metrics.totalSeconds + plan.boardingWaitSeconds) / 60)))
        mensajeRuta = nil
        mensajeAlternativa = nil
        itinerarioFocusTick += 1
    }

    func limpiar() {
        invalidarSeleccionAnterior()
        textoBusqueda = ""
        destinoSeleccionado = nil
        busquedaResultado = nil
        sugerenciasBusqueda = []
        completer.queryFragment = ""
        busquedaLocalTask?.cancel()
        buscandoLocal = false
        sugerenciasLocales = []
        avisoBusquedaLocal = nil
        routePolyline = nil
        etaMinutos = nil
        // Sin destino: volver a la sede o al punto disponible, sin elegir viaje.
        recargarLineas(cercaDe: nil)

        region = Self.regionDeReferencia(coordenadaInicio)
    }
}
