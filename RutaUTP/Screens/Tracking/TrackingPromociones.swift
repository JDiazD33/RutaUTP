//
//  TrackingPromociones.swift
//  RutaUTP
//
//  Espacios de promoción del demo de seguimiento:
//   - FilaPromocionEnRuta: la próxima promoción por delante en el viaje; se
//     destaca al acercarse.
//   - CarruselPromocionesCercanas: locales con cupón cerca, antes de viajar.
//   - FilaPromocionCompacta: fila de un local, en la tarjeta de llegada.
//
//  Lo patrocinado siempre lleva su etiqueta: se distingue, nunca se disfraza
//  de contenido orgánico. Los colores salen de la paleta de cada categoría.
//

import SwiftUI
import CoreLocation

// MARK: - Promoción en la ruta del viaje

struct FilaPromocionEnRuta: View {
    let promocion: PromocionEnRuta
    /// Metros de recorrido hasta pasar frente al local.
    let metros: Double?
    /// true mientras el aviso de cercanía está activo.
    let destacada: Bool
    let onAbrir: () -> Void

    @ScaledMetric(relativeTo: .body) private var ladoIcono: CGFloat = 44

    var body: some View {
        let negocio = promocion.negocio
        let paleta = negocio.paletaCupon
        Button(action: onAbrir) {
            HStack(alignment: .center, spacing: 12) {
                icono(paleta: paleta)
                VStack(alignment: .leading, spacing: 3) {
                    Text(encabezado)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(paleta.tinta)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(negocio.nombre)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.onSurface)
                        .fixedSize(horizontal: false, vertical: true)
                    if let cupon = negocio.cupon {
                        Label(cupon.detalle.texto, systemImage: "ticket.fill")
                            .font(.footnote)
                            .foregroundStyle(paleta.texto)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(L.t("Promocionado", "Sponsored"))
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(paleta.texto)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(paleta.texto)
                    .accessibilityHidden(true)
            }
            .padding(12)
            .background(paleta.fondo, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(destacada ? paleta.tinta.opacity(0.75) : paleta.borde.opacity(0.6),
                            lineWidth: destacada ? 1.5 : 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityHint(L.t("Abre la promoción y su cupón", "Opens the offer and its coupon"))
    }

    private func icono(paleta: PaletaCupon) -> some View {
        NegocioIcono(categoria: promocion.negocio.categoria, size: ladoIcono * 0.5)
            .foregroundStyle(paleta.tinta)
            .frame(width: ladoIcono, height: ladoIcono)
            .background(paleta.talon, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .background {
                if destacada {
                    DecorativeAnimationScope { animar in
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(paleta.tinta.opacity(0.6), lineWidth: 2)
                            .scaleEffect(animar ? 1.3 : 1)
                            .opacity(animar ? 0 : 1)
                            .animation(animar ? .easeOut(duration: 1.2).repeatForever(autoreverses: false) : nil,
                                       value: animar)
                    }
                }
            }
    }

    /// «En tu ruta · a 350 m», «Estás cerca · a 120 m» o «Pasas por aquí».
    private var encabezado: String {
        guard let metros else { return L.t("En tu ruta", "On your route") }
        if metros <= 20 { return L.t("Pasas por aquí", "You're passing by") }
        let base = destacada ? L.t("Estás cerca", "You're close") : L.t("En tu ruta", "On your route")
        return base + " · " + FormatoDistancia.cercania(metros)
    }
}

// MARK: - Promociones cerca, antes de viajar

struct CarruselPromocionesCercanas: View {
    let negocios: [Negocio]
    /// Posición del usuario; sin GPS no se muestran distancias.
    let ubicacion: CLLocationCoordinate2D?
    let onAbrir: (Negocio) -> Void

    @ScaledMetric(relativeTo: .body) private var anchoTarjeta: CGFloat = 236

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(L.t("Promociones cerca de ti", "Deals near you"))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.onSurface)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 4)
                Text(L.t("Promocionado", "Sponsored"))
                    .font(.caption)
                    .foregroundStyle(Color.onSurfaceVariant)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 10) {
                    ForEach(negocios) { negocio in
                        TarjetaPromocionCercana(
                            negocio: negocio,
                            distanciaM: ubicacion.map { NegociosService.distanciaMetros($0, negocio.coordinate) }
                        ) { onAbrir(negocio) }
                        .frame(width: min(anchoTarjeta, 320))
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.viewAligned)
            .scrollClipDisabled()
        }
    }
}

private struct TarjetaPromocionCercana: View {
    let negocio: Negocio
    let distanciaM: Double?
    let onAbrir: () -> Void

    var body: some View {
        let paleta = negocio.paletaCupon
        Button(action: onAbrir) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top, spacing: 10) {
                    NegocioIcono(categoria: negocio.categoria, size: 20)
                        .foregroundStyle(paleta.tinta)
                        .frame(width: 40, height: 40)
                        .background(paleta.talon, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(negocio.nombre)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.onSurface)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(negocio.categoria.etiqueta)
                            .font(.caption)
                            .foregroundStyle(paleta.texto)
                    }
                }
                if let cupon = negocio.cupon {
                    Label(cupon.detalle.texto, systemImage: "ticket.fill")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(paleta.tinta)
                        .lineLimit(3)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let distanciaM {
                    Text(FormatoDistancia.cercania(distanciaM))
                        .font(.caption)
                        .foregroundStyle(paleta.texto)
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(paleta.fondo, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(paleta.borde.opacity(0.6), lineWidth: 1))
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityHint(L.t("Abre la promoción y su cupón", "Opens the offer and its coupon"))
    }
}

// MARK: - Fila compacta (tarjeta de llegada)

struct FilaPromocionCompacta: View {
    let negocio: Negocio
    let onAbrir: () -> Void

    var body: some View {
        let paleta = negocio.paletaCupon
        Button(action: onAbrir) {
            HStack(spacing: 10) {
                NegocioIcono(categoria: negocio.categoria, size: 18)
                    .foregroundStyle(paleta.tinta)
                    .frame(width: 36, height: 36)
                    .background(paleta.talon, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(negocio.nombre)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.onSurface)
                        .fixedSize(horizontal: false, vertical: true)
                    if let cupon = negocio.cupon {
                        Text(cupon.detalle.texto)
                            .font(.footnote)
                            .foregroundStyle(paleta.tinta)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(paleta.texto)
                    .accessibilityHidden(true)
            }
            .padding(10)
            .frame(minHeight: 44)
            .background(paleta.fondo, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityHint(L.t("Abre la promoción y su cupón", "Opens the offer and its coupon"))
    }
}

#if DEBUG
#Preview("Promociones del viaje") {
    ScrollView {
        VStack(alignment: .leading, spacing: 16) {
            FilaPromocionEnRuta(
                promocion: PromocionEnRuta(negocio: Negocio.negocioEjemplo, metrosEnRuta: 900, desvioM: 40),
                metros: 350, destacada: false, onAbrir: {})
            FilaPromocionEnRuta(
                promocion: PromocionEnRuta(negocio: Negocio.negocioEjemplo, metrosEnRuta: 900, desvioM: 40),
                metros: 120, destacada: true, onAbrir: {})
            CarruselPromocionesCercanas(negocios: [Negocio.negocioEjemplo], ubicacion: nil, onAbrir: { _ in })
            FilaPromocionCompacta(negocio: Negocio.negocioEjemplo, onAbrir: {})
        }
        .padding(16)
    }
    .background(Color.appBackground)
}
#endif
