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
import MapKit
import UIKit

// MARK: - Burbuja del mapa

/// Pin de un local con cupón: círculo con la comida de su categoría y aro de
/// su color, con la marca del cupón. Da un saltito cada pocos segundos para
/// llamar la atención, cada burbuja a su ritmo; con «Reducir movimiento» o en
/// ahorro de energía se queda quieta. `destacado` late cuando el viaje pasa
/// cerca de este local.
struct NegocioBubbleMarker: View {
    let negocio: Negocio
    var seleccionado: Bool = false
    var destacado: Bool = false

    var body: some View {
        DecorativeAnimationScope { animar in
            pin
                .phaseAnimator(animar ? SaltoBurbuja.ciclo : [.reposo]) { vista, fase in
                    vista
                        .offset(y: fase.desplazamiento)
                        .scaleEffect(fase.escala, anchor: .bottom)
                } animation: { fase in
                    fase.animacion(pausa: pausa)
                }
        }
        .contentShape(Rectangle().inset(by: -4))
        .scaleEffect(seleccionado || destacado ? 1.12 : 1, anchor: .bottom)
        .animation(.spring(response: 0.3, dampingFraction: 0.7), value: seleccionado)
        .animation(.spring(response: 0.3, dampingFraction: 0.7), value: destacado)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(negocio.nombre + ", " + negocio.categoria.etiqueta)
        .accessibilityValue(destacado ? L.t("Estás cerca", "You're close") : "")
        .accessibilityHint(L.t("Toca para ver la promoción de demostración", "Tap to view the demo offer"))
    }

    /// Cada local espera algo distinto entre saltos: no saltan todos a la vez.
    private var pausa: Double {
        2.2 + Double(negocio.id.unicodeScalars.reduce(0) { ($0 + Int($1.value)) % 997 } % 9) * 0.15
    }

    private var pin: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .topTrailing) {
                Circle()
                    .fill(Color.appSurface)
                    .frame(width: 42, height: 42)
                    .overlay(Circle().strokeBorder(negocio.categoria.color, lineWidth: 3))
                    .overlay(Text(negocio.categoria.emoji).font(.system(size: 22)))
                    .background {
                        if destacado {
                            DecorativeAnimationScope { animar in
                                Circle()
                                    .stroke(negocio.categoria.color, lineWidth: 3)
                                    .frame(width: 50, height: 50)
                                    .scaleEffect(animar ? 1.35 : 1)
                                    .opacity(animar ? 0 : 0.9)
                                    .animation(animar ? .easeOut(duration: 1.3).repeatForever(autoreverses: false) : nil,
                                               value: animar)
                            }
                        }
                    }
                if negocio.cupon?.vigente == true {
                    Image(systemName: "ticket.fill")
                        .font(.system(size: 9, weight: .heavy))
                        .foregroundStyle(.white)
                        .frame(width: 19, height: 19)
                        .background(Circle().fill(negocio.paletaCupon.degradado))
                        .overlay(Circle().stroke(Color.appSurface, lineWidth: 1.5))
                        .offset(x: 5, y: -4)
                }
            }
            .shadow(color: .black.opacity(0.22), radius: 4, y: 2)
            if seleccionado {
                Text(negocio.nombre)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Color.onSurface).lineLimit(1)
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .background(Capsule().fill(Color.surfaceContainerLowest))
                    .frame(maxWidth: 160)
                    .padding(.top, 3)
            }
            Image(systemName: "arrowtriangle.down.fill")
                .font(.system(size: 10)).foregroundStyle(negocio.categoria.color)
                .offset(y: -2)
        }
    }
}

/// Fases del saltito de una burbuja con cupón.
enum SaltoBurbuja: CaseIterable {
    case reposo, arriba, rebote, pausa

    static let ciclo: [SaltoBurbuja] = [.reposo, .arriba, .rebote, .pausa]

    var desplazamiento: CGFloat {
        switch self {
        case .arriba: return -8
        case .rebote: return -2
        case .reposo, .pausa: return 0
        }
    }

    var escala: CGFloat { self == .arriba ? 1.06 : 1 }

    func animacion(pausa: Double) -> Animation {
        switch self {
        case .arriba: return .easeOut(duration: 0.22)
        case .rebote: return .spring(response: 0.3, dampingFraction: 0.45)
        case .reposo: return .spring(response: 0.3, dampingFraction: 0.6)
        // Sin cambio visible: solo marca el tiempo entre saltos.
        case .pausa:  return .linear(duration: pausa)
        }
    }
}

/// Pin de un local real de Apple Maps junto a la ruta: más pequeño y quieto
/// que el de un cupón, para que lo promocionado se distinga.
struct LugarBubbleMarker: View {
    let lugar: LugarEnRuta
    var seleccionado: Bool = false

    var body: some View {
        VStack(spacing: 0) {
            Circle()
                .fill(Color.appSurface)
                .frame(width: 30, height: 30)
                .overlay(Circle().strokeBorder(lugar.categoria.color, lineWidth: 2))
                .overlay(Text(lugar.categoria.emoji).font(.system(size: 15)))
                .shadow(color: .black.opacity(0.2), radius: 3, y: 1)
            Image(systemName: "arrowtriangle.down.fill")
                .font(.system(size: 7)).foregroundStyle(lugar.categoria.color)
                .offset(y: -2)
        }
        // El toque admite 44 pt aunque el pin sea pequeño.
        .contentShape(Rectangle().inset(by: -8))
        .scaleEffect(seleccionado ? 1.2 : 1, anchor: .bottom)
        .animation(.spring(response: 0.3, dampingFraction: 0.7), value: seleccionado)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(lugar.nombre + ", " + lugar.tipo)
        .accessibilityHint(L.t("Muestra el lugar de Apple Maps", "Shows the Apple Maps place"))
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

    private var forma: RoundedRectangle { RoundedRectangle(cornerRadius: 24, style: .continuous) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            portada
            VStack(alignment: .leading, spacing: 14) {
                // El logo monta sobre la portada, como en la página de un local.
                LogoNegocio(emoji: negocio.categoria.emoji, color: negocio.categoria.color)
                    .padding(.top, -48)
                nombreYDatos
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
                        .foregroundStyle(Color.onSurfaceVariant)
                        .fixedSize(horizontal: false, vertical: true)
                    Button(L.t("Reintentar lectura", "Retry reading"), action: actualizarCupon)
                        .tint(paleta.acento)
                        .frame(minHeight: 44)
                }
            }
            .padding(16)
        }
        .background(Color.surfaceContainerLowest)
        .clipShape(forma)
        .overlay(forma.stroke(contraste == .increased ? paleta.acento : Color.outlineVariant.opacity(0.4),
                              lineWidth: 1))
        .shadow(color: .black.opacity(0.18), radius: 14, x: 0, y: 6)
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

    // MARK: Portada (foto o comida de la categoría, etiquetas y cerrar)

    @ScaledMetric(relativeTo: .title) private var alturaPortada: CGFloat = 150

    /// Foto de la categoría si la app la trae (`foto-<categoría>` en Assets);
    /// si no, su comida sobre el color del local, con un patrón de fondo.
    private var portada: some View {
        PortadaComida(categoria: negocio.categoria, degradado: paleta.degradado,
                      altura: min(alturaPortada, 220))
            .overlay(alignment: .topLeading) {
                HStack(spacing: 6) {
                    if negocio.patrocinado { EtiquetaPortada(texto: L.t("Promocionado", "Sponsored")) }
                    EtiquetaPortada(texto: L.t("Demo", "Demo"))
                        .accessibilityLabel(L.t("Negocio de demostración con una promoción de ejemplo",
                                                "Demo business with a sample offer"))
                }
                .padding(12)
            }
            .overlay(alignment: .topTrailing) { BotonCerrarPortada(accion: onClose).padding(4) }
    }

    // MARK: Nombre y datos en chips

    private var nombreYDatos: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(negocio.nombre)
                .font(.system(.title2, design: .rounded).weight(.bold))
                .foregroundStyle(Color.onSurface)
                .fixedSize(horizontal: false, vertical: true)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { chips }
                VStack(alignment: .leading, spacing: 8) { chips }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var chips: some View {
        if let rating = negocio.calificacion {
            ChipDato(icono: "star.fill", texto: FormatoNumero.decimal(rating), colorIcono: .orange)
                .accessibilityLabel(L.f("Calificación {0} de 5", "Rated {0} out of 5", [FormatoNumero.decimal(rating)]))
        }
        ChipDato(icono: nil, texto: negocio.categoria.etiqueta)
        if let ubicacion {
            ChipDato(icono: "figure.walk",
                     texto: FormatoDistancia.aPie(NegociosService.distanciaMetros(ubicacion, negocio.coordinate)))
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
                    .font(.headline)
                    .foregroundStyle(cuponGuardado ? paleta.acento : Color.white)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background {
                        if !cuponGuardado { formaBoton.fill(paleta.degradado) }
                    }
                    .overlay {
                        if cuponGuardado { formaBoton.stroke(paleta.acento.opacity(0.6), lineWidth: 1.5) }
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
                    .foregroundStyle(Color.onSurfaceVariant)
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

// MARK: - Ficha de un local de Apple Maps

/// Local real de Apple Maps: portada con su comida, nombre grande y cuatro
/// accesos grandes. Nunca muestra un cupón: el local no lo ofreció.
struct FichaLugarSheet: View {
    let lugar: LugarEnRuta
    var ubicacion: CLLocationCoordinate2D?
    let onClose: () -> Void
    @Environment(\.openURL) private var openURL
    @ScaledMetric(relativeTo: .title) private var alturaPortada: CGFloat = 130

    private var telefono: URL? {
        guard let numero = lugar.mapItem.phoneNumber?.filter({ "0123456789+".contains($0) }),
              !numero.isEmpty else { return nil }
        return URL(string: "tel:" + numero)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                PortadaComida(categoria: lugar.categoria, degradado: lugar.categoria.paletaCupon.degradado,
                              altura: min(alturaPortada, 200))
                    .overlay(alignment: .topLeading) {
                        EtiquetaPortada(texto: "Apple Maps").padding(12)
                    }
                    .overlay(alignment: .topTrailing) { BotonCerrarPortada(accion: onClose).padding(4) }
                VStack(alignment: .leading, spacing: 16) {
                    LogoNegocio(emoji: lugar.categoria.emoji, color: lugar.categoria.color)
                        .padding(.top, -48)
                    VStack(alignment: .leading, spacing: 10) {
                        Text(lugar.nombre)
                            .font(.system(.title2, design: .rounded).weight(.bold))
                            .foregroundStyle(Color.onSurface)
                            .fixedSize(horizontal: false, vertical: true)
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: 8) { chips }
                            VStack(alignment: .leading, spacing: 8) { chips }
                        }
                    }
                    accesos
                    if let direccion = lugar.mapItem.placemark.title, !direccion.isEmpty {
                        Label(direccion, systemImage: "mappin.and.ellipse")
                            .font(.subheadline)
                            .foregroundStyle(Color.onSurfaceVariant)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Label(L.t("Aún sin cupones en RutaUTP · Información de Apple Maps",
                              "No coupons on RutaUTP yet · Information from Apple Maps"),
                          systemImage: "info.circle")
                        .font(.caption)
                        .foregroundStyle(Color.onSurfaceVariant)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(16)
            }
        }
        .background(Color.appBackground)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .seguirTemaForzado()
    }

    @ViewBuilder
    private var chips: some View {
        ChipDato(icono: nil, texto: lugar.tipo)
        if let ubicacion {
            ChipDato(icono: "figure.walk",
                     texto: FormatoDistancia.aPie(NegociosService.distanciaMetros(ubicacion, lugar.coordinate)))
        }
    }

    /// Accesos grandes: llegar, llamar, web y la ficha completa en Mapas.
    private var accesos: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
            AccesoGrande(icono: "figure.walk", titulo: L.t("Cómo llegar", "Directions"),
                         color: lugar.categoria.color) {
                _ = lugar.mapItem.openInMaps(launchOptions: [
                    MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeWalking])
            }
            if let telefono {
                AccesoGrande(icono: "phone.fill", titulo: L.t("Llamar", "Call"), color: lugar.categoria.color) {
                    openURL(telefono)
                }
            }
            if let web = lugar.mapItem.url {
                AccesoGrande(icono: "safari.fill", titulo: L.t("Sitio web", "Website"), color: lugar.categoria.color) {
                    openURL(web)
                }
            }
            AccesoGrande(icono: "map.fill", titulo: L.t("Ver en Mapas", "View in Maps"), color: lugar.categoria.color) {
                _ = lugar.mapItem.openInMaps()
            }
        }
    }
}

// MARK: - Piezas de las fichas

/// Portada de una ficha: la foto de la categoría si la app la trae
/// (`foto-<categoría>` en Assets); si no, su comida en grande sobre el
/// degradado, con el patrón de fondo.
struct PortadaComida: View {
    let categoria: CategoriaNegocio
    let degradado: LinearGradient
    let altura: CGFloat

    var body: some View {
        ZStack {
            if let foto = UIImage(named: "foto-" + categoria.rawValue) {
                Image(uiImage: foto)
                    .resizable()
                    .scaledToFill()
            } else {
                degradado
                PatronComida(emoji: categoria.emoji)
                Text(categoria.emoji)
                    .font(.system(size: 76))
                    .rotationEffect(.degrees(-8))
                    .shadow(color: .black.opacity(0.3), radius: 10, y: 6)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(.trailing, 28)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: altura)
        .clipped()
        .accessibilityHidden(true)
    }
}

/// Etiqueta sobre la portada, en vidrio oscuro para leerse sobre cualquier color.
struct EtiquetaPortada: View {
    let texto: String

    var body: some View {
        Text(texto)
            .font(.caption.weight(.bold))
            .foregroundStyle(.white)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .vidrio(en: Capsule(), tinte: .black.opacity(0.35))
    }
}

struct BotonCerrarPortada: View {
    let accion: () -> Void

    var body: some View {
        Button(action: accion) {
            Image(systemName: "xmark")
                .font(.body.weight(.bold))
                .foregroundStyle(.white)
                .frame(width: 34, height: 34)
                .vidrio(en: Circle(), tinte: .black.opacity(0.35), interactivo: true)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L.t("Cerrar", "Close"))
    }
}

/// Logo de un local: su comida en un círculo con el aro de su color, montado
/// sobre la portada.
struct LogoNegocio: View {
    let emoji: String
    let color: Color

    var body: some View {
        Text(emoji)
            .font(.system(size: 36))
            .frame(width: 76, height: 76)
            .background(Circle().fill(Color.appSurface))
            .overlay(Circle().strokeBorder(color, lineWidth: 3))
            .shadow(color: .black.opacity(0.18), radius: 8, y: 4)
            .accessibilityHidden(true)
    }
}

/// Dato breve en una cápsula: calificación, categoría o minutos a pie.
struct ChipDato: View {
    let icono: String?
    let texto: String
    var colorIcono: Color = .onSurfaceVariant

    var body: some View {
        HStack(spacing: 5) {
            if let icono {
                Image(systemName: icono)
                    .foregroundStyle(colorIcono)
                    .accessibilityHidden(true)
            }
            Text(texto)
                .foregroundStyle(Color.onSurface)
        }
        .font(.subheadline.weight(.semibold))
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(Capsule().fill(Color.onSurface.opacity(0.07)))
        .fixedSize()
        .accessibilityElement(children: .combine)
    }
}

/// Acceso grande de una ficha: icono y título, en vidrio desde iOS 26.
struct AccesoGrande: View {
    let icono: String
    let titulo: String
    let color: Color
    let accion: () -> Void

    var body: some View {
        Button(action: accion) {
            VStack(spacing: 6) {
                Image(systemName: icono)
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(color)
                    .accessibilityHidden(true)
                Text(titulo)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.onSurface)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.vertical, 14)
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity, minHeight: 76)
            .vidrio(en: RoundedRectangle(cornerRadius: 18, style: .continuous), interactivo: true)
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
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
