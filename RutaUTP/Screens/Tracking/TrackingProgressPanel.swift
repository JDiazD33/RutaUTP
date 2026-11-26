import SwiftUI
import MapKit

struct TrackingProgressPanel: View {
    let vm: RouteTrackingViewModel
    @ScaledMetric(relativeTo: .headline) private var altoSeparador: CGFloat = 34

    private var colorRuta: Color {
        vm.rutaGTFS?.color ?? Color.primaryContainer
    }

    var body: some View {
        Group {
            barraProgreso
            statsRow
        }
    }

    // MARK: - Progreso + stats del viaje

    private var barraProgreso: some View {
        VStack(alignment: .leading, spacing: 6) {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.onSurface.opacity(0.12))
                    Capsule()
                        .fill(colorRuta)
                        .frame(width: max(8, geo.size.width * vm.progreso))
                }
            }
            .frame(height: 6)
            .animation(.linear(duration: 0.3), value: vm.progreso)

            HStack {
                Text(L.t("Avance del recorrido", "Trip progress"))
                    .font(.caption)
                    .foregroundStyle(Color.onSurfaceVariant)
                Spacer()
                Text("\(Int(vm.progreso * 100))%")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Color.onSurface)
                    .monospacedDigit()
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L.t("Avance del recorrido", "Trip progress"))
        .accessibilityValue(L.f("{0} por ciento", "{0} percent", ["\(Int(vm.progreso * 100))"]))
    }

    /// Cuatro columnas; si el texto no cabe (Dynamic Type), dos filas de dos.
    private var statsRow: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 0) {
                statLlegada.frame(maxWidth: .infinity)
                separador
                statRestante.frame(maxWidth: .infinity)
                separador
                statPorRecorrer.frame(maxWidth: .infinity)
                separador
                statPuntos.frame(maxWidth: .infinity)
            }
            Grid(horizontalSpacing: 12, verticalSpacing: 12) {
                GridRow {
                    statLlegada.frame(maxWidth: .infinity)
                    statRestante.frame(maxWidth: .infinity)
                }
                GridRow {
                    statPorRecorrer.frame(maxWidth: .infinity)
                    statPuntos.frame(maxWidth: .infinity)
                }
            }
        }
    }

    private var separador: some View {
        Rectangle().fill(Color.onSurface.opacity(0.12)).frame(width: 1, height: altoSeparador)
    }

    private var statLlegada: some View {
        stat(icono: "clock.badge.checkmark", valor: horaLlegadaTexto,
             etiqueta: L.t("Llegada", "Arrival"))
    }

    private var statRestante: some View {
        stat(icono: "clock.fill", valor: L.f("{0} min", "{0} min", ["\(vm.minutosRestantes)"]),
             etiqueta: L.t("Restante", "Remaining"))
    }

    private var statPorRecorrer: some View {
        stat(icono: "point.topleft.down.curvedto.point.bottomright.up", valor: vm.distanciaRestanteTexto,
             etiqueta: L.t("Por recorrer", "To go"))
    }

    private var statPuntos: some View {
        stat(icono: "record.circle", valor: "\(vm.puntosGPSRegistrados)",
             etiqueta: L.t("Puntos GPS", "GPS points"))
    }

    /// Hora de llegada estimada al ritmo de la ruta calculada.
    private var horaLlegadaTexto: String {
        guard vm.etaTotalSeg != nil else { return "—" }
        let fecha = Date().addingTimeInterval(vm.remainingSeconds)
        return FormatoFecha.formateador(patron: "HH:mm", locale: FormatoFecha.localeActivo)
            .string(from: fecha)
    }

    private func stat(icono: String, valor: String, etiqueta: String) -> some View {
        VStack(spacing: 3) {
            Image(systemName: icono)
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.onSurfaceVariant)
            Text(valor)
                .font(.headline.weight(.heavy))
                .foregroundStyle(Color.onSurface)
                .monospacedDigit()
                .lineLimit(1)
            Text(etiqueta)
                .font(.caption2)
                .foregroundStyle(Color.onSurfaceVariant)
                .lineLimit(1)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(etiqueta)
        .accessibilityValue(valor == "—" ? L.t("No disponible", "Unavailable") : valor)
    }
}
