import SwiftUI

/// La empresa es un borrador hasta que el usuario confirma una sede o elige continuar sin ella.
struct SedeTrabajoSheet: View {
    let empresa: TematicaEmpresa
    let alConfirmar: () -> Void
    @State private var busqueda = ""

    private var sedes: [SedeTrabajo] { CatalogoSedesTrabajo.sedes(de: empresa) }
    private var resultados: [SedeTrabajo] {
        let consulta = busqueda.trimmingCharacters(in: .whitespacesAndNewlines)
        return sedes.filter {
            consulta.isEmpty || $0.nombre.localizedStandardContains(consulta) || $0.direccion.localizedStandardContains(consulta)
        }
    }

    var body: some View {
        List {
            Section {
                HStack(spacing: 12) {
                    LogoEmpresa(empresa: empresa).frame(width: 64, height: 30)
                    Text(empresa.nombre).font(.headline).fixedSize(horizontal: false, vertical: true)
                }
                .padding(.vertical, 5)
                if TransporteApp.busesUTPActivos, empresa != .utp {
                    Text(L.t("Confirmar otra empresa vuelve al transporte urbano y termina el viaje en curso.",
                             "Confirming another company returns to city transport and ends the current trip."))
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            Section {
                if sedes.isEmpty {
                    Text(L.f("No hay sedes verificadas de {0} disponibles para elegir en Trujillo por ahora.",
                             "There are no verified {0} workplaces available to select in Trujillo at present.", [empresa.nombre]))
                    if empresa != TematicaEmpresaStore.shared.seleccion {
                        Button(L.t("Seleccionar empresa sin sede", "Select company without a workplace")) {
                            TransporteApp.seleccionarEmpresa(empresa)
                            alConfirmar()
                        }
                    }
                } else if resultados.isEmpty {
                    ContentUnavailableView.search(text: busqueda)
                } else {
                    ForEach(resultados) { sede in
                        fila(sede)
                    }
                }
            } header: {
                Text(L.t("SEDES EN TRUJILLO", "WORKPLACES IN TRUJILLO"))
            } footer: {
                if sedes.isEmpty {
                    Text(L.t("Tu referencia actual del mapa se conserva hasta que elijas una sede disponible.",
                             "Your current map reference is kept until you choose an available workplace."))
                } else {
                    Text(L.t("La sede será tu referencia en el mapa y la app usará los colores de tu empresa.",
                             "Your workplace will be your map reference and the app will use your company colors."))
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle(L.t("Seleccionar sede", "Select workplace"))
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $busqueda, prompt: L.t("Buscar sede o dirección", "Search workplace or address"))
    }

    private func fila(_ sede: SedeTrabajo) -> some View {
        let elegida = TematicaEmpresaStore.shared.seleccion == empresa && TransporteApp.sedeSeleccionada?.id == sede.id
        return HStack(spacing: 8) {
            Button {
                AppHaptics.selection()
                TransporteApp.usarSedeTrabajo(sede)
                alConfirmar()
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: elegida ? "checkmark.circle.fill" : "mappin.circle")
                        .font(.title3)
                        .foregroundStyle(.tint)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(sede.nombre).font(.body.weight(.medium))
                        Text(sede.direccion).font(.footnote).foregroundStyle(.secondary)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(elegida ? .isSelected : [])
            .accessibilityHint(L.t("Usar esta sede al abrir el mapa", "Use this workplace when opening the map"))
            if let url = sede.googleMapsURL {
                Link(destination: url) {
                    Image(systemName: "map")
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(L.t("Ver ", "View ") + sede.nombre + L.t(" en Google Maps", " in Google Maps"))
            }
        }
        .padding(.vertical, 3)
    }
}
