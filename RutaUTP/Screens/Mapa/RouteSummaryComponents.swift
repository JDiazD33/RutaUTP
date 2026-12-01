//
//  RouteSummaryComponents.swift
//  RutaUTP
//
//  Piezas compartidas del resumen de ruta: categorías, identidad de línea y
//  recorrido. Las usan RouteSummaryPanel y RouteAlternativesSheet. También la
//  guía a pie para destinos a un paso (`CaminataDirecta`).
//

import SwiftUI
import MapKit

extension TransitRouteCategory {
    var title: String {
        switch self {
        case .recommended: return L.t("Recomendada", "Recommended")
        case .fastest: return L.t("Más rápida", "Fastest")
        case .closestBoarding: return L.t("Más cercana", "Closest boarding")
        }
    }
}

struct RouteCategoryBadges: View {
    let categories: [TransitRouteCategory]

    var body: some View {
        Text(categories.isEmpty ? L.t("Tu elección", "Your choice") : categories.map(\.title).joined(separator: " · "))
            .font(.footnote.weight(.semibold))
            .foregroundStyle(Color.onSurfaceVariant)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// La identidad de la línea siempre se lee en tinta neutra; su color GTFS
/// queda en el indicador para no perder legibilidad con líneas muy oscuras.
struct RouteLineIdentity: View {
    let route: RutaGTFS
    var showsOperator = false
    var titleFont: Font = .subheadline.weight(.semibold)

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Capsule().fill(route.color).frame(width: 4, height: 24)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(route.lineaConLetra)
                    .font(titleFont)
                    .foregroundStyle(Color.onSurface)
                    .fixedSize(horizontal: false, vertical: true)
                if showsOperator {
                    Text(route.empresa).font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }
}

struct RouteJourneyLines: View {
    let plan: TransitItinerary
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        let layout = textSize >= .xxxLarge
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 8))
        return layout {
            RouteLineIdentity(route: plan.route)
            if let transfer = plan.transfer {
                Image(systemName: textSize >= .xxxLarge ? "arrow.down" : "arrow.right")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .accessibilityLabel(L.t("1 transbordo", "1 transfer"))
                RouteLineIdentity(route: transfer.route)
            }
        }
    }
}

// MARK: - Caminata directa

/// Destino a `MapaViewModel.radioCaminataDirecta` o menos en línea recta: no
/// tiene sentido tomar micro y la guía propone ir a pie.
struct CaminataDirecta {
    /// Del usuario al destino; por las calles de Directions o, sin ellas, recto.
    let coordenadas: [CLLocationCoordinate2D]
    let metros: Double
    let segundos: Double
    /// Directions no dio indicaciones: trazo recto y distancia estimada.
    let aproximada: Bool
    /// Las calles dan un rodeo largo y ningún micro acerca más al destino.
    private(set) var ningunMicroSirve = false

    var minutos: Int { max(1, Int(ceil(segundos / 60))) }
    /// En decenas y nunca «0 m», aunque el destino quede a unos pasos.
    var metrosVisibles: Int { max(10, Int((metros / 10).rounded()) * 10) }

    static func convieneCaminar(desde origen: CLLocationCoordinate2D,
                                hasta destino: CLLocationCoordinate2D) -> Bool {
        PolylineMatching.distanceMeters(origen, destino) <= MapaViewModel.radioCaminataDirecta
    }

    init(origen: CLLocationCoordinate2D, destino: CLLocationCoordinate2D, ruta: CalculatedRoute?) {
        let puntos = ruta.map { PolylineMatching.coordinates(from: $0.polyline) } ?? []
        if let ruta, puntos.count >= 2, ruta.distance > 0 {
            coordenadas = [origen] + puntos + [destino]
            metros = ruta.distance
            segundos = ruta.expectedTravelTime > 0 ? ruta.expectedTravelTime : ruta.distance / 1.4
            aproximada = false
        } else {
            // Sin Directions: la línea recta y un margen por las esquinas.
            coordenadas = [origen, destino]
            metros = PolylineMatching.distanceMeters(origen, destino) * 1.25
            segundos = metros / 1.4
            aproximada = true
        }
    }

    /// La misma caminata cuando ningún micro ofrece algo mejor.
    func sinMicroUtil() -> CaminataDirecta {
        var copia = self
        copia.ningunMicroSirve = true
        return copia
    }
}

/// Resumen de la guía a pie: ocupa el lugar de las opciones en micro.
struct CaminataDirectaResumen: View {
    let caminata: CaminataDirecta
    @Environment(\.dynamicTypeSize) private var textSize
    /// El círculo del icono crece con el texto.
    @ScaledMetric(relativeTo: .title3) private var diametroIcono: CGFloat = 40

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            // Con tamaños de accesibilidad el tiempo pasa a su propia fila.
            if textSize.isAccessibilitySize {
                HStack(alignment: .center, spacing: 10) { icono; titulo }
                tiempo
            } else {
                HStack(alignment: .center, spacing: 10) { icono; titulo; tiempo }
            }
            Text(caminata.ningunMicroSirve
                 ? L.t("Ningún micro te deja más cerca: ir a pie es tu mejor opción.",
                       "No bus gets you any closer: walking is your best option.")
                 : L.t("Tu mejor opción es ir a pie: está tan cerca que no vale la pena tomar micro.",
                       "Your best option is to walk: it's so close a bus isn't worth it."))
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Color.appAccent)
                .fixedSize(horizontal: false, vertical: true)
            Label(L.f("{0} m a pie · sin esperar micro ni pagar pasaje",
                      "{0} m on foot · no waiting, no fare",
                      ["\(caminata.metrosVisibles)"]),
                  systemImage: "shoeprints.fill")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if caminata.aproximada {
                Label(L.t("Caminata estimada en línea recta", "Walk estimated in a straight line"),
                      systemImage: "ruler")
                    .font(.caption)
                    .foregroundStyle(Color.onSurfaceVariant)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var icono: some View {
        Image(systemName: "figure.walk")
            .font(.title3.weight(.semibold))
            .foregroundStyle(Color.appAccent)
            .frame(width: diametroIcono, height: diametroIcono)
            .background(Color.appAccent.opacity(0.12), in: Circle())
            .accessibilityHidden(true)
    }

    private var titulo: some View {
        Text(L.t("Ve caminando", "Walk there"))
            .font(.title3.weight(.semibold))
            .foregroundStyle(Color.onSurface)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var tiempo: some View {
        Text("~" + L.f("{0} min", "{0} min", ["\(caminata.minutos)"]))
            .font(.title3.weight(.semibold))
            .foregroundStyle(Color.onSurface)
            .fixedSize()
    }
}

/// Guiño de la guía a pie: la tarjeta se tambalea como quien camina, igual que
/// las burbujas con cupón. Quieta con Reducir movimiento, VoiceOver o en segundo plano.
struct TambaleoCaminata: ViewModifier {
    let activo: Bool
    @Environment(\.accessibilityReduceMotion) private var reducirMovimiento
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverActivo
    @Environment(\.scenePhase) private var fase

    func body(content: Content) -> some View {
        let tambalear = activo && !reducirMovimiento && !voiceOverActivo && fase == .active
        content.keyframeAnimator(initialValue: 0.0, repeating: tambalear) { tarjeta, vuelta in
            // Un paso a cada lado por vuelta, con un pequeño salto en cada pisada.
            let angulo = 2 * Double.pi * vuelta
            let grados = tambalear ? 1.3 * sin(angulo) : 0
            let salto = tambalear ? -2 * abs(sin(angulo)) : 0
            tarjeta
                .rotationEffect(.degrees(grados), anchor: .top)
                .offset(y: salto)
        } keyframes: { _ in
            MoveKeyframe(0.0)
            LinearKeyframe(1.0, duration: 1.6)
        }
    }
}
