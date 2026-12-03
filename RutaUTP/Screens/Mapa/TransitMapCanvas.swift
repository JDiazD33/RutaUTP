import SwiftUI
import MapKit
import Observation

struct TransitMapCanvas: View {
    let vm: MapaViewModel
    let rutaViaje: DetectionRouteGeometry?
    @Binding var cameraPosition: MapCameraPosition
    let marcadorUsuario: CLLocationCoordinate2D?
    let marcadorEsDestinoActual: Bool
    let modoColocarMarcador: Bool
    let onCameraChange: (MapCameraUpdateContext) -> Void
    let onPlacementPointChange: (CLLocationCoordinate2D?) -> Void
    let onCameraEnd: () -> Void
    let onClearMarker: () -> Void
    /// La cámara está lo bastante cerca para mostrar los avisos con su icono.
    var mapaAcercado: Bool = false
    @State private var proyeccionUsuario = ProyeccionUsuario()

    /// Caminatas punteadas y recorrido del transporte en línea continua, en
    /// orden de dibujo. En viaje, solo el tramo del pasajero: desde donde sube
    /// hasta donde baja; sin un destino que coincida con la línea, el recorrido
    /// completo.
    private var trazosRuta: [TrazoMapa] {
        let caminata = StrokeStyle(lineWidth: 4, lineCap: .round, dash: [3, 7])
        let contorno = StrokeStyle(lineWidth: 8, lineCap: .round, lineJoin: .round)
        let linea = StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round)
        var trazos: [TrazoMapa] = []
        func agregar(_ id: String, _ coordenadas: [CLLocationCoordinate2D], _ color: Color, _ estilo: StrokeStyle) {
            guard coordenadas.count >= 2 else { return }
            trazos.append(TrazoMapa(id: id, coordenadas: coordenadas, color: color, estilo: estilo))
        }
        if let rutaViaje {
            let tramo = TramoViaje(plan: vm.itinerario, rutaViaje: rutaViaje)
            // Sin guía, la línea como va hoy: con la simulación, por sus desvíos.
            let bus = tramo?.bus ?? vm.recorridoViajeVigente ?? rutaViaje.shape
            agregar("viaje-contorno-\(rutaViaje.id)", bus, .appSurface, contorno)
            agregar("viaje-linea-\(rutaViaje.id)", bus, .appPrimary, linea)
            if let transfer = tramo?.transbordo {
                agregar("viaje-caminata-transbordo", transfer.walk, .secondary, caminata)
                agregar("viaje-contorno-\(transfer.route.id)", transfer.busDibujo, .appSurface, contorno)
                agregar("viaje-linea-\(transfer.route.id)", transfer.busDibujo, transfer.route.color, linea)
            }
            if let tramo {
                agregar("viaje-caminata-final", tramo.caminata, .secondary, caminata)
            }
        } else if let plan = vm.itinerario {
            agregar("plan-caminata-subida", plan.walkToBoard, .secondary, caminata)
            agregar("plan-contorno-\(plan.route.id)", plan.busDibujo, .appSurface, contorno)
            agregar("plan-linea-\(plan.route.id)", plan.busDibujo, plan.route.color, linea)
            if let transfer = plan.transfer {
                agregar("plan-caminata-transbordo", transfer.walk, .secondary, caminata)
                agregar("plan-contorno-\(transfer.route.id)", transfer.busDibujo, .appSurface, contorno)
                agregar("plan-linea-\(transfer.route.id)", transfer.busDibujo, transfer.route.color, linea)
            }
            agregar("plan-caminata-final", plan.walkToDestination, .secondary, caminata)
        } else if let directa = vm.caminataDirecta {
            agregar("caminata-directa", directa.coordenadas, .secondary, caminata)
        }
        return trazos
    }

    /// Por debajo de este alto visible (en grados) los avisos se ven con icono.
    static let zoomDetalleAvisos: Double = 0.03

    /// Con ruta o viaje, los avisos que llegan al mapa ya son los que les
    /// afectan; el que el usuario abre también se dibuja entero, y sigue así
    /// un tiempo después de cerrar su hoja.
    private func avisoConLineas(_ cambio: CambioRutaEnMapa) -> Bool {
        rutaViaje != nil || vm.itinerario != nil
            || vm.cambiosDestacados.contains(cambio.id)
            || vm.cambiosSeleccionados?.avisos.contains(where: { $0.id == cambio.id }) == true
    }

    private func avisoConIcono(_ cambio: CambioRutaEnMapa) -> Bool {
        avisoConLineas(cambio) || mapaAcercado
    }

    /// Tramos y calles nuevas de los avisos que se dibujan con sus líneas,
    /// cada trazo una sola vez. Las líneas de una incidencia comparten la calle
    /// nueva y a menudo el tramo: tocar un cierre que afecta a doce líneas
    /// agregaba de golpe decenas de trazos idénticos al mapa.
    private var lineasCambios: [LineaCambio] {
        var vistas = Set<LineaCambio.Firma>()
        var lineas: [LineaCambio] = []
        for cambio in vm.cambiosEnMapa where avisoConLineas(cambio) {
            for (coordenadas, punteada) in [(cambio.tramo, true), (cambio.calleNueva, false)]
            where coordenadas.count >= 2 {
                let firma = LineaCambio.Firma(motivo: cambio.aviso.motivo, punteada: punteada,
                                              puntos: coordenadas.flatMap { [$0.latitude, $0.longitude] })
                guard vistas.insert(firma).inserted else { continue }
                lineas.append(LineaCambio(id: cambio.id + (punteada ? "-tramo" : "-calle"),
                                          coordenadas: coordenadas, tinta: cambio.aviso.motivo.tinta,
                                          punteada: punteada))
            }
        }
        return lineas
    }

    private var destinoCoincideConReferencia: Bool {
        guard let destino = vm.busquedaResultado else { return false }
        let referencia = vm.utpComoReferencia ? GTFSRepository.coordenadaUTP : vm.sedeTrabajo?.coordinate
        guard let referencia else { return false }
        return abs(destino.coordenada.latitude - referencia.latitude) < 1e-9
            && abs(destino.coordenada.longitude - referencia.longitude) < 1e-9
    }

    var body: some View {
        GeometryReader { geometry in
            let punto = CGPoint(x: geometry.size.width / 2, y: geometry.size.height / 2)
            let area = CGRect(origin: .zero, size: geometry.size)
            MapReader { proxy in
                mapa
                    .overlay {
                        MarcadorUsuarioProyectado(proyeccion: proyeccionUsuario)
                        if modoColocarMarcador {
                            PinEnColocacion().position(punto)
                        }
                    }
                    .onMapCameraChange(frequency: .continuous) { context in
                        proyectarUbicacion(en: proxy, area: area)
                        onCameraChange(context)
                        onPlacementPointChange(proxy.convert(punto, from: .local))
                    }
                    .onMapCameraChange(frequency: .onEnd) { context in
                        proyectarUbicacion(en: proxy, area: area)
                        onCameraChange(context)
                        onPlacementPointChange(proxy.convert(punto, from: .local))
                        onCameraEnd()
                        vm.actualizarAreaNegocios(context.region)
                    }
                    .onChange(of: vm.userRealCoordinate.map { [$0.latitude, $0.longitude] }, initial: true) { _, _ in
                        proyectarUbicacion(en: proxy, area: area)
                    }
                    .onChange(of: modoColocarMarcador) { _, colocando in
                        if colocando {
                            onPlacementPointChange(proxy.convert(punto, from: .local))
                            onCameraEnd()
                        }
                    }
                    .onChange(of: geometry.size) { _, _ in
                        proyectarUbicacion(en: proxy, area: area)
                        onPlacementPointChange(proxy.convert(punto, from: .local))
                        onCameraEnd()
                    }
            }
        }
        // Publicar las burbujas fuera del callback de MapKit y agrupar
        // movimientos rápidos del mapa, como en el demo de seguimiento.
        .task(id: vm.revisionAreaNegocios) {
            do { try await Task.sleep(for: .milliseconds(180)) } catch { return }
            vm.refrescarNegociosEnMapa()
        }
        .ignoresSafeArea()
    }

    private func proyectarUbicacion(en proxy: MapProxy, area: CGRect) {
        let puntoVisible = vm.userRealCoordinate
            .flatMap { proxy.convert($0, to: .local) }
            .flatMap { area.contains($0) ? $0 : nil }
        guard proyeccionUsuario.punto != puntoVisible else { return }
        proyeccionUsuario.punto = puntoVisible
    }

    private var mapa: some View {
        Map(position: $cameraPosition) {

            // Caminatas punteadas y recorrido del transporte en línea continua.
            ForEach(trazosRuta) { trazo in
                MapPolyline(coordinates: trazo.coordenadas)
                    .stroke(trazo.color, style: trazo.estilo)
            }

            // Negocios con cupón junto a la ruta o al viaje, por debajo de
            // paraderos y micros. Al tocarlos se abre su ficha en una hoja.
            // Locales reales de Apple Maps a los costados de la ruta, por debajo
            // de los de cupón: más pequeños y quietos.
            ForEach(vm.lugaresEnMapa) { lugar in
                Annotation(lugar.nombre, coordinate: lugar.coordinate, anchor: .bottom) {
                    Button {
                        AppHaptics.impact(.light)
                        vm.abrirLugar(lugar)
                    } label: {
                        LugarBubbleMarker(lugar: lugar, seleccionado: vm.hojaNegocios == .lugar(lugar.id))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(vm.hojaNegocios == .lugar(lugar.id) ? .isSelected : [])
                }
            }

            ForEach(vm.negociosEnMapa) { negocio in
                Annotation(negocio.nombre, coordinate: negocio.coordinate, anchor: .bottom) {
                    Button {
                        AppHaptics.impact(.light)
                        vm.abrirNegocio(negocio)
                    } label: {
                        NegocioBubbleMarker(negocio: negocio,
                                            seleccionado: vm.paginaNegocioActual?.ofertaID == negocio.id)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(vm.paginaNegocioActual?.ofertaID == negocio.id ? .isSelected : [])
                }
                .annotationTitles(.hidden)
            }

            if let rutaViaje {
                if let resto = TramoViaje(plan: vm.itinerario, rutaViaje: rutaViaje) {
                    if let transfer = resto.transbordo {
                        Annotation(transfer.board.nombreVisible, coordinate: transfer.board.coordinate, anchor: .bottom) {
                            TransitStopMarker(number: "3", title: L.t("CAMBIA", "CHANGE"), color: transfer.route.color)
                        }
                    }
                    Annotation(L.t("Baja aquí", "Get off here"), coordinate: resto.bajada.coordinate, anchor: .bottom) {
                        TransitStopMarker(number: resto.numeroBajada, title: L.t("BAJA", "EXIT"), color: .appPrimary)
                    }
                }
            } else if let plan = vm.itinerario {
                if let transfer = plan.transfer {
                    Annotation(plan.firstAlight.nombreVisible, coordinate: plan.firstAlight.coordinate, anchor: .bottom) {
                        TransitStopMarker(number: "2", title: L.t("BAJA", "EXIT"), color: .orange)
                    }
                    Annotation(transfer.board.nombreVisible, coordinate: transfer.board.coordinate, anchor: .bottom) {
                        TransitStopMarker(number: "3", title: L.t("CAMBIA", "CHANGE"), color: transfer.route.color)
                    }
                }
                Annotation(L.t("Sube aquí", "Board here"), coordinate: plan.board.coordinate, anchor: .bottom) {
                    TransitStopMarker(number: "1", title: L.t("SUBE", "BOARD"), color: .secondary)
                }
                Annotation(L.t("Baja aquí", "Get off here"), coordinate: plan.alight.coordinate, anchor: .bottom) {
                    TransitStopMarker(number: plan.transfer == nil ? "2" : "4", title: L.t("BAJA", "EXIT"), color: .appPrimary)
                }
            }

            // 3b. Cambios confirmados por la comunidad. El tramo que la línea
            // deja de recorrer se pinta punteado SOBRE su trazo continuo: el
            // contorno claro lo borra y el punteado indica que ya no pasa. La
            // calle nueva va en línea continua del mismo color: punteado es «ya
            // no pasa»; continuo es «ahora pasa por aquí».
            // Mapa libre: un punto pequeño por aviso. El icono aparece al acercar
            // el mapa; las líneas, al tocarlo o cuando afecta a la ruta o al viaje.
            ForEach(lineasCambios) { linea in
                MapPolyline(coordinates: linea.coordenadas)
                    .stroke(Color.appSurface, style: StrokeStyle(lineWidth: 8, lineCap: .round, lineJoin: .round))
                MapPolyline(coordinates: linea.coordenadas)
                    .stroke(linea.tinta, style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round,
                                                            dash: linea.punteada ? [2, 9] : []))
            }
            ForEach(vm.cambiosEnMapa) { cambio in
                Annotation(cambio.aviso.motivo.tituloAviso, coordinate: cambio.aviso.coordenada) {
                    Button {
                        vm.abrirCambios(vm.cambiosJuntoA(cambio.aviso))
                    } label: {
                        if avisoConIcono(cambio) {
                            MarcadorCambioRuta(motivo: cambio.aviso.motivo)
                        } else {
                            PuntoCambioRuta(motivo: cambio.aviso.motivo)
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(cambio.aviso.motivo.tituloAviso + ". "
                                        + (cambio.aviso.textoVia ?? cambio.aviso.place))
                    .accessibilityHint(L.t("Muestra el cambio en cada línea afectada.",
                                           "Shows the change on each affected line."))
                }
                .annotationTitles(avisoConLineas(cambio) ? .automatic : .hidden)
            }

            if vm.utpComoReferencia {
                Annotation(L.t("Campus UTP Trujillo", "UTP Trujillo campus"),
                           coordinate: GTFSRepository.coordenadaUTP) {
                    MarcadorCampusUTP(busesUTPActivos: vm.busesUTPActivos)
                }
            } else if let sede = vm.sedeTrabajo {
                Annotation(sede.nombre, coordinate: sede.coordinate, anchor: .bottom) {
                    MarcadorSedeTrabajo(sede: sede)
                }
            }

            // 4. Marcador del Destino Buscado (ej. UPAO, Casa, Mall Plaza)
            if let res = vm.busquedaResultado, !marcadorEsDestinoActual,
               !destinoCoincideConReferencia {
                Annotation(res.titulo, coordinate: res.coordenada) {
                    MarcadorDestinoBuscado(titulo: res.titulo)
                }
            }

            // 4b. Marcador dejado por el usuario. Sigue aceptando toques
            // aunque el punto GPS se dibuje sobre su punta.
            if let marcador = marcadorUsuario {
                Annotation(L.t("Mi punto", "My point"),
                           coordinate: marcador,
                           anchor: MarcadorPin.ancla) {
                    MarcadorPin { onClearMarker() }
                        .allowsHitTesting(rutaViaje == nil)
                        .accessibilityHidden(rutaViaje != nil)
                }
            }

            // 5. Marcadores de Buses Animados en Tiempo Real.
            // La preferencia limita los marcadores. El panel conserva su filtro
            // por rutas cercanas al destino, independiente de los marcadores.
            //
            // El marcador lleva el modelo 3D del bus y la etiqueta de la
            // línea encima. El ancla no es el centro de la vista: con la
            // etiqueta arriba, centrarla dejaría el vehículo dibujado por
            // debajo del punto real.
            ForEach(rutaViaje == nil ? vm.busesEnMapa : []) { bus in
                Annotation(L.t("Línea", "Line") + " \(bus.linea)",
                           coordinate: bus.coordinate,
                           anchor: BusMarker3D.ancla) {
                    Button {
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                            vm.busSeleccionado = bus
                        }
                    } label: {
                        BusMarker3D(
                            linea: bus.linea,
                            color: bus.color,
                            heading: bus.heading >= 0 ? bus.heading : 0,
                            seleccionado: vm.busSeleccionado?.id == bus.id
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        // Con locales de Apple Maps en la ruta, los de comida de Apple se ocultan:
        // cada local aparece una sola vez, como burbuja que se puede tocar.
        .mapStyle(.standard(pointsOfInterest: vm.lugaresEnMapa.isEmpty
                            ? .all : .excluding(LugaresEnRuta.categorias)))
        .mapControls {
            MapCompass().mapControlVisibility(.hidden)
            if rutaViaje == nil { MapScaleView() }
        }
        // Las anotaciones gestionan sus toques; la ficha se cierra con su X.
        // Un gesto en el Map padre competía con la selección del micro.
    }
}

/// Solo la capa del punto observa esta proyección, que cambia al mover la cámara.
@MainActor
@Observable
private final class ProyeccionUsuario {
    var punto: CGPoint?
}

/// Dibuja el GPS por encima de las anotaciones que pueden solaparlo.
private struct MarcadorUsuarioProyectado: View {
    let proyeccion: ProyeccionUsuario

    var body: some View {
        Group {
            if let punto = proyeccion.punto {
                PulsingUserMarker()
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(L.t("Mi Ubicación", "My Location"))
                    .position(punto)
            }
        }
        .animation(nil, value: proyeccion.punto)
        .allowsHitTesting(false)
    }
}

/// Una línea del mapa con identidad propia. MapKit reconoce cada `MapPolyline`
/// por su posición en el contenido y, si ahí ya había una línea con las mismas
/// coordenadas, conserva el estilo anterior: al empezar un viaje, la línea del
/// viaje heredaba el contorno blanco de la guía y no se veía el color. Con un
/// id por papel (guía o viaje) y línea, cada cambio crea una línea nueva.
private struct LineaCambio: Identifiable {
    /// Coordenadas, motivo y estilo: dos avisos con la misma firma dibujan
    /// exactamente la misma línea.
    struct Firma: Hashable {
        let motivo: MotivoCambioRuta
        let punteada: Bool
        let puntos: [Double]
    }

    /// Aviso del primero que la trae y papel: tramo o calle nueva.
    let id: String
    let coordenadas: [CLLocationCoordinate2D]
    let tinta: Color
    /// Tramo que la línea deja de recorrer; si no, la calle por la que va.
    let punteada: Bool
}

private struct TrazoMapa: Identifiable {
    let id: String
    let coordenadas: [CLLocationCoordinate2D]
    let color: Color
    let estilo: StrokeStyle
}

/// El tramo del pasajero durante el viaje: desde donde sube hasta donde baja,
/// con el transbordo y la caminata final si los hay. `nil` si no hay destino o
/// si la línea del viaje no es la de la ruta calculada.
struct TramoViaje {
    let bus: [CLLocationCoordinate2D]
    let transbordo: TransitTransfer?
    let caminata: [CLLocationCoordinate2D]
    let bajada: ParaderoGTFS
    let numeroBajada: String

    /// Todo lo que queda por recorrer, en orden: el corredor de los negocios.
    var recorrido: [CLLocationCoordinate2D] {
        bus + (transbordo.map { $0.walk + $0.busDibujo } ?? []) + caminata
    }

    init?(plan: TransitItinerary?, rutaViaje: DetectionRouteGeometry) {
        guard let plan else { return nil }
        if plan.route.id == rutaViaje.id {
            bus = plan.busDibujo
            transbordo = plan.transfer
        } else if let transfer = plan.transfer, transfer.route.id == rutaViaje.id {
            // Ya hizo el transbordo: solo queda la segunda línea.
            bus = transfer.busDibujo
            transbordo = nil
        } else {
            return nil
        }
        guard bus.count >= 2 else { return nil }
        caminata = plan.walkToDestination
        bajada = plan.alight
        numeroBajada = plan.transfer == nil ? "2" : "4"
    }
}
