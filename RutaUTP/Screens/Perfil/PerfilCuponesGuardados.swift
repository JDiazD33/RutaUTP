import SwiftUI

struct PerfilCuponesGuardados: View {
    @EnvironmentObject private var router: AppRouter
    @State private var negocios: [Negocio] = []
    @State private var mostrarColeccion = false
    @State private var explorarAlCerrar = false
    @State private var ruta: [Negocio.ID] = []
    @State private var datosCuponesInvalidos = false
    @State private var confirmarReinicio = false
    @State private var errorRecuperacion = false
    @State private var errorAlQuitar = false
    @State private var respaldo: URL?

    private var titulo: String { L.t("Mis cupones", "My coupons") }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                mostrarColeccion = true
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "ticket")
                        .font(.title3)
                        .foregroundStyle(Color.appAccent)
                        .frame(width: 32)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(titulo).font(.headline)
                        Text(negocios.isEmpty && !datosCuponesInvalidos
                             ? L.t("Sin cupones guardados", "No saved coupons")
                             : L.t("Promociones demo", "Demo offers"))
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 4)
                    if !datosCuponesInvalidos && !negocios.isEmpty {
                        Text(negocios.count, format: .number)
                            .font(.subheadline.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.tertiary)
                        .accessibilityHidden(true)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity, minHeight: 60, alignment: .leading)
                .background(Color(uiColor: .secondarySystemGroupedBackground),
                            in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(datosCuponesInvalidos)
            .padding(.horizontal, 20)

            if let respaldo {
                ShareLink(item: respaldo) {
                    Label(L.t("Compartir respaldo de cupones", "Share coupon backup"),
                          systemImage: "square.and.arrow.up")
                        .frame(minHeight: 44)
                }
                .padding(.horizontal, 20)
            }

            if datosCuponesInvalidos {
                VStack(alignment: .leading, spacing: 10) {
                    Text(L.t("No se pudieron leer tus cupones guardados. Se conservaron los datos originales.",
                             "Your saved coupons could not be read. The original data was preserved."))
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                    Button(L.t("Reintentar lectura", "Retry reading"), action: actualizar)
                        .frame(minHeight: 44)
                    Button(L.t("Respaldar y reiniciar cupones", "Back up and reset coupons")) {
                        confirmarReinicio = true
                    }
                    .frame(minHeight: 44)
                }
                .padding(.horizontal, 20)
            }
        }
        .foregroundStyle(Color.onSurface)
        .onAppear(perform: actualizar)
        .onReceive(NotificationCenter.default.publisher(for: NegociosService.cuponesActualizados)
            .receive(on: RunLoop.main)) { _ in actualizar() }
        .alert(L.t("¿Empezar una nueva lista de cupones?", "Start a new coupon list?"),
               isPresented: $confirmarReinicio) {
            Button(L.t("Respaldar y reiniciar", "Back up and reset"), role: .destructive) {
                do {
                    if let archivo = try NegociosService.shared.respaldarYReiniciarCupones() {
                        respaldo = archivo
                    }
                    actualizar()
                } catch { errorRecuperacion = true }
            }
            Button(L.t("Cancelar", "Cancel"), role: .cancel) {}
        } message: {
            Text(L.t("Se guardará una copia de los datos originales en tus documentos y la lista de cupones quedará vacía.",
                     "A copy of the original data will be saved in your documents and the coupon list will be empty."))
        }
        .alert(L.t("No se pudo reiniciar", "Couldn't reset"), isPresented: $errorRecuperacion) {
            Button(L.t("Aceptar", "OK"), role: .cancel) {}
        } message: {
            Text(L.t("No se reiniciaron los datos. Reintenta la lectura y comprueba el espacio disponible.",
                     "The data was not reset. Retry reading and check available storage."))
        }
        .sheet(isPresented: $mostrarColeccion, onDismiss: {
            ruta.removeAll()
            actualizar()
            if explorarAlCerrar {
                explorarAlCerrar = false
                router.navigate(to: .trackingDemo)
            }
        }) {
            coleccion
        }
    }

    private var coleccion: some View {
        NavigationStack(path: $ruta) {
            List {
                if !negocios.isEmpty {
                    Section {
                        ForEach(negocios) { negocio in
                            if let cupon = negocio.cupon {
                                NavigationLink(value: negocio.id) {
                                    FilaCuponGuardado(negocio: negocio, cupon: cupon)
                                }
                                .swipeActions(allowsFullSwipe: false) {
                                    Button(role: .destructive) { quitar(negocio) } label: {
                                        Label(L.t("Quitar", "Remove"), systemImage: "bookmark.slash")
                                    }
                                }
                            }
                        }
                    } header: {
                        Text(L.t("Promociones demo", "Demo offers"))
                    }
                }
            }
            .listStyle(.insetGrouped)
            .overlay {
                if negocios.isEmpty {
                    ContentUnavailableView {
                        Label(L.t("Sin cupones guardados", "No saved coupons"), systemImage: "ticket")
                    } description: {
                        Text(L.t("Guarda un cupón desde un negocio del mapa.",
                                 "Save a coupon from a business on the map."))
                    } actions: {
                        Button(L.t("Explorar negocios", "Explore businesses")) {
                            explorarAlCerrar = true
                            mostrarColeccion = false
                        }
                        .frame(minHeight: 44)
                    }
                }
            }
            .navigationTitle(titulo)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(L.t("Listo", "Done")) { mostrarColeccion = false }
                }
            }
            .navigationDestination(for: Negocio.ID.self) { id in
                if let negocio = negocios.first(where: { $0.id == id }), let cupon = negocio.cupon {
                    DetalleCuponGuardado(negocio: negocio, cupon: cupon) { quitar(negocio) }
                }
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .seguirTemaForzado()
        .alert(L.t("No se pudo quitar el cupón", "Couldn't remove coupon"), isPresented: $errorAlQuitar) {
            Button(L.t("Aceptar", "OK"), role: .cancel) { actualizar() }
        } message: {
            Text(L.t("Los cupones guardados no se pueden leer. Se conservaron los datos originales.",
                     "Saved coupons could not be read. The original data was preserved."))
        }
    }

    private func quitar(_ negocio: Negocio) {
        do {
            try NegociosService.shared.quitarCupon(negocio)
        } catch { errorAlQuitar = true }
    }

    private func actualizar() {
        datosCuponesInvalidos = NegociosService.shared.datosCuponesInvalidos
        if datosCuponesInvalidos {
            mostrarColeccion = false
        } else {
            negocios = NegociosService.shared.cuponesGuardados()
            ruta.removeAll { id in !negocios.contains { $0.id == id } }
        }
    }
}

private struct FilaCuponGuardado: View {
    let negocio: Negocio
    let cupon: CuponNegocio
    @Environment(\.dynamicTypeSize) private var tamanoTexto

    var body: some View {
        let paleta = negocio.paletaCupon
        let vencido = L.t("Vencido", "Expired")
        HStack(spacing: 12) {
            NegocioIcono(categoria: negocio.categoria, size: 20)
                .foregroundStyle(paleta.tinta)
                .frame(width: 36, height: 36)
                .background(paleta.fondo, in: RoundedRectangle(cornerRadius: 10))
            VStack(alignment: .leading, spacing: 3) {
                Text(cupon.detalle.texto)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(tamanoTexto.isAccessibilitySize ? 3 : 2, reservesSpace: true)
                Text(cupon.vigente ? negocio.nombre : vencido + " · " + negocio.nombre)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .lineLimit(tamanoTexto.isAccessibilitySize ? 2 : 1, reservesSpace: true)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 2)
        .frame(minHeight: 44)
        .accessibilityElement(children: .combine)
    }
}

private struct DetalleCuponGuardado: View {
    let negocio: Negocio
    let cupon: CuponNegocio
    let quitar: () -> Void

    var body: some View {
        ScrollView {
            CuponTicket(negocio: negocio, cupon: cupon, mostrarNegocio: true) {
                Button(role: .destructive, action: quitar) {
                    Label(L.t("Quitar", "Remove"), systemImage: "bookmark.slash")
                        .frame(minHeight: 44)
                }
                .accessibilityLabel(L.t("Quitar cupón de ", "Remove coupon from ") + negocio.nombre)
            }
            .padding(16)
        }
        .background(Color.appBackground)
        .navigationTitle(L.t("Cupón", "Coupon"))
        .navigationBarTitleDisplayMode(.inline)
    }
}
