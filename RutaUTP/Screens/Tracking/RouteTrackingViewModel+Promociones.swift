//
//  RouteTrackingViewModel+Promociones.swift
//  RutaUTP
//
//  Promociones que acompañan al viaje del demo: corredor de la ruta, ranura
//  del panel, aviso al acercarse, sugerencias sin viaje y locales junto al
//  destino. Las decisiones viven en PromocionesEnRuta; aquí solo se aplican al
//  estado observable de la pantalla.
//

import Foundation
import CoreLocation

extension RouteTrackingViewModel {

    /// Metros recorridos sobre la ruta instalada.
    var avanceM: Double { progreso * distanciaTotalM }

    /// Burbujas del mapa más el local abierto, aunque haya salido del área visible.
    var negociosEnMapa: [Negocio] {
        guard let seleccionado = negocioSeleccionado,
              !negociosCerca.contains(where: { $0.id == seleccionado.id }) else { return negociosCerca }
        return negociosCerca + [seleccionado]
    }

    // MARK: - Viaje

    /// Proyecta el catálogo sobre la ruta recién instalada. En un recálculo la
    /// ruta vuelve a empezar en cero y los avisos conservan lo ya recorrido.
    func prepararPromociones(avanceAnteriorM: Double) {
        corredorPromociones = PromocionesEnRuta.corredor(ruta: polyCoords,
                                                         acumuladas: distanciasAcumuladas,
                                                         negocios: NegociosService.shared.todos())
        avisosPromocion.reanclar(restando: avanceAnteriorM)
        promocionDestacada = nil
        destacadaDesde = nil
        actualizarPromocionesEnRuta()
        refrescarNegocios(force: true)
    }

    /// Ranura del panel y aviso al acercarse. Se llama con cada fix del viaje.
    func actualizarPromocionesEnRuta() {
        let avance = avanceM
        let proxima = PromocionesEnRuta.porDelante(corredorPromociones, avanceM: avance, limite: 1).first
        if proxima?.id != promocionEnRuta?.id {
            promocionEnRuta = proxima
            if let proxima { metricasPromociones.registrar(.vista, negocio: proxima.id) }
        }
        // De 10 en 10 m: el panel no se repinta por cada metro.
        let metros = proxima.map { (max(0, $0.metrosEnRuta - avance) / 10).rounded() * 10 }
        if metros != metrosHastaPromocion { metrosHastaPromocion = metros }

        if let destacada = promocionDestacada,
           avance - destacada.metrosEnRuta > PromocionesEnRuta.margenPasoM * 2,
           Date().timeIntervalSince(destacadaDesde ?? .distantPast) >= PromocionesEnRuta.duracionMinimaAviso {
            promocionDestacada = nil
            destacadaDesde = nil
        }
        // Nunca sobre un desvío, un recálculo, la llegada o una ficha abierta.
        let permitido = estado == .enRuta && !recalculando && negocioSeleccionado == nil
        if let nueva = avisosPromocion.evaluar(proxima, avanceM: avance, permitido: permitido) {
            promocionDestacada = nueva
            destacadaDesde = Date()
            metricasPromociones.registrar(.vista, negocio: nueva.id)
        }
    }

    /// Locales junto al destino para la tarjeta de llegada.
    func prepararPromocionesDestino() {
        guard let destino = destinoSeleccionado?.coordinate else {
            promocionesDestino = []
            return
        }
        promocionesDestino = PromocionesEnRuta.cercanas(a: destino, negocios: NegociosService.shared.todos(),
                                                        radioM: 700, limite: 3)
    }

    /// Copias y guardados hechos desde la ficha de un local durante el viaje.
    func registrarInteraccion(_ evento: EventoPromocion, negocio: Negocio) {
        guard tripInProgress else { return }
        metricasPromociones.registrar(evento, negocio: negocio.id)
    }

    /// Restablece las promociones del viaje: cancelación o viaje nuevo.
    func reiniciarPromocionesDelViaje() {
        corredorPromociones = []
        promocionEnRuta = nil
        metrosHastaPromocion = nil
        promocionDestacada = nil
        destacadaDesde = nil
        avisosPromocion = ControlAvisosPromocion()
        metricasPromociones = MetricasPromociones()
        promocionesDestino = []
        anclaPromocionesCercanas = nil
    }

    // MARK: - Sin viaje

    /// Sugerencias del panel: locales con cupón cerca del usuario, o de la
    /// referencia de la ciudad mientras no hay GPS. Solo se recalculan al
    /// moverse 100 m.
    func refrescarPromocionesCercanas(en punto: CLLocationCoordinate2D) {
        if let ancla = anclaPromocionesCercanas,
           NegociosService.distanciaMetros(ancla, punto) < 100 { return }
        anclaPromocionesCercanas = punto
        let nuevas = PromocionesEnRuta.cercanas(a: punto, negocios: NegociosService.shared.todos(),
                                                radioM: 1500, limite: 6)
        if nuevas.map(\.id) != promocionesCercanas.map(\.id) { promocionesCercanas = nuevas }
    }
}
