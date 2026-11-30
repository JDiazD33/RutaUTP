//
//  CambiosRutaMapa.swift
//  RutaUTP
//
//  Vistas de los cambios de ruta confirmados en el mapa principal: marcador,
//  fila de aviso en la guía de la ruta y hoja de detalle.
//

import SwiftUI

/// Marcador de un cambio confirmado. El icono identifica el motivo; el color
/// no es la única señal.
struct MarcadorCambioRuta: View {
    let motivo: MotivoCambioRuta

    var body: some View {
        Image(systemName: motivo.icono)
            .font(.system(size: 14, weight: .bold))
            .foregroundStyle(Color.appSurface)
            .frame(width: 32, height: 32)
            .background(motivo.tinta, in: Circle())
            .overlay { Circle().stroke(Color.appSurface, lineWidth: 2) }
            .shadow(color: .black.opacity(0.25), radius: 4, x: 0, y: 2)
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
    }
}

/// Marcador discreto del mapa libre: un punto del color del motivo. Conserva
/// un área táctil de 44 puntos; el icono aparece al acercar el mapa.
struct PuntoCambioRuta: View {
    let motivo: MotivoCambioRuta

    var body: some View {
        Circle()
            .fill(motivo.tinta)
            .frame(width: 12, height: 12)
            .overlay { Circle().stroke(Color.appSurface, lineWidth: 2) }
            .shadow(color: .black.opacity(0.2), radius: 2, x: 0, y: 1)
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
    }
}

/// Muestra de línea para la leyenda: continua o punteada, como en el mapa.
/// También la usa la leyenda del Mapa (MapaLeyendaSheet).
struct MuestraLinea: View {
    let punteada: Bool
    var tinta: Color = MotivoCambioRuta.desvio.tinta

    var body: some View {
        Path { trazo in
            trazo.move(to: CGPoint(x: 2, y: 6))
            trazo.addLine(to: CGPoint(x: 26, y: 6))
        }
        .stroke(tinta,
                style: StrokeStyle(lineWidth: 4, lineCap: .round, dash: punteada ? [2, 6] : []))
        .frame(width: 28, height: 12)
        .accessibilityHidden(true)
    }
}

/// Fila que avisa, en la guía de la ruta, de un cambio que la afecta.
struct AvisoCambioRutaFila: View {
    let avisos: [RouteChangeAlert]
    let accion: () -> Void

    var body: some View {
        if let aviso = avisos.first {
            Button(action: accion) {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: aviso.motivo.icono)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(aviso.motivo.tinta)
                        .frame(width: 22)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(avisos.count == 1 ? aviso.motivo.tituloAviso
                             : L.f("{0} y {1} más", "{0} and {1} more",
                                   [aviso.motivo.tituloAviso, "\(avisos.count - 1)"]))
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Color.onSurface)
                        Text(aviso.textoVia ?? aviso.place)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.tertiary)
                        .accessibilityHidden(true)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .frame(minHeight: 44)
                .background(aviso.motivo.tinta.opacity(0.1),
                            in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityHint(L.t("Muestra los cambios confirmados en esta ruta.",
                                   "Shows the confirmed changes on this route."))
        }
    }
}

/// Detalle de los cambios confirmados. Solo consulta: confirmar o corregir un
/// cambio se hace desde Reportar.
struct CambiosRutaDetalleSheet: View {
    let avisos: [RouteChangeAlert]
    let quorum: Int
    let nombreLinea: (RouteChangeAlert) -> String
    @Environment(\.dismiss) private var dismiss

    /// Avisos de una misma incidencia: mismo motivo, lugar, vía y vigencia. Un
    /// cierre deja un aviso por línea afectada; se leen juntos, en una sección.
    private var grupos: [[RouteChangeAlert]] {
        var claves: [String] = []
        var porClave: [String: [RouteChangeAlert]] = [:]
        for aviso in avisos {
            let clave = [aviso.reason, aviso.place, aviso.via ?? "", aviso.detalleVigencia]
                .joined(separator: "\u{1F}")
            if porClave[clave] == nil { claves.append(clave) }
            porClave[clave, default: []].append(aviso)
        }
        return claves.compactMap { porClave[$0] }
    }

    /// Nombres únicos y ordenados de las líneas de un grupo.
    private func nombres(de grupo: [RouteChangeAlert]) -> [String] {
        var nombres: [String] = []
        for nombre in grupo.map(nombreLinea) where !nombre.isEmpty && !nombres.contains(nombre) {
            nombres.append(nombre)
        }
        return nombres.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    /// «C-03 · Letra JJ, C-07 · Letra Z1 y M-34 · Letra A», para VoiceOver.
    private func lineas(de grupo: [RouteChangeAlert]) -> String {
        let nombres = nombres(de: grupo)
        let formato = ListFormatter()
        formato.locale = FormatoFecha.localeActivo
        return formato.string(from: nombres) ?? nombres.joined(separator: ", ")
    }

    /// Una ficha por código de línea con sus letras: «CT-23» + «B · BC».
    private func fichas(de grupo: [RouteChangeAlert]) -> [FichaLinea] {
        var fichas: [FichaLinea] = []
        for nombre in nombres(de: grupo) {
            let partes = nombre.components(separatedBy: L.t(" · Letra ", " · Letter "))
            let codigo = partes[0]
            let letra = partes.count > 1 ? partes[1] : nil
            if let indice = fichas.firstIndex(where: { $0.codigo == codigo }) {
                if let letra { fichas[indice].letras.append(letra) }
            } else {
                fichas.append(FichaLinea(codigo: codigo, letras: letra.map { [$0] } ?? []))
            }
        }
        return fichas
    }

    var body: some View {
        NavigationStack {
            List {
                ForEach(grupos, id: \.first?.id) { grupo in
                    Section {
                        TarjetaCambioRuta(aviso: grupo[0], fichas: fichas(de: grupo),
                                          lineasAccesibles: lineas(de: grupo),
                                          tieneCalleNueva: grupo.contains { !$0.calleNueva.isEmpty })
                    }
                }
                Section {
                    DisclosureGroup {
                        ForEach(MotivoCambioRuta.allCases) { motivo in
                            Label {
                                Text(motivo.titulo)
                            } icon: {
                                Image(systemName: motivo.icono)
                                    .foregroundStyle(motivo.tinta)
                            }
                        }
                        Label {
                            Text(L.t("Calle por la que va ahora", "Street it now takes"))
                        } icon: {
                            MuestraLinea(punteada: false)
                        }
                        Label {
                            Text(L.t("Tramo que deja de recorrer", "Stretch it no longer covers"))
                        } icon: {
                            MuestraLinea(punteada: true)
                        }
                    } label: {
                        Label(L.t("Qué significa cada color", "What each color means"),
                              systemImage: "paintpalette")
                    }
                }
                Section {
                } footer: {
                    Text(L.f("Reportes de la comunidad. Un cambio se muestra cuando lo confirman {0} cuentas distintas. Para confirmarlo o corregirlo, usa Reportar.",
                             "Community reports. A change is shown once {0} different accounts confirm it. To confirm or correct it, use Report.",
                             ["\(quorum)"]))
                }
            }
            .navigationTitle(L.t("Cambios confirmados", "Confirmed changes"))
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
}

/// Código de línea con las letras afectadas.
private struct FichaLinea: Identifiable {
    let codigo: String
    var letras: [String]
    var id: String { codigo }
}

/// Un cambio confirmado: motivo y lugar, líneas como fichas, la vía nueva y la
/// leyenda del trazo con las mismas muestras que el mapa.
private struct TarjetaCambioRuta: View {
    let aviso: RouteChangeAlert
    let fichas: [FichaLinea]
    let lineasAccesibles: String
    let tieneCalleNueva: Bool
    @ScaledMetric(relativeTo: .headline) private var lado: CGFloat = 36

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 12) {
                Image(systemName: aviso.motivo.icono)
                    .font(.headline)
                    .foregroundStyle(aviso.motivo.tinta)
                    .frame(width: lado, height: lado)
                    .background(aviso.motivo.tinta.opacity(0.16),
                                in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(aviso.motivo.tituloAviso)
                        .font(.headline)
                        .foregroundStyle(aviso.motivo.tinta)
                    Text(aviso.place)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }

            if !fichas.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text(aviso.motivo.cambiaRecorrido
                         ? (fichas.count == 1 ? L.t("Línea afectada", "Affected line")
                                              : L.t("Líneas afectadas", "Affected lines"))
                         : L.t("Reportado desde", "Reported from"))
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.secondary)
                    FlujoFichas(espacio: 6) {
                        ForEach(fichas) { ficha in
                            FichaLineaVista(ficha: ficha)
                        }
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(lineasAccesibles)
                    if !aviso.motivo.cambiaRecorrido {
                        Text(L.t("Afecta a las líneas que pasan por aquí.",
                                 "Affects the lines that pass here."))
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            if let via = aviso.via?.trimmingCharacters(in: .whitespacesAndNewlines), !via.isEmpty {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Image(systemName: "arrow.triangle.turn.up.right.diamond.fill")
                        .foregroundStyle(aviso.motivo.tinta)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L.t("Ahora va por", "Now runs along"))
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Text(via)
                            .font(.body.weight(.medium))
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(aviso.motivo.tinta.opacity(0.1),
                            in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .accessibilityElement(children: .combine)
            }

            if tieneCalleNueva || aviso.coordenadaFin != nil {
                VStack(alignment: .leading, spacing: 6) {
                    if tieneCalleNueva {
                        Label {
                            Text(L.t("Calle por la que va ahora", "Street it now takes"))
                        } icon: {
                            MuestraLinea(punteada: false, tinta: aviso.motivo.tinta)
                        }
                    }
                    Label {
                        Text(L.t("Tramo que deja de recorrer", "Stretch it no longer covers"))
                    } icon: {
                        MuestraLinea(punteada: true, tinta: aviso.motivo.tinta)
                    }
                }
                .font(.footnote)
                .foregroundStyle(.secondary)
                .accessibilityElement(children: .combine)
                .accessibilityLabel(tieneCalleNueva
                    ? L.t("En el mapa, la línea continua es la calle por la que va ahora; la punteada, el tramo que deja de recorrer.",
                          "On the map, the solid line is the street it now takes; the dotted one, the stretch it no longer covers.")
                    : L.t("En el mapa, el tramo punteado es el que la línea deja de recorrer.",
                          "On the map, the dotted stretch is the part the line no longer covers."))
            }

            Divider()

            Label(aviso.detalleVigencia,
                  systemImage: aviso.esSimulado ? "theatermasks" : "person.2")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.vertical, 6)
    }
}

/// Ficha de una línea: código en negrita y sus letras.
private struct FichaLineaVista: View {
    let ficha: FichaLinea

    var body: some View {
        HStack(spacing: 6) {
            Text(ficha.codigo)
                .font(.subheadline.weight(.bold))
                .monospacedDigit()
            if !ficha.letras.isEmpty {
                Text(ficha.letras.joined(separator: " · "))
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Color(uiColor: .tertiarySystemFill), in: Capsule())
    }
}

/// Coloca las fichas en filas y salta de línea cuando no caben.
private struct FlujoFichas: Layout {
    var espacio: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let filas = filas(ancho: proposal.width ?? .infinity, subviews: subviews)
        let alto = filas.map(\.alto).reduce(0, +) + espacio * CGFloat(max(filas.count - 1, 0))
        let ancho = filas.map(\.ancho).max() ?? 0
        return CGSize(width: proposal.width ?? ancho, height: alto)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for fila in filas(ancho: bounds.width, subviews: subviews) {
            var x = bounds.minX
            for indice in fila.indices {
                let tamano = subviews[indice].sizeThatFits(.unspecified)
                subviews[indice].place(at: CGPoint(x: x, y: y),
                                       proposal: ProposedViewSize(width: min(tamano.width, bounds.width),
                                                                  height: tamano.height))
                x += tamano.width + espacio
            }
            y += fila.alto + espacio
        }
    }

    private func filas(ancho: CGFloat, subviews: Subviews) -> [(indices: [Int], ancho: CGFloat, alto: CGFloat)] {
        var filas: [(indices: [Int], ancho: CGFloat, alto: CGFloat)] = []
        var actual: (indices: [Int], ancho: CGFloat, alto: CGFloat) = ([], 0, 0)
        for indice in subviews.indices {
            let tamano = subviews[indice].sizeThatFits(.unspecified)
            let necesario = actual.indices.isEmpty ? tamano.width : actual.ancho + espacio + tamano.width
            if !actual.indices.isEmpty && necesario > ancho {
                filas.append(actual)
                actual = ([indice], min(tamano.width, ancho), tamano.height)
            } else {
                actual = (actual.indices + [indice], min(necesario, ancho), max(actual.alto, tamano.height))
            }
        }
        if !actual.indices.isEmpty { filas.append(actual) }
        return filas
    }
}

/// Mantiene en el mapa los cambios confirmados mientras la pantalla está
/// visible y en primer plano. Fuera de eso no conserva la conexión abierta, y
/// al perderla retira los avisos en lugar de mostrarlos sin vigencia conocida.
struct CambiosRutaEnMapaModifier: ViewModifier {
    let vm: MapaViewModel
    let rutaViaje: DetectionRouteGeometry?
    let activo: Bool
    /// GPS compartido para el formulario del desvío grabado.
    let locationService: LocationServiceProtocol
    /// El servidor aceptó el reporte con el trazo grabado.
    var alEnviarDesvio: () -> Void = {}
    @StateObject private var servicio = RouteChangesService()

    func body(content: Content) -> some View {
        content
            .onChange(of: activo, initial: true) { _, activo in
                if activo { servicio.start() } else { servicio.stop() }
            }
            .onDisappear { servicio.stop() }
            .onChange(of: servicio.alerts, initial: true) { _, _ in sincronizar() }
            .onChange(of: vm.itinerario?.optionID) { _, _ in sincronizar() }
            .onChange(of: rutaViaje?.id) { _, _ in sincronizar() }
            .onChange(of: vm.rutasPorId.count) { _, _ in sincronizar() }
            // Al cerrarla, el aviso sigue dibujado un tiempo en el mapa.
            .sheet(item: Binding(get: { vm.cambiosSeleccionados },
                                 set: { vm.cambiosSeleccionados = $0 }),
                   onDismiss: { vm.mantenerCambiosDestacados() }) { seleccion in
                CambiosRutaDetalleSheet(avisos: seleccion.avisos, quorum: servicio.quorum,
                                        nombreLinea: { vm.nombreLinea(delCambio: $0) })
            }
            // Reutiliza la conexión del mapa: el formulario ya llega listo.
            .sheet(item: Binding(get: { vm.desvioPorReportar },
                                 set: { vm.desvioPorReportar = $0 })) { desvio in
                RouteChangesSheet(service: servicio, initialRouteID: desvio.routeID,
                                  locationService: locationService, desvioGrabado: desvio,
                                  alEnviarTrazo: alEnviarDesvio)
                    .seguirTemaForzado()
                    .presentationDetents([.large])
            }
    }

    @MainActor
    private func sincronizar() {
        vm.actualizarCambiosRuta(servicio.alerts, rutaViaje: rutaViaje)
    }
}

/// Propone reportar el desvío que grabó «Estoy en un micro». Aparece cuando el
/// micro retoma su recorrido; nada se envía sin que el usuario lo confirme.
struct AvisoDesvioDetectado: View {
    let desvio: TrazadorDesvio.Desvio
    let onReportar: () -> Void
    let onDescartar: () -> Void
    @Environment(\.dynamicTypeSize) private var textSize

    private var largo: String {
        Measurement(value: desvio.longitud, unit: UnitLength.meters)
            .formatted(.measurement(width: .abbreviated, usage: .road).locale(FormatoFecha.localeActivo))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: MotivoCambioRuta.desvio.icono)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(MotivoCambioRuta.desvio.tinta)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(L.t("¿El micro tomó otra calle?", "Did the bus take another street?"))
                        .font(.headline)
                        .foregroundStyle(Color.onSurface)
                    Text(L.f("Grabamos {0} fuera de su recorrido. Repórtalo para que otros vean la calle nueva.",
                             "We recorded {0} off its route. Report it so others can see the new street.",
                             [largo]))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            if textSize.isAccessibilitySize {
                VStack(spacing: 8) {
                    botonReportar
                    botonDescartar
                }
            } else {
                HStack(spacing: 10) {
                    botonDescartar
                    botonReportar
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .shadow(color: .black.opacity(0.12), radius: 10, x: 0, y: 4)
        .accessibilityElement(children: .contain)
        .onAppear {
            AccessibilityNotification.Announcement(
                L.t("Posible desvío grabado", "Possible detour recorded")).post()
        }
    }

    private var botonReportar: some View {
        Button(action: onReportar) {
            Text(L.t("Reportar desvío", "Report detour"))
                .frame(maxWidth: .infinity, minHeight: 44)
        }
        .buttonStyle(.borderedProminent)
    }

    private var botonDescartar: some View {
        Button(action: onDescartar) {
            Text(L.t("Ahora no", "Not now"))
                .frame(maxWidth: .infinity, minHeight: 44)
        }
        .buttonStyle(.bordered)
    }
}
