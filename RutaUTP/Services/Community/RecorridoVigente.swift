//
//  RecorridoVigente.swift
//  RutaUTP
//
//  Recorrido que una línea hace hoy. Las obras, los cierres y los desvíos
//  confirmados traen el tramo que la línea deja de atender (de la salida al
//  regreso) y, si se conoce, la calle por la que va ahora. Aquí ese tramo se
//  sustituye por la calle nueva y sus paraderos dejan de ofrecerse, para que
//  la guía del Mapa no haga subir ni bajar en una calle cerrada ni dibuje el
//  micro por ella.
//
//  Es el mismo cálculo del backend (`backend/rutautp_backend/desvios.py`), que
//  mueve por ahí a los micros simulados: guía, mapa y micros coinciden.
//

import Foundation
import CoreLocation

enum RecorridoVigente {

    /// Un extremo del aviso está sobre una pasada de la línea a esta distancia.
    static let radioExtremo: Double = 60
    /// Un tramo cerrado más largo no es un desvío: los extremos cayeron en
    /// pasadas distintas de la línea.
    static let largoMaximo: Double = 5_000
    /// Un paradero en el cruce donde la línea sale o vuelve sigue atendido:
    /// el micro llega a él antes de girar.
    static let margenCruce: Double = 20

    /// Tramo que una línea deja de atender, en metros sobre el recorrido del feed.
    struct Cierre {
        let avisoID: String
        let inicioM: Double
        let finM: Double
        /// Calle por la que va ahora; vacía si el aviso no la trae.
        let calleNueva: [CLLocationCoordinate2D]
    }

    // MARK: - La línea como va hoy

    /// Recorrido y paraderos de una línea con sus tramos cerrados aplicados;
    /// nil si ningún aviso la cambia.
    static func aplicar(_ avisos: [RouteChangeAlert], routeID: String, shape: [CLLocationCoordinate2D],
                        paraderos: [ParaderoGTFS]) -> (shape: [CLLocationCoordinate2D], paraderos: [ParaderoGTFS])? {
        guard shape.count >= 2 else { return nil }
        let acumuladas = acumuladas(shape)
        let cierres = cierres(de: avisos, ruta: routeID, shape: shape, acumuladas: acumuladas)
        guard !cierres.isEmpty else { return nil }
        return (recorrido(shape, acumuladas: acumuladas, cierres: cierres),
                paraderosAtendidos(paraderos, shape: shape, acumuladas: acumuladas, cierres: cierres))
    }

    /// La línea del planificador como va hoy. Conserva la duración y la
    /// distancia del feed: la velocidad del micro no cambia y un desvío más
    /// largo tarda más.
    static func aplicar(_ avisos: [RouteChangeAlert], a ruta: RutaGTFS) -> RutaGTFS? {
        guard let vigente = aplicar(avisos, routeID: ruta.id, shape: ruta.shape, paraderos: ruta.paraderos)
        else { return nil }
        return RutaGTFS(id: ruta.id, linea: ruta.linea, variante: ruta.variante, recorrido: ruta.recorrido,
                        empresa: ruta.empresa, colorHex: ruta.colorHex, color: ruta.color,
                        shape: vigente.shape, paraderos: vigente.paraderos,
                        duracionMin: ruta.duracionMin, headwayMin: ruta.headwayMin, precio: ruta.precio,
                        distanciaKm: ruta.distanciaKm, distanciaUTPMetros: ruta.distanciaUTPMetros)
    }

    /// La línea de la pestaña Rutas como va hoy, con los paraderos que atiende.
    static func aplicar(_ avisos: [RouteChangeAlert], a ruta: RutaOpcion) -> RutaOpcion? {
        guard let vigente = aplicar(avisos, routeID: ruta.id, shape: ruta.shape, paraderos: ruta.paraderos)
        else { return nil }
        return RutaOpcion(id: ruta.id, linea: ruta.linea, empresa: ruta.empresa, recorrido: ruta.recorrido,
                          frecuenciaMin: ruta.frecuenciaMin, duracionMin: ruta.duracionMin, costo: ruta.costo,
                          numParaderos: vigente.paraderos.count, distanciaKm: ruta.distanciaKm,
                          colorLinea: ruta.colorLinea, shape: vigente.shape, paraderos: vigente.paraderos,
                          paradaInicio: ruta.paradaInicio, paradaFin: ruta.paradaFin, variante: ruta.variante)
    }

    /// Tramos cerrados de una línea según los avisos, en orden de recorrido.
    /// Un cierre que se solapa con el anterior se ignora, como en el backend.
    static func cierres(de avisos: [RouteChangeAlert], ruta id: String,
                        shape: [CLLocationCoordinate2D], acumuladas: [Double]) -> [Cierre] {
        let candidatos = avisos.compactMap { aviso -> Cierre? in
            guard aviso.routeId == id, aviso.motivo.cambiaRecorrido, let regreso = aviso.coordenadaFin,
                  let tramo = tramoCerrado(salida: aviso.coordenada, regreso: regreso,
                                           en: shape, acumuladas: acumuladas) else { return nil }
            return Cierre(avisoID: aviso.id, inicioM: tramo.inicio, finM: tramo.fin,
                          calleNueva: aviso.calleNueva)
        }.sorted { ($0.inicioM, $0.avisoID) < ($1.inicioM, $1.avisoID) }
        var resultado: [Cierre] = []
        var cursor = 0.0
        for cierre in candidatos where cierre.inicioM >= cursor {
            resultado.append(cierre)
            cursor = cierre.finM
        }
        return resultado
    }

    /// El recorrido con cada tramo cerrado sustituido por su calle nueva. Sin
    /// calle nueva se conserva el trazado: la línea sigue pasando por la zona,
    /// aunque sus paraderos dejan de atenderse.
    static func recorrido(_ shape: [CLLocationCoordinate2D], acumuladas: [Double],
                          cierres: [Cierre]) -> [CLLocationCoordinate2D] {
        let desvios = cierres.filter { $0.calleNueva.count >= 2 }
        guard !desvios.isEmpty, shape.count >= 2, acumuladas.count == shape.count else { return shape }
        var resultado: [CLLocationCoordinate2D] = []
        var cursor = 0.0
        for desvio in desvios {
            resultado += shape.indices
                .filter { acumuladas[$0] >= cursor && acumuladas[$0] < desvio.inicioM }
                .map { shape[$0] }
            resultado.append(punto(en: desvio.inicioM, de: shape, acumuladas: acumuladas))
            resultado += desvio.calleNueva
            resultado.append(punto(en: desvio.finM, de: shape, acumuladas: acumuladas))
            cursor = desvio.finM
        }
        resultado += shape.indices.filter { acumuladas[$0] > cursor }.map { shape[$0] }
        return resultado
    }

    /// Paraderos que la línea sigue atendiendo: los del interior de un tramo
    /// cerrado se retiran; los del cruce donde sale o vuelve se conservan.
    static func paraderosAtendidos(_ paraderos: [ParaderoGTFS], shape: [CLLocationCoordinate2D],
                                   acumuladas: [Double], cierres: [Cierre]) -> [ParaderoGTFS] {
        guard !cierres.isEmpty, shape.count >= 2 else { return paraderos }
        let avances = avances(de: paraderos, en: shape, acumuladas: acumuladas)
        return paraderos.indices.filter { indice in
            !cierres.contains { avances[indice] > $0.inicioM + margenCruce && avances[indice] < $0.finM - margenCruce }
        }.map { paraderos[$0] }
    }

    // MARK: - Geometría (la misma que desvios.py)

    /// Distancia desde el inicio hasta cada punto del recorrido.
    static func acumuladas(_ shape: [CLLocationCoordinate2D]) -> [Double] {
        guard !shape.isEmpty else { return [] }
        var resultado = [0.0]
        resultado.reserveCapacity(shape.count)
        for i in 1..<shape.count {
            resultado.append(resultado[i - 1] + PolylineMatching.distanceMeters(shape[i - 1], shape[i]))
        }
        return resultado
    }

    /// Inicio y fin del tramo que el aviso deja de atender, en metros sobre la
    /// ruta. Una línea puede pasar dos veces por la misma avenida (ida y
    /// vuelta): de las pasadas cerca de la salida y del regreso se toma la
    /// pareja más corta con el regreso después de la salida.
    static func tramoCerrado(salida: CLLocationCoordinate2D, regreso: CLLocationCoordinate2D,
                             en shape: [CLLocationCoordinate2D],
                             acumuladas: [Double]) -> (inicio: Double, fin: Double)? {
        let inicios = pasadas(de: salida, en: shape, acumuladas: acumuladas)
        let fines = pasadas(de: regreso, en: shape, acumuladas: acumuladas)
        var mejor: (largo: Double, inicio: Double, fin: Double)?
        for inicio in inicios {
            for fin in fines where fin - inicio > 0 && fin - inicio <= largoMaximo {
                if let actual = mejor,
                   (fin - inicio, inicio, fin) >= (actual.largo, actual.inicio, actual.fin) { continue }
                mejor = (fin - inicio, inicio, fin)
            }
        }
        return mejor.map { (inicio: $0.inicio, fin: $0.fin) }
    }

    /// Parte del recorrido entre dos avances, con sus extremos interpolados.
    static func tramo(de shape: [CLLocationCoordinate2D], acumuladas: [Double],
                      desde inicio: Double, hasta fin: Double) -> [CLLocationCoordinate2D] {
        var puntos = [punto(en: inicio, de: shape, acumuladas: acumuladas)]
        puntos += shape.indices.filter { acumuladas[$0] > inicio && acumuladas[$0] < fin }.map { shape[$0] }
        puntos.append(punto(en: fin, de: shape, acumuladas: acumuladas))
        return puntos
    }

    /// Avance sobre la ruta de cada pasada que queda a `radioExtremo` o menos.
    private static func pasadas(de punto: CLLocationCoordinate2D, en shape: [CLLocationCoordinate2D],
                                acumuladas: [Double]) -> [Double] {
        guard shape.count >= 2, acumuladas.count == shape.count else { return [] }
        var resultado: [Double] = []
        for i in 0..<(shape.count - 1) {
            let proyectado = proyeccion(punto, shape[i], shape[i + 1])
            if proyectado.distancia <= radioExtremo {
                resultado.append(acumuladas[i] + proyectado.t * (acumuladas[i + 1] - acumuladas[i]))
            }
        }
        return resultado
    }

    /// Avance de cada paradero, en orden de viaje. Como en el planificador,
    /// cada uno se busca desde el anterior sobre el vértice más cercano; el
    /// avance se afina sobre sus dos segmentos.
    static func avances(de paraderos: [ParaderoGTFS], en shape: [CLLocationCoordinate2D],
                        acumuladas: [Double]) -> [Double] {
        guard shape.count >= 2, acumuladas.count == shape.count else { return [] }
        var resultado: [Double] = []
        resultado.reserveCapacity(paraderos.count)
        var inferior = 0
        for paradero in paraderos {
            let p = paradero.coordinate
            let escala = cos(p.latitude * .pi / 180)
            var cercano = inferior
            var mejor = Double.infinity
            for i in inferior..<shape.count {
                let dy = shape[i].latitude - p.latitude
                let dx = (shape[i].longitude - p.longitude) * escala
                let distancia = dx * dx + dy * dy
                if distancia < mejor {
                    mejor = distancia
                    cercano = i
                }
            }
            inferior = cercano
            var avance = acumuladas[cercano]
            var separacion = Double.infinity
            for i in max(0, cercano - 1)...min(cercano, shape.count - 2) {
                let proyectado = proyeccion(p, shape[i], shape[i + 1])
                if proyectado.distancia < separacion {
                    separacion = proyectado.distancia
                    avance = acumuladas[i] + proyectado.t * (acumuladas[i + 1] - acumuladas[i])
                }
            }
            resultado.append(avance)
        }
        return resultado
    }

    /// Fracción del segmento y distancia en metros, en un plano local.
    private static func proyeccion(_ p: CLLocationCoordinate2D, _ a: CLLocationCoordinate2D,
                                   _ b: CLLocationCoordinate2D) -> (t: Double, distancia: Double) {
        let kx = 111_320 * cos(p.latitude * .pi / 180), ky = 110_574.0
        let ax = (a.longitude - p.longitude) * kx, ay = (a.latitude - p.latitude) * ky
        let bx = (b.longitude - p.longitude) * kx, by = (b.latitude - p.latitude) * ky
        let dx = bx - ax, dy = by - ay
        let largo2 = dx * dx + dy * dy
        let t = largo2 == 0 ? 0 : min(max(-(ax * dx + ay * dy) / largo2, 0), 1)
        return (t, hypot(ax + t * dx, ay + t * dy))
    }

    /// Punto de la ruta a `metros` del inicio.
    private static func punto(en metros: Double, de shape: [CLLocationCoordinate2D],
                              acumuladas: [Double]) -> CLLocationCoordinate2D {
        guard shape.count >= 2 else { return shape.first ?? CLLocationCoordinate2D() }
        for i in 0..<(shape.count - 1) where acumuladas[i + 1] >= metros {
            let largo = acumuladas[i + 1] - acumuladas[i]
            let t = largo <= 0 ? 0 : min(max((metros - acumuladas[i]) / largo, 0), 1)
            let a = shape[i], b = shape[i + 1]
            return CLLocationCoordinate2D(latitude: a.latitude + (b.latitude - a.latitude) * t,
                                          longitude: a.longitude + (b.longitude - a.longitude) * t)
        }
        return shape[shape.count - 1]
    }
}

// MARK: - Catálogo vigente

/// Catálogo con las líneas como van hoy. Se calcula una vez por catálogo y
/// juego de avisos: rehacerlo invalida la geometría que guarda el planificador.
struct CatalogoVigente {
    let base: GTFSRouteCatalog
    let catalogo: GTFSRouteCatalog
    /// Avisos que cambian el recorrido de alguna línea, los usados aquí.
    let avisos: [RouteChangeAlert]
    /// Recorrido del feed de cada línea cambiada: el tramo cerrado se dibuja
    /// sobre él, no sobre la calle nueva.
    let recorridosFeed: [String: [CLLocationCoordinate2D]]

    init(base: GTFSRouteCatalog, avisos todos: [RouteChangeAlert]) {
        let avisos = Self.queCambianRecorrido(todos)
        let lineas = Set(avisos.map(\.routeId))
        var originales: [String: [CLLocationCoordinate2D]] = [:]
        let rutas = base.routes.map { ruta -> RutaGTFS in
            guard lineas.contains(ruta.id), let vigente = RecorridoVigente.aplicar(avisos, a: ruta) else { return ruta }
            originales[ruta.id] = ruta.shape
            return vigente
        }
        self.base = base
        self.avisos = avisos
        recorridosFeed = originales
        // Sin líneas cambiadas, el mismo catálogo: el planificador conserva su geometría.
        catalogo = originales.isEmpty ? base : GTFSRouteCatalog(routes: rutas)
    }

    /// Sirve para otra búsqueda si el catálogo y los avisos son los mismos.
    func sirve(para base: GTFSRouteCatalog, avisos todos: [RouteChangeAlert]) -> Bool {
        self.base.sharesRevision(with: base) && Self.firma(avisos) == Self.firma(Self.queCambianRecorrido(todos))
    }

    /// Cambió algún aviso de estas líneas desde que se calculó el catálogo.
    func cambiaron(_ todos: [RouteChangeAlert], lineas: [String]) -> Bool {
        let ids = Set(lineas)
        return Self.firma(avisos.filter { ids.contains($0.routeId) })
            != Self.firma(Self.queCambianRecorrido(todos).filter { ids.contains($0.routeId) })
    }

    /// Obras, cierres y desvíos con punto de regreso: los que tienen tramo.
    static func queCambianRecorrido(_ avisos: [RouteChangeAlert]) -> [RouteChangeAlert] {
        avisos.filter { $0.motivo.cambiaRecorrido && $0.coordenadaFin != nil }
    }

    /// Identidad de un juego de avisos: lo que cambia la geometría.
    private static func firma(_ avisos: [RouteChangeAlert]) -> [String] {
        avisos.map { "\($0.id)|\($0.routeId)|\($0.lat),\($0.lon)|\($0.endLat ?? 0),\($0.endLon ?? 0)|\($0.path ?? "")" }
            .sorted()
    }
}
