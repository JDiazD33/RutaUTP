//
//  MapaView.swift
//  RutaUTP
//
//  Pantalla principal del mapa.
//  - Mapa (MapKit) con la sede elegida, usuario y buses animados.
//  - Header con botón de menú y título "Mapa".
//  - Panel de búsqueda con TextField funcional y chips de destino.
//  - Al seleccionar destino: mapa hace zoom + traza la ruta con buses animados.
//  - Con ruta o viaje: negocios con cupón junto al recorrido; su ficha se
//    abre en una hoja y el cupón se guarda en Mis cupones.
//  - Bottom panel con botón REPORTAR y cards de buses.
//

import SwiftUI
import MapKit

struct MapaView: View {
    @StateObject private var store: ScreenModelStore<MapaViewModel>
    @State private var menuLocalAbierto = false
    private let mapMenu: Binding<Bool>?

    init(locationService: LocationServiceProtocol? = nil, mapMenu: Binding<Bool>? = nil) {
        self.mapMenu = mapMenu
        _store = StateObject(wrappedValue: ScreenModelStore(
            MapaViewModel(locationService: locationService)
        ))
    }

    var body: some View {
        MapaScreenContent(vm: store.model, mostrarDrawer: mapMenu ?? $menuLocalAbierto)
    }
}

private struct MapaScreenContent: View {
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverOn
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @EnvironmentObject var router: AppRouter
    @EnvironmentObject private var trackingCoordinator: PassiveTrackingCoordinator
    @Bindable var vm: MapaViewModel
    @State private var pantallaVisible = false
    @State private var tareaCamara: Task<Void, Never>?
    /// Acercamiento a la caminata de subida que sigue al encuadre de la ruta.
    @State private var enfoqueCaminata: Task<Void, Never>?
    @Binding var mostrarDrawer: Bool
    @State private var showReportarSheet = false
    @State private var showBoardingConfirmation = false
    /// «Ya subí al micro» desde la tarjeta de la ruta: directo a la línea.
    @State private var showTripSelection = false
    @State private var mostrarAvisoViaje = false
    @State private var boardingReminderTask: Task<Void, Never>?
    @State private var boardingReminderDate: Date?
    @State private var boardingReminderRoute = 0
    /// Selector de destino en el mapa para el acceso con VoiceOver.
    @State private var showElegirEnMapa = false
    @State private var showRouteAlternatives = false
    @State private var mostrarLeyenda = false
    @State private var routeDetailsPresented = false
    /// El punto central se confirma al dejar de mover el mapa durante un segundo.
    @State private var modoColocarMarcador = false
    @State private var confirmacionMarcador: Task<Void, Never>?
    /// Punto señalado por el usuario. Es un estado de la PANTALLA, no del
    /// ViewModel: no lo lee nadie más y no debe sobrevivir a la navegación
    /// hacia atrás, donde volvería a aparecer sin que se haya pedido.
    @State private var marcadorUsuario: CLLocationCoordinate2D?
    /// Punto bajo el círculo y cámara visible, sin publicar cada movimiento.
    @State private var centroMapa = CentroMapaVisible()
    /// Solo cambia al cruzar el umbral de zoom de los avisos: así el mapa no
    /// se redibuja en cada gesto de la cámara.
    @State private var mapaAcercado = false
    /// Hoja «Buscar destino», abierta desde la barra del buscador.
    @State private var mostrarBuscador = false

    @State private var cameraPosition: MapCameraPosition = .region(
        MapaViewModel.regionDeReferencia(TransporteApp.referenciaInicio)
    )

    @Environment(\.bottomNavBarHeight) private var tabBarHeight
    @Environment(\.mainNavigationHostedExternally) private var navigationHostedExternally

    /// Retirar los paneles con un movimiento corto, sin atravesar el mapa.
    /// La opacidad, los toques y VoiceOver comparten `panelesRetirados`.
    private var desplazamientoPaneles: CGFloat { reduceMotion ? 0 : 12 }

    private var animacionPaneles: Animation? {
        reduceMotion ? nil : .smooth(duration: 0.4)
    }

    private var encuadreRegion: [Double] {
        [vm.region.center.latitude, vm.region.center.longitude,
         vm.region.span.latitudeDelta, vm.region.span.longitudeDelta]
    }

    /// Paneles flotantes retirados del mapa.
    ///
    /// Estas situaciones comparten el mismo gesto visual, y por eso una sola
    /// bandera las gobierna:
    ///  - **Colocar un marcador**: el mapa debe quedar libre para elegir
    ///    el punto central sin taparlo.
    ///  - **Buscar el recorrido**: mientras se resuelve el itinerario, el
    ///    buscador y las líneas se apartan y solo queda la ventana de carga.
    ///  - **Viajar en un micro**: quedan la ficha compacta y los controles del viaje.
    ///
    /// Reutilizar el mecanismo evita tener dos animaciones distintas para el
    /// mismo movimiento; lo único que cambia es la causa.
    private var panelesRetirados: Bool {
        modoColocarMarcador || vm.buscandoItinerarioInicial || viajeActivo
    }

    private var mostrandoRuta: Bool { vm.mostrandoGuia }
    private var mostrarNavegacionPrincipal: Bool {
        vm.busquedaResultado == nil && !mostrandoRuta && !viajeActivo &&
        !modoColocarMarcador && !vm.buscandoItinerarioInicial
    }
    private var viajeActivo: Bool {
        trackingCoordinator.isEnabled && trackingCoordinator.selectedTripRoute != nil
    }

    private var rutaViajeVisible: DetectionRouteGeometry? {
        viajeActivo ? trackingCoordinator.selectedTripRoute : nil
    }

    var body: some View {
        GeometryReader { geometry in
            contenido(maximumPanelHeight: min(270, geometry.size.height * 0.34),
                      tamanoMapa: geometry.size)
        }
    }

    private func contenido(maximumPanelHeight: CGFloat, tamanoMapa: CGSize) -> some View {
        ZStack(alignment: .bottom) {

            // ── MAPA DE FONDO (iOS 17+ MapKit con MapPolyline) ──
            TransitMapCanvas(
                vm: vm,
                rutaViaje: rutaViajeVisible,
                cameraPosition: $cameraPosition,
                marcadorUsuario: marcadorUsuario,
                marcadorEsDestinoActual: marcadorEsDestinoActual,
                modoColocarMarcador: modoColocarMarcador,
                onCameraChange: actualizarCamaraVisible,
                onPlacementPointChange: actualizarPuntoVisible,
                onCameraEnd: {
                    if modoColocarMarcador { programarConfirmacionMarcador() }
                },
                onClearMarker: despejarMarcador,
                mapaAcercado: mapaAcercado
            )
            .accessibilityHidden(mostrarDrawer || (vm.calculandoItinerario && !viajeActivo))
            // VoiceOver: el mapa ocupa toda la pantalla desde arriba y se leía
            // antes que el encabezado, con cada micro, paradero, negocio y lugar
            // de Apple. Va después de los controles: el primer elemento es el
            // botón del menú, como en una barra de navegación.
            .accessibilitySortPriority(-1)

            // ── UI FLOTANTE ──
            VStack(spacing: 0) {
                // Encabezado, buscador y guía comparten una sola transición.
                VStack(spacing: 0) {
                    if !mostrandoRuta {
                        MapHeaderView(vm: vm, mostrarDrawer: $mostrarDrawer)
                            .transition(.opacity)
                    }

                    // Panel de búsqueda. Se aparta en cuanto hay un itinerario
                    // resuelto: a partir de ahí mandan la guía del viaje, el
                    // panel de transportes y los accesos al mapa. El buscador
                    // vuelve al limpiar la ruta (la X de la guía).
                    if !vm.mostrandoGuia {
                        MapSearchPanel(vm: vm, mostrarBuscador: $mostrarBuscador)
                            .padding(.horizontal, 16)
                            .padding(.top, 12)
                            .transition(.opacity)
                    }

                    if vm.busquedaResultado != nil {
                        RouteSummaryPanel(vm: vm, maximumPanelHeight: maximumPanelHeight, onConfirmBoarding: {
                            cancelarPreguntaDeViaje()
                            showBoardingConfirmation = true
                        }, onShowAlternatives: {
                            vm.cancelarSeleccionAlternativa()
                            showRouteAlternatives = true
                        }, onDetailsPresentationChange: { presented in
                            routeDetailsPresented = presented
                            if presented { cancelarPreguntaDeViaje() }
                        }, onAlreadyOnBoard: {
                            cancelarPreguntaDeViaje()
                            showTripSelection = true
                        })
                            .padding(.horizontal, 16)
                            .padding(.top, 8)
                    }
                }
                .offset(y: panelesRetirados ? -desplazamientoPaneles : 0)
                .opacity(panelesRetirados ? 0 : 1)
                // Los paneles invisibles no deben robar toques al mapa.
                .allowsHitTesting(!panelesRetirados)
                .accessibilityHidden(panelesRetirados)

                Spacer()

                // Los controles inferiores comparten la salida breve.
                VStack(spacing: 0) {
                    if mostrandoRuta {
                        HStack(alignment: .center) {
                            botonReportar
                            Spacer(minLength: 12)
                            botonMiUbicacion
                        }
                        .frame(height: 44)
                        .padding(.horizontal, 20)
                        .padding(.bottom, 56)
                        .transition(.opacity)
                    } else {
                        NearbyTransportPanel(vm: vm, mapControls: controlesMapaSinRuta)
                            .padding(.bottom, tabBarHeight)
                            .transition(.opacity)
                    }
                }
                .offset(y: panelesRetirados ? desplazamientoPaneles : 0)
                .opacity(panelesRetirados ? 0 : 1)
                .allowsHitTesting(!panelesRetirados)
                .accessibilityHidden(panelesRetirados)
                // La ficha del micro ocupa este sitio mientras está abierta.
                .modifier(OcultoConFichaDeMicro(vm: vm, fichaDisponible: !viajeActivo))
            }
            .animation(animacionPaneles, value: panelesRetirados)
            // Entrada/salida del buscador según haya o no itinerario resuelto.
            .animation(animacionPaneles, value: vm.mostrandoGuia)
            .accessibilityHidden(mostrarDrawer)

            if viajeActivo {
                MapaViajeOverlay(coordinator: trackingCoordinator,
                                 locationService: vm.sharedLocationService,
                                 itinerary: vm.itinerario,
                                 destino: vm.busquedaResultado?.titulo,
                                 mostrarAviso: $mostrarAvisoViaje,
                                 mostrarDrawer: $mostrarDrawer,
                                 statusColor: colorEstadoContribucion,
                                 onEndTrip: finalizarVistaDeViaje,
                                 reportButton: botonReportar,
                                 locationButton: botonMiUbicacion,
                                 onReportarDesvio: { vm.desvioPorReportar = $0 })
                    .transition(.opacity)
                    .accessibilityHidden(mostrarDrawer)
            }

            // ── POPUP DETALLE DE BUS ANIMADO ──
            if !viajeActivo {
                MapBusSelectionOverlay(vm: vm, tabBarHeight: tabBarHeight)
                    .zIndex(10)
                    .accessibilityHidden(mostrarDrawer)
            }

            // ── DRAWER OVERLAY ──
            if !navigationHostedExternally {
                SideDrawer(isOpen: $mostrarDrawer)
                    .environmentObject(router)
                    .zIndex(30)
            }

            // ── OVERLAY DE COLOCACIÓN DEL MARCADOR ──
            // Encima de la UI flotante: el botón de cancelar debe recibir el
            // toque aunque los paneles se estén retirando.
            MarkerPlacementOverlay(modoColocarMarcador: modoColocarMarcador,
                                   tabBarHeight: tabBarHeight, cancelarMarcador: cancelarMarcador)
                .zIndex(20)

            // ── VENTANA DE CARGA DEL ITINERARIO ──
            // Vive fuera del bloque flotante a propósito: ese bloque se retira
            // mientras se busca, y esta tarjeta es lo único que debe quedar.
            ventanaCargaItinerario
                .zIndex(15)

            // La X de la guía devuelve todos los paneles y la navegación.
            if !navigationHostedExternally && mostrarNavegacionPrincipal {
                BottomNavBar()
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .accessibilityHidden(mostrarDrawer || modoColocarMarcador || vm.calculandoItinerario)
            }
        }
        .preference(key: MapNavigationBarPresentationKey.self,
                    value: navigationHostedExternally ? MapNavigationBarPresentation(
                        isVisible: mostrarNavegacionPrincipal,
                        accessibilityHidden: mostrarDrawer || modoColocarMarcador || vm.calculandoItinerario
                    ) : nil)
        .ignoresSafeArea(edges: .bottom)
        .animation(animacionPaneles, value: mostrandoRuta)
        .animation(animacionPaneles, value: viajeActivo)
        .animation(animacionPaneles, value: vm.buscandoItinerarioInicial)
        .modifier(CambiosRutaEnMapaModifier(
            vm: vm,
            rutaViaje: rutaViajeVisible,
            activo: pantallaVisible && scenePhase == .active,
            locationService: vm.sharedLocationService,
            alEnviarDesvio: { trackingCoordinator.descartarDesvio() }))
        .onAppear {
            pantallaVisible = true
            vm.actualizarActividadVisual(scenePhase == .active && !viajeActivo)
            vm.actualizarSedeTrabajo()
            vm.iniciarGPS()
            vm.refrescarDestinos() // chips: refleja lo guardado en Guardado
            consumirDestinoPendiente()
            vm.prepararNegociosEnRuta(rutaViaje: rutaViajeVisible)
        }
        .onDisappear {
            pantallaVisible = false
            tareaCamara?.cancel()
            tareaCamara = nil
            enfoqueCaminata?.cancel()
            enfoqueCaminata = nil
            mostrarBuscador = false
            vm.actualizarActividadVisual(false)
            cancelarPreguntaDeViaje()
            confirmacionMarcador?.cancel()
            modoColocarMarcador = false
            vm.detener()
        }
        .onChange(of: scenePhase) { _, phase in
            vm.actualizarActividadVisual(pantallaVisible && phase == .active && !viajeActivo)
            if phase != .active {
                confirmacionMarcador?.cancel()
                modoColocarMarcador = false
                boardingReminderTask?.cancel()
            } else {
                vm.retirarOfertasVencidas()
                guard boardingReminderDate != nil else { return }
                // Si venció mientras la app no estaba activa, dar un momento al volver.
                iniciarEsperaDeViaje(minimumDelay: 3)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
            vm.retirarOfertasVencidas()
        }
        .onChange(of: router.destinoPendiente) { _, _ in
            consumirDestinoPendiente()
        }
        .onChange(of: trackingCoordinator.tripStartedAt, initial: true) { _, _ in
            prepararVistaDeViaje()
        }
        .onChange(of: rutaViajeVisible?.id) { _, _ in
            vm.prepararNegociosEnRuta(rutaViaje: rutaViajeVisible)
        }
        .onChange(of: viajeActivo) { _, active in
            vm.actualizarActividadVisual(pantallaVisible && scenePhase == .active && !active)
            if active {
                showRouteAlternatives = false
                vm.cancelarSeleccionAlternativa()
            }
            if !active { mostrarAvisoViaje = false }
        }
        .onChange(of: SedeTrabajoStore.shared.sede?.id) { _, _ in
            guard pantallaVisible else { return }
            vm.actualizarSedeTrabajo()
        }
        .onChange(of: SedeTrabajoStore.shared.utpComoReferencia) { _, _ in
            guard pantallaVisible else { return }
            vm.actualizarSedeTrabajo()
        }
        .onChange(of: vm.itinerarioFocusTick) { _, _ in
            guard !viajeActivo else { return }
            guard let polyline = vm.routePolyline else { return }
            programarPreguntaDeViaje(en: 30)
            // Comparar líneas mostrando su recorrido completo. La guía ocupa la
            // parte alta y los controles la baja: con el mismo margen total que
            // antes, se deja más arriba para que el recorrido caiga en la franja
            // libre del mapa y no bajo la tarjeta.
            let rect = polyline.boundingMapRect
            let lateral = max(rect.width * 0.25, 1000)
            let arriba = max(rect.height * 0.95, 2600)
            let abajo = max(rect.height * 0.35, 1000)
            moverCamara(.rect(MKMapRect(x: rect.minX - lateral, y: rect.minY - arriba,
                                        width: rect.width + 2 * lateral,
                                        height: rect.height + arriba + abajo)))
            // Tras ver el recorrido completo, la cámara se acerca sola a la
            // persona y a su caminata hasta el paradero de subida.
            programarEnfoqueCaminata(tamano: tamanoMapa)
        }
        .onChange(of: vm.destinoFocusTick) { _, _ in
            guard !viajeActivo else { return }
            if !marcadorEsDestinoActual { marcadorUsuario = nil }
            // Una respuesta cacheada puede instalar la guía en el mismo render.
            // Conservar entonces el encuadre completo y su recordatorio nuevo.
            guard !vm.mostrandoGuia else { return }
            cancelarPreguntaDeViaje()
            moverCamara(.region(vm.region))
        }
        .onChange(of: vm.busquedaResultado?.titulo) { _, _ in
            if !marcadorEsDestinoActual { marcadorUsuario = nil }
            if vm.busquedaResultado == nil { cancelarPreguntaDeViaje() }
        }
        .onChange(of: vm.calculandoItinerario) { _, calculating in
            if calculating {
                cancelarPreguntaDeViaje()
            } else if boardingReminderDate == nil, vm.itinerario != nil, !viajeActivo {
                // Cancelar o fallar una alternativa conserva el viaje anterior.
                programarPreguntaDeViaje(en: 30)
            }
        }
        .onChange(of: encuadreRegion) { _, _ in
            // Los destinos tienen su propio evento; no repetirlo por cada eje.
            guard !viajeActivo, !vm.mostrandoGuia, vm.busquedaResultado == nil else { return }
            moverCamara(.region(vm.region))
        }
        .onChange(of: vm.recentrarToken) { _, _ in
            // Recentrado explícito (botón flecha): siempre mueve la cámara,
            // sin depender de que `region` cambie de valor.
            moverCamara(.region(vm.region))
        }
        .sheet(isPresented: $showBoardingConfirmation) {
            BoardingConfirmationSheet(coordinator: trackingCoordinator,
                                      locationService: vm.sharedLocationService,
                                      itinerary: vm.itinerario,
                                      onRemindLater: { programarPreguntaDeViaje(en: 120) })
        }
        .sheet(isPresented: $showTripSelection) {
            // Quien ya dijo «Ya subí» no vuelve a ver la pregunta.
            TripSelectionSheet(coordinator: trackingCoordinator,
                               locationService: vm.sharedLocationService,
                               itinerary: vm.itinerario)
        }
        .sheet(isPresented: $showRouteAlternatives) {
            RouteAlternativesSheet(vm: vm)
        }
        .sheet(isPresented: $mostrarLeyenda) {
            MapaLeyendaSheet(vm: vm)
        }
        .sheet(item: $vm.hojaNegocios) { entrada in
            NegociosEnRutaSheet(vm: vm, entrada: entrada)
        }
        .sheet(isPresented: $showReportarSheet) {
            // La ruta del itinerario calculado entra ya seleccionada: si el
            // usuario acaba de buscar cómo llegar y luego reporta un cambio,
            // es casi siempre de ESA línea, y elegirla otra vez a mano es
            // un paso que soloServía para equivocarse.
            ReportarSheet(initialRouteID: trackingCoordinator.selectedTripRoute?.id ?? vm.itinerario?.route.id,
                          locationService: vm.sharedLocationService)
                // Alto completo: la alerta pide qué pasó, dónde y cuándo.
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
        // Buscar destino desde el historial o las sugerencias disponibles.
        .sheet(isPresented: $mostrarBuscador) {
            BuscarDestinoSheet(vm: vm) { destino in
                mostrarBuscador = false
                aplicar(destino)
            }
        }
        .fullScreenCover(isPresented: $showElegirEnMapa) {
            ElegirDestinoEnMapa(
                coordenadaInicial: vm.busquedaResultado?.coordenada,
                onElegir: { titulo, coordenada in
                    showElegirEnMapa = false
                    vm.seleccionarLugar(titulo: titulo, coordenada: coordenada)
                    vm.textoBusqueda = titulo
                },
                onCerrar: { showElegirEnMapa = false }
            )
        }
    }

    private func prepararVistaDeViaje() {
        guard viajeActivo, let inicio = trackingCoordinator.tripStartedAt else {
            mostrarAvisoViaje = false
            return
        }
        cancelarPreguntaDeViaje()
        confirmacionMarcador?.cancel()
        modoColocarMarcador = false
        mostrarBuscador = false
        vm.busSeleccionado = nil
        // No repetir el aviso cuando se vuelve al mapa durante un viaje existente.
        mostrarAvisoViaje = Date().timeIntervalSince(inicio) < 6
        vm.actualizarActividadVisual(false)
    }

    /// Aplica un destino de la hoja de búsqueda con los mismos métodos que
    /// usaba el buscador del mapa: misma cámara, ruta e historial.
    private func aplicar(_ destino: DestinoBuscado) {
        switch destino {
        case .texto(let texto):
            // La barra muestra lo buscado mientras llega el resultado.
            vm.textoBusqueda = texto
            vm.buscarTexto(texto)
        case .sugerencia(let sugerencia):
            vm.seleccionarSugerencia(sugerencia)
        case .local(let sugerencia):
            vm.seleccionarSugerenciaLocal(sugerencia)
        case .reciente(let lugar):
            vm.seleccionarDelHistorial(lugar)
        }
    }

    private func finalizarVistaDeViaje() {
        cancelarPreguntaDeViaje()
        mostrarAvisoViaje = false
        marcadorUsuario = nil
        vm.limpiar()
    }

    private func cancelarPreguntaDeViaje() {
        boardingReminderTask?.cancel()
        boardingReminderTask = nil
        boardingReminderDate = nil
        showBoardingConfirmation = false
    }

    private func programarPreguntaDeViaje(en seconds: TimeInterval) {
        cancelarPreguntaDeViaje()
        guard vm.itinerario != nil, trackingCoordinator.selectedTripRoute == nil else { return }
        boardingReminderRoute = vm.itinerarioFocusTick
        boardingReminderDate = Date().addingTimeInterval(seconds)
        iniciarEsperaDeViaje()
    }

    private func iniciarEsperaDeViaje(minimumDelay: TimeInterval = 0) {
        boardingReminderTask?.cancel()
        guard let date = boardingReminderDate else { return }
        let revision = boardingReminderRoute
        let delay = max(minimumDelay, date.timeIntervalSinceNow)
        boardingReminderTask = Task { @MainActor in
            do {
                try await Task.sleep(for: .seconds(delay))
                while !Task.isCancelled {
                    guard revision == vm.itinerarioFocusTick, vm.itinerario != nil,
                          !vm.calculandoItinerario, trackingCoordinator.selectedTripRoute == nil else {
                        boardingReminderDate = nil
                        return
                    }
                    // Mantener el recordatorio pendiente sin interrumpir otras pantallas.
                    guard scenePhase == .active else { return }
                    if !showReportarSheet && !showElegirEnMapa && !showRouteAlternatives && !routeDetailsPresented && !mostrarDrawer && !modoColocarMarcador
                        && vm.busSeleccionado == nil && vm.hojaNegocios == nil && !mostrarBuscador {
                        boardingReminderDate = nil
                        showBoardingConfirmation = true
                        return
                    }
                    try await Task.sleep(for: .seconds(2))
                }
            } catch { return }
        }
    }

    private var colorEstadoContribucion: Color {
        switch trackingCoordinator.observationPublisherState {
        case .inactive:
            return .secondary
        case .connecting:
            return .orange
        case .connected:
            return .green
        case .failed:
            return .red
        }
    }

    // MARK: - Destino pendiente (desde Guardado u otras pantallas)
    private func consumirDestinoPendiente() {
        guard router.currentScreen == .mapaPrincipal,
              let destino = router.destinoPendiente else { return }
        router.destinoPendiente = nil
        #if DEBUG
        print("[Mapa] consumiendo destino pendiente: \(destino.titulo)")
        #endif
        vm.seleccionarLugar(titulo: destino.titulo, coordenada: destino.coordinate)
        vm.textoBusqueda = destino.titulo
    }

    private var controlesMapaSinRuta: some View {
        HStack(alignment: .bottom, spacing: 12) {
            // Sin botón de cantidad de micros: el mapa queda más limpio y la
            // flota ya se ve en el mapa y en las tarjetas del panel.
            botonReportar.frame(minHeight: 44)
            Spacer(minLength: 12)
            VStack(spacing: 10) {
                botonLeyenda
                botonColocarMarcador
                botonMiUbicacion
            }
        }
        .frame(minHeight: 44)
        .padding(.horizontal, 20)
    }

    // MARK: - Leyenda

    /// Abre la leyenda del mapa. Comparte círculo con el marcador para que los
    /// tres controles de la derecha se lean como un solo grupo.
    private var botonLeyenda: some View {
        Button {
            AppHaptics.impact(.light)
            mostrarLeyenda = true
        } label: {
            IconoControlMapa(simbolo: "questionmark")
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L.t("Leyenda del mapa", "Map legend"))
        .accessibilityHint(L.t("Explica qué significa cada símbolo del mapa",
                               "Explains what each map symbol means"))
    }

    // MARK: - Botón Mi Ubicación (centra el mapa en el GPS real)
    private var botonMiUbicacion: some View {
        BotonMiUbicacion(tieneUbicacion: vm.userRealCoordinate != nil) {
            // El toque manda: no repetir después el acercamiento automático.
            enfoqueCaminata?.cancel()
            enfoqueCaminata = nil
            if mostrandoRuta || viajeActivo, let origin = vm.userRealCoordinate {
                moverCamara(.region(MapaViewModel.regionDePersona(origin, duranteViaje: true)))
            } else {
                vm.recenterOnUser()
            }
        }
    }

    // MARK: - Marcador de referencia

    /// Botón que deja caer un marcador en el mapa, al estilo Uber/InDrive:
    /// se retira la interfaz y el punto se fija automáticamente al detenerse.
    private var botonColocarMarcador: some View {
        Button {
            if voiceOverOn {
                showElegirEnMapa = true
                return
            }
            let regionActual = centroMapa.region ?? cameraPosition.region ?? vm.region
            let centro = centroMapa.coordenada ?? regionActual.center
            let cercana = MKCoordinateRegion(center: centro,
                                            latitudinalMeters: 350, longitudinalMeters: 350)
            // Acercar a las calles sin alejar un mapa que ya estuviera más cerca.
            let enfoque = MKCoordinateRegion(center: centro, span: MKCoordinateSpan(
                latitudeDelta: min(regionActual.span.latitudeDelta, cercana.span.latitudeDelta),
                longitudeDelta: min(regionActual.span.longitudeDelta, cercana.span.longitudeDelta)
            ))
            withAnimation(animacionPaneles) {
                modoColocarMarcador = true
            }
            moverCamara(.region(enfoque))
            AppHaptics.impact(.light)
        } label: {
            IconoControlMapa(simbolo: "mappin.and.ellipse")
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L.t("Colocar un marcador en el mapa",
                                "Drop a marker on the map"))
        .accessibilityHint(voiceOverOn
            ? L.t("Abre el selector de puntos con acciones para mover y confirmar el destino", "Opens the point picker with actions to move and confirm the destination")
            : L.t("Mueve el mapa. El punto se selecciona tras un segundo sin moverlo", "Move the map. The point is selected after one second without movement"))
    }

    private var marcadorEsDestinoActual: Bool {
        guard let marcador = marcadorUsuario, let destino = vm.busquedaResultado else { return false }
        return marcador.latitude == destino.coordenada.latitude && marcador.longitude == destino.coordenada.longitude
    }

    private func actualizarCamaraVisible(_ context: MapCameraUpdateContext) {
        if centroMapa.camara != context.camera, modoColocarMarcador {
            confirmacionMarcador?.cancel()
            confirmacionMarcador = nil
        }
        centroMapa.camara = context.camera
        centroMapa.region = context.region
        let acercado = context.region.span.latitudeDelta < TransitMapCanvas.zoomDetalleAvisos
        if mapaAcercado != acercado { mapaAcercado = acercado }
    }

    private func actualizarPuntoVisible(_ punto: CLLocationCoordinate2D?) {
        let cambio = centroMapa.coordenada?.latitude != punto?.latitude
            || centroMapa.coordenada?.longitude != punto?.longitude
        if cambio, modoColocarMarcador {
            confirmacionMarcador?.cancel()
            confirmacionMarcador = nil
        }
        centroMapa.coordenada = punto
    }

    private func programarConfirmacionMarcador() {
        confirmacionMarcador?.cancel()
        guard let punto = centroMapa.coordenada, CLLocationCoordinate2DIsValid(punto) else { return }
        confirmacionMarcador = Task { @MainActor in
            do {
                try await Task.sleep(for: .seconds(1))
            } catch { return }
            guard !Task.isCancelled, modoColocarMarcador, scenePhase == .active else { return }
            fijarMarcadorEnCentro()
        }
    }

    /// Fija el marcador en la coordenada que queda bajo el círculo visible.
    ///
    /// La conversión viene del mismo espacio donde se dibuja el círculo.
    private func fijarMarcadorEnCentro() {
        confirmacionMarcador?.cancel()
        confirmacionMarcador = nil
        guard modoColocarMarcador else { return }
        guard let centro = centroMapa.coordenada, CLLocationCoordinate2DIsValid(centro) else { return }
        AppHaptics.impact(.medium)
        withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) {
            marcadorUsuario = centro
            modoColocarMarcador = false
        }
        // Misma entrada que buscador y destinos guardados: cancela la ruta
        // anterior, calcula caminata + micro + caminata y actualiza las líneas.
        vm.seleccionarLugar(titulo: L.t("Punto marcado", "Marked point"), coordenada: centro)
    }

    /// Quita el marcador y devuelve los paneles a su sitio.
    private func despejarMarcador() {
        confirmacionMarcador?.cancel()
        AppHaptics.impact(.light)
        if marcadorEsDestinoActual { vm.limpiar() }
        withAnimation {
            marcadorUsuario = nil
            modoColocarMarcador = false
        }
    }

    /// La carga vive fuera de los paneles que se retiran al buscar una ruta.
    /// Conserva el aviso y su cancelación arriba, y los controles alineados abajo.
    @ViewBuilder
    private var ventanaCargaItinerario: some View {
        if vm.buscandoItinerarioInicial && !modoColocarMarcador && !viajeActivo {
            VStack {
                VStack(spacing: 0) {
                    HStack(spacing: 10) {
                        ProgressView()
                            .controlSize(.small)
                        Text(L.t("Buscando paradero y transporte…",
                                 "Finding stops and transit…"))
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Color.onSurface)
                        Spacer(minLength: 4)
                        Button {
                            confirmacionMarcador?.cancel()
                            cancelarPreguntaDeViaje()
                            marcadorUsuario = nil
                            vm.limpiar()
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 20))
                                .foregroundStyle(Color.onSurfaceVariant)
                                .frame(width: 44, height: 44)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(L.t("Cancelar búsqueda de ruta", "Cancel route search"))
                    }

                    // Si la búsqueda tarda, un micro recorre la ventana hasta
                    // que llega la ruta.
                    BusEsperaRuta()
                }
                .padding(12)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14))
                .overlay(
                    RoundedRectangle(cornerRadius: 14)
                        .stroke(Color.outlineVariant.opacity(0.30), lineWidth: 0.5)
                        .allowsHitTesting(false)
                )
                .shadow(color: .black.opacity(0.10), radius: 8, x: 0, y: 2)
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .accessibilityElement(children: .contain)

                Spacer()

                HStack {
                    botonReportar
                    Spacer(minLength: 12)
                    botonMiUbicacion
                }
                .frame(height: 44)
                .padding(.horizontal, 20)
                .padding(.bottom, tabBarHeight + 32)
            }
            .transition(.opacity)
        }
    }

    private func moverCamara(_ posicion: MapCameraPosition, duracion: Double = 0.7) {
        // Agrupar los cambios de un mismo render (GPS, destino o ruta cacheada).
        // Las respuestas nuevas retoman el movimiento sin un rebote adicional.
        tareaCamara?.cancel()
        tareaCamara = Task { @MainActor in
            await Task.yield()
            // La elección puede llegar mientras se cierra el selector a pantalla
            // completa. Conservarla aunque el mapa todavía no haya reaparecido.
            guard !Task.isCancelled else { return }
            withAnimation(reduceMotion ? nil : .smooth(duration: duracion)) {
                cameraPosition = posicion
            }
            tareaCamara = nil
        }
    }

    /// Deja leer la tarjeta con el recorrido completo y luego acerca la cámara
    /// a la persona, como el botón de ubicación, para que vea su caminata
    /// hasta el paradero. No interrumpe a quien movió el mapa, abrió otra hoja
    /// o eligió otra ruta mientras tanto.
    private func programarEnfoqueCaminata(tamano: CGSize) {
        enfoqueCaminata?.cancel()
        enfoqueCaminata = nil
        guard vm.itinerario != nil else { return }
        let revision = vm.itinerarioFocusTick
        enfoqueCaminata = Task { @MainActor in
            // Lo justo para ver el recorrido completo; luego se acerca de frente.
            do {
                try await Task.sleep(for: .seconds(1.3))
            } catch { return }
            enfoqueCaminata = nil
            guard revision == vm.itinerarioFocusTick, pantallaVisible, scenePhase == .active,
                  !viajeActivo, !vm.calculandoItinerario, !cameraPosition.positionedByUser,
                  !mostrarDrawer, !modoColocarMarcador, !mostrarBuscador, !mostrarLeyenda,
                  !showReportarSheet, !showElegirEnMapa, !showRouteAlternatives,
                  !routeDetailsPresented, !showBoardingConfirmation, !showTripSelection,
                  vm.busSeleccionado == nil, vm.hojaNegocios == nil,
                  let plan = vm.itinerario, let usuario = vm.userRealCoordinate else { return }
            moverCamara(.rect(encuadreCaminataSubida(plan, desde: usuario, tamano: tamano)),
                        duracion: 0.8)
        }
    }

    /// La persona y su caminata hasta la subida. Parte del alcance del botón
    /// de ubicación y solo se abre lo necesario para que el paradero quede a
    /// la vista, en la franja libre entre la tarjeta y los controles.
    private func encuadreCaminataSubida(_ plan: TransitItinerary, desde usuario: CLLocationCoordinate2D,
                                        tamano: CGSize) -> MKMapRect {
        let puntos = ([usuario] + plan.walkToBoard + [plan.board.coordinate]).map { MKMapPoint($0) }
        let xs = puntos.map(\.x)
        let ys = puntos.map(\.y)
        let minX = xs.min() ?? 0, maxX = xs.max() ?? 0
        let minY = ys.min() ?? 0, maxY = ys.max() ?? 0
        // Alto entre ancho de la pantalla; si aún no se midió, un teléfono en vertical.
        let proporcion = tamano.width > 0 && tamano.height > 0 ? Double(tamano.height / tamano.width) : 2.1
        // Nunca más cerca que el botón de ubicación.
        let alcance = MapaViewModel.regionDePersona(usuario, duranteViaje: true)
        let anchoMinimo = alcance.span.longitudeDelta / 360 * MKMapSize.world.width
        // La caminata ocupa como mucho tres cuartos del ancho y el 40 % del alto.
        let ancho = max(anchoMinimo, (maxX - minX) / 0.75, (maxY - minY) / (0.40 * proporcion))
        let alto = ancho * proporcion
        // Su centro queda al 62 % del alto: bajo la tarjeta y sobre los controles.
        return MKMapRect(x: (minX + maxX) / 2 - ancho / 2, y: (minY + maxY) / 2 - alto * 0.62,
                         width: ancho, height: alto)
    }

    private func cancelarMarcador() {
        confirmacionMarcador?.cancel()
        AppHaptics.impact(.light)
        withAnimation {
            modoColocarMarcador = false
        }
    }

    private var botonReportar: some View {
        Button {
            // Modo Señas: deja ver el videito antes de que el sheet tape el miniplayer.
            SeniasPresenter.shared.ejecutarTrasVerSenia(clave: "mapa.reportar") { showReportarSheet = true }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 14, weight: .semibold))
                Text(L.signable("mapa.reportar", "REPORTAR", "REPORT"))
                    .font(.labelCapsMd)
                    .appTracking(AppTracking.wideLabel)
            }
            .foregroundStyle(.onPrimaryFill)
            .padding(.horizontal, 16)
            .padding(.vertical, 9)
            .background(
                Capsule()
                    .fill(Color.primaryFill)
                    .shadow(color: .appPrimary.opacity(0.35), radius: 8, x: 0, y: 4)
            )
        }
        .buttonStyle(.plain)
        .seniable("mapa.reportar", conGesto: false)
    }

}

/// Lista, ficha y cupón navegan dentro de la misma hoja. La raíz recuerda si
/// se abrió desde un pin o desde el resumen, también con el gesto de volver.
private struct NegociosEnRutaSheet: View {
    @Bindable var vm: MapaViewModel
    let entrada: PaginaNegocios
    @State private var altura: PresentationDetent

    init(vm: MapaViewModel, entrada: PaginaNegocios) {
        self.vm = vm
        self.entrada = entrada
        switch entrada {
        case .lugar, .lista: _altura = State(initialValue: .large)
        default: _altura = State(initialValue: .medium)
        }
    }

    var body: some View {
        NavigationStack(path: $vm.navegacionNegocios) {
            pagina(entrada)
                .navigationDestination(for: PaginaNegocios.self) { pagina($0) }
        }
        .tint(Color.appAccent)
        .presentationDetents(entrada == .lista ? [.large] : [.medium, .large], selection: $altura)
        .presentationDragIndicator(.visible)
        .seguirTemaForzado()
    }

    private func pagina(_ pagina: PaginaNegocios) -> some View {
        Group {
            switch pagina {
            case .lista:
                List(vm.corredorNegocios) { oferta in
                    NavigationLink(value: PaginaNegocios.ficha(oferta.id)) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(oferta.negocio.nombre).font(.headline)
                            if let cupon = oferta.negocio.cupon { Text(cupon.detalle.texto) }
                            EtiquetasOferta(negocio: oferta.negocio).foregroundStyle(.secondary)
                        }
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(minHeight: 44)
                        .padding(.vertical, 4)
                    }
                }
                .navigationTitle(L.t("Ofertas en ruta", "Offers along the route"))
            case .ficha(let id):
                if let negocio = oferta(id), let cupon = negocio.cupon {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 16) {
                            CabeceraNegocio(negocio: negocio)
                            NavigationLink(value: PaginaNegocios.cupon(id)) {
                                EstructuraCupon(fondoSuperior: PaletaCupon.papel, fondoInferior: PaletaCupon.papel,
                                                borde: Color(uiColor: .separator)) {
                                    Text(cupon.detalle.texto)
                                        .font(.system(.title, design: .serif, weight: .semibold))
                                        .foregroundStyle(.primary)
                                        .padding(20)
                                } inferior: {
                                    HStack {
                                        Label(L.t("Ver cupón", "View coupon"), systemImage: "ticket")
                                        Spacer()
                                        Image(systemName: "arrow.right").accessibilityHidden(true)
                                    }
                                    .font(.headline)
                                    .foregroundStyle(Color.appAccent)
                                    .padding(.horizontal, 20)
                                    .frame(minHeight: 52)
                                }
                            }
                            .buttonStyle(.plain)
                            caminata(id: id, hasta: negocio.coordinate)
                            Text(negocio.promoDetalle.texto)
                                .font(.body)
                                .foregroundStyle(.secondary)
                        }
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(20)
                    }
                }
            case .cupon(let id):
                if let negocio = oferta(id) {
                    ScrollView { NegocioDetailCard(negocio: negocio, animarApertura: true).padding(16) }
                        .navigationTitle(L.t("Cupón", "Coupon"))
                }
            case .lugar(let id):
                if let lugar = vm.lugaresEnRuta.first(where: { $0.id == id }) {
                    FichaLugarSheet(lugar: lugar, vm: vm)
                }
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button(L.t("Cerrar", "Close")) { vm.hojaNegocios = nil }
            }
        }
    }

    private func oferta(_ id: String) -> Negocio? {
        vm.corredorNegocios.first { $0.id == id }?.negocio
    }

    @ViewBuilder
    private func caminata(id: String, hasta local: CLLocationCoordinate2D) -> some View {
        if let parada = vm.origenCaminata(al: local) {
            CaminataAlLocal(parada: parada, local: local, servicio: vm.routeService) { minutos in
                if let minutos {
                    Label(L.f("Aprox. {0} min a pie desde {1}", "About {0} min walk from {1}",
                              [String(minutos), parada.nombreVisible]), systemImage: "figure.walk")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            .id([String(vm.itinerarioFocusTick), id, parada.id])
        }
    }
}

/// Memoria del punto de selección y cámara, sin publicaciones por fotograma.
/// El aislamiento conserva lectura y escritura en el mismo actor que la UI.
@MainActor
private final class CentroMapaVisible {
    var coordenada: CLLocationCoordinate2D?
    var region: MKCoordinateRegion?
    var camara: MapCamera?
}

// MARK: - Espera de la ruta

/// Si la búsqueda tarda, la ventana de carga se alarga y muestra un micro
/// pixelado que avanza por su camino hasta que llega la ruta. Las búsquedas
/// rápidas no llegan a verlo, y VoiceOver sigue leyendo solo el aviso.
private struct BusEsperaRuta: View {
    /// Por debajo de esta espera la búsqueda se considera rápida.
    private static let espera: Duration = .seconds(1)
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var visible = false

    var body: some View {
        // Contenedor siempre presente: la espera empieza con la ventana.
        VStack(spacing: 0) {
            if visible {
                BusPixelado()
                    .padding(.top, 4)
                    .transition(.opacity)
            }
        }
        .accessibilityHidden(true)
        .task {
            do {
                try await Task.sleep(for: Self.espera)
            } catch { return }
            withAnimation(reduceMotion ? nil : .smooth(duration: 0.4)) {
                visible = true
            }
        }
    }
}

/// Micro de píxeles en la tinta gris del aviso: carrocería con ventanas y
/// puerta. Se queda en su sitio y parece avanzar: las ruedas giran, se mece y
/// levanta polvo, mientras el camino, el paradero y las nubes pasan hacia
/// atrás más tenues. Es un dibujo propio hecho con rectángulos.
private struct BusPixelado: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var inicio = Date()

    /// Indica que la búsqueda sigue, como el indicador de actividad: no es
    /// decoración y se mueve también con Ahorro de batería. Dura lo que la
    /// búsqueda. Queda quieto con Reducir movimiento y en segundo plano.
    private var animar: Bool { !reduceMotion && scenePhase == .active }

    private struct Celda {
        let x: Int
        let y: Int
    }

    /// Lado de cada píxel del dibujo, en puntos: nítido en pantallas 2x y 3x.
    private static let pixel: CGFloat = 2
    /// Píxeles del dibujo que el camino pasa hacia atrás cada segundo.
    private static let velocidad = 40.0
    /// Fila de la línea del camino; debajo quedan las piedritas.
    private static let filaCamino = 19
    private static let filas = 23
    private static let anchoMicro = 30
    private static let anchoNube = 12

    /// De perfil y mirando a la derecha. Las ruedas entran en los huecos de
    /// las dos últimas filas.
    private static let carroceria = celdas([
        "..XXXXXXXXXXXXXXXXXXXXXXXXXX..",
        ".XXXXXXXXXXXXXXXXXXXXXXXXXXXX.",
        ".X....X....X....X....X..X...XX",
        ".X....X....X....X....X..X....X",
        ".X....X....X....X....X..X....X",
        ".XXXXXXXXXXXXXXXXXXXXX..XXXXXX",
        ".XXXXXXXXXXXXXXXXXXXXX..XXXXXX",
        ".XXXXXXXXXXXXXXXXXXXXX..XXXX.X",
        ".XXXXXXXXXXXXXXXXXXXXXXXXXXXXX",
        ".XXX....XXXXXXXXXXXX....XXXXXX",
        "..XX....XXXXXXXXXXXX....XXXXX.",
    ])
    /// Dos posiciones del rayo: al alternarlas, la rueda gira.
    private static let ruedas = [
        celdas([".XX.", "XX.X", "X.XX", ".XX."]),
        celdas([".XX.", "X.XX", "XX.X", ".XX."]),
    ]
    private static let nube = celdas([
        "....XXXX....",
        "..XX....XX..",
        ".X........XX",
        "XXXXXXXXXXXX",
    ])
    /// Letrero sobre su poste, apoyado en el camino.
    private static let paradero = celdas(Array(repeating: "XXXXX", count: 4)
                                         + Array(repeating: "..X..", count: 8))

    private static func celdas(_ dibujo: [String]) -> [Celda] {
        var celdas: [Celda] = []
        for (fila, linea) in dibujo.enumerated() {
            for (columna, caracter) in linea.enumerated() where caracter == "X" {
                celdas.append(Celda(x: columna, y: fila))
            }
        }
        return celdas
    }

    /// Piedritas del camino en un patrón fijo y disperso.
    private static func piedra(en columna: Int) -> (fila: Int, largo: Int)? {
        var h = UInt32(truncatingIfNeeded: columna &+ 1) &* 2_654_435_761
        h ^= h >> 15
        switch h % 13 {
        case 0: return (2, 2)
        case 7: return (3, 1)
        default: return nil
        }
    }

    private static func envolver(_ valor: Int, en modulo: Int) -> Int {
        ((valor % modulo) + modulo) % modulo
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !animar)) { linea in
            Canvas { contexto, tamano in
                Self.dibujar(contexto, tamano: tamano,
                             segundos: animar ? max(0, linea.date.timeIntervalSince(inicio)) : nil)
            }
        }
        .frame(height: CGFloat(Self.filas) * Self.pixel)
        // El camino y el paradero entran y salen por los bordes sin un corte seco.
        .mask {
            LinearGradient(stops: [.init(color: .clear, location: 0),
                                   .init(color: .black, location: 0.06),
                                   .init(color: .black, location: 0.94),
                                   .init(color: .clear, location: 1)],
                           startPoint: .leading, endPoint: .trailing)
        }
    }

    /// `segundos` nulo dibuja la escena quieta: el micro parado y sin polvo.
    private static func dibujar(_ contexto: GraphicsContext, tamano: CGSize, segundos t: Double?) {
        let p = pixel
        let columnas = Int(tamano.width / p)
        guard columnas > 0 else { return }
        let gris = Color.onSurfaceVariant
        var tinta = Path()
        var tenue = Path()

        func pintar(_ celdas: [Celda], x: Int, y: Int, en ruta: inout Path) {
            for celda in celdas {
                ruta.addRect(CGRect(x: CGFloat(x + celda.x) * p, y: CGFloat(y + celda.y) * p,
                                    width: p, height: p))
            }
        }

        // Camino recorrido: las piedritas y el paradero pasan hacia atrás
        // bajo una línea continua.
        let recorrido = t.map { Int($0 * velocidad) } ?? 0
        tinta.addRect(CGRect(x: 0, y: CGFloat(filaCamino) * p, width: tamano.width, height: p))
        for columna in 0..<columnas {
            guard let piedrita = Self.piedra(en: columna + recorrido) else { continue }
            tenue.addRect(CGRect(x: CGFloat(columna) * p, y: CGFloat(filaCamino + piedrita.fila) * p,
                                 width: CGFloat(piedrita.largo) * p, height: p))
        }

        // Nubes al fondo, mucho más lentas que el camino.
        let deriva = Int((t ?? 0) * 3)
        for (fila, base) in [(1, 0.12), (0, 0.6)] {
            let x = envolver(Int(Double(columnas) * base) + anchoNube - deriva,
                             en: columnas + anchoNube) - anchoNube
            pintar(nube, x: x, y: fila, en: &tenue)
        }

        // Un paradero cada tanto: sale por la izquierda y, tras un tramo de
        // camino vacío, vuelve a aparecer por la derecha.
        let anchoParadero = 5
        let xParadero = envolver(columnas * 4 / 5 + anchoParadero - recorrido,
                                 en: columnas + 70) - anchoParadero
        pintar(paradero, x: xParadero, y: filaCamino - 12, en: &tenue)

        // El micro se queda al centro: ruedas que giran y un vaivén de un
        // píxel sobre ellas.
        let x = (columnas - anchoMicro) / 2
        let paso = t.map { Int($0 * 10) } ?? 0
        let rueda = ruedas[paso % 2]
        let salto = (paso / 2) % 2
        let filaRuedas = filaCamino - 4
        pintar(carroceria, x: x, y: filaRuedas - 9 - salto, en: &tinta)
        pintar(rueda, x: x + 4, y: filaRuedas, en: &tinta)
        pintar(rueda, x: x + 20, y: filaRuedas, en: &tinta)

        contexto.fill(tenue, with: .color(gris.opacity(0.4)))

        // Polvo de la rueda de atrás: sube un poco, se queda atrás con el
        // camino y se deshace. Cada grano sale a su turno y a su altura.
        if let t {
            let vida = 0.6
            let alturas = [3, 5, 2, 4, 3, 6]
            for (indice, altura) in alturas.enumerated() {
                let edad = (t + vida * Double(indice) / Double(alturas.count))
                    .truncatingRemainder(dividingBy: vida)
                let avance = edad / vida
                let lado = avance < 0.45 ? 2 : 1
                let polvoX = x + 3 - lado - indice % 3 - Int(edad * velocidad * 0.8)
                let subida = 1 - (1 - avance) * (1 - avance)
                let polvoY = filaCamino - lado - Int(Double(altura) * subida)
                let grano = CGRect(x: CGFloat(polvoX) * p, y: CGFloat(polvoY) * p,
                                   width: CGFloat(lado) * p, height: CGFloat(lado) * p)
                contexto.fill(Path(grano), with: .color(gris.opacity(0.55 * (1 - avance))))
            }
        }

        contexto.fill(tinta, with: .color(gris))
    }
}

// MARK: - Reportar sheet
// ReportarSheet vive en Design/Components/ReportarSheet.swift (compartido
// con Seguridad). Ver ahí el diseño completo.

#Preview {
    MapaView()
        .environmentObject(AppRouter())
        .environmentObject(
            PassiveTrackingCoordinator(locationService: LocationService())
        )
}
