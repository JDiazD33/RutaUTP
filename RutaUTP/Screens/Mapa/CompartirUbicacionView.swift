import CoreLocation
import LinkPresentation
import MapKit
import SwiftUI

struct BotonCompartirUbicacion: View {
    @ObservedObject var modelo: UbicacionEnVivo
    let gps: LocationServiceProtocol
    @State private var abierto = false

    var body: some View {
        let activa = modelo.sesion != nil
        Button {
            AppHaptics.impact(.light)
            abierto = true
        } label: {
            Image(systemName: activa ? "location.circle.fill" : "square.and.arrow.up")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(activa ? Color.white : Color.appAccent)
                .frame(width: 44, height: 44)
                .background(Circle().fill(activa ? Color.appAccent : Color.surfaceContainerLowest))
                .shadow(color: .black.opacity(0.15), radius: 6, y: 3)
        }
        .buttonStyle(PressableCapsuleStyle())
        .accessibilityLabel(activa ? L.t("Gestionar ubicación en vivo", "Manage live location")
                            : L.t("Compartir mi ubicación", "Share my location"))
        .sheet(isPresented: $abierto) {
            CompartirUbicacionView(modelo: modelo, gps: gps)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
    }
}

private struct CompartirUbicacionView: View {
    @Environment(\.dismiss) private var cerrar
    @Environment(\.openURL) private var openURL
    @ObservedObject var modelo: UbicacionEnVivo
    let gps: LocationServiceProtocol
    @State private var minutos = 15
    @State private var punto: CLLocation?
    @State private var calle: String?
    @State private var buscando = true
    private enum ModoEnvio { case enVivo, puntual }
    @State private var preparando: ModoEnvio?
    @State private var reintento = 0
    @State private var accion: Task<Void, Never>?
    @State private var envio: EnvioUbicacion?
    @State private var copiado = false
    @State private var primerEnvioPendiente: URL?

    private var puntoVisible: CLLocation? { modelo.puntoEnviado ?? punto }

    private var envioDeshabilitado: Bool {
        buscando || preparando != nil || modelo.iniciando || gps.authorizationStatus.isDenied
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    tarjeta
                    if let sesion = modelo.sesion, let enlace = modelo.enlace {
                        sesionActiva(sesion, enlace: enlace)
                    } else {
                        opciones
                    }
                    if let aviso = modelo.aviso {
                        Label(L.aviso(aviso), systemImage: "exclamationmark.circle")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
                .padding(20)
                .frame(maxWidth: 580)
                .frame(maxWidth: .infinity)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle(L.t("Compartir mi ubicación", "Share my location"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(L.t("Listo", "Done")) { cerrar() }
                }
            }
        }
        .tint(.appAccent)
        .task(id: reintento) { await localizar() }
        .task(id: punto?.timestamp) {
            calle = nil
            guard let punto else { return }
            let nombre = await Geocodificacion.nombreDelLugar(punto.coordinate)
            if !Task.isCancelled { calle = nombre }
        }
        .onReceive(gps.authorizationPublisher) { estado in
            if estado.isDenied {
                accion?.cancel()
                punto = nil
                buscando = false
            }
            if estado.isAuthorized && punto == nil && !buscando { reintento += 1 }
        }
        .onDisappear { accion?.cancel() }
        .sheet(item: $envio, onDismiss: {
            if let pendiente = primerEnvioPendiente, pendiente == modelo.enlace { modelo.detener() }
            primerEnvioPendiente = nil
        }) { item in
            HojaEnvioUbicacion(item: item) { completado in
                if !completado && item.nueva && modelo.enlace == item.url { modelo.detener() }
                primerEnvioPendiente = nil
                envio = nil
            }
            .presentationDetents([.medium, .large])
        }
    }

    private var tarjeta: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let punto = puntoVisible {
                let region = MKCoordinateRegion(center: punto.coordinate, latitudinalMeters: 750, longitudinalMeters: 750)
                Map(position: .constant(.region(region)), interactionModes: []) {
                    Annotation("", coordinate: punto.coordinate) {
                        Image(systemName: "location.fill")
                            .font(.body.weight(.bold)).foregroundStyle(.white)
                            .padding(10).background(Color.appAccent, in: Circle())
                            .overlay { Circle().strokeBorder(.white, lineWidth: 3) }
                            .shadow(radius: 3, y: 2)
                    }
                }
                .mapStyle(.standard(elevation: .flat))
                .frame(height: 175)
                .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 6) {
                Label(L.t("Mi ubicación", "My location"), systemImage: "location.fill")
                    .font(.caption.weight(.semibold)).foregroundStyle(Color.appAccent)
                if let punto = puntoVisible {
                    Text(modelo.sesion != nil ? L.t("Ubicación en vivo", "Live location")
                         : calle ?? L.t("Ubicación actual", "Current location")).font(.title3.weight(.semibold))
                    if punto.horizontalAccuracy > 100 {
                        Text(L.t("Ubicación aproximada", "Approximate location")).font(.footnote)
                    }
                    Text(L.f("Lectura de las {0}", "Location at {0}",
                             [FormatoFecha.fecha(punto.timestamp, plantilla: "jm")]))
                        .font(.footnote).foregroundStyle(.secondary)
                } else if buscando {
                    HStack {
                        ProgressView()
                        Text(L.t("Buscando tu ubicación…", "Finding your location…"))
                    }
                } else {
                    Text(gps.authorizationStatus.isDenied
                         ? L.t("Permite el acceso a tu ubicación en Ajustes.", "Allow location access in Settings.")
                         : L.t("Aún no hay una ubicación reciente.", "A recent location is not available yet."))
                    if gps.authorizationStatus.isDenied {
                        Button(L.t("Abrir Ajustes", "Open Settings")) {
                            if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                        }
                        .frame(minHeight: 44)
                    } else {
                        Button(L.t("Reintentar ubicación", "Retry location")) { reintento += 1 }
                            .frame(minHeight: 44)
                    }
                }
            }
            .padding(16)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(uiColor: .secondarySystemGroupedBackground),
                    in: RoundedRectangle(cornerRadius: 18))
        .clipShape(RoundedRectangle(cornerRadius: 18))
    }

    @ViewBuilder private var opciones: some View {
        if modelo.origen != nil {
            VStack(alignment: .leading, spacing: 8) {
                Text(L.t("Ubicación en vivo", "Live location")).font(.headline)
                Text(L.t("Quien tenga el enlace podrá seguirte incluso con la pantalla bloqueada. Se cierra al terminar el viaje o el tiempo elegido.",
                         "Anyone with the link can follow you even when your screen is locked. Sharing ends when the trip or the selected time ends."))
                    .font(.subheadline).foregroundStyle(.secondary)
                Picker(L.t("Duración", "Duration"), selection: $minutos) {
                    Text(L.t("15 minutos", "15 minutes")).tag(15)
                    Text(L.t("1 hora", "1 hour")).tag(60)
                }
                .pickerStyle(.segmented)
                .disabled(envioDeshabilitado)
                .padding(.vertical, 6)
                if preparando == .enVivo {
                    let titulo = L.t("Preparando enlace…", "Preparing link…")
                    HStack {
                        ProgressView()
                            .accessibilityHidden(true)
                        Text(titulo).font(.headline)
                        Spacer()
                        Button(L.t("Cancelar", "Cancel")) { accion?.cancel() }
                            .frame(minHeight: 44)
                    }
                    .onAppear { AccessibilityNotification.Announcement(titulo).post() }
                    Text(L.t("Si el servicio estaba en reposo, puede tardar alrededor de un minuto.",
                             "If the service was asleep, this can take about a minute."))
                        .font(.footnote).foregroundStyle(.secondary)
                } else {
                    Button { preparar(.enVivo) } label: {
                        Label(L.t("Compartir en vivo", "Share live location"), systemImage: "dot.radiowaves.left.and.right")
                            .frame(maxWidth: .infinity, minHeight: 32)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(envioDeshabilitado)
                }
            }
        }
        VStack(alignment: .leading, spacing: 8) {
            Button { preparar(.puntual) } label: {
                Label(L.t("Enviar ubicación actual", "Send current location"), systemImage: "square.and.arrow.up")
                    .frame(maxWidth: .infinity, minHeight: 32)
            }
            .buttonStyle(.bordered)
            .disabled(envioDeshabilitado)
            Text(modelo.origen == nil
                 ? L.t("Envía un punto de Apple Maps. El seguimiento en vivo aún no está disponible.",
                       "Send a pin in Apple Maps. Live sharing isn’t available yet.")
                 : L.t("Envía un punto fijo de Apple Maps.", "Send a fixed pin in Apple Maps."))
                .font(.footnote).foregroundStyle(.secondary)
        }
        if preparando == .puntual { ProgressView().frame(maxWidth: .infinity) }
    }

    private func sesionActiva(_ sesion: UbicacionEnVivo.Sesion, enlace: URL) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(L.f("Compartiendo hasta las {0}", "Sharing until {0}",
                      [FormatoFecha.fecha(sesion.fin, plantilla: "jm")]), systemImage: "dot.radiowaves.left.and.right")
                .font(.headline)
            if modelo.sinConexion {
                Text(L.t("Conexión interrumpida. Reintentando…", "Connection interrupted. Retrying…"))
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Button {
                envio = EnvioUbicacion(url: enlace, vivo: true, nueva: false)
            } label: {
                Label(L.t("Compartir enlace", "Share link"), systemImage: "square.and.arrow.up")
                    .frame(maxWidth: .infinity, minHeight: 32)
            }.buttonStyle(.borderedProminent)
            Button {
                UIPasteboard.general.string = enlace.absoluteString
                copiado = true
            } label: {
                Label(copiado ? L.t("Enlace copiado", "Link copied") : L.t("Copiar enlace", "Copy link"),
                      systemImage: copiado ? "checkmark" : "link")
                    .frame(maxWidth: .infinity, minHeight: 32)
            }.buttonStyle(.bordered)
            Button(role: .destructive) {
                modelo.detener()
                copiado = false
            } label: {
                Text(L.t("Dejar de compartir", "Stop sharing")).frame(maxWidth: .infinity, minHeight: 44)
            }
        }
    }

    private func localizar() async {
        buscando = true
        let lectura = await UbicacionPuntual.obtener(desde: gps, precisionMaxima: 5000)
        guard !Task.isCancelled else { return }
        punto = lectura
        buscando = false
    }

    private func preparar(_ modo: ModoEnvio) {
        guard !envioDeshabilitado else { return }
        preparando = modo
        modelo.aviso = nil
        accion = Task {
            defer { preparando = nil }
            switch modo {
            case .enVivo:
                if let enlace = await modelo.iniciar(minutos: minutos, puntoInicial: punto), !Task.isCancelled {
                    copiado = false
                    primerEnvioPendiente = enlace
                    envio = EnvioUbicacion(url: enlace, vivo: true, nueva: true)
                }
            case .puntual:
                if punto.map({ UbicacionPuntual.esValida($0, ahora: Date(), precisionMaxima: 5000) }) != true {
                    calle = nil
                    await localizar()
                }
                guard !Task.isCancelled, gps.authorizationStatus.isAuthorized, let punto else { return }
                var partes = URLComponents()
                partes.scheme = "https"
                partes.host = "maps.apple.com"
                partes.path = "/"
                partes.queryItems = [URLQueryItem(name: "ll", value: "\(punto.coordinate.latitude),\(punto.coordinate.longitude)"),
                                     URLQueryItem(name: "q", value: calle ?? L.t("Mi ubicación", "My location"))]
                if let enlace = partes.url { envio = EnvioUbicacion(url: enlace, vivo: false, nueva: false) }
            }
        }
    }
}

private struct EnvioUbicacion: Identifiable {
    let id = UUID()
    let url: URL
    let vivo: Bool
    let nueva: Bool
}

private struct HojaEnvioUbicacion: UIViewControllerRepresentable {
    let item: EnvioUbicacion
    let alTerminar: (Bool) -> Void

    func makeUIViewController(context: Context) -> UIActivityViewController {
        // Apple Maps aporta su propia vista previa para un punto fijo.
        let elementos: [Any] = item.vivo ? [FuenteEnlace(item: item)] : [item.url]
        let vc = UIActivityViewController(activityItems: elementos, applicationActivities: nil)
        vc.completionWithItemsHandler = { _, completado, _, _ in alTerminar(completado) }
        return vc
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}

    private final class FuenteEnlace: NSObject, UIActivityItemSource {
        let item: EnvioUbicacion
        init(item: EnvioUbicacion) { self.item = item }

        func activityViewControllerPlaceholderItem(_ activityViewController: UIActivityViewController) -> Any { item.url }
        func activityViewController(_ activityViewController: UIActivityViewController,
                                    itemForActivityType activityType: UIActivity.ActivityType?) -> Any? { item.url }
        func activityViewControllerLinkMetadata(_ activityViewController: UIActivityViewController) -> LPLinkMetadata? {
            let meta = LPLinkMetadata()
            meta.originalURL = item.url
            meta.url = item.url
            meta.title = L.t("Te comparto mi ubicación en vivo", "Follow my live location")
            if let tarjeta = Bundle.main.url(forResource: "ubicacion-en-vivo", withExtension: "png") {
                meta.imageProvider = NSItemProvider(contentsOf: tarjeta)
            }
            if let imagen = UIImage(systemName: "location.circle.fill") {
                meta.iconProvider = NSItemProvider(object: imagen)
            }
            return meta
        }
    }
}
