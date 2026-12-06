//
//  SeguridadZonas.swift
//  RutaUTP
//
//  Mapa de paraderos y lugares de ayuda cercanos.
//  
//  Estaba dentro de `SeguridadView.swift`.

import SwiftUI
import MapKit
import CoreLocation
// MARK: - Acceso al mapa de paraderos
struct AccesoParaderos: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .title2) private var tamanoIcono = 28
    private var acento: Color { colorScheme == .dark ? .primaryFixed : .appPrimary }

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 14))
            : AnyLayout(HStackLayout(spacing: 16))
        layout {
            Image(systemName: "map")
                .font(.system(size: min(tamanoIcono, 36), weight: .medium))
                .foregroundStyle(acento)
                .frame(width: 56, height: 56)
                .background(Color(uiColor: .tertiarySystemGroupedBackground), in: Circle())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 6) {
                Text(L.t("Explorar paraderos", "Explore stops"))
                    .font(.headline.weight(.semibold))
                    .foregroundStyle(.primary)
                Text(L.t("Encuentra tu próxima parada", "Find your next stop"))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            if !dynamicTypeSize.isAccessibilitySize {
                Image(systemName: "chevron.right")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(acento)
                    .accessibilityHidden(true)
            }
        }
        .multilineTextAlignment(.leading)
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(uiColor: .secondarySystemGroupedBackground),
                    in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

enum CategoriaAyudaCercana: String, CaseIterable, Identifiable {
    case comisarias, salud, bomberos
    var id: String { rawValue }
    var titulo: String {
        switch self {
        case .comisarias: return L.t("Comisarías", "Police stations")
        case .salud: return L.t("Salud", "Healthcare")
        case .bomberos: return L.t("Bomberos", "Fire stations")
        }
    }
    var icono: String {
        switch self {
        case .comisarias: return "shield.lefthalf.filled"
        case .salud: return "cross.case"
        case .bomberos: return "flame"
        }
    }
    var filtro: MKPointOfInterestFilter {
        switch self {
        case .comisarias: return MKPointOfInterestFilter(including: [.police])
        case .salud: return MKPointOfInterestFilter(including: [.hospital])
        case .bomberos: return MKPointOfInterestFilter(including: [.fireStation])
        }
    }

    // En Trujillo, la consulta por categoría `.fireStation` no devuelve nada
    // (MKError.placemarkNotFound a 5 y 15 km, comprobado el 15/11/2026), pero
    // la búsqueda por texto «bomberos» sí encuentra las compañías; algunas,
    // como Salvadora Trujillo 26, no tienen categoría asignada en Apple Maps.

    /// Comisarías y salud usan la búsqueda por categoría; bomberos, por texto.
    var buscaPorCategoria: Bool { self != .bomberos }

    /// Los puntos de Apple de la misma categoría se ocultan: cada lugar
    /// aparece una sola vez, como burbuja que se puede tocar.
    var puntosDelMapa: PointOfInterestCategories {
        switch self {
        case .comisarias: return .excluding([.police])
        case .salud: return .excluding([.hospital])
        case .bomberos: return .excluding([.fireStation])
        }
    }

    /// Consultas de texto: sin filtro (compañías sin categoría) y con el
    /// filtro de estación de bomberos (las que Apple sí clasifica).
    var consultasTexto: [(texto: String, filtro: MKPointOfInterestFilter?)] {
        guard self == .bomberos else { return [] }
        return [("bomberos", nil), ("bomberos", filtro)]
    }

    /// Hay muchas menos compañías de bomberos que comisarías o centros de salud.
    var radioMetros: CLLocationDistance { self == .bomberos ? 20_000 : 5_000 }

    /// La búsqueda por texto también trae tiendas de extintores; alguna incluso
    /// figura como estación de bomberos.
    func admite(_ item: MKMapItem) -> Bool {
        guard self == .bomberos else { return true }
        let nombre = (item.name ?? "").folding(options: [.caseInsensitive, .diacriticInsensitive],
                                                locale: Locale(identifier: "es"))
        if nombre.contains("extint") { return false }
        return nombre.contains("bomber") || item.pointOfInterestCategory == .fireStation
    }
    /// Pista de VoiceOver del acceso en «Cerca de ti».
    var pista: String {
        switch self {
        case .comisarias: return L.t("Muestra las comisarías más cercanas en un mapa", "Shows the nearest police stations on a map")
        case .salud: return L.t("Muestra hospitales y centros de salud cercanos en un mapa", "Shows nearby hospitals and health centers on a map")
        case .bomberos: return L.t("Muestra las compañías de bomberos más cercanas en un mapa", "Shows the nearest fire stations on a map")
        }
    }
}

/// Comisarías, salud o bomberos en un mapa a pantalla completa.
///
/// Búsqueda real de MapKit. El GPS es el mismo servicio compartido de la app;
/// si no hay permiso/fix, se identifica expresamente la referencia utilizada.
/// Cada lugar es una burbuja del mapa: al tocarla, su ficha aparece arriba con
/// «Ir a esta zona». La flecha centra el mapa en la persona a media distancia.
struct AyudaCercanaMapa: View {
    let categoria: CategoriaAyudaCercana
    let locationService: LocationServiceProtocol
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @EnvironmentObject private var router: AppRouter
    @Environment(\.accessibilityReduceMotion) private var reducirMovimiento
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .footnote) private var ladoCierre: CGFloat = 30
    /// VoiceOver: la burbuja se elige en el mapa, que se lee al final; sin
    /// mover el foco, la ficha aparecería arriba sin anunciarse.
    @AccessibilityFocusState(for: .voiceOver) private var fichaEnfocada: Bool
    @State private var resultados: [MKMapItem] = []
    @State private var indiceSeleccionado: Int?
    @State private var buscando = true
    @State private var error: String?
    @State private var revision = 0
    @State private var usaUbicacion = false
    @State private var centro = TransporteApp.referenciaInicio
    @State private var busqueda: MKLocalSearch?
    @State private var camara: MapCameraPosition = .region(MKCoordinateRegion(
        center: TransporteApp.referenciaInicio,
        span: MKCoordinateSpan(latitudeDelta: 0.08, longitudeDelta: 0.08)))
    /// Cámara a la vista: tocar una burbuja la centra sin acercar ni alejar.
    @State private var camaraVisible: MapCamera?
    @State private var tareaUbicacion: Task<Void, Never>?
    @State private var avisoUbicacion: String?
    @State private var altoPantalla: CGFloat = 0

    /// Media distancia: el doble que el Mapa al centrar en la persona
    /// (`MapaViewModel.regionDePersona`, 1,2 km). Se ve dónde estás y, a la
    /// vez, varias burbujas alrededor.
    static let distanciaMedia: CLLocationDistance = 2_500

    private static func region(en centro: CLLocationCoordinate2D,
                               metros: CLLocationDistance) -> MKCoordinateRegion {
        MKCoordinateRegion(center: centro, latitudinalMeters: metros, longitudinalMeters: metros)
    }

    private var referencia: String {
        if usaUbicacion { return L.t("Cerca de tu ubicación", "Near your location") }
        if TransporteApp.busesUTPActivos { return L.t("Desde el campus UTP", "From the UTP campus") }
        return TransporteApp.sedeVisible == nil
            ? L.t("Desde el centro", "From downtown")
            : L.t("Desde tu sede", "From your workplace")
    }

    private var lugarSeleccionado: MKMapItem? {
        guard let indiceSeleccionado, resultados.indices.contains(indiceSeleccionado) else { return nil }
        return resultados[indiceSeleccionado]
    }

    /// Con letra de accesibilidad, los datos se desplazan dentro de la ficha
    /// para que el mapa no quede tapado.
    private var limiteDatos: CGFloat { max(160, altoPantalla * 0.32) }

    /// La ficha baja entera desde arriba, sin fundido, como la del micro en el
    /// Mapa. Con Reducir movimiento solo se funde.
    private var transicionFicha: AnyTransition {
        reducirMovimiento ? .opacity : .move(edge: .top)
    }

    var body: some View {
        Map(position: $camara, selection: $indiceSeleccionado) {
            // El punto azul se ve siempre que haya permiso, también si la
            // búsqueda tuvo que usar otra referencia.
            UserAnnotation()
            ForEach(Array(resultados.enumerated()), id: \.offset) { indice, item in
                Marker(item.name ?? categoria.titulo, systemImage: categoria.icono,
                       coordinate: item.placemark.coordinate)
                    .tint(Color.appAccent)
                    .tag(indice)
            }
        }
        .mapStyle(.standard(pointsOfInterest: categoria.puntosDelMapa))
        .mapControls { MapCompass() }
        .onMapCameraChange(frequency: .onEnd) { camaraVisible = $0.camera }
        // VoiceOver: la cabecera, la ficha y la flecha van antes que las
        // burbujas del mapa, que ocupa toda la pantalla.
        .accessibilitySortPriority(-1)
        .safeAreaInset(edge: .top, spacing: 0) { parteSuperior }
        .overlay(alignment: .bottomTrailing) {
            BotonMiUbicacion(tieneUbicacion: usaUbicacion) { centrarEnMi() }
                .padding(.trailing, 16)
                .padding(.bottom, 16)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { altoPantalla = $0 }
        // Pantalla completa: el gesto de escape de VoiceOver cierra la ficha
        // y, sin ficha, vuelve a Seguridad.
        .accessibilityAction(.escape) {
            if indiceSeleccionado != nil { indiceSeleccionado = nil } else { dismiss() }
        }
        .tint(Color.appAccent)
        .seguirTemaForzado()
        .task(id: revision) { await cargar() }
        .onChange(of: indiceSeleccionado) { _, indice in
            guard let indice, resultados.indices.contains(indice) else { return }
            AppHaptics.selection()
            centrar(resultados[indice])
        }
        .onDisappear {
            busqueda?.cancel()
            tareaUbicacion?.cancel()
        }
    }

    // MARK: - Arriba: cabecera, ficha y avisos

    private var parteSuperior: some View {
        VStack(alignment: .leading, spacing: 10) {
            cabecera
            if let lugar = lugarSeleccionado {
                fichaLugar(lugar)
                    // Resuelve la disposición antes de animarla: el contenido
                    // se mueve con la ficha en vez de colocarse por separado.
                    .geometryGroup()
                    // Baja por detrás de la cabecera, no por encima.
                    .zIndex(-1)
                    .transition(transicionFicha)
                    .task(id: indiceSeleccionado) {
                        fichaEnfocada = false
                        guard await FocoAccesible.esperar() else { return }
                        fichaEnfocada = true
                    }
            } else {
                estado
            }
            if let avisoUbicacion {
                avisoDeUbicacion(avisoUbicacion)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 8)
        .animation(reducirMovimiento ? nil : .easeInOut(duration: 0.25), value: indiceSeleccionado)
    }

    private var cabecera: some View {
        HStack(alignment: .top, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: categoria.icono)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Color.appAccent)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(categoria.titulo)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.onSurface)
                    Text(referencia)
                        .font(.caption)
                        .foregroundStyle(Color.onSurfaceVariant)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)

            Spacer(minLength: 0)

            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Color.onSurface)
                    .frame(minWidth: 44, minHeight: 44)
                    .background(.regularMaterial, in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L.t("Cerrar", "Close"))
        }
    }

    /// Sin ficha abierta: búsqueda en curso, error, sin resultados o la pista.
    @ViewBuilder
    private var estado: some View {
        if buscando {
            aviso {
                HStack(spacing: 10) {
                    ProgressView()
                    Text(L.t("Buscando lugares…", "Finding places…"))
                }
            }
        } else if let error {
            aviso {
                VStack(alignment: .leading, spacing: 8) {
                    Text(error)
                    botonReintentar
                }
            }
        } else if resultados.isEmpty {
            aviso {
                VStack(alignment: .leading, spacing: 8) {
                    Text(L.t("No encontramos lugares de esta categoría cerca de la referencia.",
                             "No places in this category were found near the reference location."))
                    botonReintentar
                }
            }
        } else {
            aviso {
                Label(L.t("Toca un lugar del mapa para ver sus datos",
                          "Tap a place on the map to see its details"),
                      systemImage: "hand.tap.fill")
            }
        }
    }

    private var botonReintentar: some View {
        Button(L.t("Reintentar", "Retry")) { revision += 1 }
            .buttonStyle(.bordered)
            .controlSize(.large)
    }

    private func avisoDeUbicacion(_ texto: String) -> some View {
        aviso {
            VStack(alignment: .leading, spacing: 8) {
                Label(texto, systemImage: "location.slash")
                if !locationService.authorizationStatus.isAuthorized {
                    Button(L.t("Abrir Ajustes", "Open Settings")) {
                        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                }
            }
        }
    }

    private func aviso<Contenido: View>(@ViewBuilder _ contenido: () -> Contenido) -> some View {
        contenido()
            .font(.subheadline)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    // MARK: - Ficha del lugar

    private func fichaLugar(_ item: MKMapItem) -> some View {
        let forma = RoundedRectangle(cornerRadius: 20, style: .continuous)
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 8) {
                if dynamicTypeSize.isAccessibilitySize {
                    ScrollView { datosLugar(item) }
                        .frame(height: limiteDatos)
                } else {
                    datosLugar(item)
                }
                botonCerrarFicha
            }
            Button { irALaZona(item) } label: {
                Label(L.t("Ir a esta zona", "Go to this area"),
                      systemImage: "arrow.triangle.turn.up.right.diamond.fill")
                    .font(.bodyMdMedium)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .foregroundStyle(Color.onPrimaryFill)
                    .background(Color.primaryFill, in: RoundedRectangle(cornerRadius: 16))
            }
            .buttonStyle(.plain)
        }
        .padding(14)
        // Mismo material que la ficha del micro: se lee sobre cualquier zona.
        .background {
            forma
                .fill(.regularMaterial)
                .shadow(color: .black.opacity(0.18), radius: 12, x: 0, y: 6)
        }
        .overlay {
            forma
                .strokeBorder(Color.outlineVariant.opacity(0.30), lineWidth: 0.5)
                .allowsHitTesting(false)
        }
        .accessibilityElement(children: .contain)
    }

    private func datosLugar(_ item: MKMapItem) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: categoria.icono)
                    .font(.bodySmMedium)
                    .frame(width: 32, height: 32)
                    .background(Color.primaryContainer, in: RoundedRectangle(cornerRadius: 10))
                    .foregroundStyle(Color.onPrimaryContainer)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(item.name ?? categoria.titulo)
                        .font(.bodyMdMedium).foregroundStyle(Color.onSurface)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityFocused($fichaEnfocada)
                    Text(distancia(item)).font(.bodyXs).foregroundStyle(Color.onSurfaceVariant)
                    // Misma regla que la guía del mapa: a un paso, mejor a pie.
                    // Solo desde la ubicación real, no desde la referencia.
                    if usaUbicacion,
                       CaminataDirecta.convieneCaminar(desde: centro, hasta: item.placemark.coordinate) {
                        Label(L.t("Puedes ir caminando", "You can walk there"), systemImage: "figure.walk")
                            .font(.bodyXsMedium)
                            .foregroundStyle(Color.appAccent)
                    }
                }
            }
            dato(direccion(item), icono: "mappin")
            if let telefono = textoDisponible(item.phoneNumber) {
                dato(telefono, icono: "phone")
            }
            if let sitio = textoDisponible(item.url?.host) {
                dato(sitio, icono: "globe")
            }
        }
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var botonCerrarFicha: some View {
        // El área táctil mide 44 pt; el margen negativo deja el círculo visible
        // alineado con el borde del contenido, como en la ficha del micro.
        let margen = max(0, (44 - ladoCierre) / 2)
        return Button { indiceSeleccionado = nil } label: {
            Image(systemName: "xmark")
                .font(.footnote.weight(.bold))
                .foregroundStyle(Color.onSurfaceVariant)
                .frame(width: ladoCierre, height: ladoCierre)
                .background(Color.surfaceContainerHighest, in: Circle())
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding([.top, .trailing], -margen)
        .accessibilityLabel(L.t("Cerrar ficha", "Close details"))
    }

    private func dato(_ texto: String, icono: String) -> some View {
        Label(texto, systemImage: icono)
            .font(.bodySm).foregroundStyle(Color.onSurfaceVariant)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func textoDisponible(_ valor: String?) -> String? {
        guard let texto = valor?.trimmingCharacters(in: .whitespacesAndNewlines), !texto.isEmpty else { return nil }
        return texto
    }

    private func direccion(_ item: MKMapItem) -> String {
        textoDisponible(item.placemark.title) ?? L.t("Dirección no disponible", "Address unavailable")
    }

    // MARK: - Cámara

    private func mover(a posicion: MapCameraPosition) {
        withAnimation(reducirMovimiento ? nil : .easeInOut(duration: 0.35)) {
            camara = posicion
        }
    }

    /// Lleva la burbuja tocada al centro sin acercar ni alejar, para que la
    /// ficha de arriba no la tape.
    private func centrar(_ item: MKMapItem) {
        let destino = item.placemark.coordinate
        if let camaraVisible {
            mover(a: .camera(MapCamera(centerCoordinate: destino, distance: camaraVisible.distance,
                                       heading: camaraVisible.heading, pitch: camaraVisible.pitch)))
        } else {
            mover(a: .region(Self.region(en: destino, metros: Self.distanciaMedia)))
        }
    }

    /// La flecha: centra en la persona a media distancia. Si los lugares se
    /// buscaron desde otra referencia, al llegar la ubicación se buscan otra
    /// vez alrededor de la persona.
    private func centrarEnMi() {
        guard tareaUbicacion == nil else { return }
        avisoUbicacion = nil
        tareaUbicacion = Task { @MainActor in
            let lectura = await UbicacionPuntual.obtener(desde: locationService)
            tareaUbicacion = nil
            guard !Task.isCancelled else { return }
            guard let lectura else {
                avisoUbicacion = locationService.authorizationStatus.isAuthorized
                    ? L.t("No recibimos señal GPS. Inténtalo de nuevo.", "No GPS signal received. Please try again.")
                    : L.t("Activa Ubicación en Ajustes para ver dónde estás.",
                          "Enable Location in Settings to see where you are.")
                return
            }
            if usaUbicacion {
                centro = lectura.coordinate
                mover(a: .region(Self.region(en: centro, metros: Self.distanciaMedia)))
            } else {
                revision += 1
            }
        }
    }

    // MARK: - Búsqueda

    @MainActor
    private func cargar() async {
        buscando = true
        error = nil
        indiceSeleccionado = nil
        resultados = []
        let ubicacion = await UbicacionPuntual.obtener(desde: locationService)
        guard !Task.isCancelled else { return }
        usaUbicacion = ubicacion != nil
        centro = ubicacion?.coordinate ?? TransporteApp.referenciaInicio
        // Cerca de la persona, a media distancia, mientras llegan los lugares.
        mover(a: .region(Self.region(en: centro, metros: Self.distanciaMedia)))
        defer { busqueda = nil; buscando = false }
        var encontrados: [MKMapItem] = []
        var falloRed = false
        if categoria.buscaPorCategoria {
            let request = MKLocalPointsOfInterestRequest(center: centro, radius: categoria.radioMetros)
            request.pointOfInterestFilter = categoria.filtro
            await ejecutar(MKLocalSearch(request: request), en: &encontrados, falloRed: &falloRed)
        }
        for consulta in categoria.consultasTexto {
            guard !Task.isCancelled else { return }
            let request = MKLocalSearch.Request()
            request.naturalLanguageQuery = consulta.texto
            request.region = MKCoordinateRegion(center: centro, latitudinalMeters: categoria.radioMetros * 2,
                                                longitudinalMeters: categoria.radioMetros * 2)
            request.resultTypes = .pointOfInterest
            request.pointOfInterestFilter = consulta.filtro
            await ejecutar(MKLocalSearch(request: request), en: &encontrados, falloRed: &falloRed)
        }
        guard !Task.isCancelled else { return }

        let origen = CLLocation(latitude: centro.latitude, longitude: centro.longitude)
        func metros(_ item: MKMapItem) -> CLLocationDistance {
            origen.distance(from: CLLocation(latitude: item.placemark.coordinate.latitude,
                                             longitude: item.placemark.coordinate.longitude))
        }
        var unicos: [MKMapItem] = []
        for item in encontrados where categoria.admite(item) && metros(item) <= categoria.radioMetros {
            // Las dos consultas de texto repiten lugares.
            let repetido = unicos.contains { otro in
                otro.name == item.name
                    || CLLocation(latitude: otro.placemark.coordinate.latitude,
                                  longitude: otro.placemark.coordinate.longitude)
                        .distance(from: CLLocation(latitude: item.placemark.coordinate.latitude,
                                                   longitude: item.placemark.coordinate.longitude)) < 60
            }
            if !repetido { unicos.append(item) }
        }
        resultados = unicos.sorted { metros($0) < metros($1) }
        // La burbuja más cercana siempre a la vista: si queda más allá de la
        // media distancia (pasa con bomberos), la cámara se abre lo justo sin
        // mover el centro. El 2,6 deja margen para la burbuja en el borde.
        if let cercano = resultados.first, metros(cercano) * 2.6 > Self.distanciaMedia {
            mover(a: .region(Self.region(en: centro, metros: metros(cercano) * 2.6)))
        }
        // Sin resultados no es un fallo de red: el aviso de arriba lo explica.
        if resultados.isEmpty && falloRed {
            self.error = ConectividadService.shared.estado == .sinConexion
                ? L.t("Sin conexión. Esta búsqueda usa Apple Maps y necesita internet.",
                      "No connection. This search uses Apple Maps and needs internet.")
                : L.t("No pudimos buscar el lugar. Revisa tu conexión.",
                      "Could not find the location. Check your connection.")
        }
    }

    /// Ejecuta una búsqueda cancelable al cerrar el mapa. MapKit lanza
    /// `placemarkNotFound` cuando no hay resultados: eso no es un fallo de red.
    @MainActor
    private func ejecutar(_ search: MKLocalSearch, en encontrados: inout [MKMapItem],
                          falloRed: inout Bool) async {
        busqueda = search
        do {
            encontrados += try await search.start().mapItems
        } catch {
            let fallo = error as NSError
            let sinResultados = fallo.domain == MKErrorDomain
                && fallo.code == Int(MKError.Code.placemarkNotFound.rawValue)
            if !sinResultados { falloRed = true }
        }
    }

    private func distancia(_ item: MKMapItem) -> String {
        let origen = CLLocation(latitude: centro.latitude, longitude: centro.longitude)
        let destino = CLLocation(latitude: item.placemark.coordinate.latitude,
                                 longitude: item.placemark.coordinate.longitude)
        let kilometros = FormatoNumero.decimal(origen.distance(from: destino) / 1_000)
        return usaUbicacion
            ? L.f("{0} km de ti · en línea recta", "{0} km from you · straight line", [kilometros])
            : L.f("{0} km de la referencia · en línea recta", "{0} km from the reference · straight line", [kilometros])
    }

    private func irALaZona(_ item: MKMapItem) {
        let coordenada = item.placemark.coordinate
        router.destinoPendiente = DestinoPendiente(titulo: item.name ?? categoria.titulo,
            lat: coordenada.latitude, lon: coordenada.longitude)
        dismiss()
        router.navigate(to: .mapaPrincipal)
    }
}

#Preview {
    SeguridadView().environmentObject(AppRouter())
}
