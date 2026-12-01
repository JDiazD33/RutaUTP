//
//  ReportarSheet.swift
//  RutaUTP
//
//  Sheet compartido para reportar incidentes. Lo usan Mapa (pill REPORTAR)
//  y Seguridad (acceso Reportar): una sola implementación.
//
//  - La hoja empieza por lo que pasó: un reporte de seguridad estructurado
//    (qué pasó, qué se llevaron, dónde y cuándo), llamada al 105 y
//    descripción opcional, dictada o escrita.
//  - Antes había un selector «Tipo de reporte» (Alerta, Sugerencia, Otro)
//    encima de «¿Qué pasó?»: dos preguntas para lo mismo. Ahora los otros
//    reportes son filas que abren su propio formulario: «Cambios de ruta,
//    obras o tráfico» (su hoja de siempre) y «Sugerencia o comentario», que
//    reúne lo que antes eran Sugerencia y Otro.
//  - Al enviar, la misma hoja confirma y, en una alerta, sugiere qué hacer.
//

import SwiftUI

struct ReportarSheet: View {

    /// Ruta que el usuario tenía seleccionada en el mapa al abrir el reporte.
    /// Si viene, "Cambios de ruta" la ofrece ya elegida en el Picker.
    var initialRouteID: String? = nil
    /// GPS compartido de la app, para que el formulario no abra un segundo
    /// `CLLocationManager` mientras está en pantalla.
    var locationService: LocationServiceProtocol

    private enum Destino: Hashable {
        case sugerencia
    }

    /// Qué se envió y cuándo. Con valor, la hoja muestra la confirmación.
    private struct Registro: Equatable {
        let tipo: TipoReporte
        let fecha: Date
    }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var acento: Color { colorScheme == .dark ? .primaryFixed : .appPrimary }
    private var superficie: Color { Color(uiColor: .secondarySystemGroupedBackground) }
    @State private var ruta: [Destino] = []
    @State private var descripcion: String = ""
    @State private var textoSugerencia: String = ""
    @State private var seguridad = ReporteSeguridad()
    @StateObject private var geocodificacion = GeocodificacionComunidadModel()
    @State private var registro: Registro?
    @State private var llamada: LineaAyuda = .policia
    @State private var mostrarLlamada = false
    @State private var showRouteChanges = false
    @StateObject private var routeChanges = RouteChangesService()
    @AppStorage(ContactoEmergencia.claveNombre) private var contactoNombre = ""
    @AppStorage(ContactoEmergencia.claveNumero) private var contactoNumero = ""

    /// Basta con elegir qué pasó; escribir es opcional.
    private var puedeEnviar: Bool { seguridad.incidente != nil }

    private var puedeEnviarSugerencia: Bool {
        !textoSugerencia.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        NavigationStack(path: $ruta) {
            Group {
                if let registro {
                    confirmacion(registro)
                } else {
                    formulario
                }
            }
            .transition(.opacity)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: registro)
            .navigationDestination(for: Destino.self) { _ in
                formularioSugerencia
            }
        }
        .tint(acento)
        .cerrarTecladoAlTocarFuera()
        .sheet(isPresented: $showRouteChanges) {
            RouteChangesSheet(service: routeChanges,
                              initialRouteID: initialRouteID,
                              locationService: locationService)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
                .seguirTemaForzado()
                .onAppear { routeChanges.start() }
                .onDisappear { routeChanges.stop() }
        }
        .alert(llamada.tituloLlamar, isPresented: $mostrarLlamada) {
            Button(L.t("Llamar", "Call")) { llamar(llamada) }
            Button(L.t("Cancelar", "Cancel"), role: .cancel) { }
        } message: {
            Text(mensajeLlamada(llamada))
        }
        .onDisappear { geocodificacion.cancelar() }
    }

    // MARK: - Formulario

    private var formulario: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 22) {
                encabezado
                // Otros reportes, cada uno con su formulario.
                VStack(spacing: 8) {
                    accesoCambiosDeRuta
                    accesoSugerencia
                }
                SeccionReporteSeguridad(reporte: $seguridad,
                                        geocodificacion: geocodificacion,
                                        locationService: locationService,
                                        acento: acento,
                                        alLlamar: pedirLlamada)
                descripcionAlerta
                FilaReporteAnonimo(anonimo: $seguridad.anonimo)
            }
            .padding(20)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color.appBackground.ignoresSafeArea())
        .safeAreaInset(edge: .bottom, spacing: 0) {
            botonEnviar(L.t("Enviar reporte", "Send report"),
                        habilitado: puedeEnviar,
                        pista: L.t("Elige qué pasó para enviar.", "Choose what happened to send.")) {
                registrar(.alerta)
            }
        }
        .navigationTitle(L.t("Reportar incidente", "Report an incident"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(L.t("Cancelar", "Cancel")) { dismiss() }
            }
        }
    }

    // MARK: - Sugerencia o comentario

    /// Lo que no es un incidente: ideas para el servicio o cualquier otra cosa.
    private var formularioSugerencia: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 22) {
                Text(L.t("Propón mejoras (frecuencias, limpieza, nuevos paraderos o precios justos) o cuéntanos otra cosa que debamos saber.",
                         "Suggest improvements (frequency, cleanliness, new stops or fair fares) or tell us anything else we should know."))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                CampoDescripcionReporte(descripcion: $textoSugerencia, tipo: .sugerencia)
            }
            .padding(20)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color.appBackground.ignoresSafeArea())
        .safeAreaInset(edge: .bottom, spacing: 0) {
            botonEnviar(L.t("Enviar sugerencia", "Send suggestion"),
                        habilitado: puedeEnviarSugerencia,
                        pista: L.t("Escribe o dicta tu sugerencia para enviar.",
                                   "Type or dictate your suggestion to send.")) {
                registrar(.sugerencia)
            }
        }
        .navigationTitle(L.t("Sugerencia o comentario", "Suggestion or comment"))
        .navigationBarTitleDisplayMode(.inline)
    }

    private func registrar(_ tipo: TipoReporte) {
        AppHaptics.success()
        // Desde la sugerencia se vuelve a la raíz, que ya muestra la confirmación.
        var transaccion = Transaction()
        transaccion.disablesAnimations = !ruta.isEmpty || reduceMotion
        withTransaction(transaccion) {
            registro = Registro(tipo: tipo, fecha: Date())
            ruta = []
        }
    }

    /// Descripción de una alerta: opcional, con un ejemplo según lo que pasó.
    /// Las frases rápidas sobran: «¿Qué pasó?» ya cubre robo, acoso, etc.
    private var descripcionAlerta: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let incidente = seguridad.incidente {
                Text(incidente.guiaDescripcion)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            CampoDescripcionReporte(descripcion: $descripcion,
                                    tipo: .alerta,
                                    placeholder: seguridad.incidente?.placeholder
                                        ?? L.t("Cuenta qué pasó con tus palabras…",
                                               "Tell us what happened in your own words…"),
                                    sugerencias: [],
                                    opcional: true)
        }
    }

    // MARK: - Confirmación

    // Mensaje honesto: el reporte no se envía a ningún sitio todavía. El
    // texto anterior ("Reporte enviado / Gracias por colaborar") prometía
    // una operación que no ocurre, que es justo lo que el proyecto evita
    // en otras pantallas (OfflineMapSheet, NegocioDetailCard).
    private func confirmacion(_ registro: Registro) -> some View {
        let esAlerta = registro.tipo == .alerta
        return ReporteRegistradoView(
            resumen: esAlerta ? resumenAlerta : [],
            pasos: esAlerta ? seguridad.pasos(nombreContacto: nombreContacto) : [],
            textoCompartir: esAlerta
                ? seguridad.textoCompartir(descripcion: descripcion,
                                           direccion: geocodificacion.direccion,
                                           fecha: registro.fecha)
                : nil,
            acento: acento,
            alLlamar: pedirLlamada,
            alTerminar: { dismiss() })
        .toolbar(.hidden, for: .navigationBar)
    }

    private var resumenAlerta: [ReporteRegistradoView.Dato] {
        guard let incidente = seguridad.incidente else { return [] }
        var datos = [ReporteRegistradoView.Dato(id: "incidente", icono: incidente.icono, texto: incidente.titulo)]
        let objetos = seguridad.objetosReportados
        if !objetos.isEmpty {
            datos.append(.init(id: "objetos", icono: "bag",
                               texto: L.f("Se llevaron: {0}", "Taken: {0}",
                                          [objetos.map(\.titulo).joined(separator: ", ")])))
        }
        if let lugar = seguridad.lugar, let texto = seguridad.lugarDescrito {
            datos.append(.init(id: "lugar", icono: lugar.icono, texto: texto))
        }
        datos.append(.init(id: "momento", icono: "clock", texto: seguridad.momento.titulo))
        if let coordenada = seguridad.coordenada {
            let texto = geocodificacion.direccion
                ?? (geocodificacion.buscando
                    ? L.t("Buscando dirección…", "Looking up address…")
                    : SeccionReporteSeguridad.coordenadasTexto(coordenada))
            datos.append(.init(id: "ubicacion", icono: "mappin.and.ellipse", texto: texto))
        }
        if seguridad.anonimo {
            datos.append(.init(id: "anonimo", icono: "eye.slash",
                               texto: L.t("Reporte anónimo", "Anonymous report")))
        }
        return datos
    }

    // MARK: - Llamadas

    /// Nombre del contacto de emergencia; `nil` si no hay un número válido.
    private var nombreContacto: String? {
        ContactoEmergencia.telefonoValido(contactoNumero) == nil ? nil : contactoNombre
    }

    private func pedirLlamada(_ linea: LineaAyuda) {
        llamada = linea
        mostrarLlamada = true
    }

    private func mensajeLlamada(_ linea: LineaAyuda) -> String {
        if let mensaje = linea.mensajeConfirmacion { return mensaje }
        let datos = [contactoNombre.trimmingCharacters(in: .whitespacesAndNewlines),
                     ContactoEmergencia.telefonoValido(contactoNumero) ?? ""]
        return datos.filter { !$0.isEmpty }.joined(separator: "\n")
    }

    private func llamar(_ linea: LineaAyuda) {
        let numero = linea == .contacto ? ContactoEmergencia.telefonoValido(contactoNumero) : linea.numero
        guard let numero, let url = URL(string: "tel://" + numero) else { return }
        UIApplication.shared.open(url)
    }

    // MARK: - Encabezado

    private var encabezado: some View {
        HStack(alignment: .center, spacing: 16) {
            Text(L.t("Tu reporte ayuda a otros estudiantes", "Your report helps other students"))
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "megaphone")
                .font(.title3)
                .foregroundStyle(acento)
                .frame(minWidth: 44, minHeight: 44)
                .background(superficie, in: Circle())
                .accessibilityHidden(true)
        }
    }

    private var accesoCambiosDeRuta: some View {
        Button { showRouteChanges = true } label: {
            HStack(spacing: 12) {
                Image(systemName: "arrow.triangle.branch")
                    .font(.body).foregroundStyle(acento)
                    .frame(minWidth: 24).accessibilityHidden(true)
                Text(L.t("Cambios de ruta, obras o tráfico", "Route changes, roadworks or traffic"))
                    .font(.body.weight(.medium))
                    .foregroundStyle(Color.onSurface)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color(uiColor: .tertiaryLabel))
                    .accessibilityHidden(true)
            }
            .padding(16)
            .frame(minHeight: 52)
            .background(superficie, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// Misma forma que «Cambios de ruta»: abre su propio formulario.
    private var accesoSugerencia: some View {
        NavigationLink(value: Destino.sugerencia) {
            HStack(spacing: 12) {
                Image(systemName: "lightbulb")
                    .font(.body).foregroundStyle(acento)
                    .frame(minWidth: 24).accessibilityHidden(true)
                Text(L.t("Sugerencia o comentario", "Suggestion or comment"))
                    .font(.body.weight(.medium))
                    .foregroundStyle(Color.onSurface)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color(uiColor: .tertiaryLabel))
                    .accessibilityHidden(true)
            }
            .padding(16)
            .frame(minHeight: 52)
            .background(superficie, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - Enviar

    private func botonEnviar(_ titulo: String, habilitado: Bool, pista: String,
                             accion: @escaping () -> Void) -> some View {
        Button(action: accion) {
            Label(titulo, systemImage: "paperplane")
                .font(.headline)
                .fixedSize(horizontal: false, vertical: true)
                .multilineTextAlignment(.center)
                .foregroundStyle(habilitado ? Color.onPrimaryFill : Color.onSurfaceVariant)
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
                .frame(maxWidth: .infinity, minHeight: 54)
                .background(habilitado ? Color.primaryFill : Color.surfaceContainerHigh,
                            in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(!habilitado)
        .accessibilityHint(habilitado ? "" : pista)
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: habilitado)
        .background(Color.appSurface)
        .overlay(alignment: .top) { Divider() }
    }
}

// MARK: - Datos por tipo de reporte

extension TipoReporte {
    var iconoContorno: String {
        switch self {
        case .alerta: return "exclamationmark.shield"
        case .trafico: return "car"
        case .sugerencia: return "lightbulb"
        case .otro: return "ellipsis.bubble"
        }
    }


    var icono: String {
        switch self {
        case .alerta:     return "exclamationmark.shield.fill"
        case .trafico:    return "car.fill"
        case .sugerencia: return "lightbulb.fill"
        case .otro:       return "ellipsis.bubble.fill"
        }
    }

    var titulo: String {
        switch self {
        case .alerta:     return L.t("Alerta", "Alert")
        case .trafico:    return L.t("Tráfico", "Traffic")
        case .sugerencia: return L.t("Sugerencia", "Suggestion")
        case .otro:       return L.t("Otro", "Other")
        }
    }

    /// Qué esperamos que cuente el usuario, según el tipo elegido.
    var detalle: String {
        switch self {
        case .alerta:
            return L.t("Cuenta qué pasó: robo, acoso o una persona sospechosa. Indica el lugar aproximado.",
                       "Tell us what happened: theft, harassment or a suspicious person. Include the approximate location.")
        case .trafico:
            return L.t("Cuenta cómo está el tráfico: congestión o choques. Indica el lugar aproximado.",
                       "Describe traffic conditions: congestion or crashes. Include the approximate location.")
        case .sugerencia:
            return L.t("Propón mejoras: frecuencias, limpieza, nuevos paraderos o precios justos.",
                       "Suggest improvements: frequency, cleanliness, new stops or fair fares.")
        case .otro:
            return L.t("Cualquier otra cosa que la comunidad deba saber.",
                       "Anything else the community should know.")
        }
    }

    var placeholder: String {
        switch self {
        case .alerta:     return L.t("Ej. Vi a una persona sospechosa cerca del paradero…", "e.g. I saw a suspicious person near the stop…")
        case .trafico:    return L.t("Ej. Choque en Av. España, tráfico detenido…", "e.g. Crash on Av. España, traffic stopped…")
        case .sugerencia: return L.t("Ej. La línea B debería pasar más seguido…", "e.g. Line B should run more often…")
        case .otro:       return L.t("¿Qué sucede?", "What's happening?")
        }
    }

    /// Frases rápidas que el usuario puede tocar para empezar a escribir.
    var sugerencias: [String] {
        switch self {
        case .alerta:
            return [L.t("Robo en el paradero", "Theft at the stop"),
                    L.t("Persona sospechosa", "Suspicious person"),
                    L.t("Acoso", "Harassment")]
        case .trafico:
            return [L.t("Tráfico detenido", "Traffic stopped"),
                    L.t("Choque", "Crash"),
                    L.t("Congestión en el paradero", "Congestion at the stop")]
        case .sugerencia:
            return [L.t("Más frecuencia", "More frequency"),
                    L.t("Nuevo paradero", "New stop"),
                    L.t("Mejor limpieza", "Better cleanliness")]
        case .otro:
            return []
        }
    }
}
