//
//  BuscarDestinoSheet.swift
//  RutaUTP
//
//  Hoja «Buscar destino», que se abre al tocar «¿A dónde vas hoy?». Reúne lo
//  ya buscado, los lugares guardados y las sugerencias de Apple.
//
//  Antes la lista se desplegaba sobre el mapa, apretada entre el buscador y el
//  teclado, y desaparecía al cerrar el teclado. En la hoja, deslizar o tocar la
//  lista cierra el teclado y deja todos los lugares a la vista.
//

import SwiftUI
import MapKit

/// Destino elegido en la hoja. `MapaView` lo aplica igual que el resto de
/// entradas de destino, con la misma transición de cámara y paneles.
enum DestinoBuscado {
    /// «Buscar» del teclado o la fila «Buscar «…»»: el mejor resultado.
    case texto(String)
    case sugerencia(MKLocalSearchCompletion)
    /// Sin red: paradero o lugar guardado del iPhone.
    case local(SugerenciaLocal)
    case reciente(LugarBuscado)
    case guardado(LugarGuardado)
}

struct BuscarDestinoSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    let vm: MapaViewModel
    let onElegir: (DestinoBuscado) -> Void

    /// Texto propio de la hoja: cerrarla sin elegir no toca el destino actual.
    @State private var consulta = ""
    @FocusState private var campoEnfocado: Bool
    @State private var pestana: Pestana = .sugeridos
    @State private var lugarPorQuitar: LugarGuardado?
    @State private var confirmarBorrarHistorial = false
    @State private var avisoGuardado: String?
    @ScaledMetric(relativeTo: .body) private var ladoIcono: CGFloat = 40

    private enum Pestana: Hashable { case sugeridos, guardados }

    private var acento: Color { colorScheme == .dark ? .primaryFixed : .appPrimary }
    private var texto: String { consulta.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var fondoNeutro: Color { Color.onSurfaceVariant.opacity(0.12) }

    var body: some View {
        NavigationStack {
            List {
                switch pestana {
                case .sugeridos: sugeridos
                case .guardados: guardados
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(Color.appBackground)
            // Deslizar o tocar la lista cierra el teclado y la lista sigue a la vista.
            .scrollDismissesKeyboard(.immediately)
            .simultaneousGesture(TapGesture().onEnded { campoEnfocado = false })
            .overlay { estadoVacio }
            .safeAreaInset(edge: .top, spacing: 0) { cabecera }
            .tint(Color.appAccent)
            .navigationTitle(L.t("Buscar destino", "Search destination"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L.t("Cerrar", "Close")) { dismiss() }
                }
            }
            .confirmationDialog(
                L.f("¿Quitar «{0}» de Guardados?", "Remove “{0}” from Saved?", [lugarPorQuitar?.nombre ?? ""]),
                isPresented: Binding(get: { lugarPorQuitar != nil }, set: { if !$0 { lugarPorQuitar = nil } }),
                titleVisibility: .visible,
                presenting: lugarPorQuitar
            ) { lugar in
                Button(L.t("Quitar", "Remove"), role: .destructive) { quitar(lugar) }
                Button(L.t("Cancelar", "Cancel"), role: .cancel) {}
            } message: { _ in
                Text(L.t("También dejará de aparecer en Guardado.", "It will also disappear from Saved."))
            }
            .confirmationDialog(L.t("¿Borrar el historial de búsqueda?", "Clear search history?"),
                                isPresented: $confirmarBorrarHistorial, titleVisibility: .visible) {
                Button(L.t("Borrar historial", "Clear history"), role: .destructive) { vm.borrarHistorial() }
                Button(L.t("Cancelar", "Cancel"), role: .cancel) {}
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .onAppear {
            // Guardado puede haber cambiado en otra pestaña; las sugerencias
            // de una búsqueda anterior no deben aparecer al escribir.
            vm.refrescarDestinos()
            vm.actualizarTextoBusqueda("")
        }
        .task {
            // Enfocar en el mismo instante de la presentación no siempre abre
            // el teclado: se espera a que la hoja empiece a subir.
            try? await Task.sleep(for: .milliseconds(150))
            guard !Task.isCancelled else { return }
            campoEnfocado = true
        }
        .onChange(of: consulta) { _, nuevo in vm.actualizarTextoBusqueda(nuevo) }
        // Si la red cambia mientras se escribe, la lista cambia de fuente.
        .onChange(of: vm.usaBusquedaLocal) { _, _ in vm.actualizarTextoBusqueda(consulta) }
    }

    // MARK: - Cabecera fija: campo y selector

    private var cabecera: some View {
        VStack(spacing: 12) {
            campoBusqueda
            Picker(L.t("Lista de destinos", "Destination list"), selection: $pestana) {
                Text(L.t("Sugeridos", "Suggested")).tag(Pestana.sugeridos)
                Text(L.t("Guardados", "Saved")).tag(Pestana.guardados)
            }
            .pickerStyle(.segmented)
            if let avisoGuardado {
                Label(avisoGuardado, systemImage: "exclamationmark.triangle")
                    .font(.footnote)
                    .foregroundStyle(Color.appError)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 6)
        .background(Color.appBackground)
    }

    private var campoBusqueda: some View {
        HStack(spacing: 10) {
            Image(systemName: vm.usaBusquedaLocal ? "wifi.slash" : "magnifyingglass")
                .foregroundStyle(Color.onSurfaceVariant)
                .accessibilityHidden(true)
            TextField(vm.usaBusquedaLocal
                      ? L.t("Paradero o lugar guardado", "Stop or saved place")
                      : L.t("¿A dónde vas hoy?", "Where to today?"),
                      text: $consulta)
                .font(.body)
                .foregroundStyle(Color.onSurface)
                .focused($campoEnfocado)
                .submitLabel(.search)
                .onSubmit { buscarTexto() }
                .accessibilityHint(vm.usaBusquedaLocal
                    ? L.t("Sin conexión: busca entre los paraderos y tus lugares guardados",
                          "No connection: searches stops and your saved places")
                    : "")
            if !consulta.isEmpty {
                Button { consulta = "" } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(Color.onSurfaceVariant.opacity(0.6))
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L.t("Limpiar búsqueda", "Clear search"))
            }
        }
        .padding(.leading, 12)
        .padding(.trailing, consulta.isEmpty ? 12 : 0)
        .frame(minHeight: 48)
        .background(Color.surfaceContainerLow, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    // MARK: - Sugeridos

    @ViewBuilder
    private var sugeridos: some View {
        if texto.isEmpty {
            if !vm.historialBusqueda.isEmpty {
                Section {
                    ForEach(vm.historialBusqueda) { filaReciente($0) }
                } header: {
                    HStack {
                        Text(L.t("Recientes", "Recent"))
                        Spacer(minLength: 8)
                        Button(L.t("Borrar", "Clear")) { confirmarBorrarHistorial = true }
                            .font(.footnote.weight(.semibold))
                            .accessibilityLabel(L.t("Borrar historial", "Clear history"))
                    }
                }
            }
        } else {
            Section {
                // Con el teclado cerrado al deslizar, esta fila hace de «Buscar».
                Button { buscarTexto() } label: {
                    fila(icono: "magnifyingglass", fondo: fondoNeutro, tinta: acento,
                         titulo: L.f("Buscar «{0}»", "Search for “{0}”", [texto]), detalle: "")
                }
                .buttonStyle(.plain)
                ForEach(Array(vm.historialBusqueda.filter { $0.coincide(con: texto) }.prefix(3))) {
                    filaReciente($0)
                }
            }
            if vm.usaBusquedaLocal {
                seccionLocal
            } else if !vm.sugerenciasBusqueda.isEmpty {
                Section(L.t("Sugerencias", "Suggestions")) {
                    ForEach(vm.sugerenciasBusqueda, id: \.self) { filaSugerencia($0) }
                }
            }
        }
    }

    /// Sin red: paraderos del feed y lugares guardados del iPhone.
    private var seccionLocal: some View {
        Section {
            if vm.buscandoLocal && vm.sugerenciasLocales.isEmpty {
                ProgressView(L.t("Buscando en el iPhone…", "Searching on this iPhone…"))
            } else if vm.sugerenciasLocales.isEmpty {
                Text(L.t("Ningún paradero ni lugar guardado coincide. Prueba con el nombre de una avenida o de un paradero.",
                         "No stop or saved place matches. Try the name of an avenue or a stop."))
                    .font(.subheadline)
                    .foregroundStyle(Color.onSurfaceVariant)
            } else {
                ForEach(vm.sugerenciasLocales) { filaLocal($0) }
            }
        } header: {
            Label(ConectividadService.shared.estado == .sinConexion
                  ? L.t("Sin conexión · datos del iPhone", "No connection · data on this iPhone")
                  : L.t("Modo offline · datos del iPhone", "Offline mode · data on this iPhone"),
                  systemImage: "wifi.slash")
        }
    }

    // MARK: - Guardados

    @ViewBuilder
    private var guardados: some View {
        let lugares = guardadosVisibles
        let otros = lugares.filter { !$0.esParadero }
        let paraderos = lugares.filter(\.esParadero)
        if !otros.isEmpty {
            Section(L.t("Lugares guardados", "Saved places")) {
                ForEach(otros) { filaGuardado($0) }
            }
        }
        if !paraderos.isEmpty {
            Section(L.t("Paraderos guardados", "Saved stops")) {
                ForEach(paraderos) { filaGuardado($0) }
            }
        }
    }

    private var guardadosVisibles: [LugarGuardado] {
        let conUbicacion = vm.lugaresParaChips.filter { $0.coordinate.map(CLLocationCoordinate2DIsValid) == true }
        guard !texto.isEmpty else { return conUbicacion }
        return conUbicacion.filter {
            $0.nombre.localizedStandardContains(texto) || $0.direccion.localizedStandardContains(texto)
        }
    }

    @ViewBuilder
    private var estadoVacio: some View {
        switch pestana {
        case .sugeridos:
            if texto.isEmpty && vm.historialBusqueda.isEmpty {
                ContentUnavailableView {
                    Label(L.t("Sin búsquedas recientes", "No recent searches"), systemImage: "clock")
                } description: {
                    Text(L.t("Aquí aparecerán los lugares que busques.", "Places you search for will appear here."))
                }
            }
        case .guardados:
            if guardadosVisibles.isEmpty {
                ContentUnavailableView {
                    Label(L.t("Ningún lugar guardado coincide.", "No saved place matches."), systemImage: "bookmark")
                } description: {
                    Text(L.t("Toca el marcador junto a un lugar buscado para guardarlo.",
                             "Tap the bookmark next to a searched place to save it."))
                }
            }
        }
    }

    // MARK: - Filas

    /// Reloj (ya se buscó) y marcador para guardarlo. Deslizar la fila la
    /// quita del historial.
    private func filaReciente(_ lugar: LugarBuscado) -> some View {
        HStack(spacing: 4) {
            Button { elegir(.reciente(lugar)) } label: {
                fila(icono: "clock", fondo: fondoNeutro, tinta: Color.onSurfaceVariant,
                     titulo: lugar.titulo, detalle: lugar.detalle)
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(lugar.titulo)
            .accessibilityValue([L.t("Buscado antes", "Searched before"), lugar.detalle]
                .filter { !$0.isEmpty }.joined(separator: ", "))
            .accessibilityHint(L.t("Busca una ruta hasta este lugar", "Finds a route to this place"))
            marcador(de: lugar.titulo,
                     guardado: vm.lugarGuardado(titulo: lugar.titulo, coordenada: lugar.coordenada)) {
                guardar(lugar)
            }
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            Button(role: .destructive) { vm.quitarDelHistorial(lugar) } label: {
                Label(L.t("Quitar del historial", "Remove from history"), systemImage: "trash")
            }
        }
    }

    private func filaGuardado(_ lugar: LugarGuardado) -> some View {
        let detalle = lugar.direccion.isEmpty ? lugar.categoria.label : lugar.direccion
        return HStack(spacing: 4) {
            Button { elegir(.guardado(lugar)) } label: {
                fila(icono: lugar.icono, fondo: Color.appPrimary.opacity(0.1), tinta: Color.appAccent,
                     titulo: lugar.nombre, detalle: detalle)
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(lugar.nombre)
            .accessibilityValue(detalle)
            .accessibilityHint(L.t("Busca una ruta hasta este lugar", "Finds a route to this place"))
            marcador(de: lugar.nombre, guardado: lugar) {}
        }
        .swipeActions(edge: .trailing) {
            if !lugar.esFijo {
                // Sin rol destructivo: la fila solo se quita tras confirmar.
                Button { lugarPorQuitar = lugar } label: {
                    Label(L.t("Quitar de Guardados", "Remove from Saved"), systemImage: "bookmark.slash")
                }
                .tint(.red)
            }
        }
    }

    private func filaSugerencia(_ sugerencia: MKLocalSearchCompletion) -> some View {
        Button { elegir(.sugerencia(sugerencia)) } label: {
            fila(icono: "mappin", fondo: fondoNeutro, tinta: acento,
                 titulo: sugerencia.title, detalle: sugerencia.subtitle)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(sugerencia.title)
        .accessibilityValue(sugerencia.subtitle)
        .accessibilityHint(L.t("Busca una ruta hasta este lugar", "Finds a route to this place"))
    }

    private func filaLocal(_ sugerencia: SugerenciaLocal) -> some View {
        Button { elegir(.local(sugerencia)) } label: {
            fila(icono: sugerencia.icono, fondo: fondoNeutro, tinta: acento,
                 titulo: sugerencia.titulo, detalle: sugerencia.detalle)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(sugerencia.titulo)
        .accessibilityValue(sugerencia.detalle)
        .accessibilityHint(L.t("Busca una ruta hasta este lugar con los datos del iPhone",
                               "Finds a route to this place using data on this iPhone"))
    }

    private func fila(icono: String, fondo: Color, tinta: Color, titulo: String, detalle: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icono)
                .font(.body.weight(.semibold))
                .foregroundStyle(tinta)
                .frame(width: ladoIcono, height: ladoIcono)
                .background(fondo, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
                Text(titulo)
                    .font(.body.weight(.medium))
                    .foregroundStyle(Color.onSurface)
                    .lineLimit(2)
                if !detalle.isEmpty {
                    Text(detalle)
                        .font(.subheadline)
                        .foregroundStyle(Color.onSurfaceVariant)
                        .lineLimit(2)
                }
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 4)
        }
        .padding(.vertical, 4)
        .frame(minHeight: 52)
        .contentShape(Rectangle())
    }

    /// Marcador vacío: guarda el lugar. Lleno: ya está en Guardado y pide
    /// confirmación para quitarlo. Los lugares fijos de la app no se quitan.
    @ViewBuilder
    private func marcador(de titulo: String, guardado: LugarGuardado?,
                          guardar: @escaping () -> Void) -> some View {
        if let guardado {
            if guardado.esFijo {
                iconoMarcador(lleno: true)
                    .accessibilityLabel(L.t("Guardado", "Saved"))
            } else {
                Button { lugarPorQuitar = guardado } label: { iconoMarcador(lleno: true) }
                    .buttonStyle(.plain)
                    .accessibilityLabel(L.t("Quitar de Guardados", "Remove from Saved"))
                    .accessibilityValue(titulo)
            }
        } else {
            Button(action: guardar) { iconoMarcador(lleno: false) }
                .buttonStyle(.plain)
                .accessibilityLabel(L.t("Guardar lugar", "Save place"))
                .accessibilityValue(titulo)
        }
    }

    private func iconoMarcador(lleno: Bool) -> some View {
        Image(systemName: lleno ? "bookmark.fill" : "bookmark")
            .font(.body.weight(.semibold))
            .foregroundStyle(acento)
            .frame(width: 36, height: 36)
            .background(Circle().fill(fondoNeutro))
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
    }

    // MARK: - Acciones

    private func elegir(_ destino: DestinoBuscado) {
        campoEnfocado = false
        onElegir(destino)
    }

    private func buscarTexto() {
        guard !texto.isEmpty else { return }
        elegir(.texto(texto))
    }

    private func guardar(_ lugar: LugarBuscado) {
        guard vm.guardarLugarBuscado(lugar) else {
            avisarFalloGuardado()
            return
        }
        avisoGuardado = nil
        AppHaptics.success()
        AccessibilityNotification.Announcement(L.t("Guardado en tus lugares", "Saved to your places")).post()
    }

    private func quitar(_ lugar: LugarGuardado) {
        guard vm.quitarLugarGuardado(lugar) else {
            avisarFalloGuardado()
            return
        }
        avisoGuardado = nil
        AccessibilityNotification.Announcement(L.t("Quitado de Guardados", "Removed from Saved")).post()
    }

    private func avisarFalloGuardado() {
        let aviso = L.t("No se pudieron cambiar tus lugares guardados.", "Couldn't update your saved places.")
        avisoGuardado = aviso
        AppHaptics.warning()
        AccessibilityNotification.Announcement(aviso).post()
    }
}
