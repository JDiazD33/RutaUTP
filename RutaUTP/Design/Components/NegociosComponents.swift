//
//  NegociosComponents.swift
//  RutaUTP
//
//  UI de los "negocios en ruta": burbuja del mapa + card de detalle con
//  cupón (el ticket vive en CuponTicket.swift). La comparten el Mapa (ruta y
//  viaje), el demo de seguimiento y Mis cupones de Perfil.
//
//  Regla visual: lo patrocinado se distingue (badge + borde de categoría),
//  nunca se disfraza de contenido orgánico. La confianza es el activo.
//

import SwiftUI
import CoreLocation
import UIKit

// MARK: - Burbuja del mapa

/// Pin de negocio estilo Google Maps: globo del color de la categoría con el
/// ícono de la comida adentro. Sin texto: la promo vive en la card al tocar.
/// Compacto a propósito: en el mapa compite con buses, usuario y destino.
/// `destacado` late cuando el viaje pasa cerca de este local.
struct NegocioBubbleMarker: View {
    let negocio: Negocio
    var seleccionado: Bool = false
    var destacado: Bool = false

    var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .bottomTrailing) {
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .fill(LinearGradient(colors: [negocio.categoria.color.opacity(0.85), negocio.categoria.color],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 44, height: 44)
                    .overlay(RoundedRectangle(cornerRadius: 15).stroke(Color.appSurface, lineWidth: 3))
                    .background {
                        if destacado {
                            DecorativeAnimationScope { animar in
                                RoundedRectangle(cornerRadius: 18, style: .continuous)
                                    .stroke(negocio.categoria.color, lineWidth: 3)
                                    .frame(width: 52, height: 52)
                                    .scaleEffect(animar ? 1.35 : 1)
                                    .opacity(animar ? 0 : 0.9)
                                    .animation(animar ? .easeOut(duration: 1.3).repeatForever(autoreverses: false) : nil,
                                               value: animar)
                            }
                        }
                    }
                NegocioIcono(categoria: negocio.categoria, size: 23)
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                if negocio.cupon?.vigente == true {
                    Image(systemName: "ticket.fill")
                        .font(.system(size: 9, weight: .heavy))
                        .foregroundStyle(negocio.categoria.paletaCupon.tinta)
                        .padding(4)
                        .background(Circle().fill(negocio.categoria.paletaCupon.fondo))
                        .overlay(Circle().stroke(Color.appSurface, lineWidth: 1.5))
                        .offset(x: 3, y: 3)
                }
            }
            if seleccionado {
                Text(negocio.nombre)
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(Color.onSurface).lineLimit(1)
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .background(Capsule().fill(Color.surfaceContainerLowest))
                    .frame(maxWidth: 150)
            }
            Image(systemName: "arrowtriangle.down.fill")
                .font(.system(size: 9)).foregroundStyle(negocio.categoria.color)
                .offset(y: -1)
        }
        .shadow(color: negocio.categoria.color.opacity(0.3), radius: 5, y: 3)
        .frame(minWidth: 48, minHeight: 54)
        .contentShape(Rectangle())
        .scaleEffect(seleccionado || destacado ? 1.12 : 1, anchor: .bottom)
        .animation(.spring(response: 0.3, dampingFraction: 0.7), value: seleccionado)
        .animation(.spring(response: 0.3, dampingFraction: 0.7), value: destacado)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(negocio.nombre + ", " + negocio.categoria.etiqueta)
        .accessibilityValue(destacado ? L.t("Estás cerca", "You're close") : "")
        .accessibilityHint(L.t("Toca para ver la promoción de demostración", "Tap to view the demo offer"))
    }
}

// MARK: - Card de detalle

/// Detalle del negocio tocado: nombre, rating, distancia desde la posición
/// actual, promo completa y cupón con forma de ticket (copiar código + guardar).
/// Toda la ficha usa la paleta de la categoría, en claro y en oscuro.
struct NegocioDetailCard: View {
    let negocio: Negocio
    /// Posición del usuario en el momento del render; la distancia se
    /// recalcula en vivo mientras el micro avanza.
    let ubicacion: CLLocationCoordinate2D?
    let onClose: () -> Void
    /// Copias y guardados, para las métricas del viaje del demo.
    var alInteractuar: ((EventoPromocion) -> Void)?

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.colorSchemeContrast) private var contraste
    @State private var cuponGuardado: Bool
    @State private var datosCuponesInvalidos = false
    @State private var errorGuardado = false

    init(negocio: Negocio,
         ubicacion: CLLocationCoordinate2D?,
         onClose: @escaping () -> Void,
         alInteractuar: ((EventoPromocion) -> Void)? = nil) {
        self.negocio = negocio
        self.ubicacion = ubicacion
        self.onClose = onClose
        self.alInteractuar = alInteractuar
        _cuponGuardado = State(initialValue: NegociosService.shared.cuponGuardado(negocio))
    }

    private var paleta: PaletaCupon { negocio.categoria.paletaCupon }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            encabezado
            Label(L.t("Negocio demo · promoción de ejemplo", "Demo business · sample offer"),
                  systemImage: "info.circle")
                .font(.caption)
                .foregroundStyle(paleta.texto)
                .fixedSize(horizontal: false, vertical: true)
            infoLugar
            Text(negocio.promoDetalle.texto)
                .font(.subheadline)
                .foregroundStyle(Color.onSurface)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let cupon = negocio.cupon {
                CuponTicket(negocio: negocio, cupon: cupon,
                            alCopiar: { alInteractuar?(.copia) }) {
                    if cupon.vigente { accionGuardar }
                }
            }
            if datosCuponesInvalidos {
                Text(L.t("No se pudieron leer tus cupones guardados. Se conservaron los datos originales.",
                         "Your saved coupons could not be read. The original data was preserved."))
                    .font(.footnote)
                    .foregroundStyle(paleta.texto)
                    .fixedSize(horizontal: false, vertical: true)
                Button(L.t("Reintentar lectura", "Retry reading"), action: actualizarCupon)
                    .tint(paleta.tinta)
                    .frame(minHeight: 44)
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(paleta.superficie)
                .shadow(color: .black.opacity(0.22), radius: 14, x: 0, y: 6)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(contraste == .increased ? paleta.tinta : paleta.borde.opacity(0.6), lineWidth: 1)
        )
        .onAppear(perform: actualizarCupon)
        .onReceive(NotificationCenter.default.publisher(for: NegociosService.cuponesActualizados)
            .receive(on: RunLoop.main)) { _ in
                actualizarCupon()
        }
        .alert(L.t("No se pudo guardar el cupón", "Couldn't save coupon"), isPresented: $errorGuardado) {
            Button(L.t("Aceptar", "OK"), role: .cancel) {}
        } message: {
            Text(L.t("Los cupones guardados no se pueden leer. Se conservaron los datos originales.",
                     "Saved coupons could not be read. The original data was preserved."))
        }
    }

    private func actualizarCupon() {
        datosCuponesInvalidos = NegociosService.shared.datosCuponesInvalidos
        if !datosCuponesInvalidos {
            cuponGuardado = NegociosService.shared.cuponGuardado(negocio)
        }
    }

    // MARK: Encabezado (icono, nombre, rating, cerrar)

    @ViewBuilder
    private var encabezado: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    iconoEncabezado
                    Spacer()
                    botonCerrar
                }
                nombreYMetadatos
            }
        } else {
            HStack(alignment: .top, spacing: 12) {
                iconoEncabezado
                nombreYMetadatos
                botonCerrar
            }
        }
    }

    private var iconoEncabezado: some View {
        NegocioIcono(categoria: negocio.categoria, size: 24)
            .foregroundStyle(paleta.tinta)
            .frame(width: 48, height: 48)
            .background(paleta.fondo, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(paleta.borde.opacity(0.5), lineWidth: 1))
    }

    private var nombreYMetadatos: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(negocio.nombre)
                .font(.headline)
                .foregroundStyle(Color.onSurface)
                .fixedSize(horizontal: false, vertical: true)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 6) {
                    metadatosEncabezado
                }
                .fixedSize(horizontal: true, vertical: false)
                VStack(alignment: .leading, spacing: 4) {
                    metadatosEncabezado
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var botonCerrar: some View {
        Button(action: onClose) {
            Image(systemName: "xmark.circle.fill")
                .font(.title2)
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(paleta.texto)
                .frame(width: 44, height: 44)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L.t("Cerrar", "Close"))
    }

    @ViewBuilder
    private var metadatosEncabezado: some View {
        Text(negocio.categoria.etiqueta)
            .font(.footnote)
            .foregroundStyle(paleta.texto)
            .fixedSize(horizontal: false, vertical: true)
        if let rating = negocio.calificacion {
            Label(FormatoNumero.decimal(rating), systemImage: "star.fill")
                .labelStyle(.titleAndIcon)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(paleta.texto)
                .accessibilityLabel(L.f("Calificación {0} de 5", "Rated {0} out of 5", [FormatoNumero.decimal(rating)]))
        }
        if negocio.patrocinado {
            Text(L.t("Promocionado", "Sponsored"))
                .font(.caption.weight(.semibold))
                .foregroundStyle(paleta.tinta)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(Capsule().fill(paleta.talon))
        }
    }

    // MARK: Dirección + horario + distancia

    private var infoLugar: some View {
        VStack(alignment: .leading, spacing: 6) {
            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
                : AnyLayout(HStackLayout(alignment: .top, spacing: 8))
            layout {
                Label("\(negocio.direccion) · \(negocio.distrito)", systemImage: "mappin")
                    .font(.footnote)
                    .foregroundStyle(paleta.texto)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let ubicacion {
                    Text(FormatoDistancia.cercania(NegociosService.distanciaMetros(ubicacion, negocio.coordinate)))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(paleta.tinta)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(paleta.talon))
                }
            }
            Label(negocio.horario.texto, systemImage: "clock")
                .font(.footnote)
                .foregroundStyle(paleta.texto)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: Guardar cupón (va en el talón del ticket)

    private var accionGuardar: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button {
                do {
                    cuponGuardado = try NegociosService.shared.alternarCupon(negocio)
                    if cuponGuardado { AppHaptics.success() } else { AppHaptics.impact(.light) }
                    alInteractuar?(.guardado(cuponGuardado))
                } catch {
                    actualizarCupon()
                    errorGuardado = true
                }
            } label: {
                Label(cuponGuardado ? L.t("Guardado", "Saved") : L.t("Guardar cupón", "Save coupon"),
                      systemImage: cuponGuardado ? "checkmark.circle.fill" : "bookmark.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(cuponGuardado ? paleta.tinta : paleta.sobreRelleno)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background { formaBoton.fill(cuponGuardado ? Color.clear : paleta.relleno) }
                    .overlay {
                        if cuponGuardado { formaBoton.stroke(paleta.tinta.opacity(0.55), lineWidth: 1.5) }
                    }
                    .contentShape(formaBoton)
            }
            .buttonStyle(.plain)
            .accessibilityHint(cuponGuardado
                               ? L.t("Lo quita de Mis cupones", "Removes it from My coupons")
                               : L.t("Lo guarda en Mis cupones, en Perfil", "Saves it to My coupons, in Profile"))
            if cuponGuardado {
                Text(L.t("Lo encuentras en Perfil, en Mis cupones.", "You'll find it in Profile, under My coupons."))
                    .font(.caption)
                    .foregroundStyle(paleta.texto)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// Cápsula; con tamaños de accesibilidad, rectángulo para el texto en dos líneas.
    private var formaBoton: AnyShape {
        dynamicTypeSize.isAccessibilitySize
            ? AnyShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            : AnyShape(Capsule())
    }
}

// MARK: - Hoja de la ficha

/// La ficha del local en una hoja de media altura, ampliable: la misma al
/// tocar una burbuja del Mapa y al abrir un cupón de Mis cupones.
struct FichaNegocioSheet: View {
    let negocio: Negocio
    /// Posición del usuario, para la distancia; nil la oculta.
    var ubicacion: CLLocationCoordinate2D?
    let onClose: () -> Void

    var body: some View {
        ScrollView {
            NegocioDetailCard(negocio: negocio, ubicacion: ubicacion, onClose: onClose)
                .padding(20)
        }
        .background(Color.appBackground)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .seguirTemaForzado()
    }
}

// Preview y fixture de ejemplo.
//
// Todo va bajo #if DEBUG por un detalle importante: el macro #Preview NO
// envuelve su cuerpo en #if DEBUG, así que las previews se compilan también
// en Release. Por eso el fixture tiene que existir en ambas configuraciones
// y, para no viajar en el binario de distribución, se excluye aquí.
#if DEBUG

#Preview("Burbuja") {
    ZStack {
        Color(hex: "#e8ecef").ignoresSafeArea()
        VStack(spacing: 24) {
            NegocioBubbleMarker(negocio: Negocio.negocioEjemplo)
            NegocioBubbleMarker(negocio: Negocio.negocioEjemplo, seleccionado: true)
        }
    }
    .padding(40)
}

#Preview("Card · claro") {
    ZStack {
        Color(hex: "#3a4a55").ignoresSafeArea()
        NegocioDetailCard(
            negocio: Negocio.negocioEjemplo,
            ubicacion: CLLocationCoordinate2D(latitude: -8.0982, longitude: -79.0381),
            onClose: {}
        )
        .padding(16)
    }
    .preferredColorScheme(.light)
}

#Preview("Card · oscuro") {
    ZStack {
        Color(hex: "#0a0a0a").ignoresSafeArea()
        NegocioDetailCard(
            negocio: Negocio.negocioEjemplo,
            ubicacion: CLLocationCoordinate2D(latitude: -8.0982, longitude: -79.0381),
            onClose: {}
        )
        .padding(16)
    }
    .preferredColorScheme(.dark)
}

// MARK: - Fixture de previews

extension Negocio {
    /// Negocio de ejemplo para previews y pruebas manuales.
    static var negocioEjemplo: Negocio {
        Negocio(
            id: "preview-polleria",
            nombre: "Pollería La Brasita Norteña",
            categoria: .polleria,
            latitud: -8.09745,
            longitud: -79.03799,
            direccion: "Av. Nicolás de Piérola 1150",
            distrito: "Trujillo",
            promoCorta: TextoBilingue(es: "🍗 1/4 pollo + papas 2x1",
                                      en: "🍗 1/4 chicken + fries 2x1"),
            promoDetalle: TextoBilingue(
                es: "De a dos: pide un 1/4 de pollo a la brasa con papas doradas y el segundo va por nuestra cuenta.",
                en: "For two: order a 1/4 rotisserie chicken with golden fries and the second one is on us."
            ),
            cupon: CuponNegocio(
                codigo: "RUTA-2X1POLLO",
                detalle: TextoBilingue(es: "2x1 en 1/4 de pollo + papas",
                                       en: "2x1 on 1/4 chicken + fries"),
                condiciones: TextoBilingue(es: "Lun a Jue desde las 3 pm. Mostrando el cupón en la app.",
                                           en: "Mon-Thu from 3 pm. Showing the in-app coupon."),
                vence: "2026-12-31"
            ),
            horario: TextoBilingue(es: "Lun-Sáb 11:00-22:30 · Dom 12:00-22:00",
                                   en: "Mon-Sat 11:00-22:30 · Sun 12:00-22:00"),
            telefono: "+51 944 302 118",
            patrocinado: true,
            calificacion: 4.6
        )
    }
}
#endif

/// Símbolo compartido por cupones, marcadores y detalle del negocio.
struct NegocioIcono: View {
    let categoria: CategoriaNegocio
    var size: CGFloat = 24

    var body: some View {
        Image(categoria.iconoAsset)
            .renderingMode(.template)
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}
