//
//  MapaViewModel+CambiosRuta.swift
//  RutaUTP
//
//  Cambios de ruta confirmados por la comunidad sobre el mapa principal:
//  qué avisos tocan la ruta mostrada y qué tramo deja de atenderse.
//

import Foundation
import CoreLocation
import SwiftUI

/// Aviso confirmado listo para dibujar: marcador y, si se conoce, el tramo
/// del recorrido habitual que la línea deja de atender y la calle nueva por
/// la que va ahora.
struct CambioRutaEnMapa: Identifiable {
    let aviso: RouteChangeAlert
    let tramo: [CLLocationCoordinate2D]
    var calleNueva: [CLLocationCoordinate2D] = []
    var id: String { aviso.id }
}

/// Avisos que se consultan a la vez en la hoja de detalle.
struct SeleccionCambiosRuta: Identifiable {
    let avisos: [RouteChangeAlert]
    var id: String { avisos.map(\.id).joined(separator: "|") }
}

extension MapaViewModel {
    /// Sin ruta ni viaje se muestran todos los avisos vigentes, con un tope
    /// para que una jornada con muchos reportes no cubra el mapa. Un cierre
    /// deja un aviso por cada línea que lo recorre: el tope cuenta líneas, no
    /// lugares, y deja sitio a varios cierres a la vez. Es el mismo máximo de
    /// incidencias simuladas del backend, para que la presentación se vea entera.
    static let maximoCambiosSinRuta = 100

    /// Dos avisos del mismo motivo a esta distancia se dibujan uno sobre otro.
    static let radioMismoLugar: CLLocationDistance = 60
    /// Avisos del mismo motivo y lugar a esta distancia son una incidencia: las
    /// líneas no se desvían todas en la misma esquina.
    static let radioMismaIncidencia: CLLocationDistance = 500

    /// Instala los avisos vigentes y decide cuáles se dibujan.
    ///
    /// Con un viaje activo se muestran los de esa línea; con una ruta
    /// calculada, los que tocan lo que el pasajero recorre a bordo; sin
    /// ninguna de las dos, todos. Solo llegan aquí avisos ya confirmados por
    /// el quorum del servidor: un reporte aislado nunca se dibuja.
    func actualizarCambiosRuta(_ avisos: [RouteChangeAlert], rutaViaje: DetectionRouteGeometry?) {
        if cambiosRuta != avisos {
            cambiosRuta = avisos
            cambiosPorOpcion = [:]
        }
        // Un aviso nuevo o retirado en las líneas de la guía: buscarla otra vez
        // sobre el recorrido de hoy. Durante un viaje, la guía se conserva.
        if rutaViaje == nil, !calculandoItinerario, let plan = itinerario,
           let destino = busquedaResultado?.coordenada,
           catalogoVigente?.cambiaron(avisos, lineas: plan.routeIDs) == true {
            calcularRutaHacia(destino)
        }
        // El tramo cerrado se mide sobre el recorrido del feed: la guía ya va
        // por la calle nueva.
        var recorridos = rutasPorId.mapValues(\.shape)
        if let plan = itinerario {
            recorridos[plan.route.id] = recorridoFeed(plan.route.id, actual: plan.route.shape)
            if let transfer = plan.transfer {
                recorridos[transfer.route.id] = recorridoFeed(transfer.route.id, actual: transfer.route.shape)
            }
        }
        let recorridoViaje = rutaViaje.map { recorridoFeed($0.id, actual: $0.shape) }
        if let rutaViaje, let recorridoViaje { recorridos[rutaViaje.id] = recorridoViaje }

        let visibles: [RouteChangeAlert]
        if let rutaViaje, let recorridoViaje {
            visibles = avisos.filter { aviso in
                let misma = aviso.routeId == rutaViaje.id
                return TramoCambioRuta.afecta(
                    aviso, tramo: misma ? TramoCambioRuta.coordenadas(de: aviso, en: recorridoViaje) : nil,
                    recorrido: rutaViaje.shape, mismaRuta: misma)
            }
        } else if let plan = itinerario {
            visibles = cambios(afectando: plan)
        } else {
            visibles = Array(avisos.prefix(Self.maximoCambiosSinRuta))
        }
        cambiosEnMapa = visibles.map { aviso in
            let tramo = recorridos[aviso.routeId].flatMap { TramoCambioRuta.coordenadas(de: aviso, en: $0) }
            return CambioRutaEnMapa(aviso: aviso, tramo: tramo ?? [], calleNueva: aviso.calleNueva)
        }
        // Un desvío nuevo en la línea del viaje mueve su trazo y sus negocios.
        prepararNegociosEnRuta(rutaViaje: rutaViaje)
        // Un aviso que venció no debe seguir abierto ni destacado como si
        // estuviera vigente.
        let vigentesIDs = Set(avisos.map(\.id))
        if !cambiosDestacados.isSubset(of: vigentesIDs) {
            cambiosDestacados.formIntersection(vigentesIDs)
        }
        if let abiertos = cambiosSeleccionados {
            let vigentes = abiertos.avisos.compactMap { abierto in avisos.first { $0.id == abierto.id } }
            if vigentes.isEmpty {
                cambiosSeleccionados = nil
            } else if vigentes != abiertos.avisos {
                cambiosSeleccionados = SeleccionCambiosRuta(avisos: vigentes)
            }
        }
    }

    /// Tiempo que un aviso sigue dibujado entero tras cerrar su hoja.
    static let duracionDestacado: Duration = .seconds(120)

    /// Abre la hoja de detalle y destaca esos avisos en el mapa: su tramo y su
    /// calle nueva se dibujan aunque el mapa esté alejado. Sustituye a los
    /// destacados anteriores, para no acumular líneas de avisos ya consultados.
    func abrirCambios(_ avisos: [RouteChangeAlert]) {
        tareaFinDestacados?.cancel()
        tareaFinDestacados = nil
        cambiosDestacados = Set(avisos.map(\.id))
        cambiosSeleccionados = SeleccionCambiosRuta(avisos: avisos)
    }

    /// El aviso tocado y los de las demás líneas afectadas por la misma
    /// incidencia, él primero. Un cierre afecta a todas las líneas que pasan
    /// por la calle y sus marcadores coinciden: tocar uno los muestra todos.
    func cambiosJuntoA(_ aviso: RouteChangeAlert) -> [RouteChangeAlert] {
        let origen = CLLocation(latitude: aviso.lat, longitude: aviso.lon)
        let vecinos = cambiosEnMapa.map(\.aviso).filter { otro in
            guard otro.id != aviso.id, otro.reason == aviso.reason else { return false }
            let distancia = CLLocation(latitude: otro.lat, longitude: otro.lon).distance(from: origen)
            return distancia <= Self.radioMismoLugar
                || (otro.place == aviso.place && distancia <= Self.radioMismaIncidencia)
        }
        return [aviso] + vecinos
    }

    /// Al cerrar la hoja, el aviso sigue a la vista un tiempo para ubicarlo en
    /// el mapa; después vuelve a ser un punto. Abrir otro aviso lo reemplaza.
    func mantenerCambiosDestacados() {
        tareaFinDestacados?.cancel()
        guard !cambiosDestacados.isEmpty else { return }
        tareaFinDestacados = Task { [weak self] in
            try? await Task.sleep(for: Self.duracionDestacado)
            guard !Task.isCancelled, let self else { return }
            withAnimation(.easeOut(duration: 0.3)) { self.cambiosDestacados = [] }
            self.tareaFinDestacados = nil
        }
    }

    /// Avisos confirmados que tocan los tramos en bus de una opción de ruta.
    ///
    /// La geometría a bordo de una opción no cambia al comprobar sus caminatas,
    /// así que el resultado se conserva hasta que cambian los avisos.
    func cambios(afectando plan: TransitItinerary) -> [RouteChangeAlert] {
        guard !cambiosRuta.isEmpty else { return [] }
        let ids: [String]
        if let guardados = cambiosPorOpcion[plan.optionID] {
            ids = guardados
        } else {
            var tramos = [(ruta: plan.route, recorrido: plan.busDibujo)]
            if let transfer = plan.transfer { tramos.append((transfer.route, transfer.busDibujo)) }
            ids = cambiosRuta.filter { aviso in
                tramos.contains { tramo in
                    let misma = aviso.routeId == tramo.ruta.id
                    let feed = recorridoFeed(tramo.ruta.id, actual: tramo.ruta.shape)
                    return TramoCambioRuta.afecta(
                        aviso, tramo: misma ? TramoCambioRuta.coordenadas(de: aviso, en: feed) : nil,
                        recorrido: tramo.recorrido, mismaRuta: misma)
                }
            }.map(\.id)
            if cambiosPorOpcion.count > 200 { cambiosPorOpcion = [:] }
            cambiosPorOpcion[plan.optionID] = ids
        }
        return cambiosRuta.filter { ids.contains($0.id) }
    }

    /// Catálogo con los avisos vigentes aplicados a sus líneas. Se reutiliza
    /// mientras no cambien el catálogo ni los avisos que alteran recorridos.
    func catalogoConCambios(para catalogo: GTFSRouteCatalog) -> CatalogoVigente {
        if let actual = catalogoVigente, actual.sirve(para: catalogo, avisos: cambiosRuta) { return actual }
        let nuevo = CatalogoVigente(base: catalogo, avisos: cambiosRuta)
        catalogoVigente = nuevo
        return nuevo
    }

    /// Recorrido del feed de una línea cambiada; `actual` para las demás.
    func recorridoFeed(_ routeID: String, actual: [CLLocationCoordinate2D]) -> [CLLocationCoordinate2D] {
        catalogoVigente?.recorridosFeed[routeID] ?? actual
    }

    /// Nombre visible de la línea de un aviso; vacío si no está en el catálogo.
    func nombreLinea(delCambio aviso: RouteChangeAlert) -> String {
        if let ruta = rutasPorId[aviso.routeId] { return ruta.lineaConLetra }
        if let plan = itinerario {
            if plan.route.id == aviso.routeId { return plan.route.lineaConLetra }
            if let transfer = plan.transfer, transfer.route.id == aviso.routeId {
                return transfer.route.lineaConLetra
            }
        }
        return ""
    }
}
