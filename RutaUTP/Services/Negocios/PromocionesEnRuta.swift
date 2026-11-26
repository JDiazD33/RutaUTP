//
//  PromocionesEnRuta.swift
//  RutaUTP
//
//  Motor de las promociones en ruta, compartido por el Mapa y el demo de
//  seguimiento. Decide qué locales acompañan al viaje, cuáles caben en el mapa
//  sin amontonarse, cuál ocupa la ranura del panel y cuándo destacar uno al
//  acercarse, con tope de frecuencia. Es lógica pura: recibe la geometría del
//  recorrido y el catálogo y devuelve decisiones, sin vistas ni estado global,
//  para poder llevarla a un backend o a otra plataforma sin tocar la interfaz.
//

import Foundation
import CoreLocation

/// Local promocionado proyectado sobre la ruta instalada.
struct PromocionEnRuta: Identifiable, Equatable {
    let negocio: Negocio
    /// Metros desde el inicio del recorrido hasta el punto de la ruta más
    /// cercano al local.
    let metrosEnRuta: Double
    /// Distancia entre el local y la ruta: lo que el usuario se aparta.
    let desvioM: Double

    var id: String { negocio.id }

    static func == (lhs: PromocionEnRuta, rhs: PromocionEnRuta) -> Bool {
        lhs.id == rhs.id && lhs.metrosEnRuta == rhs.metrosEnRuta && lhs.desvioM == rhs.desvioM
    }
}

enum PromocionesEnRuta {

    /// Ancho del corredor a cada lado de la ruta. Un local más lejos ya no
    /// queda «de camino».
    static let anchoCorredorM: Double = 180
    /// Distancia de recorrido a la que se destaca la próxima promoción.
    static let radioAvisoM: Double = 160
    /// Un local que se acaba de pasar sigue en la ranura este margen: el GPS
    /// proyecta el avance con algo de ruido.
    static let margenPasoM: Double = 30
    /// Recorrido mínimo entre dos avisos destacados.
    static let separacionAvisosM: Double = 600
    /// Sin avisos en los primeros metros: el usuario aún lee el itinerario.
    static let inicioSinAvisosM: Double = 50
    /// Avisos destacados como máximo por viaje.
    static let avisosPorViaje = 4
    /// Tiempo mínimo que un aviso sigue destacado, aunque el micro ya pasó.
    static let duracionMinimaAviso: TimeInterval = 6

    /// Locales con cupón vigente dentro del corredor, ordenados por su
    /// posición en el recorrido. `acumuladas[i]` es la distancia desde el
    /// inicio hasta `ruta[i]`, igual que `distanciasAcumuladas` del viaje.
    static func corredor(ruta: [CLLocationCoordinate2D], acumuladas: [Double],
                         negocios: [Negocio],
                         anchoM: Double = anchoCorredorM) -> [PromocionEnRuta] {
        guard ruta.count >= 2, acumuladas.count == ruta.count else { return [] }
        let plano = PlanoLocal(referencia: ruta[0])
        let puntos = ruta.map(plano.proyectar)
        // La caja de la ruta, ampliada con el corredor, descarta casi todo el
        // catálogo sin recorrer segmentos.
        let xs = puntos.map(\.x), ys = puntos.map(\.y)
        guard let minX = xs.min(), let maxX = xs.max(),
              let minY = ys.min(), let maxY = ys.max() else { return [] }

        var resultado: [PromocionEnRuta] = []
        for negocio in negocios where negocio.cupon?.vigente == true {
            let p = plano.proyectar(negocio.coordinate)
            guard p.x >= minX - anchoM, p.x <= maxX + anchoM,
                  p.y >= minY - anchoM, p.y <= maxY + anchoM else { continue }
            var mejor: (distancia: Double, metros: Double)?
            for i in 0..<(puntos.count - 1) {
                let a = puntos[i], b = puntos[i + 1]
                let dx = b.x - a.x, dy = b.y - a.y
                let largo2 = dx * dx + dy * dy
                let t = largo2 > 0
                    ? min(max(((p.x - a.x) * dx + (p.y - a.y) * dy) / largo2, 0), 1)
                    : 0
                let distancia = hypot(p.x - (a.x + t * dx), p.y - (a.y + t * dy))
                // Estricto: en un empate se conserva el primer paso por la calle.
                if let actual = mejor, !(distancia < actual.distancia) { continue }
                mejor = (distancia, acumuladas[i] + t * (acumuladas[i + 1] - acumuladas[i]))
            }
            if let mejor, mejor.distancia <= anchoM {
                resultado.append(PromocionEnRuta(negocio: negocio, metrosEnRuta: mejor.metros,
                                                 desvioM: mejor.distancia))
            }
        }
        return resultado.sorted { ($0.metrosEnRuta, $0.id) < ($1.metrosEnRuta, $1.id) }
    }

    /// Promociones que quedan por delante del avance, en orden de recorrido.
    static func porDelante(_ corredor: [PromocionEnRuta], avanceM: Double,
                           limite: Int = .max) -> [PromocionEnRuta] {
        Array(corredor.lazy.filter { $0.metrosEnRuta >= avanceM - margenPasoM }.prefix(limite))
    }

    /// Locales con cupón vigente más cercanos a un punto, de más cerca a más
    /// lejos: sugerencias sin viaje y locales junto al destino.
    static func cercanas(a punto: CLLocationCoordinate2D, negocios: [Negocio],
                         radioM: Double, limite: Int) -> [Negocio] {
        negocios
            .filter { $0.cupon?.vigente == true }
            .map { ($0, NegociosService.distanciaMetros(punto, $0.coordinate)) }
            .filter { $0.1 <= radioM }
            .sorted { ($0.1, $0.0.id) < ($1.1, $1.0.id) }
            .prefix(limite)
            .map(\.0)
    }

    /// Distancia desde el inicio hasta cada punto del recorrido: la entrada
    /// `acumuladas` de `corredor` para una ruta que no la trae calculada.
    static func acumuladas(_ ruta: [CLLocationCoordinate2D]) -> [Double] {
        guard var anterior = ruta.first else { return [] }
        var resultado = [0.0]
        resultado.reserveCapacity(ruta.count)
        for punto in ruta.dropFirst() {
            resultado.append(resultado[resultado.count - 1] + NegociosService.distanciaMetros(anterior, punto))
            anterior = punto
        }
        return resultado
    }

    /// Burbujas que caben en el mapa: locales del corredor que `incluir`
    /// acepta (el área visible), separados `separacionM` entre sí para no
    /// amontonarse. Quien llama deriva la separación del zoom. Entra primero
    /// `prioritario` (el local que late) y después los más pegados a la ruta.
    /// Se devuelven en orden de recorrido.
    static func espaciadas(_ corredor: [PromocionEnRuta], separacionM: Double, limite: Int,
                           prioritario: String? = nil,
                           incluir: (CLLocationCoordinate2D) -> Bool = { _ in true }) -> [PromocionEnRuta] {
        let candidatas = corredor.filter { incluir($0.negocio.coordinate) }.sorted { a, b in
            if (a.id == prioritario) != (b.id == prioritario) { return a.id == prioritario }
            return (a.desvioM, a.metrosEnRuta, a.id) < (b.desvioM, b.metrosEnRuta, b.id)
        }
        var elegidas: [PromocionEnRuta] = []
        for candidata in candidatas where elegidas.count < limite {
            let libre = elegidas.allSatisfy {
                NegociosService.distanciaMetros($0.negocio.coordinate, candidata.negocio.coordinate) >= separacionM
            }
            if libre { elegidas.append(candidata) }
        }
        return elegidas.sorted { ($0.metrosEnRuta, $0.id) < ($1.metrosEnRuta, $1.id) }
    }

    /// Plano local en metros alrededor de la ruta. Suficiente para corredores
    /// urbanos de unos cientos de metros.
    private struct PlanoLocal {
        let referencia: CLLocationCoordinate2D
        private let metrosPorGradoLat = 111_320.0
        private let metrosPorGradoLon: Double

        init(referencia: CLLocationCoordinate2D) {
            self.referencia = referencia
            metrosPorGradoLon = 111_320.0 * cos(referencia.latitude * .pi / 180)
        }

        func proyectar(_ coordenada: CLLocationCoordinate2D) -> (x: Double, y: Double) {
            ((coordenada.longitude - referencia.longitude) * metrosPorGradoLon,
             (coordenada.latitude - referencia.latitude) * metrosPorGradoLat)
        }
    }
}

/// Tope de frecuencia de los avisos destacados: una vez por local y viaje, como
/// máximo `avisosPorViaje`, separados por `separacionAvisosM` de recorrido. Se
/// mide en metros y no en segundos para que 1×, 3× y 10× avisen en los mismos
/// puntos de la ruta.
struct ControlAvisosPromocion: Equatable {
    private(set) var avisados: Set<String> = []
    private(set) var ultimoAvisoM: Double?

    /// Devuelve la promoción que se debe destacar ahora y registra el aviso.
    mutating func evaluar(_ proxima: PromocionEnRuta?, avanceM: Double,
                          permitido: Bool) -> PromocionEnRuta? {
        guard permitido, let proxima, !avisados.contains(proxima.id),
              avisados.count < PromocionesEnRuta.avisosPorViaje,
              avanceM >= PromocionesEnRuta.inicioSinAvisosM,
              proxima.metrosEnRuta - avanceM <= PromocionesEnRuta.radioAvisoM else { return nil }
        if let ultimoAvisoM, avanceM - ultimoAvisoM < PromocionesEnRuta.separacionAvisosM { return nil }
        avisados.insert(proxima.id)
        ultimoAvisoM = avanceM
        return proxima
    }

    /// Una ruta recalculada vuelve a medir desde cero: se conserva lo ya
    /// recorrido desde el último aviso.
    mutating func reanclar(restando metros: Double) {
        guard let ultimoAvisoM, metros > 0 else { return }
        self.ultimoAvisoM = ultimoAvisoM - metros
    }
}

/// Interacción con una promoción. Tiene la forma de los eventos que contará el
/// backend: el canje es la métrica de negocio, por encima de las impresiones.
enum EventoPromocion: Equatable {
    case vista
    case apertura
    case copia
    case guardado(Bool)
}

/// Interacciones con las promociones de un viaje. Viven solo en memoria; el
/// resumen de llegada muestra cuántas se vieron y cuántos cupones se guardaron.
struct MetricasPromociones: Equatable {
    private(set) var vistas: Set<String> = []
    private(set) var aperturas: Set<String> = []
    private(set) var copias: Set<String> = []
    private(set) var guardados: Set<String> = []

    mutating func registrar(_ evento: EventoPromocion, negocio id: String) {
        switch evento {
        case .vista:
            vistas.insert(id)
        case .apertura:
            // Abrir la ficha también es verla.
            vistas.insert(id)
            aperturas.insert(id)
        case .copia:
            copias.insert(id)
        case .guardado(let guardado):
            if guardado { guardados.insert(id) } else { guardados.remove(id) }
        }
    }
}
