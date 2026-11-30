//
//  HistorialBusqueda.swift
//  RutaUTP
//
//  Lugares que la persona ya buscó en el Mapa. Aparecen como sugerencias al
//  escribir en «¿A dónde vas hoy?», con un botón para guardarlos.
//

import Foundation
import CoreLocation

/// Un destino elegido desde la búsqueda del Mapa.
struct LugarBuscado: Identifiable, Equatable, Codable {
    let id: UUID
    var titulo: String
    var detalle: String
    var lat: Double
    var lon: Double
    var fecha: Date

    var coordenada: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: lat, longitude: lon)
    }

    /// El mismo nombre a menos de 60 m: una búsqueda repetida sube al
    /// primer puesto en vez de duplicarse.
    func esElMismo(titulo otro: String, coordenada otra: CLLocationCoordinate2D) -> Bool {
        titulo.compare(otro, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
            && PolylineMatching.distanceMeters(coordenada, otra) < 60
    }

    /// Coincide con lo que se está escribiendo, sin distinguir mayúsculas ni tildes.
    func coincide(con texto: String) -> Bool {
        titulo.localizedStandardContains(texto) || detalle.localizedStandardContains(texto)
    }
}

/// Historial en `UserDefaults`, del más reciente al más antiguo.
///
/// Solo guarda destinos elegidos en el buscador: no registra los accesos
/// rápidos ni los lugares guardados, que ya tienen su propia lista. Es un
/// historial, no un dato que la persona haya escrito: si no se puede leer,
/// se empieza de nuevo.
enum HistorialBusqueda {
    static let clave = "mapa.historialBusqueda.v1"
    static let maximo = 20

    static func cargar(_ defaults: UserDefaults = .standard) -> [LugarBuscado] {
        guard let datos = defaults.data(forKey: clave),
              let lugares = try? JSONDecoder().decode([LugarBuscado].self, from: datos) else { return [] }
        return lugares
    }

    static func guardar(_ lugares: [LugarBuscado], _ defaults: UserDefaults = .standard) {
        guard let datos = try? JSONEncoder().encode(lugares) else { return }
        defaults.set(datos, forKey: clave)
    }

    /// Coloca el lugar primero, sin duplicarlo, y conserva los más recientes.
    static func registrando(titulo: String, detalle: String, coordenada: CLLocationCoordinate2D,
                            en lista: [LugarBuscado], fecha: Date = Date()) -> [LugarBuscado] {
        let nombre = titulo.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !nombre.isEmpty, CLLocationCoordinate2DIsValid(coordenada) else { return lista }
        let anterior = lista.first { $0.esElMismo(titulo: nombre, coordenada: coordenada) }
        let lugar = LugarBuscado(id: anterior?.id ?? UUID(), titulo: nombre,
                                 detalle: detalle.trimmingCharacters(in: .whitespacesAndNewlines),
                                 lat: coordenada.latitude, lon: coordenada.longitude, fecha: fecha)
        let resto = lista.filter { $0.id != lugar.id }
        return Array(([lugar] + resto).prefix(maximo))
    }
}

extension MapaViewModel {
    // MARK: - Historial de búsqueda

    /// Anota un destino elegido desde el buscador.
    func registrarBusqueda(titulo: String, detalle: String, coordenada: CLLocationCoordinate2D) {
        historialBusqueda = HistorialBusqueda.registrando(titulo: titulo, detalle: detalle,
                                                          coordenada: coordenada, en: historialBusqueda)
        HistorialBusqueda.guardar(historialBusqueda)
    }

    func seleccionarDelHistorial(_ lugar: LugarBuscado) {
        seleccionarLugar(titulo: lugar.titulo, coordenada: lugar.coordenada)
        registrarBusqueda(titulo: lugar.titulo, detalle: lugar.detalle, coordenada: lugar.coordenada)
    }

    func quitarDelHistorial(_ lugar: LugarBuscado) {
        historialBusqueda.removeAll { $0.id == lugar.id }
        HistorialBusqueda.guardar(historialBusqueda)
    }

    func borrarHistorial() {
        historialBusqueda = []
        HistorialBusqueda.guardar([])
    }

    // MARK: - Guardar desde el buscador

    /// Lugar guardado que corresponde a un resultado: mismo nombre y a menos
    /// de 100 m. Los lugares sin coordenadas no cuentan.
    func lugarGuardado(titulo: String, coordenada: CLLocationCoordinate2D) -> LugarGuardado? {
        lugaresParaChips.first { lugar in
            guard let propia = lugar.coordinate else { return false }
            return lugar.nombre.compare(titulo, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
                && PolylineMatching.distanceMeters(propia, coordenada) < 100
        }
    }

    /// Lo añade a Guardado con la categoría «Otro». Devuelve `false` si los
    /// lugares guardados no se pueden escribir.
    @discardableResult
    func guardarLugarBuscado(_ lugar: LugarBuscado) -> Bool {
        guardarLugar(titulo: lugar.titulo, direccion: lugar.detalle, coordenada: lugar.coordenada)
    }

    func guardarLugar(titulo: String, direccion: String, coordenada: CLLocationCoordinate2D) -> Bool {
        guard lugarGuardado(titulo: titulo, coordenada: coordenada) == nil else { return true }
        let nuevo = LugarGuardado(nombre: titulo, direccion: direccion, categoria: .otro,
                                  lat: coordenada.latitude, lon: coordenada.longitude)
        guard LugaresStore.guardar(LugaresStore.cargar() + [nuevo]) else { return false }
        refrescarDestinos()
        return true
    }

    /// Los lugares fijos de la app no se quitan.
    @discardableResult
    func quitarLugarGuardado(_ lugar: LugarGuardado) -> Bool {
        guard !lugar.esFijo, LugaresStore.eliminar(lugar) else { return false }
        refrescarDestinos()
        return true
    }
}
