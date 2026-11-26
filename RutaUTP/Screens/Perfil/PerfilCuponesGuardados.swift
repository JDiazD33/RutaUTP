import SwiftUI

// MARK: - Cupones de los negocios del Tracking Demo

struct PerfilCuponesGuardados: View {
    @EnvironmentObject private var router: AppRouter
    @Environment(\.colorScheme) private var colorScheme
    @State private var negocios: [Negocio] = []
    @State private var seleccionado: Negocio?
    @State private var datosCuponesInvalidos = false
    @State private var confirmarReinicio = false
    @State private var errorRecuperacion = false
    @State private var respaldo: URL?
    @ScaledMetric(relativeTo: .body) private var anchoCupon: CGFloat = 296

    private var acento: Color { colorScheme == .dark ? .primaryFixed : .appPrimary }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(L.t("Mis cupones", "My coupons"))
                        .font(.title3.weight(.semibold))
                        .accessibilityAddTraits(.isHeader)
                    Text(L.t("Promociones demo", "Demo offers"))
                        .font(.caption).foregroundStyle(Color.onSurfaceVariant)
                }
                Spacer(minLength: 8)
                Text("\(negocios.count)")
                    .font(.subheadline.weight(.medium)).monospacedDigit()
                    .foregroundStyle(Color.onSurfaceVariant)
            }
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
            } else if negocios.isEmpty {
                // Hueco de un cupón todavía sin guardar: misma forma de ticket,
                // contorno discontinuo y el acento de la temática.
                EstructuraCupon(fondoSuperior: acento.opacity(0.06), fondoInferior: acento.opacity(0.10),
                                borde: acento.opacity(0.45), contornoDiscontinuo: true) {
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: "ticket")
                            .font(.title3)
                            .foregroundStyle(acento)
                            .frame(width: 44, height: 44)
                            .background(acento.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(L.t("Sin cupones guardados", "No saved coupons"))
                                .font(.subheadline.weight(.semibold))
                            Text(L.t("Guarda un cupón desde un negocio del mapa.",
                                     "Save a coupon from a business on the map."))
                                .font(.caption).foregroundStyle(Color.onSurfaceVariant)
                        }
                        .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(16)
                } inferior: {
                    Button {
                        router.navigate(to: .trackingDemo)
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "map")
                                .frame(width: 28, height: 28)
                                .accessibilityHidden(true)
                            Text(L.t("Explorar negocios", "Explore businesses"))
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 4)
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Color.onSurfaceVariant.opacity(0.55))
                                .accessibilityHidden(true)
                        }
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(acento)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                        .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 20)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(alignment: .top, spacing: 14) {
                        ForEach(negocios) { negocio in
                            PerfilCuponCard(negocio: negocio) { seleccionado = negocio }
                                .frame(width: min(anchoCupon, 340))
                        }
                    }
                    .scrollTargetLayout()
                    .padding(.horizontal, 20).padding(.bottom, 4)
                }
                .scrollTargetBehavior(.viewAligned)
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
        .sheet(item: $seleccionado, onDismiss: actualizar) { negocio in
            ScrollView {
                NegocioDetailCard(negocio: negocio, ubicacion: nil) { seleccionado = nil }
                    .padding(20)
            }
            .background(Color.appBackground)
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
            .seguirTemaForzado()
        }
    }

    private func actualizar() {
        datosCuponesInvalidos = NegociosService.shared.datosCuponesInvalidos
        if !datosCuponesInvalidos {
            negocios = NegociosService.shared.cuponesGuardados()
        }
    }
}

/// Cupón guardado: el mismo ticket de la ficha del local, con el local en la
/// cabecera y las acciones de Perfil en el talón.
private struct PerfilCuponCard: View {
    let negocio: Negocio
    let abrir: () -> Void
    @State private var errorGuardado = false

    var body: some View {
        if let cupon = negocio.cupon {
            let paleta = negocio.paletaCupon
            CuponTicket(negocio: negocio, cupon: cupon, mostrarNegocio: true, alAbrir: abrir) {
                HStack(spacing: 8) {
                    Button(action: abrir) {
                        Text(L.t("Ver promoción", "View offer"))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(paleta.sobreRelleno)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                            .frame(minHeight: 44)
                            .background(Capsule().fill(paleta.relleno))
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    Spacer(minLength: 4)
                    Button(role: .destructive) {
                        do {
                            try NegociosService.shared.quitarCupon(negocio)
                        } catch {
                            errorGuardado = true
                        }
                    } label: {
                        Image(systemName: "bookmark.slash")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(paleta.tinta)
                            .frame(width: 44, height: 44)
                            .background(Circle().fill(paleta.fondo))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(L.t("Quitar cupón de ", "Remove coupon from ") + negocio.nombre)
                }
            }
            .alert(L.t("No se pudo quitar el cupón", "Couldn't remove coupon"), isPresented: $errorGuardado) {
                Button(L.t("Aceptar", "OK"), role: .cancel) {}
            } message: {
                Text(L.t("Los cupones guardados no se pueden leer. Se conservaron los datos originales.",
                         "Saved coupons could not be read. The original data was preserved."))
            }
        }
    }
}
