//
//  SeccionReporteSeguridad.swift
//  RutaUTP
//
//  Campos de una alerta de seguridad en ReportarSheet: llamada al 105,
//  qué pasó, qué se llevaron (solo en un robo), dónde y cuándo.
//
//  Solo «¿Qué pasó?» es obligatorio. Quien acaba de sufrir un robo puede
//  enviar el reporte con un toque; la ubicación y el resto suman detalle.
//

import SwiftUI
import MapKit
import CoreLocation

struct SeccionReporteSeguridad: View {

    @Binding var reporte: ReporteSeguridad
    /// Vive en la hoja: la dirección sigue disponible en la confirmación.
    @ObservedObject var geocodificacion: GeocodificacionComunidadModel
    let locationService: LocationServiceProtocol
    let acento: Color
    /// Pide confirmar la llamada; la hoja muestra la alerta y marca.
    let alLlamar: (LineaAyuda) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .body) private var tamanoIconoEmergencia: CGFloat = 36
    @State private var buscandoUbicacion = false
    @State private var errorUbicacion: String?
    @State private var tareaUbicacion: Task<Void, Never>?
    @State private var mostrarMapa = false

    private var superficie: Color { Color(uiColor: .secondarySystemGroupedBackground) }

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            bannerEmergencia
            seccionIncidente
            if reporte.incidente == .robo {
                seccionObjetos
                    .transition(.opacity)
            }
            seccionDondeCuando
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: reporte.incidente)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: reporte.lugar)
        .onChange(of: reporte.lugar) { _, _ in AppHaptics.selection() }
        .onChange(of: reporte.momento) { _, _ in AppHaptics.selection() }
        .fullScreenCover(isPresented: $mostrarMapa) {
            MapaUbicacionPicker(inicial: reporte.coordenada, locationService: locationService) { coordenada in
                fijarUbicacion(coordenada)
            }
            .seguirTemaForzado()
        }
        .onDisappear { cancelarBusquedaUbicacion() }
    }

    // MARK: - Emergencia

    /// Primero lo urgente: si la persona sigue en peligro, reportar puede esperar.
    private var bannerEmergencia: some View {
        Button {
            AppHaptics.impact(.medium)
            alLlamar(.policia)
        } label: {
            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
                : AnyLayout(HStackLayout(spacing: 12))
            layout {
                HStack(spacing: 12) {
                    Image(systemName: "phone.fill")
                        .font(.body.weight(.semibold))
                        .frame(width: tamanoIconoEmergencia, height: tamanoIconoEmergencia)
                        .background(Color.onErrorContainer.opacity(0.12), in: Circle())
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L.t("¿Estás en peligro ahora?", "Are you in danger right now?"))
                            .font(.subheadline.weight(.semibold))
                        Text(L.t("Llama a la Policía al 105.", "Call the police at 105."))
                            .font(.footnote)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                Text(L.t("Llamar", "Call"))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.errorContainer)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(Color.onErrorContainer, in: Capsule())
            }
            .foregroundStyle(Color.onErrorContainer)
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
            .background(Color.errorContainer, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L.t("Llamar al 105 emergencias", "Call emergency services at 105"))
        .accessibilityHint(L.t("¿Estás en peligro ahora?", "Are you in danger right now?"))
        .accessibilityAddTraits(.isButton)
    }

    // MARK: - Qué pasó

    private var seccionIncidente: some View {
        VStack(alignment: .leading, spacing: 8) {
            encabezado(L.t("¿Qué pasó?", "What happened?"))
            VStack(spacing: 0) {
                ForEach(IncidenteSeguridad.allCases) { incidente in
                    filaIncidente(incidente)
                    if incidente != IncidenteSeguridad.allCases.last {
                        Divider().padding(.leading, 56)
                    }
                }
            }
            .background(superficie, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
    }

    private func filaIncidente(_ incidente: IncidenteSeguridad) -> some View {
        let elegido = reporte.incidente == incidente
        return Button {
            guard !elegido else { return }
            AppHaptics.selection()
            reporte.incidente = incidente
        } label: {
            HStack(spacing: 12) {
                Image(systemName: incidente.icono)
                    .font(.body)
                    .foregroundStyle(acento)
                    .frame(minWidth: 28)
                VStack(alignment: .leading, spacing: 2) {
                    Text(incidente.titulo)
                        .font(.body)
                        .foregroundStyle(Color.onSurface)
                    Text(incidente.detalle)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "checkmark")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(acento)
                    .opacity(elegido ? 1 : 0)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(minHeight: 56)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(incidente.titulo)
        .accessibilityHint(incidente.detalle)
        .accessibilityAddTraits(elegido ? [.isButton, .isSelected] : .isButton)
    }

    // MARK: - Qué se llevaron

    private var columnasObjetos: Int { dynamicTypeSize.isAccessibilitySize ? 1 : 2 }

    private var filasObjetos: [[ObjetoRobado]] {
        let todos = ObjetoRobado.allCases
        return stride(from: 0, to: todos.count, by: columnasObjetos).map {
            Array(todos[$0..<min($0 + columnasObjetos, todos.count)])
        }
    }

    private var seccionObjetos: some View {
        VStack(alignment: .leading, spacing: 8) {
            encabezado(L.t("¿Qué te quitaron?", "What was taken?"), opcional: true)
            Grid(horizontalSpacing: 8, verticalSpacing: 8) {
                ForEach(filasObjetos, id: \.self) { fila in
                    GridRow {
                        ForEach(fila) { objeto in
                            fichaObjeto(objeto)
                        }
                        if fila.count < columnasObjetos {
                            Color.clear.gridCellUnsizedAxes([.horizontal, .vertical])
                        }
                    }
                }
            }
        }
    }

    /// Selección múltiple: cada ficha se marca o desmarca por separado.
    private func fichaObjeto(_ objeto: ObjetoRobado) -> some View {
        let marcado = reporte.objetos.contains(objeto)
        return Button {
            AppHaptics.selection()
            if marcado {
                reporte.objetos.remove(objeto)
            } else {
                reporte.objetos.insert(objeto)
            }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: marcado ? "checkmark.circle.fill" : objeto.icono)
                    .font(.body)
                    .foregroundStyle(marcado ? Color.onPrimaryFill : acento)
                    .frame(minWidth: 24)
                Text(objeto.titulo)
                    .font(.subheadline.weight(marcado ? .semibold : .regular))
                    .foregroundStyle(marcado ? Color.onPrimaryFill : Color.onSurface)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: 48, maxHeight: .infinity, alignment: .leading)
            .background(marcado ? Color.primaryFill : superficie,
                        in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(objeto.titulo)
        .accessibilityAddTraits(marcado ? [.isButton, .isSelected] : .isButton)
    }

    // MARK: - Dónde y cuándo

    private var seccionDondeCuando: some View {
        VStack(alignment: .leading, spacing: 8) {
            encabezado(L.t("¿Dónde y cuándo?", "Where and when?"))
            VStack(spacing: 0) {
                FilaMenuFormulario(titulo: L.t("Lugar", "Place"),
                                   valor: reporte.lugar?.titulo ?? L.t("Elegir", "Choose"),
                                   pendiente: reporte.lugar == nil,
                                   conFondo: false) {
                    Picker(L.t("Lugar", "Place"), selection: $reporte.lugar) {
                        ForEach(LugarIncidente.allCases) { lugar in
                            Label(lugar.titulo, systemImage: lugar.icono)
                                .tag(Optional(lugar))
                        }
                    }
                    .pickerStyle(.inline)
                }
                if reporte.lugar == .micro {
                    Divider().padding(.leading, 16)
                    campoMicro
                }
                Divider().padding(.leading, 16)
                FilaMenuFormulario(titulo: L.t("Cuándo", "When"),
                                   valor: reporte.momento.titulo,
                                   conFondo: false) {
                    Picker(L.t("Cuándo", "When"), selection: $reporte.momento) {
                        ForEach(MomentoIncidente.allCases) { momento in
                            Text(momento.titulo).tag(momento)
                        }
                    }
                    .pickerStyle(.inline)
                }
                Divider().padding(.leading, 16)
                ubicacion
            }
            .background(superficie, in: RoundedRectangle(cornerRadius: 16, style: .continuous))

            if let errorUbicacion {
                Text(errorUbicacion)
                    .font(.footnote)
                    .foregroundStyle(Color.appError)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// La línea o la placa ayudan a identificar el micro en la denuncia.
    private var campoMicro: some View {
        HStack(spacing: 12) {
            Image(systemName: "bus")
                .font(.body)
                .foregroundStyle(acento)
                .frame(minWidth: 24)
                .accessibilityHidden(true)
            TextField(L.t("Línea o placa del micro (opcional)", "Bus line or plate (optional)"),
                      text: $reporte.detalleMicro)
                .font(.body)
                .foregroundStyle(Color.onSurface)
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
                .submitLabel(.done)
                .onChange(of: reporte.detalleMicro) { _, nuevo in
                    if nuevo.count > ReporteSeguridad.maxDetalleMicro {
                        reporte.detalleMicro = String(nuevo.prefix(ReporteSeguridad.maxDetalleMicro))
                    }
                }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(minHeight: 52)
    }

    // MARK: - Ubicación

    @ViewBuilder
    private var ubicacion: some View {
        if let coordenada = reporte.coordenada {
            ubicacionMarcada(coordenada)
        } else if buscandoUbicacion {
            HStack(spacing: 12) {
                ProgressView()
                    .frame(minWidth: 24)
                Text(L.t("Buscando tu ubicación…", "Finding your location…"))
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button(L.t("Cancelar", "Cancel")) { cancelarBusquedaUbicacion() }
                    .font(.body)
                    .frame(minHeight: 44)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 4)
            .frame(minHeight: 52)
        } else {
            filaAccion(L.t("Usar mi ubicación actual", "Use my current location"),
                       icono: "location.fill") {
                usarUbicacionActual()
            }
            Divider().padding(.leading, 52)
            filaAccion(L.t("Marcar en el mapa", "Mark on the map"),
                       icono: "map", navega: true) {
                AppHaptics.selection()
                mostrarMapa = true
            }
        }
    }

    /// Fila de acción: con `navega`, abre otra pantalla y lleva chevron.
    private func filaAccion(_ titulo: String, icono: String, navega: Bool = false,
                            accion: @escaping () -> Void) -> some View {
        Button(action: accion) {
            HStack(spacing: 12) {
                Image(systemName: icono)
                    .font(.body)
                    .foregroundStyle(acento)
                    .frame(minWidth: 24)
                    .accessibilityHidden(true)
                Text(titulo)
                    .font(.body)
                    .foregroundStyle(navega ? Color.onSurface : acento)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if navega {
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color(uiColor: .tertiaryLabel))
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(minHeight: 52)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func ubicacionMarcada(_ coordenada: CLLocationCoordinate2D) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            // Tocar el mapa vuelve a abrir el selector para ajustar el punto.
            Button {
                AppHaptics.selection()
                mostrarMapa = true
            } label: {
                Map(initialPosition: .camera(MapCamera(centerCoordinate: coordenada, distance: 600))) {
                    Marker(L.t("Lugar del incidente", "Incident location"), coordinate: coordenada)
                        .tint(Color.appError)
                }
                .disabled(true)
                .frame(height: 140)
                .frame(maxWidth: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                // `initialPosition` solo vale al crear el mapa: otro punto, otro mapa.
                .id("\(coordenada.latitude),\(coordenada.longitude)")
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L.t("Editar ubicación en el mapa", "Edit location on map"))

            HStack(spacing: 8) {
                Group {
                    if geocodificacion.buscando {
                        ProgressView().controlSize(.small)
                    } else {
                        Image(systemName: "mappin.and.ellipse")
                            .foregroundStyle(acento)
                    }
                }
                .frame(minWidth: 24)
                .accessibilityHidden(true)
                Text(geocodificacion.buscando
                     ? L.t("Buscando dirección…", "Looking up address…")
                     : (geocodificacion.direccion ?? Self.coordenadasTexto(coordenada)))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button {
                    quitarUbicacion()
                } label: {
                    Text(L.t("Quitar", "Remove"))
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(Color.appError)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L.t("Quitar ubicación", "Remove location"))
            }
        }
        .padding(12)
    }

    static func coordenadasTexto(_ coordenada: CLLocationCoordinate2D) -> String {
        String(format: "%.4f, %.4f", coordenada.latitude, coordenada.longitude)
    }

    private func usarUbicacionActual() {
        AppHaptics.selection()
        tareaUbicacion?.cancel()
        errorUbicacion = nil
        buscandoUbicacion = true
        tareaUbicacion = Task { @MainActor in
            let lectura = await UbicacionPuntual.obtener(desde: locationService)
            guard !Task.isCancelled else { return }
            buscandoUbicacion = false
            tareaUbicacion = nil
            if let lectura {
                fijarUbicacion(lectura.coordinate)
            } else {
                errorUbicacion = locationService.authorizationStatus.isAuthorized
                    ? L.t("No pudimos obtener tu ubicación. Márcala en el mapa.",
                          "We couldn't get your location. Mark it on the map.")
                    : L.t("Permite el acceso a tu ubicación en Ajustes o marca el lugar en el mapa.",
                          "Allow location access in Settings or mark the place on the map.")
            }
        }
    }

    private func cancelarBusquedaUbicacion() {
        tareaUbicacion?.cancel()
        tareaUbicacion = nil
        buscandoUbicacion = false
    }

    private func fijarUbicacion(_ coordenada: CLLocationCoordinate2D) {
        errorUbicacion = nil
        reporte.coordenada = coordenada
        geocodificacion.buscar(coordenada)
    }

    private func quitarUbicacion() {
        AppHaptics.impact(.light)
        reporte.coordenada = nil
        geocodificacion.cancelar(limpiar: true)
    }

    // MARK: - Encabezados

    private func encabezado(_ texto: String, opcional: Bool = false) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(texto)
                .font(.headline)
                .foregroundStyle(Color.onSurface)
                .accessibilityAddTraits(.isHeader)
            if opcional {
                Text(L.t("Opcional", "Optional"))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: - Anónimo

/// Interruptor para que el reporte no muestre el nombre de quien lo envía.
struct FilaReporteAnonimo: View {
    @Binding var anonimo: Bool

    var body: some View {
        Toggle(isOn: $anonimo) {
            VStack(alignment: .leading, spacing: 2) {
                Text(L.t("Reportar de forma anónima", "Report anonymously"))
                    .font(.body)
                    .foregroundStyle(Color.onSurface)
                Text(L.t("Otros estudiantes no verán tu nombre.", "Other students won't see your name."))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(minHeight: 56)
        .background(Color(uiColor: .secondarySystemGroupedBackground),
                    in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}
