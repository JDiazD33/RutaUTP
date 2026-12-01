//
//  MapaViewModel+Negocios.swift
//  RutaUTP
//
//  Ofertas vigentes y comercios de Apple Maps que acompañan al recorrido visible.
//

import Foundation
import MapKit

enum PaginaNegocios: Hashable, Identifiable {
    case lista, ficha(String), cupon(String), lugar(String)

    var id: Self { self }

    var ofertaID: String? {
        switch self {
        case .ficha(let id), .cupon(let id): return id
        default: return nil
        }
    }
}

extension MapaViewModel {

    /// Burbujas con cupón como máximo a la vez.
    static let limiteNegociosEnMapa = 2
    /// Locales de Apple Maps como máximo a la vez, además de los de cupón.
    static let limiteLugaresEnMapa = 18

    /// Recalcula el corredor cuando cambia el recorrido: la guía instalada o,
    /// en viaje, el tramo del pasajero, también si cambian sus desvíos.
    /// Repetir el mismo recorrido no hace nada.
    func prepararNegociosEnRuta(rutaViaje: DetectionRouteGeometry?) {
        rutaViajeNegocios = rutaViaje
        let avisosViaje = rutaViaje.map { ruta in
            CatalogoVigente.queCambianRecorrido(cambiosRuta).filter { $0.routeId == ruta.id }
        } ?? []
        let clave = [rutaViaje?.id ?? "", itinerario?.optionID.joined(separator: "|") ?? "",
                     caminataDirecta.map { "a-pie|\($0.coordenadas.count)|\(Int($0.metros))" } ?? ""]
            + avisosViaje.map { "\($0.id)|\($0.path ?? "")" }.sorted()
        guard clave != claveCorredorNegocios else { return }
        claveCorredorNegocios = clave

        hojaNegocios = nil

        // Sin guía que coincida, la línea del viaje como va hoy.
        var viajeVigente: [CLLocationCoordinate2D]?
        if let rutaViaje, TramoViaje(plan: itinerario, rutaViaje: rutaViaje) == nil {
            viajeVigente = RecorridoVigente.aplicar(avisosViaje, routeID: rutaViaje.id,
                                                    shape: rutaViaje.shape, paraderos: [])?.shape
        }
        recorridoViajeVigente = viajeVigente

        let recorrido = recorridoNegocios(rutaViaje: rutaViaje, viajeVigente: viajeVigente)
        corredorNegocios = recorrido.count >= 2
            ? PromocionesEnRuta.corredor(ruta: recorrido,
                                         acumuladas: PromocionesEnRuta.acumuladas(recorrido),
                                         negocios: NegociosService.shared.todos()).sorted {
                ($0.desvioM, $0.metrosEnRuta, $0.id) < ($1.desvioM, $1.metrosEnRuta, $1.id)
            }
            : []
        buscarLugares(en: recorrido)
        refrescarNegociosEnMapa()
    }

    /// Lo mismo que dibuja el mapa. En viaje, el tramo del pasajero, o la
    /// línea completa si no coincide con la guía. Sin viaje, caminatas y
    /// micros de la guía: pasar a pie frente a un local también es de camino.
    func recorridoNegocios(rutaViaje: DetectionRouteGeometry?,
                           viajeVigente: [CLLocationCoordinate2D]?) -> [CLLocationCoordinate2D] {
        if let rutaViaje {
            if let tramo = TramoViaje(plan: itinerario, rutaViaje: rutaViaje) { return tramo.recorrido }
            return PolylineMatching.decimate(viajeVigente ?? rutaViaje.shape, maxPoints: 400)
        }
        guard let plan = itinerario else { return caminataDirecta?.coordenadas ?? [] }
        var puntos = plan.walkToBoard + plan.busDibujo
        if let transfer = plan.transfer { puntos += transfer.walk + transfer.busDibujo }
        return puntos + plan.walkToDestination
    }

    /// Pide a Apple Maps los locales de comida a lo largo del recorrido. Se
    /// muestran a medida que llegan; otro recorrido cancela la búsqueda.
    private func buscarLugares(en recorrido: [CLLocationCoordinate2D]) {
        tareaLugares?.cancel()
        tareaLugares = nil
        lugaresEnRuta = []
        guard recorrido.count >= 2 else { return }
        tareaLugares = Task { @MainActor [weak self] in
            await LugaresEnRuta.buscar(en: recorrido) { lugares in
                guard let self, !Task.isCancelled else { return }
                self.lugaresEnRuta = lugares
                self.refrescarNegociosEnMapa()
            }
        }
    }

    /// Guarda el área visible al terminar un gesto del mapa. Solo cuenta un
    /// desplazamiento de un sexto del alto visible o un cambio de zoom del
    /// 15 %: un gesto pequeño no elige otras burbujas.
    func actualizarAreaNegocios(_ region: MKCoordinateRegion) {
        if let actual = areaNegocios {
            let altoM = region.span.latitudeDelta * 111_320
            let movido = NegociosService.distanciaMetros(actual.center, region.center) >= altoM / 6
            let zoom = abs(region.span.latitudeDelta - actual.span.latitudeDelta)
                >= actual.span.latitudeDelta * 0.15
            let umbral = TransitMapCanvas.zoomDetalleAvisos
            let cambiaDetalle = (actual.span.latitudeDelta < umbral) != (region.span.latitudeDelta < umbral)
            guard movido || zoom || cambiaDetalle else { return }
        }
        areaNegocios = region
        if !corredorNegocios.isEmpty || !lugaresEnRuta.isEmpty { revisionAreaNegocios += 1 }
    }

    /// Elige las burbujas del área visible, separadas según el zoom: primero
    /// las de cupón y después los locales de Apple Maps, sin pisarse. Ni fila
    /// militar ni huecos: los más pegados a la ruta entran primero. Lo abierto
    /// sigue en el mapa aunque salga del área.
    func refrescarNegociosEnMapa() {
        let area = areaNegocios
        // Una burbuja mide unos 50 pt: separarlas un noveno del alto visible.
        let altoM = (area?.span.latitudeDelta ?? 0.05) * 111_320
        let separacion = min(max(altoM / 9, 90), 2500)
        // Con margen fuera de la pantalla: al desplazar, ya están ahí.
        let enArea: (CLLocationCoordinate2D) -> Bool = { coordenada in
            guard let area else { return true }
            return abs(coordenada.latitude - area.center.latitude) <= area.span.latitudeDelta * 0.65
                && abs(coordenada.longitude - area.center.longitude) <= area.span.longitudeDelta * 0.65
        }

        let seleccion = paginaNegocioActual?.ofertaID
        let candidatas = corredorNegocios.filter { $0.id == seleccion || enArea($0.negocio.coordinate) }
        let nuevos = PromocionesEnRuta.espaciadas(candidatas, separacionM: separacion,
                                                  limite: Self.limiteNegociosEnMapa,
                                                  prioritario: seleccion).map(\.negocio)
        if nuevos.map(\.id) != negociosEnMapa.map(\.id) { negociosEnMapa = nuevos }

        // Los locales de Apple Maps son más pequeños: algo más juntos.
        var lugares: [LugarEnRuta] = []
        var ocupados = nuevos.map(\.coordinate)
        let mostrarDetalle = (area?.span.latitudeDelta ?? .infinity) < TransitMapCanvas.zoomDetalleAvisos
        let candidatos = (mostrarDetalle ? lugaresEnRuta : []).filter { enArea($0.coordinate) }
            .sorted { ($0.desvioM, $0.id) < ($1.desvioM, $1.id) }
        for lugar in candidatos where lugares.count < Self.limiteLugaresEnMapa {
            guard ocupados.allSatisfy({ NegociosService.distanciaMetros($0, lugar.coordinate) >= separacion * 0.8 })
            else { continue }
            lugares.append(lugar)
            ocupados.append(lugar.coordinate)
        }
        if case .lugar(let id) = hojaNegocios, let abierto = lugaresEnRuta.first(where: { $0.id == id }),
           !lugares.contains(where: { $0.id == id }) {
            lugares.append(abierto)
        }
        if lugares.map(\.id) != lugaresEnMapa.map(\.id) { lugaresEnMapa = lugares }
    }

    /// El cambio de día puede vencer ofertas sin que se instale otra ruta.
    func retirarOfertasVencidas() {
        let vigentes = corredorNegocios.filter { $0.negocio.cupon?.vigente == true }
        guard vigentes.count != corredorNegocios.count else { return }
        corredorNegocios = vigentes
        if let id = paginaNegocioActual?.ofertaID, !vigentes.contains(where: { $0.id == id }) {
            hojaNegocios = nil
        } else if hojaNegocios == .lista, vigentes.isEmpty {
            hojaNegocios = nil
        }
        refrescarNegociosEnMapa()
    }

    func abrirNegocio(_ negocio: Negocio) {
        guard negocio.cupon?.vigente == true, corredorNegocios.contains(where: { $0.id == negocio.id }) else { return }
        busSeleccionado = nil
        hojaNegocios = .ficha(negocio.id)
    }

    func abrirLugar(_ lugar: LugarEnRuta) {
        guard lugaresEnRuta.contains(where: { $0.id == lugar.id }) else { return }
        busSeleccionado = nil
        hojaNegocios = .lugar(lugar.id)
    }

    /// Solo puntos en los que el pasajero sube, cambia de micro o baja.
    func origenCaminata(al local: CLLocationCoordinate2D) -> ParaderoGTFS? {
        guard let plan = itinerario else { return nil }
        if let viaje = rutaViajeNegocios {
            return TramoViaje(plan: plan, rutaViaje: viaje)?.bajada
        }
        var paradas = [plan.board, plan.firstAlight]
        if let transfer = plan.transfer { paradas += [transfer.board, transfer.alight] }
        return paradas.min {
            NegociosService.distanciaMetros($0.coordinate, local) < NegociosService.distanciaMetros($1.coordinate, local)
        }
    }
}
