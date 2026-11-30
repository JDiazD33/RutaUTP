// Monedero local de demostración. No procesa pagos ni valida viajes.

import Foundation
import CoreFoundation
import Combine

struct MovimientoMonedero: Codable, Identifiable, Equatable {
    let id: UUID
    let fecha: Date
    /// El signo identifica la operación también en el historial anterior.
    let importe: Double
    /// Billetera con la que se hizo la recarga (`BilleteraPago.rawValue`).
    ///
    /// Es opcional porque el historial anterior no la guardaba, y se guarda
    /// como texto para que un valor desconocido no invalide todo el historial:
    /// solo se pierde el nombre de la billetera en esa fila.
    var origen: String? = nil

    var esRecarga: Bool { importe > 0 }
    var billetera: BilleteraPago? { origen.flatMap(BilleteraPago.init(rawValue:)) }
    var descripcion: String {
        guard esRecarga else { return L.t("Pasaje (simulado)", "Fare (simulated)") }
        if let billetera {
            return L.f("Recarga con {0}", "Top-up with {0}", [billetera.nombre])
        }
        return L.t("Recarga de demostración", "Demo top-up")
    }
    // Codable omite la antigua descripción traducida: las claves adicionales
    // del historial v1 se ignoran al leer y el texto sigue el idioma actual.
}

/// Diagnóstico local sin modificar preferencias ni registrar un movimiento.
enum ErrorCobroPasaje: Equatable {
    case datosLocalesInvalidos
    case importeInvalido
    case saldoInsuficiente

    var mensaje: String {
        switch self {
        case .datosLocalesInvalidos:
            return L.t("No se pudieron recuperar los datos del monedero. Las operaciones están bloqueadas y los datos originales se conservan.",
                       "Wallet data could not be recovered. Operations are blocked and the original data has been preserved.")
        case .importeInvalido:
            return L.t("El importe no es válido para este monedero. No se hicieron cambios.",
                       "The amount is not valid for this wallet. No changes were made.")
        case .saldoInsuficiente:
            return L.t("Saldo insuficiente. Recarga para continuar.",
                       "Not enough balance. Top up to continue.")
        }
    }
}

@MainActor
final class MonederoStore: ObservableObject {
    /// Referencia de la demo, no una tarifa consultada para una ruta concreta.
    private static let tarifaCentimos = 250
    static var tarifaReferencia: Double { Double(tarifaCentimos) / 100 }
    /// Saldo con el que arranca la demo, en céntimos.
    ///
    /// Fuente única del valor: el estado inicial de `saldoCentimos` sale de
    /// aquí. Antes había además un `saldoInicial: Double = 10.00` que no leía
    /// nadie, así que editar el saldo "obvio" no hacía nada.
    private static let saldoInicialCentimos = 1_000
    /// Límite de la demo; mantiene los cálculos y las conversiones acotados.
    private static let maximoCentimos = 100_000_000

    @Published private var saldoCentimos = MonederoStore.saldoInicialCentimos
    @Published private(set) var movimientos: [MovimientoMonedero] = []
    @Published private(set) var datosLocalesInvalidos = false

    private static let llaveSaldo = "monedero.saldo.v1"
    private static let llaveMovimientos = "monedero.movimientos.v1"
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        cargar()
    }

    var saldo: Double { Double(saldoCentimos) / 100 }
    var pasajesDisponibles: Int { saldoCentimos / Self.tarifaCentimos }
    var saldoTexto: String { FormatoNumero.soles(saldo) }
    var tarifaTexto: String { FormatoNumero.soles(Self.tarifaReferencia) }

    /// Rechaza importes no finitos, no positivos, con fracciones de céntimo
    /// o que excedan el límite. Un rechazo no modifica saldo ni historial.
    ///
    /// - Parameter billetera: con qué billetera se pagó, para el historial.
    @discardableResult
    func recargar(_ importe: Double, con billetera: BilleteraPago? = nil) -> Bool {
        guard cargar(),
              let centimos = Self.centimos(importe), centimos > 0,
              centimos <= Self.maximoCentimos - saldoCentimos else { return false }
        return registrar(importe: Double(centimos) / 100, saldoNuevo: saldoCentimos + centimos,
                         origen: billetera?.rawValue)
    }

    @discardableResult
    func cobrarPasaje() -> Bool { cobrarPasaje(Self.tarifaReferencia) }

    @discardableResult
    func cobrarPasaje(_ importe: Double) -> Bool {
        guard cargar(), errorParaCobrarPasaje(importe) == nil,
              let centimos = Self.centimos(importe) else { return false }
        return registrar(importe: -Double(centimos) / 100, saldoNuevo: saldoCentimos - centimos)
    }

    /// La lectura y el cobro comparten exactamente el límite y la tolerancia
    /// binaria de céntimos. No endurecer cargar(): un saldo cero sigue válido.
    static func importeValidoParaPasaje(_ importe: Double) -> Double? {
        guard let centimos = Self.centimos(importe), centimos > 0 else { return nil }
        return Double(centimos) / 100
    }

    func errorParaCobrarPasaje(_ importe: Double) -> ErrorCobroPasaje? {
        guard !datosLocalesInvalidos else { return .datosLocalesInvalidos }
        guard let centimos = Self.centimos(importe), centimos > 0 else { return .importeInvalido }
        guard saldoCentimos >= centimos else { return .saldoInsuficiente }
        return nil
    }

    private static func centimos(_ importe: Double) -> Int? {
        guard importe.isFinite, importe >= 0,
              importe <= Double(maximoCentimos) / 100 else { return nil }
        let escalado = importe * 100
        let redondeado = escalado.rounded()
        // Tolera únicamente el error de representación binaria de Double.
        guard abs(escalado - redondeado) <= 0.000001 else { return nil }
        return Int(redondeado)
    }

    private func registrar(importe: Double, saldoNuevo: Int, origen: String? = nil) -> Bool {
        let movimiento = MovimientoMonedero(id: UUID(), fecha: Date(), importe: importe, origen: origen)
        let nuevos = Array(([movimiento] + movimientos).prefix(20))
        guard let data = try? JSONEncoder().encode(nuevos) else { return false }
        defaults.set(data, forKey: Self.llaveMovimientos)
        defaults.set(Double(saldoNuevo) / 100, forKey: Self.llaveSaldo)
        movimientos = nuevos
        saldoCentimos = saldoNuevo
        return true
    }

    /// Reintenta sin borrar ni migrar preferencias. Las operaciones releen
    /// también antes de calcular el nuevo saldo sobre el estado vigente.
    @discardableResult
    func reintentarLectura() -> Bool { cargar() }

    private struct Carga {
        var saldoCentimos: Int
        var movimientos: [MovimientoMonedero] = []
    }

    @discardableResult
    private func cargar() -> Bool {
        guard let carga = leer() else {
            if saldoCentimos != 0 { saldoCentimos = 0 }
            datosLocalesInvalidos = true
            return false
        }
        if saldoCentimos != carga.saldoCentimos { saldoCentimos = carga.saldoCentimos }
        if movimientos != carga.movimientos { movimientos = carga.movimientos }
        datosLocalesInvalidos = false
        return true
    }

    /// Validar ambas claves antes de publicar una lectura evita estados
    /// parciales y permite detectar daños posteriores a la inicialización.
    private func leer() -> Carga? {
        var carga = Carga(saldoCentimos: Self.saldoInicialCentimos)
        if let almacenado = defaults.object(forKey: Self.llaveSaldo) {
            guard let numero = almacenado as? NSNumber,
                  CFGetTypeID(numero) != CFBooleanGetTypeID(),
                  let centimos = Self.centimos(numero.doubleValue) else { return nil }
            carga.saldoCentimos = centimos
        }
        if let almacenado = defaults.object(forKey: Self.llaveMovimientos) {
            guard let data = almacenado as? Data,
                  let guardados = try? JSONDecoder().decode([MovimientoMonedero].self, from: data),
                  Set(guardados.map(\.id)).count == guardados.count,
                  guardados.allSatisfy({
                      $0.fecha.timeIntervalSinceReferenceDate.isFinite &&
                      (Self.centimos(abs($0.importe)) ?? 0) > 0
                  }), defaults.object(forKey: Self.llaveSaldo) != nil else { return nil }
            carga.movimientos = Array(guardados.prefix(20))
        }
        return carga
    }
}
