//
//  LugaresEnRuta.swift
//  RutaUTP
//
//  Locales reales de comida y café junto al recorrido, tomados de Apple Maps:
//  los mismos que el usuario ve en Mapas (pollerías, cevicherías, cafés,
//  heladerías…), en su sitio real y no en mitad de la pista. Solo traen su
//  información; nunca un cupón que el local no ofreció. Los cupones siguen
//  viniendo del catálogo de promociones.
//

import Foundation
import MapKit

/// Local de Apple Maps a pocos metros de la ruta.
struct LugarEnRuta: Identifiable, Equatable {
    let id: String
    let nombre: String
    /// Solo para el dibujo: deducida del nombre o del tipo de Apple Maps.
    let categoria: CategoriaNegocio
    /// «Pollería», «Cafetería», «Restaurante»…
    let tipo: String
    let coordinate: CLLocationCoordinate2D
    /// Distancia del local a la ruta: los más pegados a ella entran primero.
    let desvioM: Double
    let mapItem: MKMapItem

    static func == (lhs: LugarEnRuta, rhs: LugarEnRuta) -> Bool { lhs.id == rhs.id }
}

enum LugaresEnRuta {

    /// Comida y café: lo que tiene sentido para cupones durante el viaje.
    static let categorias: [MKPointOfInterestCategory] = [.restaurant, .cafe, .bakery, .foodMarket]
    /// Un local más lejos de la ruta ya no queda «a los costados».
    static let anchoCorredorM: Double = 120
    /// Consultas como máximo por recorrido, para no saturar Apple Maps.
    static let maximoConsultas = 24
    /// Distancia mínima entre dos puntos de consulta a lo largo de la ruta.
    static let separacionConsultasM: Double = 450

    /// Consulta Apple Maps a lo largo de la ruta y entrega los locales del
    /// corredor a medida que llegan, para que las burbujas aparezcan sin
    /// esperar a la última consulta. Una consulta fallida se salta.
    @MainActor
    static func buscar(en recorrido: [CLLocationCoordinate2D],
                       alAvanzar: @MainActor ([LugarEnRuta]) -> Void) async {
        let consulta = puntosDeConsulta(recorrido)
        var porID: [String: LugarEnRuta] = [:]
        for punto in consulta.puntos {
            guard !Task.isCancelled else { return }
            let pedido = MKLocalPointsOfInterestRequest(center: punto, radius: consulta.radio)
            pedido.pointOfInterestFilter = MKPointOfInterestFilter(including: categorias)
            guard let respuesta = try? await MKLocalSearch(request: pedido).start() else { continue }
            guard !Task.isCancelled else { return }
            var nuevos = false
            for item in respuesta.mapItems {
                guard let lugar = lugar(de: item, recorrido: recorrido), porID[lugar.id] == nil else { continue }
                porID[lugar.id] = lugar
                nuevos = true
            }
            if nuevos { alAvanzar(Array(porID.values)) }
        }
    }

    /// Puntos repartidos a lo largo de la ruta y el radio que los cubre.
    static func puntosDeConsulta(_ recorrido: [CLLocationCoordinate2D])
        -> (puntos: [CLLocationCoordinate2D], radio: Double) {
        guard recorrido.count >= 2 else { return ([], 0) }
        let total = PolylineMatching.totalLengthMeters(recorrido)
        let paso = max(separacionConsultasM, total / Double(maximoConsultas - 1))
        var puntos = [recorrido[0]]
        var acumulado = 0.0
        var siguiente = paso
        for i in 1..<recorrido.count {
            let a = recorrido[i - 1], b = recorrido[i]
            let largo = PolylineMatching.distanceMeters(a, b)
            while largo > 0, acumulado + largo >= siguiente, puntos.count < maximoConsultas {
                let t = (siguiente - acumulado) / largo
                puntos.append(CLLocationCoordinate2D(latitude: a.latitude + (b.latitude - a.latitude) * t,
                                                     longitude: a.longitude + (b.longitude - a.longitude) * t))
                siguiente += paso
            }
            acumulado += largo
        }
        if puntos.count < maximoConsultas, let ultimo = recorrido.last { puntos.append(ultimo) }
        // Círculos solapados: entre dos puntos no queda ningún tramo sin cubrir.
        return (puntos, min(1_000, max(250, paso * 0.75)))
    }

    /// El local si queda dentro del corredor de la ruta.
    private static func lugar(de item: MKMapItem, recorrido: [CLLocationCoordinate2D]) -> LugarEnRuta? {
        guard let nombre = item.name?.trimmingCharacters(in: .whitespacesAndNewlines), !nombre.isEmpty else {
            return nil
        }
        let coordenada = item.placemark.coordinate
        guard CLLocationCoordinate2DIsValid(coordenada),
              let desvio = PolylineMatching.match(point: coordenada, on: recorrido)?.distanceToRoute,
              desvio <= anchoCorredorM else { return nil }
        let (categoria, tipo) = clasificar(nombre: nombre, tipo: item.pointOfInterestCategory)
        let id = "\(nombre.lowercased())|\(Int((coordenada.latitude * 1e4).rounded()))|\(Int((coordenada.longitude * 1e4).rounded()))"
        return LugarEnRuta(id: id, nombre: nombre, categoria: categoria, tipo: tipo,
                           coordinate: coordenada, desvioM: desvio, mapItem: item)
    }

    /// Categoría del dibujo y tipo visible. Apple Maps llama «restaurante» a
    /// una pollería o a una cevichería: el nombre del local lo precisa.
    static func clasificar(nombre: String, tipo: MKPointOfInterestCategory?) -> (CategoriaNegocio, String) {
        let texto = nombre.folding(options: [.caseInsensitive, .diacriticInsensitive],
                                   locale: Locale(identifier: "es_PE"))
        let reglas: [(CategoriaNegocio, [String])] = [
            (.polleria, ["pollo", "polleria", "brasa", "broaster", "rostiz"]),
            (.cevicheria, ["cevich", "marisc", "pescad"]),
            (.chifa, ["chifa", "wok"]),
            (.pizza, ["pizz"]),
            (.burger, ["burger", "hamburg", "sangu", "sandwich"]),
            (.heladeria, ["helad", "gelat", "ice cream", "frozen"]),
            (.jugueria, ["jugo", "juguer", "smoothie", "batido"]),
            (.salchipapas, ["salchipapa"]),
            (.empanadas, ["empanad"]),
            (.panaderia, ["panader", "pasteler", "bakery", "dulceria", "tortas"]),
            (.cafeteria, ["cafe", "coffee", "starbucks"]),
        ]
        for (categoria, palabras) in reglas where palabras.contains(where: { texto.contains($0) }) {
            return (categoria, categoria.etiqueta)
        }
        switch tipo {
        case .cafe?:       return (.cafeteria, CategoriaNegocio.cafeteria.etiqueta)
        case .bakery?:     return (.panaderia, CategoriaNegocio.panaderia.etiqueta)
        case .foodMarket?: return (.menu, L.t("Mercado", "Market"))
        default:           return (.menu, L.t("Restaurante", "Restaurant"))
        }
    }
}
