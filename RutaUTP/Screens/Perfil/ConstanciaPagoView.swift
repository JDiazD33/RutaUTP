//
//  ConstanciaPagoView.swift
//  RutaUTP
//
//  Constancia que aparece tras pagar un pasaje con QR.
//
//  Recoge lo que muestran las constancias de las billeteras (monto, a quién se
//  pagó, fecha y hora, número de operación), con el estilo de la app y sin
//  copiar el aspecto de ninguna. Como el pago es simulado, el título y una
//  etiqueta junto al monto lo dicen, y no hay botón para compartir: esta
//  pantalla no debe poder pasar por un comprobante real ante un cobrador.
//

import SwiftUI

/// Lo que se muestra en la constancia de un pago simulado.
struct ConstanciaPago: Identifiable, Equatable {
    let id = UUID()
    let importe: Double
    let fecha: Date
    /// Nombre tal como lo trae el QR. Se muestra abreviado (`cobradorVisible`).
    let cobrador: String?
    let billetera: String?
    /// Número de la demo: no lo emite ningún banco ni billetera.
    let operacion: String

    /// Ocho dígitos al azar para el número de operación de la demo.
    static func nuevaOperacion() -> String {
        String(format: "%08d", Int.random(in: 0...99_999_999))
    }

    /// Nombre e inicial del apellido («Joaquin D.»), como hacen las
    /// billeteras para no exponer el nombre completo de quien cobra.
    var cobradorVisible: String? {
        guard let cobrador else { return nil }
        let partes = cobrador.split(whereSeparator: \.isWhitespace)
        guard let nombre = partes.first else { return nil }
        guard let apellido = partes.dropFirst().first(where: { $0.first?.isLetter == true }),
              let inicial = apellido.first else { return String(nombre) }
        return "\(nombre) \(inicial)."
    }
}

struct ConstanciaPagoView: View {
    let constancia: ConstanciaPago
    let alTerminar: () -> Void
    let alEscanearOtro: () -> Void

    @Environment(\.dynamicTypeSize) private var textSize
    @AccessibilityFocusState(for: .voiceOver) private var enfocarTitulo: Bool
    @ScaledMetric(relativeTo: .largeTitle) private var tamanoIcono: CGFloat = 56

    /// Con tamaños de accesibilidad, etiqueta y valor van uno bajo el otro.
    private var apilarFilas: Bool { textSize.isAccessibilitySize }

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                encabezado
                detalles

                Text(L.t("Es una demostración: no se movió dinero real y esta pantalla no sirve como comprobante de pago.",
                         "This is a demo: no real money moved and this screen is not proof of payment."))
                    .font(.footnote)
                    .foregroundStyle(Color.onSurfaceVariant)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 20)
            .padding(.top, 32)
            .padding(.bottom, 16)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom) { botones }
        .background(Color(uiColor: .systemGroupedBackground).ignoresSafeArea())
        // En `onAppear` el título aún no existe para VoiceOver (`FocoAccesible`).
        .task {
            guard await FocoAccesible.esperar() else { return }
            enfocarTitulo = true
        }
    }

    // MARK: - Encabezado

    private var encabezado: some View {
        VStack(spacing: 10) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: tamanoIcono, weight: .semibold))
                .foregroundStyle(Color.appAccent)
                .accessibilityHidden(true)

            Text(L.t("Pago simulado", "Simulated payment"))
                .font(.title2.weight(.semibold))
                .foregroundStyle(Color.onSurface)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .accessibilityFocused($enfocarTitulo)

            Text(FormatoNumero.soles(constancia.importe))
                .font(.system(.largeTitle, design: .rounded).weight(.bold))
                .monospacedDigit()
                .foregroundStyle(Color.onSurface)
                .lineLimit(1)
                .minimumScaleFactor(0.5)

            Text(L.t("Pasaje de micro", "Bus fare"))
                .font(.subheadline)
                .foregroundStyle(Color.onSurfaceVariant)

            // Junto al monto, para que se vea aunque nadie lea el pie.
            Label(L.t("Sin dinero real", "No real money"), systemImage: "info.circle")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Color.onSurface)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Capsule().fill(Color(uiColor: .tertiarySystemFill)))
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Detalles

    private var detalles: some View {
        VStack(spacing: 0) {
            if let cobrador = constancia.cobradorVisible {
                fila(L.t("Cobrador", "Collector"), cobrador)
                separador
            }
            if let billetera = constancia.billetera {
                fila(L.t("Billetera", "Wallet"), billetera)
                separador
            }
            fila(L.t("Fecha y hora", "Date and time"),
                 FormatoFecha.fecha(constancia.fecha, plantilla: "d MMM y j mm"))
            separador
            fila(L.t("N.º de operación", "Transaction no."), constancia.operacion,
                 deletrear: true)
            separador
            fila(L.t("Pagado con", "Paid with"), L.t("Saldo de demostración", "Demo balance"))
        }
        .background(Color(uiColor: .secondarySystemGroupedBackground),
                    in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var separador: some View {
        Divider().padding(.leading, 16)
    }

    /// - Parameter deletrear: VoiceOver lee el valor dígito a dígito, como se
    ///   dicta un número de operación.
    private func fila(_ etiqueta: String, _ valor: String, deletrear: Bool = false) -> some View {
        (apilarFilas ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
                     : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 12))) {
            Text(etiqueta)
                .font(.subheadline)
                .foregroundStyle(Color.onSurfaceVariant)
            if !apilarFilas { Spacer(minLength: 8) }
            Text(valor)
                .font(.body.weight(.medium))
                .monospacedDigit()
                .foregroundStyle(Color.onSurface)
                .multilineTextAlignment(apilarFilas ? .leading : .trailing)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(etiqueta)
        .accessibilityValue(deletrear ? Text(valor).speechSpellsOutCharacters() : Text(valor))
    }

    // MARK: - Acciones

    private var botones: some View {
        VStack(spacing: 10) {
            Button {
                AppHaptics.impact(.light)
                alTerminar()
            } label: {
                Text(L.t("Listo", "Done"))
            }
            .buttonStyle(BotonMonederoStyle(destacado: true))

            Button {
                AppHaptics.impact(.light)
                alEscanearOtro()
            } label: {
                Label(L.t("Escanear otro", "Scan another"), systemImage: "qrcode.viewfinder")
            }
            .buttonStyle(BotonMonederoStyle())
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 8)
        .background(Color(uiColor: .systemGroupedBackground))
    }
}
