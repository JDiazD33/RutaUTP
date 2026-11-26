//
//  MapaViewModel+Negocios.swift
//  RutaUTP
//
//  Negocios con cupón a lo largo del recorrido. En cuanto el Mapa muestra la
//  ruta hacia un destino, y durante el viaje, los locales con promoción
//  vigente junto a ese recorrido aparecen como burbujas. Al tocar una se abre
//  su ficha con el cupón, que se guarda en Mis cupones. Las decisiones viven
//  en PromocionesEnRuta, el mismo motor del demo de seguimiento.
//

import Foundation
import MapKit

extension MapaViewModel {

    /// Burbujas como máximo a la vez: más competirían con micros y paraderos.
    static let limiteNegociosEnMapa = 12

    /// Recalcula el corredor cuando cambia el recorrido: la guía instalada o,
    /// en viaje, el tramo del pasajero. Repetir el mismo recorrido no hace nada.
    func prepararNegociosEnRuta(rutaViaje: DetectionRouteGeometry?) {
        let clave = [rutaViaje?.id ?? "", itinerario?.optionID.joined(separator: "|") ?? ""]
        guard clave != claveCorredorNegocios else { return }
        claveCorredorNegocios = clave
        let recorrido = Self.recorridoNegocios(plan: itinerario, rutaViaje: rutaViaje)
        corredorNegocios = recorrido.count >= 2
            ? PromocionesEnRuta.corredor(ruta: recorrido,
                                         acumuladas: PromocionesEnRuta.acumuladas(recorrido),
                                         negocios: NegociosService.shared.todos())
            : []
        // Con otro recorrido, el local cercano se mide de nuevo sin esperar 15 m.
        ultimaPosicionNegocios = nil
        _ = recalcularNegocioCercano()
        refrescarNegociosEnMapa()
    }

    /// Lo mismo que dibuja el mapa. En viaje, el tramo del pasajero, o la
    /// línea completa si no coincide con la guía. Sin viaje, caminatas y
    /// micros de la guía: pasar a pie frente a un local también es de camino.
    static func recorridoNegocios(plan: TransitItinerary?,
                                  rutaViaje: DetectionRouteGeometry?) -> [CLLocationCoordinate2D] {
        if let rutaViaje {
            if let tramo = TramoViaje(plan: plan, rutaViaje: rutaViaje) { return tramo.recorrido }
            return PolylineMatching.decimate(rutaViaje.shape, maxPoints: 400)
        }
        guard let plan else { return [] }
        var puntos = plan.walkToBoard + plan.busDibujo
        if let transfer = plan.transfer { puntos += transfer.walk + transfer.busDibujo }
        return puntos + plan.walkToDestination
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
            guard movido || zoom else { return }
        }
        areaNegocios = region
        if !corredorNegocios.isEmpty { revisionAreaNegocios += 1 }
    }

    /// Elige las burbujas del área visible, separadas según el zoom. El local
    /// abierto sigue en el mapa aunque salga del área.
    func refrescarNegociosEnMapa() {
        var nuevos: [Negocio] = []
        if !corredorNegocios.isEmpty {
            let area = areaNegocios
            // Una burbuja mide unos 50 pt: separarlas un noveno del alto visible.
            let altoM = (area?.span.latitudeDelta ?? 0.05) * 111_320
            let separacion = min(max(altoM / 9, 90), 2500)
            nuevos = PromocionesEnRuta.espaciadas(corredorNegocios, separacionM: separacion,
                                                  limite: Self.limiteNegociosEnMapa,
                                                  prioritario: negocioDestacadoID) { coordenada in
                guard let area else { return true }
                // Con margen fuera de la pantalla: al desplazar, ya están ahí.
                return abs(coordenada.latitude - area.center.latitude) <= area.span.latitudeDelta * 0.65
                    && abs(coordenada.longitude - area.center.longitude) <= area.span.longitudeDelta * 0.65
            }.map(\.negocio)
        }
        if let abierto = negocioSeleccionado, !nuevos.contains(where: { $0.id == abierto.id }) {
            nuevos.append(abierto)
        }
        if nuevos.map(\.id) != negociosEnMapa.map(\.id) { negociosEnMapa = nuevos }
    }

    /// Con cada fix GPS: destaca el local del corredor más cercano.
    func actualizarNegocioCercano() {
        if recalcularNegocioCercano() { refrescarNegociosEnMapa() }
    }

    /// Local con cupón a 160 m o menos de la posición, mientras hay ruta o
    /// viaje. Solo vuelve a medir tras moverse 15 m. Devuelve si cambió.
    private func recalcularNegocioCercano() -> Bool {
        var cercano: String?
        if !corredorNegocios.isEmpty, let posicion = userRealCoordinate {
            if let ultima = ultimaPosicionNegocios,
               NegociosService.distanciaMetros(ultima, posicion) < 15 { return false }
            ultimaPosicionNegocios = posicion
            cercano = PromocionesEnRuta.cercanas(a: posicion, negocios: corredorNegocios.map(\.negocio),
                                                 radioM: PromocionesEnRuta.radioAvisoM, limite: 1).first?.id
        }
        guard cercano != negocioDestacadoID else { return false }
        negocioDestacadoID = cercano
        return true
    }

    /// Abre la ficha de un local y lo encuadra justo por encima de la hoja,
    /// con el mismo zoom. Usa el canal del botón de ubicación, como un micro.
    func abrirNegocio(_ negocio: Negocio) {
        busSeleccionado = nil
        negocioSeleccionado = negocio
        guard let area = areaNegocios else { return }
        // La hoja cubre la mitad inferior y la guía la parte alta: el local
        // queda un poco por encima del centro, en la franja libre.
        let centro = CLLocationCoordinate2D(
            latitude: negocio.coordinate.latitude - area.span.latitudeDelta * 0.05,
            longitude: negocio.coordinate.longitude)
        recentrarToken += 1
        region = MKCoordinateRegion(center: centro, span: area.span)
    }
}
