//
//  NegociosComponents.swift
//  RutaUTP
//
//  UI de los "negocios en ruta": burbuja del mapa + card de detalle con
//  cupón (el ticket vive en CuponTicket.swift). La comparten el Mapa (ruta y
//  viaje), el demo de seguimiento y Mis cupones de Perfil.
//

import SwiftUI
import CoreLocation
import MapKit
import Contacts
import UIKit

// MARK: - Burbuja del mapa

/// La marca de ticket identifica una oferta. El área táctil es mayor que el dibujo.
struct NegocioBubbleMarker: View {
    let negocio: Negocio
    var seleccionado = false
    var destacado = false
    @Environment(\.accessibilityReduceMotion) private var reducirMovimiento
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverActivo
    @Environment(\.scenePhase) private var fase
    @State private var impulso = false

    var body: some View {
        let acento = negocio.paletaCupon.acento
        let cuponVigente = negocio.cupon.flatMap { $0.vigente ? $0 : nil }
        let balancear = cuponVigente != nil && !seleccionado && !reducirMovimiento && !voiceOverActivo && fase == .active
        let diametro: CGFloat = seleccionado ? 40 : 36
        VStack(spacing: -2) {
            Image(systemName: negocio.categoria.simbolo)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(seleccionado ? Color.appSurface : Color.onSurface)
                .frame(width: diametro, height: diametro)
                .background(seleccionado ? Color.onSurface : Color.appSurface, in: Circle())
                .overlay(Circle().strokeBorder(destacado ? acento : Color.outlineVariant, lineWidth: 1))
                .overlay(alignment: .topTrailing) {
                    if cuponVigente != nil {
                        Image(systemName: "ticket.fill")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(acento)
                            .padding(2)
                            .background(Color.appSurface, in: Capsule())
                            .offset(x: 3, y: -1)
                    }
                }
            Image(systemName: "arrowtriangle.down.fill")
                .font(.system(size: 7))
                .foregroundStyle(seleccionado ? Color.onSurface : Color.appSurface)
        }
        .shadow(color: .black.opacity(0.22), radius: 2, y: 1)
        .keyframeAnimator(initialValue: 0.0, trigger: impulso) { burbuja, grados in
            burbuja.rotationEffect(.degrees(balancear ? grados : 0), anchor: .bottom)
        } keyframes: { _ in
            CubicKeyframe(-7.0, duration: 0.16)
            CubicKeyframe(6.0, duration: 0.24)
            CubicKeyframe(-2.5, duration: 0.18)
            CubicKeyframe(0.0, duration: 0.16)
        }
        .frame(width: 50, height: 50, alignment: .bottom)
        .contentShape(Rectangle())
        .task(id: balancear) {
            guard balancear else { return }
            // Desfasa los locales cercanos para que no se balanceen en coro.
            try? await Task.sleep(for: .milliseconds(450 + Int(negocio.id.hashValue.magnitude % 1_200)))
            while !Task.isCancelled {
                impulso.toggle()
                try? await Task.sleep(for: .seconds(5))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(negocio.nombre)
        .accessibilityValue(cuponVigente?.detalle.texto ?? negocio.categoria.etiqueta)
        .accessibilityHint(cuponVigente != nil ? L.t("Toca para ver la promoción de demostración", "Tap to view the demo offer")
                                              : L.t("Ver detalles", "View details"))
    }
}

private extension CategoriaNegocio {
    var simbolo: String {
        switch self {
        case .cafeteria: return "cup.and.saucer.fill"
        case .jugueria: return "leaf.fill"
        case .cevicheria: return "fish.fill"
        default: return "fork.knife"
        }
    }
}

/// Pin de un local real de Apple Maps junto a la ruta: más pequeño y quieto
/// que el de un cupón, para que lo promocionado se distinga.
struct LugarBubbleMarker: View {
    let lugar: LugarEnRuta
    var seleccionado: Bool = false

    var body: some View {
        let diametro: CGFloat = seleccionado ? 39 : 34
        VStack(spacing: 0) {
            Circle()
                .fill(Color.appSurface)
                .frame(width: diametro, height: diametro)
                .overlay(Circle().strokeBorder(Color.outlineVariant, lineWidth: 1))
                .overlay(Image(systemName: lugar.categoria.simbolo).font(.system(size: 16, weight: .medium))
                    .foregroundStyle(Color.onSurfaceVariant))
                .shadow(color: .black.opacity(0.2), radius: 3, y: 1)
            Image(systemName: "arrowtriangle.down.fill")
                .font(.system(size: 7)).foregroundStyle(lugar.categoria.color)
                .offset(y: -2)
        }
        .frame(width: 50, height: 50, alignment: .bottom)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(lugar.nombre + ", " + lugar.tipo)
        .accessibilityHint(L.t("Muestra el lugar de Apple Maps", "Shows the Apple Maps place"))
    }
}

// MARK: - Card de detalle

/// El catálogo local contiene ofertas de demostración. El patrocinio se lee de cada ficha.
struct EtiquetasOferta: View {
    let negocio: Negocio

    var body: some View {
        let demo = L.t("Demo", "Demo")
        Text(negocio.patrocinado ? L.t("Patrocinado", "Sponsored") + " · " + demo : demo)
            .font(.caption.weight(.semibold))
    }
}

struct CabeceraNegocio: View {
    let negocio: Negocio

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(negocio.categoria.etiqueta, systemImage: negocio.categoria.simbolo)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Text(negocio.nombre)
                .font(.title2.bold())
                .accessibilityAddTraits(.isHeader)
            EtiquetasOferta(negocio: negocio).foregroundStyle(.secondary)
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// Estimación peatonal de MapKit. La identidad de la vista incluye la instalación,
/// el comercio y el paradero. Salir de la ficha cancela su consumidor de Directions.
struct CaminataAlLocal<Contenido: View>: View {
    let parada: ParaderoGTFS?
    let local: CLLocationCoordinate2D
    let servicio: RouteCalculationService
    @ViewBuilder let contenido: (Int?) -> Contenido
    @State private var minutos: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) { contenido(minutos) }
            .task {
                guard let parada,
                      let ruta = try? await servicio.calculateRoute(from: parada.coordinate, to: local,
                                                                     transportType: .walking),
                      !Task.isCancelled, ruta.distance > 0, ruta.expectedTravelTime.isFinite,
                      ruta.expectedTravelTime > 0 else { return }
                minutos = Int(ceil(ruta.expectedTravelTime / 60))
            }
    }
}

/// Ticket compartido con Perfil y el simulador. Conserva sus acciones de guardado y copia.
struct NegocioDetailCard: View {
    let negocio: Negocio
    let onClose: (() -> Void)?
    var alInteractuar: ((EventoPromocion) -> Void)?

    @State private var animarApertura: Bool
    @State private var cuponGuardado: Bool
    @State private var datosCuponesInvalidos = false
    @State private var errorGuardado = false

    init(negocio: Negocio, animarApertura: Bool = false, onClose: (() -> Void)? = nil,
         alInteractuar: ((EventoPromocion) -> Void)? = nil) {
        self.negocio = negocio
        self.onClose = onClose
        self.alInteractuar = alInteractuar
        let guardado = NegociosService.shared.cuponGuardado(negocio)
        _cuponGuardado = State(initialValue: guardado)
        _animarApertura = State(initialValue: animarApertura && !guardado)
    }

    private var paleta: PaletaCupon { negocio.categoria.paletaCupon }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let cupon = negocio.cupon {
                CuponTicket(negocio: negocio, cupon: cupon, mostrarNegocio: true,
                            alCopiar: { alInteractuar?(.copia) }, alCerrar: onClose,
                            animarApertura: animarApertura) {
                    if cupon.vigente { accionGuardar }
                }
            } else {
                CabeceraNegocio(negocio: negocio)
                if let onClose { Button(L.t("Cerrar", "Close"), action: onClose).frame(minHeight: 44) }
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
                    .foregroundStyle(cuponGuardado ? Color.primary : Color.onPrimaryFill)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .padding(.vertical, 2)
                    .background(cuponGuardado ? Color(uiColor: .tertiarySystemFill) : Color.primaryFill,
                                in: RoundedRectangle(cornerRadius: 12))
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

}

// MARK: - Hoja de la ficha

/// Acceso directo al ticket desde Mis cupones.
struct FichaNegocioSheet: View {
    let negocio: Negocio
    let onClose: () -> Void

    var body: some View {
        ScrollView {
            NegocioDetailCard(negocio: negocio, onClose: onClose)
                .padding(20)
        }
        .background(Color.appBackground)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .seguirTemaForzado()
    }
}

// MARK: - Ficha de un local de Apple Maps

/// Información y direcciones del local que devuelve Apple Maps.
struct FichaLugarSheet: View {
    let lugar: LugarEnRuta
    let vm: MapaViewModel
    @Environment(\.dynamicTypeSize) private var textSize
    @State private var errorGuardado = false

    private var direccion: String? {
        if let postal = lugar.mapItem.placemark.postalAddress {
            let texto = CNPostalAddressFormatter.string(from: postal, style: .mailingAddress)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !texto.isEmpty { return texto }
        }
        return lugar.mapItem.placemark.title
    }

    private var enlace: URL? {
        var url = URLComponents()
        url.scheme = "https"
        url.host = "maps.apple.com"
        url.path = "/"
        url.queryItems = [URLQueryItem(name: "q", value: lugar.nombre),
                          URLQueryItem(name: "ll", value: "\(lugar.coordinate.latitude),\(lugar.coordinate.longitude)")]
        return url.url
    }

    var body: some View {
        let parada = vm.origenCaminata(al: lugar.coordinate)
        List {
            Section {
                VStack(alignment: .leading, spacing: 18) {
                    cabecera
                    CaminataAlLocal(parada: parada, local: lugar.coordinate, servicio: vm.routeService) { minutos in
                        acciones(parada: parada, minutos: minutos)
                    }
                    .id([String(vm.itinerarioFocusTick), lugar.id, parada?.id ?? ""])
                }
                .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 0, trailing: 0))
                .listRowBackground(Color.clear)
            }
            Section {
                Button {
                    lugar.mapItem.openInMaps()
                } label: {
                    dato(L.t("Horario", "Hours"), L.t("Consultar en Mapas", "Check in Maps"))
                }
            } header: {
                Text(L.t("Detalles", "Details"))
                    .font(.title3.bold())
                    .foregroundStyle(.primary)
                    .textCase(nil)
                    .accessibilityAddTraits(.isHeader)
            }
            Section {
                if let numero = lugar.mapItem.phoneNumber, !numero.isEmpty {
                    let digitos = numero.filter { "0123456789+".contains($0) }
                    if !digitos.isEmpty, let tel = URL(string: "tel:" + digitos) {
                        Link(destination: tel) { dato(L.t("Teléfono", "Phone"), numero) }
                    }
                }
                if let web = lugar.mapItem.url, let host = web.host() {
                    Link(destination: web) { dato(L.t("Sitio web", "Website"), host) }
                }
                if let direccion, !direccion.isEmpty {
                    dato(L.t("Dirección", "Address"), direccion)
                        .textSelection(.enabled)
                } else {
                    Button { lugar.mapItem.openInMaps() } label: {
                        Label(L.t("Ver en Mapas", "View in Maps"), systemImage: "map")
                            .frame(minHeight: 44)
                    }
                }
            } footer: {
                Text(L.t("Aún sin cupones en RutaUTP · Información de Apple Maps",
                         "No coupons on RutaUTP yet · Information from Apple Maps"))
            }
        }
        .listStyle(.insetGrouped)
        .toolbar(.hidden, for: .navigationBar)
        .alert(L.t("No se pudo guardar el lugar", "Couldn't save place"), isPresented: $errorGuardado) {
            Button(L.t("Aceptar", "OK"), role: .cancel) {}
        }
    }

    private var cabecera: some View {
        let layout = textSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 4))
        let guardado = vm.lugarGuardado(titulo: lugar.nombre, coordenada: lugar.coordinate) != nil
        return layout {
            VStack(alignment: .leading, spacing: 3) {
                Text(lugar.nombre).font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
                Text(lugar.tipo).font(.subheadline).foregroundStyle(.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 2) {
                Button {
                    if vm.guardarLugar(titulo: lugar.nombre, direccion: direccion ?? "", coordenada: lugar.coordinate) {
                        AppHaptics.success()
                        AccessibilityNotification.Announcement(L.t("Guardado en tus lugares", "Saved to your places")).post()
                    } else { errorGuardado = true }
                } label: { control(guardado ? "checkmark" : "plus") }
                .disabled(guardado)
                .accessibilityLabel(guardado ? L.t("Lugar guardado", "Saved place") : L.t("Guardar lugar", "Save place"))
                if let enlace {
                    ShareLink(item: enlace) { control("square.and.arrow.up") }
                        .accessibilityLabel(L.t("Compartir lugar", "Share place"))
                }
                Button { vm.hojaNegocios = nil } label: { control("xmark") }
                    .accessibilityLabel(L.t("Cerrar", "Close"))
            }
            .buttonStyle(.plain)
        }
    }

    private func control(_ icono: String) -> some View {
        Image(systemName: icono)
            .font(.body.weight(.semibold))
            .foregroundStyle(.secondary)
            .frame(width: 32, height: 32)
            .background(Color(uiColor: .tertiarySystemFill), in: Circle())
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
    }

    private func acciones(parada: ParaderoGTFS?, minutos: Int?) -> some View {
        let layout = textSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
        return VStack(alignment: .leading, spacing: 6) {
            layout {
                Button {
                    let opciones = [MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeWalking]
                    if let parada {
                        let origen = MKMapItem(placemark: MKPlacemark(coordinate: parada.coordinate))
                        origen.name = parada.nombreVisible
                        MKMapItem.openMaps(with: [origen, lugar.mapItem], launchOptions: opciones)
                    } else {
                        lugar.mapItem.openInMaps(launchOptions: opciones)
                    }
                } label: {
                    let titulo = minutos.map { L.f("{0} min", "{0} min", [String($0)]) } ?? L.t("Cómo llegar", "Directions")
                    accion(titulo, icono: "figure.walk", principal: true)
                }
                .accessibilityLabel(L.t("Cómo llegar", "Directions"))
                .accessibilityValue(minutos.map { L.f("{0} min a pie", "{0} min walk", [String($0)]) } ?? "")
                Menu {
                    Button { lugar.mapItem.openInMaps() } label: {
                        Label(L.t("Ver en Mapas", "View in Maps"), systemImage: "map")
                    }
                    if let direccion, !direccion.isEmpty {
                        Button {
                            UIPasteboard.general.string = direccion
                        } label: {
                            Label(L.t("Copiar dirección", "Copy address"), systemImage: "doc.on.doc")
                        }
                    }
                } label: { accion(L.t("Más", "More"), icono: "ellipsis", principal: false) }
            }
            .buttonStyle(.plain)
            if let parada {
                Text(L.f("Desde {0}", "From {0}", [parada.nombreVisible]))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func accion(_ titulo: String, icono: String, principal: Bool) -> some View {
        VStack(spacing: 5) {
            Image(systemName: icono).font(.title3.weight(.semibold))
            Text(titulo).font(.subheadline.weight(.semibold))
        }
        .foregroundStyle(principal ? Color.onPrimaryFill : Color.primary)
        .frame(maxWidth: .infinity, minHeight: 44)
        .padding(.vertical, 7)
        .background(principal ? Color.primaryFill : Color(uiColor: .tertiarySystemFill),
                    in: RoundedRectangle(cornerRadius: 14))
    }

    private func dato(_ titulo: String, _ valor: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(titulo).font(.subheadline).foregroundStyle(.secondary)
            Text(valor).font(.body)
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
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
