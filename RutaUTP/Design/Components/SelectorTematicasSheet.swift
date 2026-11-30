import SwiftUI

/// La misma tinta monocromática para todas las marcas, incluido el campus UTP.
struct LogoEmpresa: View {
    let empresa: TematicaEmpresa
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        if let asset = empresa.logoAsset {
            Image(asset)
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .foregroundStyle(colorScheme == .dark ? Color.white : Color.black)
                .accessibilityHidden(true)
        }
    }
}

struct EmpresasSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var textSize
    @State private var busqueda = ""

    private var opciones: [TematicaEmpresa] {
        let consulta = busqueda.trimmingCharacters(in: .whitespacesAndNewlines)
        return TematicaEmpresa.todas.filter { consulta.isEmpty || $0.nombre.localizedStandardContains(consulta) }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                if opciones.isEmpty {
                    ContentUnavailableView.search(text: busqueda)
                } else {
                    LazyVGrid(columns: textSize >= .xxxLarge ? [GridItem(.flexible())] : [GridItem(.adaptive(minimum: 144), spacing: 12)],
                              spacing: 12) {
                        ForEach(opciones) { empresa in
                            boton(empresa)
                        }
                    }
                    .padding(16)
                }
            }
            .background(EstiloPreferencias.fondo)
            .navigationTitle(L.t("Seleccionar empresa", "Select company"))
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $busqueda, prompt: L.t("Buscar empresa", "Search company"))
            .navigationDestination(for: TematicaEmpresa.self) { empresa in
                SedeTrabajoSheet(empresa: empresa, alConfirmar: { dismiss() })
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L.t("Cerrar", "Close")) { dismiss() }
                }
            }
        }
        .tintePreferencias()
    }

    private func boton(_ empresa: TematicaEmpresa) -> some View {
        let elegida = TematicaEmpresaStore.shared.seleccion == empresa
        let color = PaletasEmpresa.paleta(para: empresa).colorMarca
        return NavigationLink(value: empresa) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    LogoEmpresa(empresa: empresa)
                        .frame(maxWidth: 104, maxHeight: 32, alignment: .leading)
                    Spacer(minLength: 0)
                    if elegida {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(.tint)
                    }
                }
                Text(empresa.nombre)
                    .font(.headline)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, minHeight: 68, alignment: .leading)
            .padding(14)
            .background {
                RoundedRectangle(cornerRadius: 16)
                    .fill(Color(uiColor: .secondarySystemGroupedBackground))
                    .overlay(RoundedRectangle(cornerRadius: 16).fill(color.opacity(elegida ? 0.13 : 0.04)))
            }
            .overlay {
                if elegida { RoundedRectangle(cornerRadius: 16).strokeBorder(.tint, lineWidth: 2) }
            }
            .contentShape(RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(empresa.nombre)
        .accessibilityHint(L.t("Muestra las sedes de esta empresa", "Shows this company's workplaces"))
        .accessibilityAddTraits(elegida ? .isSelected : [])
    }
}
