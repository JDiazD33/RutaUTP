//
//  TrackingDemoComponents.swift
//  RutaUTP
//
//  Componentes visuales exclusivos del Tracking Demo:
//   - UserNavMarker: marcador de usuario con cono de rumbo (estilo apps
//     de navegación) + halo pulsante.
//   - BotonFlotanteMapa: botón circular flotante (seguir / encuadrar ruta)
//     con anillo pulsante para invitar al tap.
//   - VehiclePopupCard: popup en vivo del vehículo tocado (línea, rumbo,
//     velocidad estimada, distancia y frescura de la señal).
//   - ResumenLlegadaCard: alerta de llegada con métricas del viaje
//     (duración, distancia, velocidad media y puntos GPS) y promociones
//     junto al destino.
//   - BotonTracking: estilo de los botones del panel.
//

import SwiftUI
import CoreLocation

// MARK: - Marcador de usuario con rumbo

/// Punto de usuario estilo navegación: halo pulsante + cono semitransparente
/// que apunta al rumbo actual (GPS course o simulado por el modo demo).
struct UserNavMarker: View {
    /// Rumbo en grados; -1 = desconocido (sin cono).
    let heading: Double

    var body: some View {
        DecorativeAnimationScope { animar in
            ZStack {
                Circle()
                    .fill(Color.secondary.opacity(0.28))
                    .frame(width: animar ? 38 : 26, height: animar ? 38 : 26)
                    .animation(animar ? .easeInOut(duration: 1.1).repeatForever(autoreverses: true) : nil,
                               value: animar)

                if heading >= 0 {
                    ConoDireccion()
                        .fill(Color.secondary.opacity(0.40))
                        .frame(width: 48, height: 48)
                        .rotationEffect(.degrees(heading))
                        .allowsHitTesting(false)
                }

                Circle()
                    .fill(Color.secondary)
                    .frame(width: 16, height: 16)
                    .overlay(Circle().stroke(.white, lineWidth: 2.5))
                    .shadow(color: .black.opacity(0.35), radius: 3)
            }
        }
    }
}

/// Abanico de ~75° apuntando hacia arriba; se rota con `.rotationEffect`
/// para orientarlo al rumbo (0° = norte).
struct ConoDireccion: Shape {
    func path(in rect: CGRect) -> Path {
        let centro = CGPoint(x: rect.midX, y: rect.midY)
        let radio = min(rect.width, rect.height) / 2
        let apertura: CGFloat = .pi * 75 / 180
        var path = Path()
        path.move(to: centro)
        path.addArc(center: centro, radius: radio,
                    startAngle: .radians(-Double.pi / 2 - Double(apertura) / 2),
                    endAngle: .radians(-Double.pi / 2 + Double(apertura) / 2),
                    clockwise: false)
        path.closeSubpath()
        return path
    }
}

// MARK: - Botón flotante del mapa

/// Botón circular oscuro para los controles de cámara (seguir ubicación,
/// encuadrar ruta). `pulsante` enciende un anillo que late para invitar
/// al tap (ej. seguimiento desactivado con viaje en curso).
struct BotonFlotanteMapa: View {
    let icono: String
    let etiqueta: String
    var destacado: Bool = false
    var pulsante: Bool = false
    let action: () -> Void


    var body: some View {
        Button {
            AppHaptics.selection()
            action()
        } label: {
            ZStack {
                if pulsante {
                    DecorativeAnimationScope { animar in
                        Circle()
                            .stroke(Color.appPrimary.opacity(0.7), lineWidth: 2)
                            .frame(width: 52, height: 52)
                            .scaleEffect(animar ? 1.3 : 0.9)
                            .opacity(animar ? 0 : 1)
                            .animation(animar ? .easeInOut(duration: 1.3).repeatForever(autoreverses: false) : nil,
                                       value: animar)
                    }
                }

                Image(systemName: icono)
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(destacado ? Color.onPrimaryFill : Color.onSurface)
                    .frame(width: 46, height: 46)
                    .background(Circle().fill(destacado ? Color.primaryFill
                                                        : Color.surfaceContainerLowest.opacity(0.92)))
                    .overlay(Circle().stroke(Color.onSurface.opacity(0.12), lineWidth: 1))
                    .shadow(color: .black.opacity(0.35), radius: 6, x: 0, y: 2)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(etiqueta)
    }
}

// MARK: - Popup de vehículo (tap en un bus del mapa)

/// Ficha en vivo del vehículo seleccionado. Se alimenta del stream del
/// provider (4 Hz), así que velocidad y distancia se actualizan solas
/// mientras el bus se mueve.
struct VehiclePopupCard: View {
    let vehiculo: VehiclePosition
    /// Velocidad recibida o estimada en m/s; nil cuando se desconoce.
    let velocidadMs: Double?
    /// Distancia desde la posición del usuario (nil = sin GPS).
    let distanciaM: Double?
    let enVivo: Bool
    let onClose: () -> Void

    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        Group {
            if textSize >= .xxxLarge {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        iconoLinea
                        Spacer()
                        botonCerrar
                    }
                    datosVehiculo
                }
            } else {
                HStack(alignment: .top, spacing: 12) {
                    iconoLinea
                    datosVehiculo
                    botonCerrar
                }
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color.surfaceContainerLowest.opacity(0.96))
                .shadow(color: .black.opacity(0.4), radius: 14, x: 0, y: 4)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Color.onSurface.opacity(0.1), lineWidth: 1)
        )
    }

    private var iconoLinea: some View {
        VStack(spacing: 4) {
            Image(systemName: "bus.fill")
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(.onPrimaryFill)
                .frame(width: 42, height: 42)
                .background(Circle().fill(Color.primaryContainer))
                .accessibilityHidden(true)
            Text("L-\(vehiculo.linea)")
                .font(.caption2.weight(.heavy))
                .foregroundStyle(.onSurface)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L.t("Línea ", "Line ") + vehiculo.linea)
    }

    private var datosVehiculo: some View {
        VStack(alignment: .leading, spacing: 4) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 6) { tituloYEstado }
                    .fixedSize(horizontal: true, vertical: false)
                VStack(alignment: .leading, spacing: 4) { tituloYEstado }
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) { metricas }
                    .fixedSize(horizontal: true, vertical: false)
                VStack(alignment: .leading, spacing: 4) { metricas }
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(Color.onSurface.opacity(0.7))

            (Text(L.t("Actualizado ", "Updated "))
                .foregroundStyle(Color.onSurface.opacity(0.45))
             + Text(Date(timeIntervalSince1970: vehiculo.timestamp), style: .relative)
                .bold()
                .foregroundStyle(Color.onSurface.opacity(0.7)))
                .font(.caption2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private var tituloYEstado: some View {
        Text(L.t("Ubicación del vehículo", "Vehicle location"))
            .font(.subheadline.bold())
            .foregroundStyle(Color.onSurface)
            .fixedSize(horizontal: false, vertical: true)
        Text(enVivo ? L.t("POSICIÓN RECIBIDA", "RECEIVED POSITION") : L.t("DEMO", "DEMO"))
            .font(.caption2.bold())
            .foregroundStyle(enVivo ? .black : Color.onSurface)
            .appTracking(AppTracking.wideLabel)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Capsule().fill(enVivo ? Color(hex: "#8affc1")
                                               : Color.onSurface.opacity(0.14)))
    }

    @ViewBuilder private var metricas: some View {
        if vehiculo.heading >= 0 {
            Label(cardinal(vehiculo.heading), systemImage: "location.north.fill")
                .fixedSize(horizontal: false, vertical: true)
        }
        if let v = velocidadKmh {
            Label("\(v) km/h", systemImage: "speedometer")
                .fixedSize(horizontal: false, vertical: true)
        }
        if let d = distanciaM {
            Label(L.f("a {0} de ti", "{0} away", ["\(Self.formatoDistancia(d))"]), systemImage: "figure.walk")
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var botonCerrar: some View {
        Button(action: onClose) {
            Image(systemName: "xmark.circle.fill")
                .font(.system(size: 20))
                .foregroundStyle(Color.onSurface.opacity(0.5))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L.t("Cerrar", "Close"))
    }

    private var velocidadKmh: Int? {
        guard let ms = velocidadMs, ms.isFinite, (0...100).contains(ms) else { return nil }
        return Int((ms * 3.6).rounded())
    }

    /// Rumbo en grados → punto cardinal (N, NE, E, …).
    private func cardinal(_ grados: Double) -> String {
        let direcciones = [L.t("N", "N"), L.t("NE", "NE"), L.t("E", "E"), L.t("SE", "SE"),
                           L.t("S", "S"), L.t("SO", "SW"), L.t("O", "W"), L.t("NO", "NW")]
        let normalizado = (grados.truncatingRemainder(dividingBy: 360) + 360 + 22.5) / 45
        return direcciones[Int(normalizado) % direcciones.count]
    }

    static func formatoDistancia(_ metros: Double) -> String {
        metros >= 1000
            ? FormatoNumero.decimal(metros / 1000) + " km"
            : "\(Int(metros)) m"
    }
}

// MARK: - Resumen de llegada

/// Alerta de fin de viaje con las métricas de la sesión (duración, distancia,
/// velocidad media y puntos GPS), las promociones vistas en la ruta y los
/// locales con cupón junto al destino.
struct ResumenLlegadaCard: View {
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverOn
    @AccessibilityFocusState(for: .voiceOver) private var enfocarTitulo: Bool

    private var apilarContenido: Bool { textSize >= .xxxLarge }
    let resumen: RouteTrackingViewModel.ResumenViaje
    let destino: String
    /// Locales con cupón vigente cerca del destino (hasta tres).
    var promociones: [Negocio] = []
    var onAbrirNegocio: (Negocio) -> Void = { _ in }
    let onCerrar: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: 50))
                .foregroundStyle(Color(light: "#087C55", dark: "#8affc1"))
                .accessibilityHidden(true)

            VStack(spacing: 4) {
                Text(L.t("¡Llegaste a tu destino!", "You arrived!"))
                    .font(.title3.weight(.heavy))
                    .fixedSize(horizontal: false, vertical: true)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Color.onSurface)
                Text(destino)
                    .font(.subheadline.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Color.appAccent)
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            // VoiceOver: la tarjeta aparece sobre el viaje y el foco seguía detrás.
            .accessibilityFocused($enfocarTitulo)
            .task {
                guard voiceOverOn, await FocoAccesible.esperar() else { return }
                enfocarTitulo = true
            }

            (apilarContenido ? AnyLayout(VStackLayout(spacing: 8))
                              : AnyLayout(HStackLayout(spacing: 8))) {
                celda("clock.fill", formatoDuracion(resumen.duracionS),
                      L.t("Duración", "Duration"))
                celda("point.topleft.down.curvedto.point.bottomright.up",
                      VehiclePopupCard.formatoDistancia(resumen.distanciaM),
                      L.t("Recorrido", "Distance"))
            }
            (apilarContenido ? AnyLayout(VStackLayout(spacing: 8))
                              : AnyLayout(HStackLayout(spacing: 8))) {
                celda("speedometer", "\(Int(resumen.velocidadKmh)) km/h",
                      L.t("Vel. media", "Avg. speed"))
                celda("record.circle", "\(resumen.puntos)",
                      L.t("Puntos GPS", "GPS points"))
            }

            if !promociones.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text(L.t("Cerca de tu destino", "Near your destination"))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.onSurface)
                        .accessibilityAddTraits(.isHeader)
                    ForEach(promociones) { negocio in
                        FilaPromocionCompacta(negocio: negocio) { onAbrirNegocio(negocio) }
                    }
                }
            }

            if let actividad = textoActividadPromociones {
                Text(actividad)
                    .font(.footnote)
                    .foregroundStyle(Color.onSurfaceVariant)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Button(action: onCerrar) {
                Text(L.t("Terminar", "Done"))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(BotonTracking(estilo: .principal))
        }
        .padding(22)
        .frame(maxWidth: 340)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(Color.surfaceContainerLowest)
                .shadow(color: .black.opacity(0.5), radius: 24)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(Color.onSurface.opacity(0.1), lineWidth: 1)
        )
    }

    /// «Viste 4 promociones en tu ruta · 1 cupón guardado».
    private var textoActividadPromociones: String? {
        guard resumen.promocionesVistas > 0 else { return nil }
        let vistas = resumen.promocionesVistas == 1
            ? L.t("Viste 1 promoción en tu ruta", "You saw 1 deal on your route")
            : L.f("Viste {0} promociones en tu ruta", "You saw {0} deals on your route",
                  ["\(resumen.promocionesVistas)"])
        switch resumen.cuponesGuardados {
        case 0: return vistas
        case 1: return vistas + " · " + L.t("1 cupón guardado", "1 coupon saved")
        default:
            return vistas + " · " + L.f("{0} cupones guardados", "{0} coupons saved",
                                        ["\(resumen.cuponesGuardados)"])
        }
    }

    private func celda(_ icono: String, _ valor: String, _ etiqueta: String) -> some View {
        VStack(spacing: 4) {
            Image(systemName: icono)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Color.onSurface.opacity(0.5))
            Text(valor)
                .font(.headline.weight(.heavy))
                .fixedSize(horizontal: false, vertical: true)
                .foregroundStyle(Color.onSurface)
            Text(etiqueta)
                .font(.caption.weight(.medium))
                .fixedSize(horizontal: false, vertical: true)
                .multilineTextAlignment(.center)
                .foregroundStyle(Color.onSurfaceVariant)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(etiqueta)
        .accessibilityValue(valor)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.onSurface.opacity(0.06)))
    }

    /// "12:45" o "1h 05m".
    private func formatoDuracion(_ segundos: TimeInterval) -> String {
        let total = Int(segundos)
        if total >= 3600 {
            return String(format: "%dh %02dm", total / 3600, (total % 3600) / 60)
        }
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

// MARK: - Botones del panel

/// Botones del panel de seguimiento: relleno de la temática, tonal o
/// destructivo. Alto mínimo de 48 pt, Dynamic Type y un estado desactivado
/// legible. `mantenerColor` conserva el relleno mientras una acción está en
/// curso (el botón sigue desactivado).
struct BotonTracking: ButtonStyle {
    enum Estilo { case principal, tonal, destructivo }
    var estilo: Estilo = .principal
    var mantenerColor = false

    func makeBody(configuration: Configuration) -> some View {
        EtiquetaBotonTracking(configuration: configuration, estilo: estilo, mantenerColor: mantenerColor)
    }

    private struct EtiquetaBotonTracking: View {
        let configuration: ButtonStyleConfiguration
        let estilo: Estilo
        let mantenerColor: Bool
        @Environment(\.isEnabled) private var habilitado

        private var activo: Bool { habilitado || mantenerColor }

        var body: some View {
            configuration.label
                .font(estilo == .principal ? .headline : .subheadline.weight(.semibold))
                .foregroundStyle(primerPlano)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .frame(minHeight: 48)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(fondo))
                .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .opacity(configuration.isPressed ? 0.8 : 1)
        }

        private var fondo: Color {
            guard activo else { return Color.onSurface.opacity(0.10) }
            switch estilo {
            case .principal:   return .primaryFill
            case .tonal:       return Color.appPrimary.opacity(0.14)
            case .destructivo: return Color.appError.opacity(0.12)
            }
        }

        private var primerPlano: Color {
            guard activo else { return Color.onSurface.opacity(0.45) }
            switch estilo {
            case .principal:   return .onPrimaryFill
            case .tonal:       return .appAccent
            case .destructivo: return .appError
            }
        }
    }
}

#Preview("Marcador + botones") {
    ZStack {
        Color.appBackground.ignoresSafeArea()
        VStack(spacing: 28) {
            UserNavMarker(heading: 45)
            HStack(spacing: 16) {
                BotonFlotanteMapa(icono: "location.fill", etiqueta: "Seguir", destacado: true) {}
                BotonFlotanteMapa(icono: "arrow.up.left.and.down.right.magnifyingglass",
                                  etiqueta: "Ruta", pulsante: true) {}
            }
        }
    }
}

#Preview("Popup vehículo") {
    ZStack {
        Color.appBackground.ignoresSafeArea()
        VehiclePopupCard(
            vehiculo: VehiclePosition(id: "SIM-3", linea: "B",
                                      lat: -8.11, lon: -79.03, heading: 130, speed: -1),
            velocidadMs: 8.4,
            distanciaM: 340,
            enVivo: false,
            onClose: {}
        )
        .padding(16)
    }
}

#Preview("Resumen llegada") {
    ZStack {
        Color.appBackground.ignoresSafeArea()
        ResumenLlegadaCard(
            resumen: .init(duracionS: 1140, distanciaM: 3200, puntos: 87, velocidadKmh: 10.1,
                           promocionesVistas: 4, cuponesGuardados: 1),
            destino: "UTP",
            onCerrar: {}
        )
    }
}


struct TransitStopMarker: View {
    let number: String
    let title: String
    let color: Color
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 5) {
                Image(systemName: "bus.fill")
                Text(number.isEmpty ? title : number + " · " + title)
            }
            .font(.caption2.weight(.heavy))
            .foregroundStyle(.white)
            .padding(.horizontal, 10).padding(.vertical, 8)
            .background(Capsule().fill(color))
            .overlay(Capsule().stroke(Color.appSurface, lineWidth: 2))
            Rectangle().fill(color).frame(width: 3, height: 10)
            Circle().fill(color).frame(width: 7, height: 7)
        }
        .shadow(color: .black.opacity(0.18), radius: 4, y: 2)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(number.isEmpty ? title : number + ", " + title)
    }
}
