//
//  VehicleTrackingProviding.swift
//  RutaUTP
//
//  Protocolo que abstrae "de dónde vienen las posiciones de vehículos"
//  para mostrar en el mapa. Permite cambiar entre simulación local y
//  backend real sin tocar MapaViewModel ni la vista que lo consume.
//
//  Decisión de diseño: AsyncStream (iOS 15+) en vez de Combine para que
//  el consumidor pueda iterar con `for await positions in provider.positions()`,
//  alineado con el resto async/await del módulo nuevo.
//

import Foundation

@MainActor
protocol VehicleTrackingProviding: AnyObject {
    /// Transporte; la procedencia de cada dato pertenece a `VehiclePosition.dataOrigin`.
    var source: VehicleTrackingSource { get }
    /// Una cuenta de solo lectura puede seguir recibiendo al cambiar
    /// pestaña; el ciclo de vida de la app sigue controlando el transporte.
    var keepsConnectionWhileMapHidden: Bool { get }

    /// Inicia la emisión de posiciones. Idempotente: llamar dos veces no duplica.
    func start()

    /// Detiene la emisión de posiciones. Libera timers/sockets.
    func stop()

    /// Snapshots completos de la flota actual; los pendientes pueden reemplazarse.
    /// Cada instancia mantiene un lector; el stream no difunde a varios lectores.
    /// Se renueva en cada start/stop. El consumidor debe iterar con `for await`.
    func positions() -> AsyncStream<[VehiclePosition]>

    /// Snapshot síncrono de la última posición conocida de cada vehículo.
    /// Útil para acceso puntual sin colgarse a un stream.
    var currentPositions: [VehiclePosition] { get }

    /// Actualizar antes de presentar para descartar posiciones que hayan
    /// caducado desde la última entrega de AsyncStream.
    func positionsForPresentation() -> [VehiclePosition]
}

extension VehicleTrackingProviding {
    var keepsConnectionWhileMapHidden: Bool { false }
    func positionsForPresentation() -> [VehiclePosition] { currentPositions }
}
