//
//  MapaViewModel+Negocios.swift
//  RutaUTP
//
//  Negocios a los costados del recorrido. En cuanto el Mapa muestra la ruta
//  hacia un destino, y durante el viaje, aparecen como burbujas:
//   - los locales con cupón del catálogo de promociones (PromocionesEnRuta),
//     que dan un saltito para llamar la atención;
//   - los locales reales de comida y café de Apple Maps (LugaresEnRuta), desde
//     donde empieza la caminata hasta el paradero final, con su información.
//  Con la simulación, el recorrido ya trae sus obras, cierres y desvíos.
//

import Foundation
import MapKit

extension MapaViewModel {

    /// Burbujas con cupón como máximo a la vez.
    static let limiteNegociosEnMapa = 12
    /// Locales de Apple Maps como máximo a la vez, además de los de cupón.
    static let limiteLugaresEnMapa = 18

    /// Recalcula el corredor cuando cambia el recorrido: la guía instalada o,
    /// en viaje, el tramo del pasajero, también si cambian sus desvíos.
    /// Repetir el mismo recorrido no hace nada.
    func prepararNegociosEnRuta(rutaViaje: DetectionRouteGeometry?) {
        let avisosViaje = rutaViaje.map { ruta in
            CatalogoVigente.queCambianRecorrido(cambiosRuta).filter { $0.routeId == ruta.id }
        } ?? []
        let clave = [rutaViaje?.id ?? "", itinerario?.optionID.joined(separator: "|") ?? ""]
            + avisosViaje.map { "\($0.id)|\($0.path ?? "")" }.sorted()
        guard clave != claveCorredorNegocios else { return }
        claveCorredorNegocios = clave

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
                                         negocios: NegociosService.shared.todos())
            : []
        // Con otro recorrido, el local cercano se mide de nuevo sin esperar 15 m.
        ultimaPosicionNegocios = nil
        _ = recalcularNegocioCercano()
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
        guard let plan = itinerario else { return [] }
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
            guard movido || zoom else { return }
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

        var nuevos: [Negocio] = []
        if !corredorNegocios.isEmpty {
            nuevos = PromocionesEnRuta.espaciadas(corredorNegocios, separacionM: separacion,
                                                  limite: Self.limiteNegociosEnMapa,
                                                  prioritario: negocioDestacadoID,
                                                  incluir: enArea).map(\.negocio)
        }
        if let abierto = negocioSeleccionado, !nuevos.contains(where: { $0.id == abierto.id }) {
            nuevos.append(abierto)
        }
        if nuevos.map(\.id) != negociosEnMapa.map(\.id) { negociosEnMapa = nuevos }

        // Los locales de Apple Maps son más pequeños: algo más juntos.
        var lugares: [LugarEnRuta] = []
        var ocupados = nuevos.map(\.coordinate)
        let candidatos = lugaresEnRuta.filter { enArea($0.coordinate) }
            .sorted { ($0.desvioM, $0.id) < ($1.desvioM, $1.id) }
        for lugar in candidatos where lugares.count < Self.limiteLugaresEnMapa {
            guard ocupados.allSatisfy({ NegociosService.distanciaMetros($0, lugar.coordinate) >= separacion * 0.8 })
            else { continue }
            lugares.append(lugar)
            ocupados.append(lugar.coordinate)
        }
        if let abierto = lugarSeleccionado, !lugares.contains(where: { $0.id == abierto.id }) {
            lugares.append(abierto)
        }
        if lugares.map(\.id) != lugaresEnMapa.map(\.id) { lugaresEnMapa = lugares }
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

    /// Abre la ficha de un local con cupón y lo encuadra sobre la hoja.
    func abrirNegocio(_ negocio: Negocio) {
        busSeleccionado = nil
        lugarSeleccionado = nil
        negocioSeleccionado = negocio
        enfocarSobreLaHoja(negocio.coordinate)
    }

    /// Abre la ficha de un local de Apple Maps y lo encuadra sobre la hoja.
    func abrirLugar(_ lugar: LugarEnRuta) {
        busSeleccionado = nil
        negocioSeleccionado = nil
        lugarSeleccionado = lugar
        enfocarSobreLaHoja(lugar.coordinate)
    }

    /// Lleva el punto justo por encima de la hoja, con el mismo zoom, por el
    /// canal del botón de ubicación, como un micro.
    private func enfocarSobreLaHoja(_ coordenada: CLLocationCoordinate2D) {
        guard let area = areaNegocios else { return }
        // La hoja cubre la mitad inferior y la guía la parte alta: el local
        // queda un poco por encima del centro, en la franja libre.
        let centro = CLLocationCoordinate2D(latitude: coordenada.latitude - area.span.latitudeDelta * 0.05,
                                            longitude: coordenada.longitude)
        recentrarToken += 1
        region = MKCoordinateRegion(center: centro, span: area.span)
    }
}
