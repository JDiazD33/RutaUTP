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
        alternativasAceptadas = []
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
            // Tras la recomendada, con su misma preferencia: menos caminata en
            // total, subida y bajada incluidas, y con caminatas parecidas la más
            // rápida. Primero las opciones sensatas: el micro acerca al destino,
            // no da una vuelta mucho más larga que la más rápida ni obliga a
            // caminar mucho más que la que menos camina. Antes se comprobaban las
            // cuatro subidas más cercanas aunque obligaran a caminar más que
            // yendo a pie.
            let rapida = options.alternatives.map(\.estimatedJourneySeconds).min() ?? 0
            let acercan = options.alternatives.filter {
                $0.ahorraCaminata && TransitItinerary.tiempoRazonable($0.estimatedJourneySeconds, frente: rapida)
            }
            let menorCaminata = (acercan.isEmpty ? options.alternatives : acercan).map(\.walkingMeters).min() ?? 0
            let sensatas = Set(acercan.filter {
                TransitItinerary.caminataRazonable($0.walkingMeters, frente: menorCaminata)
            }.map(\.optionID))
            let preferidas = options.alternatives.map { plan in
                (plan: plan, sensata: sensatas.contains(plan.optionID),
                 orden: TransitItinerary.preferencia(caminata: plan.walkingMeters,
                                                     segundos: plan.estimatedJourneySeconds,
                                                     menorCaminata: menorCaminata))
            }.sorted { lhs, rhs in
                if lhs.sensata != rhs.sensata { return lhs.sensata }
                if lhs.orden != rhs.orden { return lhs.orden < rhs.orden }
                return lhs.plan.optionID.lexicographicallyPrecedes(rhs.plan.optionID)
            }.map(\.plan)
            /// La comprobada con menos caminata real, por si ninguna cumple el límite.
            var sugerencia: (installed: InstalledTransitItinerary, caminata: Double, subida: Double)?
            // Si la recomendada no cumple Directions, reintentar con la misma
            // preferencia; no saltar a la más rápida con una caminata mucho mayor.
            let recommended = options.highlights.filter { $0.categories.contains(.recommended) }.map(\.plan)
            var primeras: [TransitItinerary] = []
            for plan in recommended + preferidas where !primeras.contains(where: { $0.optionID == plan.optionID }) {
                guard primeras.count < Self.opcionesComprobadas else { break }
                primeras.append(plan)
            }
            // Antes de quedarse con una sugerencia que excede el límite, también
            // las demás tarjetas del resumen: una sin comprobar puede cumplir
            // aunque las primeras no. Antes, de un punto del centro a Mallplaza
            // se recomendaba la M-20, que deja a 1,3 km, y la M-06, que deja en
            // la puerta, no se comprobaba hasta elegir su tarjeta.
            let tarjetas = options.highlights.map(\.plan).filter { plan in
                !primeras.contains { $0.optionID == plan.optionID }
            }
            for candidate in primeras + tarjetas {
                let plan = await candidate.withWalkingDirections(using: self.routeService)
                guard !Task.isCancelled, self.routeRevision == revision else { return }
                let installed = InstalledTransitItinerary(plan: plan)
                let metrics = installed.metrics
                guard Self.cumpleCaminata(metrics, limite: limite) else {
                    let caminata = metrics.walkToBoardMeters + metrics.transferWalkMeters
                        + metrics.walkToDestinationMeters
                    if metrics.walkingWithinTransferLimit, sugerencia.map({ caminata < $0.caminata }) ?? true {
                        sugerencia = (installed, caminata, candidate.walkToBoardMeters)
                    }
                    self.alternativasItinerario.removeAll { $0.optionID == candidate.optionID }
                    self.rutasDestacadas.removeAll { $0.plan.optionID == candidate.optionID }
                    continue
                }
                self.instalarRecomendada(installed, masCercana: self.subeMasCerca(candidate.walkToBoardMeters,
                                                                                  sensatas: sensatas))
                // La guía ya está a la vista: las demás tarjetas se comprueban detrás.
                self.calculandoItinerario = false
                await self.comprobarTarjetas(revision: revision, limite: limite)
                return
            }
            // Ninguna cumple el límite con la caminata real: mejor una sugerencia
            // con el paradero y la caminata a la vista que ninguna ruta, salvo
            // que ir a pie hasta el destino sea más corto.
            if let sugerencia, caminataLarga.map({ sugerencia.caminata < $0.metros }) ?? true {
                self.instalarRecomendada(sugerencia.installed,
                                         masCercana: self.subeMasCerca(sugerencia.subida, sensatas: sensatas))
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
        alternativasAceptadas = []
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
        // Ya se guió con su caminata real: basta reinstalarla. Antes se volvía a
        // comprobar y la sugerencia instalada por falta de otra, que excede el
        // límite, se rechazaba al regresar a su tarjeta: el carrusel quedaba en
        // ella con el contador y el mapa de la opción anterior.
        let aceptada = alternativasAceptadas.contains(candidate.optionID)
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
            if aceptada {
                self.instalarItinerario(InstalledTransitItinerary(plan: candidate))
                return
            }
            let plan = await candidate.withWalkingDirections(using: self.routeService)
            guard !Task.isCancelled, self.routeRevision == revision else { return }
            let installed = InstalledTransitItinerary(plan: plan)
            guard Self.cumpleCaminata(installed.metrics, limite: radio) else {
                // Como en la búsqueda, deja de ofrecerse, también como tarjeta:
                // el carrusel vuelve a la opción instalada sin poder elegirla otra vez.
                self.alternativasItinerario.removeAll { $0.optionID == candidate.optionID }
                self.rutasDestacadas.removeAll { $0.plan.optionID == candidate.optionID }
                let lineas = ([candidate.route] + (candidate.transfer.map { [$0.route] } ?? []))
                    .map(\.lineaConLetra).joined(separator: " → ")
                self.mensajeAlternativa = L.f(
                    "La caminata de la opción {0} supera el límite permitido. Elige otra ruta.",
                    "The walking distance for option {0} exceeds the allowed limit. Choose another route.",
                    [lineas])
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

    /// «Más cercana» cayó con las que no cumplen: la hereda la instalada si
    /// sube prácticamente igual de cerca que las opciones sensatas que quedan.
    private func subeMasCerca(_ subida: Double, sensatas: Set<[String]>) -> Bool {
        let menor = alternativasItinerario.filter { sensatas.contains($0.optionID) }
            .map(\.walkToBoardMeters).min() ?? subida
        return subida <= menor + TransitItinerary.empateSubida
    }

    /// La caminata real cabe en el límite de la búsqueda en cada extremo y el
    /// transbordo no obliga a caminar de más.
    private static func cumpleCaminata(_ metrics: ItineraryMetrics, limite: Double) -> Bool {
        metrics.walkToBoardMeters <= limite && metrics.walkToDestinationMeters <= limite
            && metrics.walkingWithinTransferLimit
    }

    /// Comprueba con la caminata real las demás tarjetas del resumen, detrás de
    /// la guía ya instalada. La que no cumple deja de ofrecerse antes de que se
    /// elija; la que cumple guarda su caminata y elegirla la instala sin
    /// esperar a Directions. Elegir otra tarjeta o buscar otro destino la corta.
    private func comprobarTarjetas(revision: UUID, limite: Double) async {
        for candidate in rutasDestacadas.map(\.plan) where !alternativasAceptadas.contains(candidate.optionID) {
            let plan = await candidate.withWalkingDirections(using: routeService)
            guard !Task.isCancelled, routeRevision == revision else { return }
            guard Self.cumpleCaminata(ItineraryMetrics(plan: plan), limite: limite) else {
                alternativasItinerario.removeAll { $0.optionID == plan.optionID }
                rutasDestacadas.removeAll { $0.plan.optionID == plan.optionID }
                continue
            }
            if let index = alternativasItinerario.firstIndex(where: { $0.optionID == plan.optionID }) {
                alternativasItinerario[index] = plan
            }
            if let index = rutasDestacadas.firstIndex(where: { $0.plan.optionID == plan.optionID }) {
                rutasDestacadas[index].plan = plan
            }
            alternativasAceptadas.insert(plan.optionID)
        }
    }

    /// Instala la opción comprobada como recomendada si todavía no hay otra.
    /// `masCercana`: sube prácticamente igual de cerca que las opciones
    /// sensatas que quedan; lleva esa etiqueta si ninguna otra tarjeta la tiene.
    private func instalarRecomendada(_ installed: InstalledTransitItinerary, masCercana: Bool) {
        let plan = installed.plan
        if !rutasDestacadas.contains(where: { $0.categories.contains(.recommended) }) {
            let previous = categorias(de: plan)
            rutasDestacadas.removeAll { $0.plan.optionID == plan.optionID }
            let cercana = masCercana && !rutasDestacadas.contains { $0.categories.contains(.closestBoarding) }
            let categories = TransitRouteCategory.allCases.filter {
                $0 == .recommended || ($0 == .closestBoarding && cercana) || previous.contains($0)
            }
            rutasDestacadas.insert(TransitRouteHighlight(plan: plan, categories: categories), at: 0)
            rutasDestacadas = Array(rutasDestacadas.prefix(3))
        }
        instalarItinerario(installed)
    }

    private func instalarItinerario(_ installed: InstalledTransitItinerary) {
        itinerarioInstalado = installed
        let plan = installed.plan
        alternativasAceptadas.insert(plan.optionID)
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
