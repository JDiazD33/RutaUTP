import SwiftUI
import MapKit

struct MapHeaderView: View {
    @Environment(\.colorScheme) private var colorScheme
    let vm: MapaViewModel
    @Binding var mostrarDrawer: Bool

    private var acento: Color { colorScheme == .dark ? .primaryFixed : .appPrimary }

    // MARK: - Header
    var body: some View {
        HStack(spacing: 12) {
            BotonMenuMapa(menuAbierto: $mostrarDrawer)

            VStack(alignment: .leading, spacing: 3) {
                Text(vm.busesUTPActivos ? L.t("Buses UTP", "UTP buses") : L.t("Mapa", "Map"))
                    .font(.title.weight(.semibold))
                    .foregroundStyle(Color.onSurface)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)

                if vm.fuenteFlota == .real {
                    // Tener credenciales no demuestra que hayan llegado posiciones.
                    // El proveedor elimina los vehículos cuando sus datos caducan.
                    let hayDatosRecientes = vm.hayPosicionesRealesRecientes
                    Text(hayDatosRecientes
                         ? L.t("DATOS RECIENTES", "RECENT DATA")
                         : L.t("ESPERANDO DATOS", "WAITING FOR DATA"))
                        .font(.caption2.weight(.semibold))
                        // Gris del sistema en ambos estados: el texto ya los distingue y
                        // el verde competía con las líneas y los micros del mapa.
                        .foregroundStyle(Color(uiColor: .secondaryLabel))
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityLabel(hayDatosRecientes
                            ? L.t("Posiciones recientes de vehículos", "Recent vehicle positions")
                            : L.t("Esperando posiciones de vehículos", "Waiting for vehicle positions"))
                }
            }

            Spacer(minLength: 8)

            Image(systemName: "map")
                .font(.title3)
                .foregroundStyle(acento)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 8)
        .frame(minHeight: 60)
        .background(Color.appSurface)
        .overlay(
            Rectangle()
                .fill(Color.outlineVariant.opacity(0.25))
                .frame(height: 1),
            alignment: .bottom
        )
    }
}

/// Mismo acceso al menú en la vista inicial y durante un viaje.
///
/// VoiceOver: al cerrarse el menú, el foco vuelve a este botón. El menú vive
/// fuera de las pestañas y el botón deja de estar oculto en la misma
/// actualización que lo cierra; pedir el foco en ese instante no es fiable, por
/// eso se espera a que termine la salida del panel (`FocoAccesible`).
struct BotonMenuMapa: View {
    @Environment(\.colorScheme) private var colorScheme
    @Binding var menuAbierto: Bool
    @AccessibilityFocusState(for: .voiceOver) private var enfocado: Bool
    @State private var visible = false
    @State private var tareaFoco: Task<Void, Never>?

    private var acento: Color { colorScheme == .dark ? .primaryFixed : .appPrimary }

    var body: some View {
        Button {
            AppHaptics.impact(.light)
            menuAbierto = true
        } label: {
            Image(systemName: "line.3.horizontal")
                .font(.body.weight(.semibold))
                .foregroundStyle(acento)
                .frame(minWidth: 44, minHeight: 44)
                .background(.regularMaterial, in: Circle())
                .overlay {
                    Circle()
                        .strokeBorder(Color(uiColor: .separator).opacity(0.35), lineWidth: 0.5)
                        .allowsHitTesting(false)
                }
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L.t("Abrir menú", "Open menu"))
        .accessibilityFocused($enfocado)
        .onChange(of: menuAbierto) { _, abierto in
            tareaFoco?.cancel()
            // Un valor que ya era verdadero no mueve el foco: se reinicia al
            // abrir para que el regreso sea siempre un cambio.
            guard !abierto else {
                enfocado = false
                return
            }
            tareaFoco = Task { @MainActor in
                // Otra pestaña o pantalla pudo ocupar el lugar del mapa.
                guard await FocoAccesible.esperar(), visible, !menuAbierto else { return }
                enfocado = true
            }
        }
        .onAppear { visible = true }
        .onDisappear {
            visible = false
            tareaFoco?.cancel()
        }
    }
}
