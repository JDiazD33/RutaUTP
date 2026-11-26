import SwiftUI
import MapKit

struct MapSearchPanel: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Bindable var vm: MapaViewModel
    /// Abre la hoja «Buscar destino» (ver BuscarDestinoSheet). La búsqueda ya
    /// no se escribe sobre el mapa: la lista y el teclado viven en esa hoja.
    @Binding var mostrarBuscador: Bool
    @Binding var showDestinosGuardados: Bool
    @AccessibilityFocusState private var guardadosEnfocados: Bool

    private var acento: Color { colorScheme == .dark ? .primaryFixed : .appPrimary }
    private var animacionBusqueda: Animation? {
        reduceMotion ? nil : .smooth(duration: 0.25)
    }
    private var textoGuia: String {
        vm.usaBusquedaLocal
            ? L.t("Paradero o lugar guardado", "Stop or saved place")
            : L.t("¿A dónde vas hoy?", "Where to today?")
    }

    /// Abre los mismos paraderos que se guardan desde Seguridad.
    private var botonDestinosGuardados: some View {
        Button {
            AppHaptics.impact(.light)
            showDestinosGuardados = true
        } label: {
            Image(systemName: "bookmark.fill")
                .font(.body.weight(.semibold))
                .foregroundStyle(acento)
                .frame(minWidth: 30, minHeight: 30)
                .background(
                    Circle().fill(Color.surfaceContainer)
                )
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L.t("Paraderos y lugares guardados", "Saved stops and places"))
        .accessibilityFocused($guardadosEnfocados)
        .accessibilityHint(L.t("Elige un destino guardado para calcular cómo llegar.",
                              "Choose a saved destination to find directions."))
    }

    // MARK: - Search panel
    var body: some View {
        VStack(spacing: 8) {
            barraBusqueda

            // Sin red: resultado vacío al confirmar el texto
            if let aviso = vm.avisoBusquedaLocal {
                Label(aviso, systemImage: "wifi.slash")
                    .font(.footnote)
                    .foregroundStyle(Color.onSurfaceVariant)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .transition(.opacity)
            }

            // Chips
            destinosRapidos
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(.ultraThinMaterial)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(Color.outlineVariant.opacity(0.30), lineWidth: 0.5)
        )
        .shadow(color: .black.opacity(0.06), radius: 6, x: 0, y: 2)
        .animation(animacionBusqueda, value: vm.avisoBusquedaLocal)
        .animation(animacionBusqueda, value: vm.destinos.map(\.id))
        .onChange(of: showDestinosGuardados) { _, abierto in
            if !abierto && vm.busquedaResultado == nil { guardadosEnfocados = true }
        }
    }

    /// Parece un campo de búsqueda y abre la hoja, como en otras apps de viaje.
    /// Muestra el destino elegido o, sin destino, la pregunta de siempre.
    private var barraBusqueda: some View {
        HStack(spacing: 10) {
            Button {
                mostrarBuscador = true
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: vm.usaBusquedaLocal ? "wifi.slash" : "magnifyingglass")
                        .foregroundStyle(.onSurfaceVariant)
                        .font(.body)
                        .frame(minWidth: 22)
                    Text(vm.textoBusqueda.isEmpty ? textoGuia : vm.textoBusqueda)
                        .font(.body)
                        .foregroundStyle(vm.textoBusqueda.isEmpty ? Color.onSurfaceVariant : Color.onSurface)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(textoGuia)
            .accessibilityValue(vm.textoBusqueda)
            .accessibilityHint(vm.usaBusquedaLocal
                ? L.t("Sin conexión: busca entre los paraderos y tus lugares guardados",
                      "No connection: searches stops and your saved places")
                : L.t("Abre la búsqueda de destinos", "Opens destination search"))
            estadoBusqueda

            botonDestinosGuardados
        }
        // El botón de guardados ya aporta los 44 pt táctiles: la barra no
        // necesita relleno vertical extra para cumplirlos.
        .padding(.leading, 12)
        .padding(.trailing, 4)
        .padding(.vertical, 2)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.surfaceContainerLow))
    }

    @ViewBuilder
    private var estadoBusqueda: some View {
        if vm.buscando {
            ProgressView()
                .scaleEffect(0.8)
                .accessibilityLabel(L.t("Buscando destino", "Searching for destination"))
        } else if !vm.textoBusqueda.isEmpty {
            Button {
                vm.limpiar()
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(.onSurfaceVariant.opacity(0.5))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L.t("Borrar destino y ruta", "Clear destination and route"))
            .frame(minWidth: 44, minHeight: 44)
        }
    }

    private var destinosRapidos: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(vm.destinos) { destino in
                    chip(destino)
                        .transition(.opacity)
                }
            }
            // Respiración para la manita del distintivo: el ScrollView
            // recorta todo lo que sale del contenido y la parte de arriba
            // (y la derecha del último chip) se veía a la mitad.
            .padding(.leading, 2)
            .padding(.trailing, 10)
            .padding(.top, 6)
        }
    }

    private func chip(_ destino: DestinoChip) -> some View {
        let activo = vm.destinoSeleccionado?.id == destino.id
            && vm.destinoSeleccionado?.lat == destino.lat
            && vm.destinoSeleccionado?.lon == destino.lon
        return Button {
            SeniasPresenter.shared.ejecutarTrasVerSenia(clave: destino.claveSenia) {
                vm.seleccionar(destino: destino)
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: destino.icon)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(acento)
                    .frame(minWidth: 20)
                Text(destino.label)
                    .font(.subheadline.weight(.medium))
                    .lineLimit(1)
                if activo {
                    Image(systemName: "checkmark")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(acento)
                        .transition(.opacity)
                }
            }
            .foregroundStyle(Color.onSurface)
            .padding(.horizontal, 10)
            .frame(minHeight: 34)
            .background(activo ? acento.opacity(0.12) : Color.surfaceContainerLow, in: Capsule())
            .overlay(Capsule().stroke(activo ? acento.opacity(0.45) : Color.clear, lineWidth: 0.5))
            // Compacto a la vista, con un área cómoda para tocar.
            .frame(minHeight: 44)
            .contentShape(Rectangle())
            .animation(animacionBusqueda, value: activo)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(destino.label)
        .accessibilityValue(activo ? L.t("Seleccionado", "Selected") : "")
        .accessibilityAddTraits(activo ? .isSelected : [])
        .accessibilityHint(L.t("Mostrar este destino en el mapa", "Show this destination on the map"))
        .seniable(destino.claveSenia, conGesto: false)
    }
}
