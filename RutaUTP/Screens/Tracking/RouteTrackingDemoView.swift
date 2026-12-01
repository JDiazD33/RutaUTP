// Demo de seguimiento: viaje en transporte público sobre GTFS, con las
// promociones de los negocios en ruta como foco. No tiene buscador propio: el
// destino se elige entre la sede y las referencias fijas del Mapa, y la
// caminata máxima entre los radios de Preferencia.radio.
// Los comercios y sus cupones son datos demo del catálogo local.

import SwiftUI
import MapKit
import CoreLocation
import UIKit

struct RouteTrackingDemoView: View {
    @StateObject private var store: ScreenModelStore<RouteTrackingViewModel>

    init(locationService: LocationServiceProtocol) {
        _store = StateObject(wrappedValue: ScreenModelStore(
            RouteTrackingViewModel(locationService: locationService)
        ))
    }

    /// RootView retiene el mismo modelo cuando esta vista deja de existir.
    init(model: RouteTrackingViewModel) {
        _store = StateObject(wrappedValue: ScreenModelStore(model))
    }

    var body: some View {
        TrackingScreenContent(vm: store.model)
    }
}

private struct TrackingScreenContent: View {
    @EnvironmentObject private var router: AppRouter
    @Bindable var vm: RouteTrackingViewModel
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverOn
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.dismiss) private var dismiss
    @State private var pantallaVisible = false
    @ScaledMetric(relativeTo: .body) private var ladoBotonBarra: CGFloat = 44

    // Las anotaciones cambian durante la simulación: nunca usar encuadre automático.
    @State private var cameraPosition: MapCameraPosition = .region(MKCoordinateRegion(
        center: TransporteApp.referenciaInicio,
        span: MKCoordinateSpan(latitudeDelta: 0.035, longitudeDelta: 0.035)))
    @State private var seguir: Bool = true
    @State private var ultimoCentroCamara: CLLocationCoordinate2D?
    @State private var rumboCamara: Double?
    @State private var ultimaActualizacionCamara: Date = .distantPast
    /// Chip tocado; nil conserva el viaje o usa la sede/centro como sugerencia.
    @State private var destinoElegido: RouteTrackingViewModel.DestinoDemo?

    /// Tema elegido en Ajustes. La card de negocio es contenido flotante y
    /// sigue el tema del usuario como el resto del app.
    @AppStorage("isDarkMode") private var isDarkMode = false

    // Los negocios en ruta viven en el ViewModel: son datos y una consulta,
    // no presentación.

    /// Confirmación antes de cortar un viaje en curso.
    @State private var confirmarDetener: Bool = false
    /// Pasos del itinerario: plegados para dejar a la vista el avance y la promoción.
    @State private var mostrarPasos = false

    /// Al recrear la pantalla, el destino del viaje sigue siendo el seleccionado.
    private var destinoActual: RouteTrackingViewModel.DestinoDemo {
        destinoElegido ?? vm.destinoSeleccionado ?? vm.destinos[0]
    }

    /// El resumen de llegada cubre la pantalla: lo de detrás sale de VoiceOver.
    private var mostrandoResumen: Bool { vm.estado == .finalizado && vm.resumen != nil }

    var body: some View {
        ZStack {
            Color.appBackground.ignoresSafeArea()

            TrackingMapCanvas(vm: vm, cameraPosition: $cameraPosition,
                              vehiculoSeleccionadoID: $vm.vehiculoSeleccionadoID,
                              destinoActual: destinoActual)
                .accessibilityHidden(mostrandoResumen)
                // VoiceOver: los controles van antes que los micros, paraderos y
                // locales del mapa, que ocupa toda la pantalla desde arriba.
                .accessibilitySortPriority(-1)

            VStack(spacing: 0) {
                topBar
                Spacer()

                // Controles flotantes de cámara (seguir / encuadrar ruta).
                HStack {
                    Spacer()
                    controlesMapa
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 10)

                // Card del negocio o del vehículo tocado: directamente sobre
                // el panel inferior, sin taparlo nunca. La de negocio sigue el
                // tema elegido en Ajustes.
                if let negocio = vm.negocioSeleccionado {
                    // La tarjeta puede crecer con Dynamic Type. Comparte el
                    // espacio disponible con el panel y permite leerla completa.
                    ScrollView {
                        NegocioDetailCard(
                            negocio: negocio, animarApertura: true,
                            onClose: {
                                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) {
                                    vm.negocioSeleccionado = nil
                                }
                            },
                            alInteractuar: { vm.registrarInteraccion($0, negocio: negocio) }
                        )
                        // Otro local es otra ficha: su estado de guardado no se hereda.
                        .id(negocio.id)
                        .environment(\.colorScheme, isDarkMode ? .dark : .light)
                        .padding(.horizontal, 14)
                    }
                    .frame(maxHeight: 380)
                    .scrollBounceBehavior(.basedOnSize)
                    .padding(.bottom, 10)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                } else if let vehiculo = vm.vehiculoSeleccionado {
                    ViewThatFits(in: .vertical) {
                        fichaVehiculo(vehiculo).fixedSize(horizontal: false, vertical: true)
                        ScrollView {
                            fichaVehiculo(vehiculo)
                        }
                        .scrollBounceBehavior(.basedOnSize)
                    }
                    .frame(maxHeight: 240)
                    .padding(.bottom, 10)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }

                ScrollView(showsIndicators: false) {
                    panelInferior
                }
                .frame(maxHeight: vm.tripInProgress ? 430 : 400)
                .scrollBounceBehavior(.basedOnSize)
            }
            .accessibilityHidden(mostrandoResumen)

            // Resumen de llegada con dim que enfoca la card.
            if vm.estado == .finalizado, let resumen = vm.resumen {
                ZStack {
                    Color.black.opacity(0.45).ignoresSafeArea()
                    ViewThatFits(in: .vertical) {
                        resumenLlegada(resumen).fixedSize(horizontal: false, vertical: true)
                        ScrollView {
                            resumenLlegada(resumen)
                                .frame(maxWidth: .infinity)
                        }
                        .scrollBounceBehavior(.basedOnSize)
                    }
                    .padding(16)
                    .transition(.scale(scale: 0.92).combined(with: .opacity))
                }
                // VoiceOver: el resumen es modal; el gesto de escape lo cierra
                // igual que su botón.
                .accessibilityElement(children: .contain)
                .accessibilityAddTraits(.isModal)
                .accessibilityAction(.escape) { vm.cancelTrip() }
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .task {
            vm.actualizarActividadVisual(pantallaVisible && scenePhase == .active)
            // Sin GPS todavía: sugerencias alrededor de la referencia de la ciudad.
            if vm.posicion == nil { vm.refrescarPromocionesCercanas(en: TransporteApp.referenciaInicio) }
            await vm.requestPermissionAndStart()
        }
        .onAppear {
            pantallaVisible = true
            vm.actualizarActividadVisual(scenePhase == .active)
        }
        .onChange(of: SedeTrabajoStore.shared.sede?.id) { _, _ in
            guard !vm.tripInProgress, vm.destinoSeleccionado == nil, destinoElegido == nil else { return }
            cameraPosition = .region(MKCoordinateRegion(
                center: TransporteApp.referenciaInicio,
                span: MKCoordinateSpan(latitudeDelta: 0.035, longitudeDelta: 0.035)))
        }
        .onDisappear {
            pantallaVisible = false
            vm.suspenderPantalla()
        }
        .onChange(of: scenePhase) { _, phase in
            vm.actualizarActividadVisual(pantallaVisible && phase == .active)
        }
        .onChange(of: vm.posicionTick) { _, _ in
            vm.refrescarNegocios()
            seguirPosicion()
        }
        // Al arrancar el viaje: encuadre de toda la ruta (el usuario decide
        // cuándo pasar a seguimiento con el botón flotante).
        .onChange(of: vm.calculandoRuta) { _, calculating in
            if !calculating && vm.itinerary != nil { encuadrarRuta() }
        }
        .onChange(of: vm.tripInProgress) { _, activo in
            if activo {
                mostrarPasos = false
                encuadrarRuta()
            }
        }
        // Activar el demo implica querer VER el avance: seguimiento automático.
        .onChange(of: vm.modoDemo) { _, activo in
            if activo {
                seguir = true
                if let pos = vm.posicion { moverCamara(a: pos) }
            }
        }
        // Feedback háptico en los cambios de estado clave.
        .onChange(of: vm.estado) { _, nuevo in
            switch nuevo {
            case .fueraDeRuta:  AppHaptics.warning()
            case .cercaDestino: AppHaptics.impact(.medium)
            case .finalizado:   AppHaptics.success()
            default: break
            }
        }
        // Aviso de una promoción cercana: un toque suave y, con VoiceOver, su anuncio.
        .onChange(of: vm.promocionDestacada?.id) { _, id in
            guard id != nil, let promocion = vm.promocionDestacada else { return }
            AppHaptics.impact(.light)
            guard voiceOverOn, scenePhase == .active else { return }
            let oferta = promocion.negocio.cupon.map { ". " + $0.detalle.texto } ?? ""
            AccesibilidadIdioma.anunciar(L.f("Promoción cerca: {0}", "Deal nearby: {0}",
                                             [promocion.negocio.nombre]) + oferta)
        }
        .confirmationDialog(L.t("¿Finalizar el viaje?", "End the trip?"),
                            isPresented: $confirmarDetener,
                            titleVisibility: .visible) {
            Button(L.t("Sí, finalizar", "Yes, end it"), role: .destructive) {
                vm.cancelTrip()
            }
            Button(L.t("Cancelar", "Cancel"), role: .cancel) {}
        }
    }

    private func fichaVehiculo(_ vehiculo: VehiclePosition) -> some View {
        VehiclePopupCard(
            vehiculo: vehiculo,
            velocidadMs: vm.velocidadesVehiculos[vehiculo.id],
            distanciaM: vm.posicion.map {
                PolylineMatching.distanceMeters($0, vehiculo.coordinate)
            },
            enVivo: vm.fuenteVehiculos == .real,
            onClose: {
                withAnimation(.easeInOut(duration: 0.2)) { vm.vehiculoSeleccionadoID = nil }
            }
        )
        .padding(.horizontal, 14)
    }

    private func resumenLlegada(_ resumen: RouteTrackingViewModel.ResumenViaje) -> some View {
        ResumenLlegadaCard(
            resumen: resumen,
            destino: vm.destinoSeleccionado?.label ?? L.t("tu destino", "your destination"),
            promociones: vm.promocionesDestino,
            onAbrirNegocio: { negocio in
                vm.cancelTrip()
                abrirNegocio(negocio)
            },
            onCerrar: { vm.cancelTrip() }
        )
    }

    /// Abre la ficha de un local desde el panel y lo encuadra por encima de
    /// las tarjetas, que cubren la mitad inferior del mapa.
    private func abrirNegocio(_ negocio: Negocio) {
        AppHaptics.impact(.light)
        seguir = false
        withAnimation(reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 0.8)) {
            vm.vehiculoSeleccionadoID = nil
            vm.negocioSeleccionado = negocio
        }
        let centro = CLLocationCoordinate2D(latitude: negocio.coordinate.latitude - 0.0035,
                                            longitude: negocio.coordinate.longitude)
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.6)) {
            cameraPosition = .region(MKCoordinateRegion(
                center: centro, span: MKCoordinateSpan(latitudeDelta: 0.014, longitudeDelta: 0.014)))
        }
    }

    // MARK: - Cámara: seguimiento suave con rumbo

    /// Persigue la posición sin pelear con el usuario: solo recentra si se
    /// alejó ≥ 18 m del centro o giró ≥ 30°, con un mínimo de 0.35 s entre
    /// movimientos para no apilar animaciones en el modo demo.
    private func seguirPosicion() {
        guard seguir, let nueva = vm.posicion else { return }

        let movido = ultimoCentroCamara.map { PolylineMatching.distanceMeters($0, nueva) }
            ?? .greatestFiniteMagnitude
        let giro: Double = {
            guard let rumboCamara, vm.rumbo >= 0 else { return 0 }
            let delta = abs(rumboCamara - vm.rumbo).truncatingRemainder(dividingBy: 360)
            return min(delta, 360 - delta)
        }()
        guard movido >= 18 || giro >= 30 else { return }
        guard Date().timeIntervalSince(ultimaActualizacionCamara) >= 0.35 else { return }

        moverCamara(a: nueva)
    }

    /// Recentra la cámara. En viaje: vista 3D (pitch 55) rotando con el
    /// rumbo; en reposo: norte arriba, plano y más abierto.
    private func moverCamara(a coord: CLLocationCoordinate2D) {
        ultimoCentroCamara = coord
        let enViaje = vm.tripInProgress
        let heading = (enViaje && vm.rumbo >= 0) ? vm.rumbo : 0
        rumboCamara = heading
        ultimaActualizacionCamara = Date()
        withAnimation(.easeInOut(duration: 0.6)) {
            cameraPosition = .camera(
                MapCamera(centerCoordinate: coord,
                          distance: enViaje ? 550 : 1100,
                          heading: heading,
                          pitch: enViaje ? 55 : 0)
            )
        }
    }

    /// Encuadra toda la ruta calculada (vista general antes de arrancar el
    /// seguimiento). Desactiva `seguir` para no saltar de inmediato a la
    /// cámara de persecución: el botón late invitando al tap.
    private func encuadrarRuta() {
        guard let polyline = vm.routePolyline else { return }
        seguir = false
        var rect = polyline.boundingMapRect
        let margen = max(rect.width, rect.height) * 0.22
        rect = MKMapRect(x: rect.minX - margen, y: rect.minY - margen,
                         width: rect.width + margen * 2, height: rect.height + margen * 2)
        withAnimation(.easeInOut(duration: 0.7)) {
            cameraPosition = .region(MKCoordinateRegion(rect))
        }
    }

    // MARK: - Controles flotantes del mapa

    private var controlesMapa: some View {
        VStack(spacing: 10) {
            if vm.tripInProgress, vm.routePolyline != nil {
                BotonFlotanteMapa(
                    icono: "arrow.up.left.and.down.right.magnifyingglass",
                    etiqueta: L.t("Ver toda la ruta", "See the full route")
                ) {
                    encuadrarRuta()
                }
            }

            BotonFlotanteMapa(
                icono: seguir ? "location.fill" : "location",
                etiqueta: seguir ? L.t("Siguiendo tu ubicación", "Following your location")
                                 : L.t("Centrar en mi ubicación", "Center on my location"),
                destacado: seguir,
                pulsante: vm.tripInProgress && !seguir
            ) {
                seguir = true
                if let pos = vm.posicion { moverCamara(a: pos) }
            }
        }
    }

    // MARK: - Barra superior

    private var topBar: some View {
        HStack(spacing: 12) {
            botonBarra(icono: "xmark", etiqueta: L.t("Cerrar seguimiento", "Close tracking")) {
                vm.stop()
                router.navigate(to: .mapaPrincipal)
                dismiss()
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(vm.fuenteVehiculos == .real
                     ? L.t("Seguimiento", "Tracking")
                     : L.t("Demo de seguimiento", "Tracking demo"))
                    .font(.headline)
                    .foregroundStyle(Color.onSurface)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
                estadoConexion
            }
            .accessibilityElement(children: .combine)

            Spacer(minLength: 8)

            botonBarra(icono: isDarkMode ? "sun.max.fill" : "moon.fill",
                       etiqueta: L.t("Cambiar tema claro u oscuro", "Toggle light or dark theme")) {
                isDarkMode.toggle()
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(
            LinearGradient(colors: [Color.appBackground.opacity(0.92), Color.appBackground.opacity(0)],
                           startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea(edges: .top)
        )
    }

    private func botonBarra(icono: String, etiqueta: String,
                            accion: @escaping () -> Void) -> some View {
        let lado = min(ladoBotonBarra, 60)
        return Button(action: accion) {
            Image(systemName: icono)
                .font(.body.weight(.semibold))
                .foregroundStyle(Color.onSurface)
                .frame(width: lado, height: lado)
                .background(Circle().fill(Color.surfaceContainerLowest.opacity(0.94)))
                .overlay(Circle().stroke(Color.onSurface.opacity(0.08), lineWidth: 1))
                .shadow(color: .black.opacity(0.18), radius: 6, x: 0, y: 2)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(etiqueta)
    }

    /// Procedencia de la flota (VehicleTrackingProviding.source) y permiso de GPS.
    private var estadoConexion: some View {
        let gps: (texto: String, color: Color) = {
            switch vm.authStatus {
            case .authorizedAlways, .authorizedWhenInUse:
                return (L.t("GPS activo", "GPS on"), Color(light: "#087C55", dark: "#8affc1"))
            case .denied, .restricted:
                return (L.t("GPS desactivado", "GPS off"), .appError)
            case .notDetermined:
                return (L.t("Sin GPS", "No GPS"), .onSurfaceVariant)
            @unknown default:
                return ("GPS", .onSurfaceVariant)
            }
        }()
        let flota = vm.fuenteVehiculos == .real
            ? (vm.vehiculos.isEmpty ? L.t("Esperando datos", "Waiting for data")
                                    : L.t("Datos recientes", "Recent data"))
            : L.t("Flota simulada", "Simulated fleet")
        return HStack(spacing: 6) {
            Circle()
                .fill(gps.color)
                .frame(width: 7, height: 7)
                .accessibilityHidden(true)
            Text(flota + " · " + gps.texto)
                .font(.caption.weight(.medium))
                .foregroundStyle(Color.onSurfaceVariant)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - Panel inferior

    private var panelInferior: some View {
        VStack(alignment: .leading, spacing: 14) {
            TrackingInstructionPanel(vm: vm)

            if let err = vm.errorMessage {
                Label {
                    Text(L.aviso(err))
                } icon: {
                    Image(systemName: "exclamationmark.triangle.fill")
                }
                .font(.footnote)
                .foregroundStyle(Color.onErrorContainer)
                .fixedSize(horizontal: false, vertical: true)
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.errorContainer))
            }

            // Banner de recálculo (desvío sostenido detectado).
            if vm.recalculando {
                HStack(spacing: 8) {
                    ProgressView()
                        .controlSize(.small)
                        .tint(Self.tintaAviso)
                    Text(L.t("Recalculando ruta…", "Recalculating route…"))
                        .font(.subheadline.weight(.semibold))
                }
                .foregroundStyle(Self.tintaAviso)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Self.fondoAviso))
                .transition(.opacity.combined(with: .move(edge: .top)))
            }

            if vm.tripInProgress {
                TrackingProgressPanel(vm: vm)
                if let promocion = vm.promocionEnRuta {
                    FilaPromocionEnRuta(
                        promocion: promocion,
                        metros: vm.metrosHastaPromocion,
                        destacada: vm.promocionDestacada?.id == promocion.id
                    ) {
                        abrirNegocio(promocion.negocio)
                    }
                    .transition(.opacity)
                }
                pasosDelViaje
                controlesViaje
            } else {
                if let stop = vm.nearestStop, let meters = vm.nearestStopMeters {
                    Label(L.t("Paradero cercano: ", "Nearest stop: ") + stop.nombreVisible + " · \(Int(meters)) m",
                          systemImage: "bus.fill")
                        .font(.footnote)
                        .foregroundStyle(Color.onSurfaceVariant)
                        .fixedSize(horizontal: false, vertical: true)
                }
                selectorDestino
                    .disabled(vm.calculandoRuta)
                if !vm.promocionesCercanas.isEmpty {
                    CarruselPromocionesCercanas(negocios: vm.promocionesCercanas,
                                                ubicacion: vm.posicion) { negocio in
                        abrirNegocio(negocio)
                    }
                }
            }

            if vm.estado == .sinPermiso {
                Button {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                } label: {
                    Label(L.t("Abrir Ajustes", "Open Settings"), systemImage: "gearshape.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(BotonTracking(estilo: .principal))
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(Color.surfaceContainerLowest.opacity(0.97))
                .shadow(color: .black.opacity(0.28), radius: 16, x: 0, y: -4)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(Color.onSurface.opacity(0.08), lineWidth: 1)
        )
        .padding(.horizontal, 12)
        .padding(.bottom, 8)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: vm.promocionEnRuta?.id)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: vm.recalculando)
    }

    /// Naranja del aviso de recálculo, legible en claro y en oscuro.
    private static let tintaAviso = Color(light: "#84410B", dark: "#F9BC8B")
    private static let fondoAviso = Color(light: "#FCEEE3", dark: "#2D1F13")

    // MARK: - Selección de destino (chips = chips fijos del Mapa)

    private var selectorDestino: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L.t("Destino", "Destination"))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.onSurface)
                .accessibilityAddTraits(.isHeader)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(vm.destinos) { destino in
                        chipDestino(destino)
                    }
                }
            }
            .scrollClipDisabled()

            filaCaminata

            Button {
                Task { await vm.iniciar(destino: destinoActual) }
            } label: {
                HStack(spacing: 8) {
                    if vm.calculandoRuta {
                        ProgressView()
                            .tint(Color.onPrimaryFill)
                        Text(L.t("Calculando ruta…", "Calculating route…"))
                    } else {
                        Image(systemName: "play.fill")
                        Text(L.f("Iniciar viaje a {0}", "Start trip to {0}", ["\(destinoActual.label)"]))
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(BotonTracking(estilo: .principal, mantenerColor: vm.calculandoRuta))
            .disabled(vm.posicion == nil || vm.calculandoRuta)
            .accessibilityHint(L.t("Calcula la ruta real y activa el tracking",
                                   "Calculates the real route and starts tracking"))
        }
    }

    private func chipDestino(_ destino: RouteTrackingViewModel.DestinoDemo) -> some View {
        let seleccionado = destino.id == destinoActual.id
            && destino.coordinate.latitude == destinoActual.coordinate.latitude
            && destino.coordinate.longitude == destinoActual.coordinate.longitude
        return Button {
            AppHaptics.selection()
            withAnimation(reduceMotion ? nil : .spring(response: 0.3, dampingFraction: 0.8)) {
                destinoElegido = destino
            }
        } label: {
            Label(destino.label, systemImage: destino.icon)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(seleccionado ? Color.onPrimaryFill : Color.onSurface)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .frame(minHeight: 44)
                .background(Capsule().fill(seleccionado ? Color.primaryFill : Color.surfaceContainerHigh))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(seleccionado ? .isSelected : [])
    }

    /// Caminata máxima hasta el paradero, al subir y al bajar.
    private var filaCaminata: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 12))
        return layout {
            VStack(alignment: .leading, spacing: 2) {
                Text(L.t("Caminata máxima en cada extremo", "Maximum walk at each end"))
                    .font(.subheadline)
                    .foregroundStyle(Color.onSurface)
                Text(L.f("Paraderos a menos de {0} m del origen y destino",
                         "Stops within {0} m of origin and destination", ["\(Int(vm.radioParadero))"]))
                    .font(.caption)
                    .foregroundStyle(Color.onSurfaceVariant)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)

            Picker(L.t("Caminata máxima en cada extremo", "Maximum walk at each end"),
                   selection: $vm.radioParadero) {
                ForEach(RouteTrackingViewModel.Preferencia.radio.valoresPermitidos, id: \.self) { radio in
                    Text("\(Int(radio)) m").tag(radio)
                }
            }
            .pickerStyle(.menu)
            .labelsHidden()
            .tint(Color.appAccent)
            .frame(minHeight: 44)
        }
    }

    // MARK: - Pasos del viaje

    @ViewBuilder
    private var pasosDelViaje: some View {
        if let installed = vm.installedItinerary {
            let ruta = vm.rutaGTFS ?? installed.plan.route
            DisclosureGroup(isExpanded: $mostrarPasos) {
                itinerarySummary(installed)
                    .padding(.top, 10)
            } label: {
                HStack(spacing: 10) {
                    Circle()
                        .fill(ruta.color)
                        .frame(width: 10, height: 10)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(L.t("Ruta real · ", "Real route · ") + installed.plan.lineDescription)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.onSurface)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(L.t("Pasos del viaje", "Trip steps"))
                            .font(.caption)
                            .foregroundStyle(Color.onSurfaceVariant)
                    }
                }
            }
            .tint(Color.appAccent)
            // Plegado, el aviso de caminata estimada sigue a la vista.
            if installed.plan.walkingApproximate && !mostrarPasos {
                AvisoRutaAproximada()
            }
        } else if vm.rutaAproximada {
            AvisoRutaAproximada(motivo: .rutaSinDatos)
        }
    }

    private func itinerarySummary(_ installed: InstalledTransitItinerary) -> some View {
        let plan = installed.plan
        let metrics = installed.metrics
        return VStack(alignment: .leading, spacing: 8) {
            Label("1 · " + plan.board.nombreVisible + " · \(Int(metrics.walkToBoardMeters)) m " + L.t("a pie", "walk"),
                  systemImage: "figure.walk")
            Label(L.t("Micro ", "Bus ") + plan.route.lineaConLetra + " · " + plan.route.precioTexto,
                  systemImage: "bus.fill")
                .fixedSize(horizontal: false, vertical: true)
            if let transfer = plan.transfer {
                Text(L.t("1 transbordo", "1 transfer")).fontWeight(.bold)
                Label(L.t("Baja en ", "Get off at ") + plan.firstAlight.nombreVisible, systemImage: "mappin.and.ellipse")
                Label(L.t("Camina ", "Walk ") + "\(Int(ceil(metrics.transferWalkMeters))) m · " + transfer.board.nombreVisible,
                      systemImage: "figure.walk")
                Label(L.t("Luego toma ", "Then take ") + transfer.route.lineaConLetra + " · " + transfer.route.precioTexto,
                      systemImage: "arrow.triangle.swap")
                    .fixedSize(horizontal: false, vertical: true)
                Text(L.t("El tiempo incluye una espera estimada para el segundo micro.",
                         "Time includes an estimated wait for the second bus."))
                    .foregroundStyle(Color.onSurfaceVariant)
            }
            Label((plan.transfer == nil ? "2 · " : "4 · ") + plan.alight.nombreVisible + " · \(Int(metrics.walkToDestinationMeters)) m " + L.t("al destino", "to destination"),
                  systemImage: "flag.checkered")
            Text(L.t("··· Caminata     ━ Recorrido del micro", "··· Walk     ━ Bus route"))
                .font(.caption)
                .foregroundStyle(Color.onSurfaceVariant)
            if plan.walkingApproximate {
                AvisoRutaAproximada()
            }
        }
        .font(.footnote.weight(.medium))
        .foregroundStyle(Color.onSurface)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.surfaceContainerHigh))
    }

    // MARK: - Controles del viaje (demo / velocidad / detener)

    private var controlesViaje: some View {
        VStack(alignment: .leading, spacing: 10) {
            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(spacing: 10))
                : AnyLayout(HStackLayout(spacing: 10))
            layout {
                // Modo demo: simula el avance por la ruta (prueba en simulador).
                Button {
                    AppHaptics.impact(.light)
                    vm.modoDemo.toggle()
                } label: {
                    Label(vm.modoDemo ? L.t("Pausar demo", "Pause demo")
                                      : L.t("Simular avance", "Simulate progress"),
                          systemImage: vm.modoDemo ? "pause.fill" : "play.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(BotonTracking(estilo: vm.modoDemo ? .tonal : .principal))
                .accessibilityLabel(vm.modoDemo ? L.t("Pausar demo", "Pause demo")
                                                : L.t("Simular avance por la ruta", "Simulate progress along the route"))

                Button(role: .destructive) {
                    confirmarDetener = true
                } label: {
                    Label(L.t("Detener", "Stop"), systemImage: "stop.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(BotonTracking(estilo: .destructivo))
            }

            // Velocidad de la simulación (visible solo con el demo corriendo).
            // 1× = ritmo real de la ruta activa; 3× y 10× para no esperar.
            if vm.modoDemo {
                VStack(alignment: .leading, spacing: 6) {
                    Picker(L.t("Velocidad de la simulación", "Simulation speed"), selection: velocidadDemo) {
                        ForEach(RouteTrackingViewModel.Preferencia.velocidad.valoresPermitidos, id: \.self) { factor in
                            Text("\(Int(factor))×").tag(factor)
                        }
                    }
                    .pickerStyle(.segmented)

                    Text(L.f("1× = ritmo real (~{0} km/h)", "1× = real pace (~{0} km/h)", ["\(vm.velocidadSimKmh)"]))
                        .font(.caption)
                        .foregroundStyle(Color.onSurfaceVariant)
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: vm.modoDemo)
    }

    /// El selector segmentado conserva la validación del modelo y su háptica.
    private var velocidadDemo: Binding<Double> {
        Binding(get: { vm.velocidadDemo }, set: { nuevo in
            guard nuevo != vm.velocidadDemo else { return }
            AppHaptics.selection()
            vm.velocidadDemo = nuevo
        })
    }
}

#Preview {
    RouteTrackingDemoView(locationService: LocationService())
        .environmentObject(AppRouter())
}
