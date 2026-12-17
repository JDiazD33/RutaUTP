//
//  NavegacionRutaView.swift
//  RutaUTP
//
//  Navegación ACTIVA sobre el recorrido real de la ruta (shape GTFS):
//   - GPS real del usuario proyectado sobre la polyline (PolylineMatching)
//   - Progreso del viaje (0...1), próximo paradero y paraderos restantes
//   - Paradero de bajada a elección; por defecto, el final de la línea
//   - Minutos y metros restantes hasta ese paradero, proporcionales al avance
//   - Aviso "prepárate para bajar" al acercarse y aviso de llegada
//   - Cambios de ruta confirmados por la comunidad que afectan a la línea
//   - Modo demo: simula el viaje completo a lo largo del shape (para
//     probar en simulador o sin moverse del sitio)
//
//  La guía sigue el GPS del usuario sobre el shape GTFS. Las estimaciones
//  comunitarias de vehículos pertenecen al flujo de tracking independiente.
//

import SwiftUI
import MapKit
import CoreLocation

// MARK: - Vista
struct NavegacionRutaView: View {
    let ruta: RutaOpcion
    let onFinish: () -> Void

    @StateObject private var viewModel: NavegacionRutaViewModel
    /// Avisos confirmados de cambios de ruta; solo conecta con la pantalla visible.
    @StateObject private var cambiosRuta = RouteChangesService()
    @State private var encuadre = EncuadreNavegacion.seguir
    @State private var pantallaVisible = false
    @State private var alturaCabecera: CGFloat = 60
    @State private var alturaContenido: CGFloat = 260
    @State private var buscandoCalle = false
    @State private var textoCalle = ""
    @State private var consultaCalle: ConsultaCalleRuta?
    @State private var eligiendoParadero = false
    @State private var confirmandoFinalizar = false
    @State private var mostrarCambios = false
    @State private var avisos: [RouteChangeAlert] = []
    @State private var cambiosEnMapa: [CambioRutaEnMapa] = []
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reducirMovimiento
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverOn
    @AccessibilityFocusState(for: .voiceOver) private var enfocarLlegada: Bool

    /// Recorrido del feed cuando `ruta` ya trae obras, cierres o desvíos
    /// aplicados: el tramo que la línea deja de atender se mide sobre él.
    let recorridoFeed: [CLLocationCoordinate2D]?
    let reservaMapa: ReservaMapaNavegacion?

    init(ruta: RutaOpcion, locationService: LocationServiceProtocol,
         recorridoFeed: [CLLocationCoordinate2D]? = nil, reservaMapa: ReservaMapaNavegacion? = nil,
         onFinish: @escaping () -> Void) {
        self.ruta = ruta
        self.recorridoFeed = recorridoFeed
        self.reservaMapa = reservaMapa
        self.onFinish = onFinish
        _viewModel = StateObject(wrappedValue: NavegacionRutaViewModel(ruta: ruta, locationService: locationService))
    }

    private var acento: Color { colorScheme == .dark ? .primaryFixed : .appPrimary }
    private var llego: Bool { viewModel.estado == .finalizado }
    private var mostrarUsuario: Bool { viewModel.gpsAutorizado }
    private var mapaActivo: Bool {
        pantallaVisible && scenePhase == .active && !eligiendoParadero && !mostrarCambios
            && !buscandoCalle && consultaCalle == nil
    }
    private var nombreMicro: String {
        viewModel.modoDemo
            ? L.f("Micro simulado de la línea {0}", "Simulated bus on line {0}", [ruta.lineaConLetra])
            : L.t("Inicio del recorrido", "Route start") + ", " + ruta.paradaInicioVisible
    }
    private var identificacion: (codigo: String, letra: String) {
        GTFSNombreParser.identificacionTransporte(linea: ruta.linea, variante: ruta.variante)
    }

    private var primeraLectura: ((CLLocation) -> Void)? {
        guard viewModel.estado == .esperandoGPS else { return nil }
        return { [viewModel] lectura in
            guard viewModel.estado == .esperandoGPS else { return }
            viewModel.recibirGPS(lectura)
        }
    }

    private func mapa(_ geometria: GeometryProxy, alturaPanel: CGFloat) -> some View {
        MapaNavegacionRepresentable(
            shape: viewModel.shape,
            paraderos: ruta.paraderos,
            colorLinea: UIColor(ruta.colorLinea),
            rumbo: viewModel.heading,
            mostrarUsuario: mostrarUsuario,
            posicion: viewModel.posicion ?? viewModel.referenciaGPS,
            microEnInicio: !mostrarUsuario && viewModel.progreso == 0,
            nombreInicio: ruta.paradaInicioVisible,
            destino: viewModel.coordenadaDestino,
            nombreDestino: viewModel.nombreDestino,
            cambios: cambiosEnMapa,
            consulta: consultaCalle,
            reserva: reservaMapa,
            encuadre: $encuadre,
            nombreMicro: nombreMicro,
            margenes: UIEdgeInsets(
                top: geometria.safeAreaInsets.top + alturaCabecera + 32,
                left: 32,
                bottom: geometria.safeAreaInsets.bottom + alturaPanel + 86,
                right: 32
            ),
            reducirMovimiento: reducirMovimiento || viewModel.ajustandoDemo,
            alTocarCambio: { mostrarCambios = true },
            primeraLectura: primeraLectura
        )
        .ignoresSafeArea()
        .accessibilityHidden(llego)
        // VoiceOver: el mapa empieza arriba y expone cada paradero; sin
        // esto se leían todos antes que la cabecera y su botón de volver.
        .accessibilitySortPriority(-1)
    }

    var body: some View {
        GeometryReader { geometria in
            let altoDisponible = max(geometria.size.height * 0.35, geometria.size.height - alturaCabecera - 200)
            let alturaPanel = min(alturaContenido, geometria.size.height * 0.56, altoDisponible)
            ZStack {
                mapa(geometria, alturaPanel: alturaPanel)

                VStack(spacing: 12) {
                    cabecera
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { alturaCabecera = $0 }
                    Spacer(minLength: 0)
                    if viewModel.estado != .sinRecorrido { controlesMapa }
                    ScrollView {
                        VStack(spacing: 0) {
                            if let consultaCalle {
                                PanelConsultaCalleRuta(consulta: consultaCalle, modelo: viewModel) {
                                    volverAlRecorrido()
                                }
                            } else {
                                contenidoPanel
                            }
                        }
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { alturaContenido = $0 }
                    }
                    .id(consultaCalle?.id.uuidString ?? modoVisible)
                    .scrollBounceBehavior(.basedOnSize)
                    .frame(height: alturaPanel)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .strokeBorder(Color(uiColor: .separator).opacity(0.35), lineWidth: 0.5)
                            .allowsHitTesting(false)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                // Deja libre el pie nativo de Apple Maps y su aviso legal.
                .padding(.bottom, 32)
                .accessibilityHidden(llego)

                if llego {
                    alertaLlegada
                        .transition(.opacity)
                }
            }
            .animation(reducirMovimiento ? nil : .easeInOut(duration: 0.25), value: llego)
        }
        .onAppear {
            NotificacionesService.shared.navegacionAbierta = true
            pantallaVisible = true
            viewModel.actualizarPermisoGPS()
            actualizarServicios()
        }
        .task { await viewModel.prepararParaderos() }
        .onDisappear {
            NotificacionesService.shared.navegacionAbierta = false
            pantallaVisible = false
            viewModel.actualizarActividadVisual(false)
            viewModel.terminar()
            actualizarServicios()
        }
        .onChange(of: mapaActivo, initial: true) { _, activo in
            viewModel.actualizarActividadVisual(activo)
        }
        .onChange(of: scenePhase) { _, phase in
            if pantallaVisible && phase == .active { viewModel.actualizarPermisoGPS() }
            actualizarServicios()
        }
        .onChange(of: mantenerEncendida) { _, activa in
            UIApplication.shared.isIdleTimerDisabled = activa
        }
        .onChange(of: cambiosRuta.alerts, initial: true) { _, alertas in
            actualizarCambios(alertas)
        }
        .onChange(of: faseAccesible) { _, fase in
            guard !viewModel.ajustandoDemo else { return }
            switch fase {
            case "cerca", "pasado": AppHaptics.warning()
            case "final": AppHaptics.success()
            default: break
            }
            guard voiceOverOn, scenePhase == .active, pantallaVisible else { return }
            // La llegada no se anuncia: su alerta recibe el foco (abajo).
            if viewModel.estado != .finalizado {
                AccesibilidadIdioma.anunciar(instruccion + ". " + subtitulo)
            }
        }
        // La alerta de llegada se inserta en la misma actualización que cambia
        // `llego`: el foco se pide cuando ya existe para VoiceOver.
        .task(id: llego) {
            enfocarLlegada = false
            guard llego, voiceOverOn, await FocoAccesible.esperar() else { return }
            enfocarLlegada = true
        }
        .sheet(isPresented: $buscandoCalle) {
            BuscarCalleRuta(modelo: viewModel, texto: $textoCalle) { resultado in
                consultaCalle = resultado
                encuadre = .consulta
                AppHaptics.selection()
            }
        }
        .onChange(of: llego) { _, llegada in
            if llegada {
                buscandoCalle = false
                if consultaCalle != nil { volverAlRecorrido() }
            }
        }
        .sheet(isPresented: $eligiendoParadero) {
            SelectorParaderoBajada(viewModel: viewModel, linea: ruta.linea, finalDeLinea: ruta.paradaFinVisible)
        }
        .sheet(isPresented: $mostrarCambios) {
            CambiosRutaDetalleSheet(avisos: avisos, quorum: cambiosRuta.quorum,
                                    nombreLinea: { $0.routeId == ruta.id ? ruta.lineaConLetra : "" })
        }
        .accessibilityAction(.escape) {
            if consultaCalle != nil { volverAlRecorrido() } else { finalizar() }
        }
    }

    /// La pantalla sigue el avance con el teléfono a la vista: se mantiene
    /// encendida mientras está visible y en primer plano, y los avisos de
    /// cambios de ruta solo conservan su conexión en ese mismo caso.
    private var mantenerEncendida: Bool {
        mapaActivo && !llego && (mostrarUsuario || (viewModel.modoDemo && !viewModel.demoPausada))
    }

    private func actualizarServicios() {
        let activa = pantallaVisible && scenePhase == .active
        UIApplication.shared.isIdleTimerDisabled = mantenerEncendida
        if activa { cambiosRuta.start() } else { cambiosRuta.stop() }
    }

    /// Avisos que tocan el recorrido de esta línea. Se calculan al cambiar los
    /// avisos, no en cada lectura del GPS.
    private func actualizarCambios(_ alertas: [RouteChangeAlert]) {
        let recorrido = viewModel.shape
        let feed = recorridoFeed ?? recorrido
        var afectan: [RouteChangeAlert] = []
        var enMapa: [CambioRutaEnMapa] = []
        for aviso in alertas {
            let misma = aviso.routeId == ruta.id
            let tramo = misma ? TramoCambioRuta.coordenadas(de: aviso, en: feed) : nil
            guard TramoCambioRuta.afecta(aviso, tramo: tramo, recorrido: recorrido, mismaRuta: misma) else { continue }
            afectan.append(aviso)
            enMapa.append(CambioRutaEnMapa(aviso: aviso, tramo: tramo ?? [], calleNueva: aviso.calleNueva))
        }
        if afectan.isEmpty { mostrarCambios = false }
        avisos = afectan
        cambiosEnMapa = enMapa
    }

    private func volverAlRecorrido(_ modo: EncuadreNavegacion = .seguir) {
        consultaCalle = nil
        encuadre = modo
    }

    private func finalizar() {
        if viewModel.viajeEnCurso {
            confirmandoFinalizar = true
        } else if viewModel.enVistaPrevia || (llego && viewModel.usaGPS) {
            onFinish()
        } else {
            volverAlRecorrido()
            viewModel.volverAlInicio()
        }
    }

    private func iniciarSimulacion() {
        AppHaptics.selection()
        encuadre = .seguir
        viewModel.iniciarDemo()
    }

    // MARK: - Cabecera
    private var modoVisible: String {
        if viewModel.enVistaPrevia { return L.t("Vista previa", "Preview") }
        if viewModel.modoDemo { return L.t("Simulación", "Simulation") }
        return L.t("Viaje con GPS", "GPS trip")
    }

    private var cabecera: some View {
        HStack(alignment: .top, spacing: 10) {
            tarjetaLinea
            Spacer(minLength: 0)
            if viewModel.viajeEnCurso {
                botonFinalizar
            } else {
                Button(action: finalizar) {
                    Image(systemName: viewModel.enVistaPrevia ? "xmark" : "chevron.backward")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Color.onSurface)
                        .frame(minWidth: 44, minHeight: 44)
                        .background(.regularMaterial, in: Circle())
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(viewModel.enVistaPrevia
                                    ? L.t("Cerrar", "Close")
                                    : L.t("Volver a la vista previa", "Back to preview"))
            }
        }
    }

    private var tarjetaLinea: some View {
        HStack(spacing: 10) {
            Group {
                if identificacion.letra.isEmpty {
                    Image(systemName: "bus.fill")
                        .font(.headline)
                } else {
                    Text(identificacion.letra)
                        .font(.system(.headline, design: .rounded).weight(.bold))
                }
            }
            .foregroundStyle(ruta.colorLinea.textoContrastante(esquema: colorScheme))
            .padding(.horizontal, 8)
            .frame(minWidth: 36, minHeight: 36)
            .background(ruta.colorLinea, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(L.t("Línea ", "Line ") + identificacion.codigo)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.onSurface)
                Text(modoVisible)
                    .font(.caption)
                    .foregroundStyle(Color.onSurfaceVariant)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .frame(minHeight: 44)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L.t("Línea ", "Line ") + ruta.lineaConLetra + ". " + ruta.empresa)
        .accessibilityValue(modoVisible)
        .accessibilityAddTraits(.isHeader)
    }

    private var botonFinalizar: some View {
        Button(role: .destructive) {
            finalizar()
        } label: {
            ViewThatFits(in: .horizontal) {
                Text(L.t("Finalizar", "End")).fixedSize()
                Image(systemName: "stop.fill")
            }
                .accessibilityLabel(L.t("Finalizar", "End"))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color(light: "#FFFFFF", dark: "#3B0007"))
                .padding(.horizontal, 16)
                .frame(minWidth: 44, minHeight: 44)
                .background(Color.appError, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .confirmationDialog(L.t("¿Finalizar la navegación?", "End navigation?"),
                            isPresented: $confirmandoFinalizar, titleVisibility: .visible) {
            Button(L.t("Finalizar", "End"), role: .destructive) { onFinish() }
            Button(L.t("Seguir navegando", "Keep navigating"), role: .cancel) {}
        } message: {
            Text(L.t("Dejaremos de seguir tu avance en esta línea.",
                     "We'll stop following your progress on this line."))
        }
    }

    // MARK: - Controles del mapa
    private var controlesMapa: some View {
        HStack(spacing: 10) {
            Button {
                buscandoCalle = true
            } label: {
                ViewThatFits(in: .horizontal) {
                    Label(L.t("Buscar calle", "Find street"), systemImage: "magnifyingglass").fixedSize()
                    Image(systemName: "magnifyingglass")
                }
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 14)
                .frame(minWidth: 48, minHeight: 48)
                .background(.regularMaterial, in: Capsule())
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .foregroundStyle(Color.onSurface)
            .accessibilityLabel(L.t("Buscar calle", "Find street"))
            Spacer(minLength: 0)
            botonesEncuadre.fixedSize()
        }
    }

    private var botonesEncuadre: some View {
        HStack(spacing: 0) {
            Button {
                volverAlRecorrido(.recorrido)
            } label: {
                Image(systemName: "point.topleft.down.curvedto.point.bottomright.up")
                    .foregroundStyle(encuadre == .recorrido ? acento : Color.onSurface)
                    .frame(minWidth: 48, minHeight: 48)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(L.t("Ver recorrido completo", "Show entire route"))
            .accessibilityAddTraits(encuadre == .recorrido ? .isSelected : [])

            Divider().frame(height: 26)

            Button {
                volverAlRecorrido()
            } label: {
                Image(systemName: mostrarUsuario ? "location.fill" : "bus.fill")
                    .foregroundStyle(encuadre == .seguir ? acento : Color.onSurface)
                    .frame(minWidth: 48, minHeight: 48)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(mostrarUsuario ? L.t("Seguir mi ubicación", "Follow my location")
                                : viewModel.modoDemo ? L.t("Seguir al micro", "Follow the bus")
                                : L.t("Ver inicio del recorrido", "Show route start"))
            .accessibilityAddTraits(encuadre == .seguir ? .isSelected : [])
        }
        .font(.body.weight(.semibold))
        .buttonStyle(.plain)
        .background(.regularMaterial, in: Capsule())
    }

    // MARK: - Panel inferior
    private var contenidoPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Instrucción principal según estado
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: iconoEstado)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(colorEstado)
                    .frame(minWidth: 44, minHeight: 44)
                    .background(colorEstado.opacity(0.14), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 3) {
                    Text(instruccion)
                        .font(.headline)
                        .foregroundStyle(Color.onSurface)
                    Text(subtitulo)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(instruccion)
            .accessibilityValue(subtitulo)

            switch viewModel.estado {
            case .vistaPrevia:
                filaDestino
                resumen
                VStack(spacing: 8) {
                    Button {
                        AppHaptics.selection()
                        encuadre = .seguir
                        viewModel.iniciarGPS()
                    } label: {
                        Label(L.t("Iniciar con GPS", "Start with GPS"), systemImage: "location.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(BotonTracking())
                    .accessibilityHint(L.t("Sigue tu ubicación durante el viaje.", "Follow your location during the trip."))
                    botonSimular
                }
            case .sinPermiso:
                Button {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                } label: {
                    Label(L.t("Abrir Ajustes", "Open Settings"), systemImage: "gear")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(BotonTracking())
                botonSimular
            case .sinRecorrido:
                EmptyView()
            default:
                if viewModel.modoDemo {
                    reproductor
                    resumen
                    filaDestino
                } else {
                    filaDestino
                    avance
                    datos
                }
            }

            if !avisos.isEmpty {
                AvisoCambioRutaFila(avisos: avisos) { mostrarCambios = true }
            }
        }
        .padding(16)
    }

    private var botonSimular: some View {
        Button(action: iniciarSimulacion) {
            Label(L.t("Simular recorrido", "Simulate route"), systemImage: "play.fill")
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(BotonTracking(estilo: .tonal))
        .accessibilityHint(L.t("Recorre la línea desde el inicio sin usar tu ubicación.",
                               "Preview the line from the start without using your location."))
    }

    private var resumen: some View {
        var partes: [String] = []
        if viewModel.modoDemo {
            partes.append((Double(porcentaje) / 100).formatted(.percent.locale(FormatoFecha.localeActivo)))
        } else if ruta.duracionMin > 0 {
            partes.append(L.f("{0} min", "{0} min", ["\(viewModel.minutosRestantes)"]))
        }
        partes.append(viewModel.distanciaRestanteTexto)
        if !viewModel.paradas.isEmpty {
            partes.append(viewModel.paraderosRestantes == 1
                          ? L.t("1 paradero", "1 stop")
                          : L.f("{0} paraderos", "{0} stops", ["\(viewModel.paraderosRestantes)"]))
        }
        return Text(partes.joined(separator: "  ·  "))
            .font(.subheadline)
            .monospacedDigit()
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity)
            .multilineTextAlignment(.center)
    }

    // MARK: - Reproducción de la simulación
    private var reproductor: some View {
        VStack(spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text(viewModel.demoPausada ? L.t("Simulación en pausa", "Simulation paused")
                     : L.t("Tiempo de simulación restante", "Simulation time left"))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 6)
                let tiempo = Duration.seconds(viewModel.segundosDemoRestantes)
                Text(tiempo.formatted(.time(pattern: tiempo >= .seconds(3600) ? .hourMinuteSecond : .minuteSecond)))
                    .fixedSize()
                    .fontWeight(.semibold)
                    .monospacedDigit()
            }
            .font(.caption)
            .accessibilityElement(children: .combine)

            Slider(value: Binding(get: { viewModel.progresoViaje }, set: { avance in
                encuadre = .seguir
                viewModel.buscarEnDemo(avance)
            }), in: 0...1, onEditingChanged: viewModel.ajustarDemo)
            .tint(acento)
            .frame(minHeight: 44)
            .accessibilityLabel(L.t("Avance de la simulación", "Simulation progress"))
            .accessibilityValue(L.f("{0} por ciento", "{0} percent", ["\(porcentaje)"]))

            HStack(spacing: 12) {
                Button(action: iniciarSimulacion) {
                    Image(systemName: "arrow.counterclockwise")
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(L.t("Reiniciar simulación", "Restart simulation"))
                Spacer(minLength: 0)
                Button {
                    AppHaptics.selection()
                    viewModel.alternarPausa()
                } label: {
                    Image(systemName: viewModel.demoPausada ? "play.fill" : "pause.fill")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(Color.onPrimaryFill)
                        .frame(minWidth: 50, minHeight: 50)
                        .background(Color.primaryFill, in: Circle())
                        .contentShape(Circle())
                }
                .accessibilityLabel(viewModel.demoPausada
                                    ? L.t("Reanudar simulación", "Resume simulation")
                                    : L.t("Pausar simulación", "Pause simulation"))
                Spacer(minLength: 0)
                menuVelocidad
            }
            .foregroundStyle(acento)
            .font(.body.weight(.semibold))
            .buttonStyle(.plain)
        }
    }

    private var menuVelocidad: some View {
        Menu {
            Picker(L.t("Velocidad de la simulación", "Simulation speed"), selection: $viewModel.velocidadDemo) {
                ForEach(NavegacionRutaViewModel.Velocidad.allCases, id: \.self) { velocidad in
                    Text(velocidad == .normal ? L.t("1× · Ritmo estimado", "1× · Estimated pace") : velocidad.texto)
                        .tag(velocidad)
                }
            }
        } label: {
            HStack(spacing: 4) {
                Text(viewModel.velocidadDemo.texto)
                    .monospacedDigit()
                Image(systemName: "chevron.down").font(.caption.weight(.semibold))
            }
            .padding(.horizontal, 10)
            .frame(minWidth: 56, minHeight: 44)
            .background(acento.opacity(0.12), in: Capsule())
            .contentShape(Capsule())
        }
        .accessibilityLabel(L.t("Velocidad de la simulación", "Simulation speed"))
        .accessibilityValue(viewModel.velocidadDemo.texto)
        .onChange(of: viewModel.velocidadDemo) { _, _ in AppHaptics.selection() }
    }

    /// Paradero donde la persona baja; tocarlo permite elegir otro.
    private var filaDestino: some View {
        Button {
            eligiendoParadero = true
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "flag.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(acento)
                    .frame(width: 22)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(viewModel.destino == nil ? L.t("Bajada al final de la línea", "Get off at the end of the line")
                         : L.t("Bajas en", "You get off at"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(viewModel.nombreDestino)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.onSurface)
                    if dynamicTypeSize.isAccessibilitySize {
                        Text(ruta.costo).font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                if !dynamicTypeSize.isAccessibilitySize {
                    Text(ruta.costo)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(minHeight: 52)
            .background(Color(uiColor: .quaternarySystemFill),
                        in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L.t("Bajas en", "You get off at") + " " + viewModel.nombreDestino)
        .accessibilityValue(L.t("Pasaje ", "Fare ") + ruta.costo)
        .accessibilityHint(L.t("Abre la lista de paraderos para elegir dónde bajar.",
                               "Opens the stop list to choose where to get off."))
    }

    private var avance: some View {
        VStack(alignment: .leading, spacing: 6) {
            ProgressView(value: viewModel.progresoViaje)
                .tint(acento)
            HStack(alignment: .firstTextBaseline) {
                Text(L.t("Avance de tu viaje · tiempos estimados", "Trip progress · estimated times"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                Text(Double(porcentaje) / 100, format: .percent.precision(.fractionLength(0)))
                    .font(.caption.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(Color.onSurface)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L.t("Avance de tu viaje, tiempos estimados", "Trip progress, estimated times"))
        .accessibilityValue(L.f("{0} por ciento", "{0} percent", ["\(porcentaje)"]))
    }

    private var porcentaje: Int { Int((viewModel.progresoViaje * 100).rounded(.down)) }

    private var datos: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), alignment: .leading),
                                 count: dynamicTypeSize.isAccessibilitySize ? 1 : 3),
                  alignment: .leading, spacing: 12) {
            dato(icono: "clock",
                 valor: viewModel.posicion == nil || ruta.duracionMin <= 0
                    ? "—" : "~" + L.f("{0} min", "{0} min", ["\(viewModel.minutosRestantes)"]),
                 etiqueta: L.t("Restante", "Remaining"))
            dato(icono: "point.topleft.down.curvedto.point.bottomright.up",
                 valor: viewModel.distanciaRestanteTexto, etiqueta: L.t("Por recorrer", "To go"))
            dato(icono: "mappin.and.ellipse",
                 valor: "\(viewModel.paraderosRestantes)", etiqueta: L.t("Paraderos", "Stops"))
        }
    }

    private func dato(icono: String, valor: String, etiqueta: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(valor)
                .font(.title3.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(Color.onSurface)
            Label(etiqueta, systemImage: icono)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(etiqueta)
        .accessibilityValue(valor == "—" ? L.t("No disponible", "Unavailable") : valor)
    }

    // MARK: - Estado → UI
    /// Excluye metros variables para no interrumpir la lectura en cada actualización GPS.
    private var faseAccesible: String {
        switch viewModel.estado {
        case .vistaPrevia: return "inicio"
        case .enSalida: return "salida"
        case .esperandoGPS: return "gps"
        case .sinRecorrido: return "sinRecorrido"
        case .sinPermiso: return "permiso"
        case .enRuta: return "ruta"
        case .fueraDeRuta: return "fuera"
        case .cercaDestino: return "cerca"
        case .destinoPasado: return "pasado"
        case .finalizado: return "final"
        }
    }
    private var iconoEstado: String {
        switch viewModel.estado {
        case .vistaPrevia, .enSalida: return "bus.fill"
        case .sinRecorrido: return "map"
        case .esperandoGPS:  return "antenna.radiowaves.left.and.right"
        case .sinPermiso:    return "location.slash"
        case .enRuta:        return "bus.fill"
        case .fueraDeRuta:   return "exclamationmark.triangle.fill"
        case .cercaDestino:  return "bell.badge.fill"
        case .destinoPasado: return "arrow.uturn.backward"
        case .finalizado:    return "checkmark.circle.fill"
        }
    }

    /// Tonos con contraste suficiente en claro y oscuro; el icono acompaña al color.
    private var colorEstado: Color {
        switch viewModel.estado {
        case .esperandoGPS:  return Color(uiColor: .secondaryLabel)
        case .sinPermiso:    return .appError
        case .vistaPrevia, .enSalida, .enRuta: return acento
        case .sinRecorrido, .fueraDeRuta, .destinoPasado:
            return Color(light: "#B4470B", dark: "#FFA466")
        case .cercaDestino:  return Color(light: "#7A5C00", dark: "#FFD54F")
        case .finalizado:    return Color(light: "#1F6F45", dark: "#81DCA6")
        }
    }

    private var instruccion: String {
        switch viewModel.estado {
        case .vistaPrevia:
            return L.t("Inicio del recorrido", "Route start")
        case .enSalida:
            return viewModel.demoPausada
                ? L.t("Inicio del recorrido", "Route start")
                : L.f("Salida en {0} s", "Departing in {0} s", [String(viewModel.segundosParaSalir)])
        case .sinRecorrido:
            return L.t("Recorrido no disponible", "Route unavailable")
        case .esperandoGPS:
            return viewModel.referenciaGPS == nil
                ? L.t("Buscando señal GPS…", "Finding GPS signal…")
                : L.t("Afinando tu ubicación…", "Refining your location…")
        case .sinPermiso:
            return viewModel.precisionReducida
                ? L.t("Activa la ubicación precisa", "Turn on Precise Location")
                : L.t("Activa la ubicación para navegar", "Enable location to navigate")
        case .enRuta:
            return viewModel.paraderoSiguiente != nil
                ? L.t("Próximo paradero", "Next stop")
                : L.t("Continúa por el recorrido", "Continue along the route")
        case .fueraDeRuta(let metros):
            return viewModel.haEntradoEnRuta
                ? L.f("Fuera del recorrido · {0} m", "Off route · {0} m", ["\(Int(metros))"])
                : L.t("Acércate a un paradero", "Head to a stop")
        case .cercaDestino:
            return L.t("Prepárate para bajar", "Get ready to get off")
        case .destinoPasado:
            return L.t("Ya pasaste tu paradero", "You passed your stop")
        case .finalizado:
            return viewModel.destino == nil
                ? L.t("Llegaste al final de la línea", "You reached the end of the line")
                : L.t("Llegaste a tu paradero", "You reached your stop")
        }
    }

    private var subtitulo: String {
        switch viewModel.estado {
        case .vistaPrevia, .enSalida:
            return ruta.paradaInicioVisible
        case .sinRecorrido:
            return L.t("Esta línea no tiene un trazado válido para navegar.", "This line has no valid route geometry.")
        case .esperandoGPS:
            return L.t("Usaremos tu ubicación para mostrar tu avance.", "Your location will show your progress.")
        case .sinPermiso:
            return L.t("Permite el acceso a tu ubicación en Ajustes.", "Allow location access in Settings.")
        case .enRuta:
            let nombre = viewModel.paraderoSiguiente?.nombreVisible ?? viewModel.nombreDestino
            return nombre + (viewModel.distanciaProximoParaderoTexto.map { " · " + $0 } ?? "")
        case .fueraDeRuta:
            guard let paradero = viewModel.paraderoCercano, let metros = viewModel.distanciaParaderoM else {
                return L.t("Busca un paradero de la línea ", "Look for a stop on line ") + ruta.linea
            }
            let distancia = metros >= 1000 ? FormatoNumero.decimal(metros / 1000) + " km" : "\(Int(metros)) m"
            return paradero.nombreVisible + " · " + distancia + L.t(" en línea recta", " straight-line distance")
        case .cercaDestino:
            return viewModel.nombreDestino + " · " + viewModel.distanciaRestanteTexto
        case .destinoPasado:
            return L.t("Baja en el siguiente o elige otro paradero.", "Get off at the next one or choose another stop.")
        case .finalizado:
            return viewModel.nombreDestino
        }
    }

    // MARK: - Alerta de llegada
    private var alertaLlegada: some View {
        ZStack {
            Color.black.opacity(0.35)
                .ignoresSafeArea()
                .accessibilityHidden(true)

            ViewThatFits(in: .vertical) {
                contenidoLlegada
                ScrollView { contenidoLlegada }
            }
            .frame(maxWidth: 340)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .padding(24)
            // Modal para VoiceOver: el mapa de UIKit queda fuera de su alcance.
            .accessibilityElement(children: .contain)
            .accessibilityAddTraits(.isModal)
        }
    }

    private var tituloLlegada: String {
        if viewModel.modoDemo { return L.t("Fin de la simulación", "Simulation complete") }
        return viewModel.destino == nil
            ? L.t("Fin del recorrido", "End of the route")
            : L.t("Llegaste a tu paradero", "You reached your stop")
    }

    private var contenidoLlegada: some View {
        VStack(spacing: 14) {
            Image(systemName: "checkmark.circle.fill")
                .font(.largeTitle)
                .imageScale(.large)
                .foregroundStyle(Color(light: "#1F6F45", dark: "#81DCA6"))
                .symbolEffect(.bounce, value: reducirMovimiento ? false : llego)
                .accessibilityHidden(true)
            Text(tituloLlegada)
                .font(.title2.weight(.semibold))
                .foregroundStyle(Color.onSurface)
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            Text((viewModel.modoDemo ? "" : L.t("Llegaste a ", "You arrived at ")) + viewModel.nombreDestino)
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .accessibilityFocused($enfocarLlegada)

            Button(action: finalizar) {
                Text(viewModel.modoDemo ? L.t("Volver a la vista previa", "Back to preview") : L.t("Terminar", "Done"))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(BotonTracking())

            if viewModel.modoDemo {
                Button(action: iniciarSimulacion) {
                    Label(L.t("Repetir simulación", "Replay simulation"), systemImage: "arrow.counterclockwise")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(BotonTracking(estilo: .tonal))
            }
            if let destino = viewModel.destino, destino.fraccion < 1 {
                Button {
                    viewModel.elegirDestino(nil)
                } label: {
                    Text(L.t("Seguir en esta línea", "Stay on this line"))
                        .font(.body.weight(.medium))
                        .foregroundStyle(acento)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(24)
    }
}

// MARK: - Paradero de bajada
/// Lista de paraderos en orden de viaje para elegir dónde bajar.
private struct SelectorParaderoBajada: View {
    @ObservedObject var viewModel: NavegacionRutaViewModel
    let linea: String
    let finalDeLinea: String
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @State private var busqueda = ""

    private var acento: Color { colorScheme == .dark ? .primaryFixed : .appPrimary }

    private var resultados: [NavegacionRutaViewModel.ParadaEnRuta] {
        let texto = busqueda.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !texto.isEmpty else { return viewModel.paradas }
        return viewModel.paradas.filter { $0.paradero.nombreVisible.localizedStandardContains(texto) }
    }

    var body: some View {
        NavigationStack {
            List {
                if busqueda.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Section {
                        fila(titulo: finalDeLinea, detalle: L.t("Final de la línea", "End of the line"),
                             elegida: viewModel.destino == nil, pasada: false) {
                            viewModel.elegirDestino(nil)
                        }
                    }
                }
                Section {
                    if viewModel.paradas.isEmpty {
                        Text(viewModel.preparandoParaderos
                             ? L.t("Cargando paraderos…", "Loading stops…")
                             : L.t("Esta línea no tiene paraderos sobre su recorrido.",
                                   "This line has no stops along its route."))
                            .foregroundStyle(.secondary)
                    } else if resultados.isEmpty {
                        Text(L.t("Ningún paradero coincide con la búsqueda.", "No stops match your search."))
                            .foregroundStyle(.secondary)
                    }
                    ForEach(resultados) { parada in
                        let pasada = viewModel.yaPaso(parada)
                        let inicio = parada.fraccion == 0
                        fila(titulo: parada.paradero.nombreVisible,
                             detalle: inicio ? L.t("Inicio del recorrido", "Route start")
                                : pasada ? L.t("Ya pasaste este paradero", "You already passed this stop") : nil,
                             elegida: viewModel.destino?.id == parada.id, pasada: pasada || inicio) {
                            viewModel.elegirDestino(parada)
                        }
                    }
                } header: {
                    Text(L.t("En orden de viaje", "In travel order"))
                }
            }
            .searchable(text: $busqueda, prompt: L.t("Buscar paradero", "Search stops"))
            .navigationTitle(L.t("¿Dónde bajas?", "Where do you get off?"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(L.t("Cerrar", "Close")) { dismiss() }
                }
            }
        }
        .tint(Color.appAccent)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .seguirTemaForzado()
    }

    private func fila(titulo: String, detalle: String?, elegida: Bool, pasada: Bool,
                      accion: @escaping () -> Void) -> some View {
        Button {
            AppHaptics.selection()
            accion()
            dismiss()
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(titulo)
                        .foregroundStyle(pasada ? Color(uiColor: .secondaryLabel) : Color.onSurface)
                    if let detalle {
                        Text(detalle)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                if elegida {
                    Image(systemName: "checkmark")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(acento)
                        .accessibilityHidden(true)
                }
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(pasada)
        .accessibilityAddTraits(elegida ? .isSelected : [])
    }
}


#Preview {
    NavegacionRutaView(
        ruta: RutaOpcion(
            id: "17350695", linea: "C-01", empresa: "Nuevos Girasoles",
            recorrido: "Av. Miguel Grau (ramal circular)",
            frecuenciaMin: 4, duracionMin: 77, costo: "S/ 2.50",
            numParaderos: 247, distanciaKm: 21.3, colorLinea: Color(hex: "#00CC00"),
            shape: [], paraderos: [],
            paradaInicio: "Av. Miguel Grau", paradaFin: "Av. Miguel Grau"
        ),
        locationService: LocationService(),
        onFinish: {}
    )
}
