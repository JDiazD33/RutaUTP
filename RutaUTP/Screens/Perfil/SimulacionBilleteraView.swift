//
//  SimulacionBilleteraView.swift
//  RutaUTP
//
//  Pantalla de ejemplo de una billetera digital. Enseña en la demo qué ve y
//  qué aprueba el usuario cuando RutaUTP lo manda a su billetera.
//
//  No es la app de Yapo ni la de Plun, y lo dice: arriba lleva la etiqueta
//  «Simulación» y abajo una nota. Solo usa las marcas propias de la demo. El
//  enlace «RutaUTP» de arriba imita el que pone iOS para volver a la app que
//  abrió otra; usarlo no responde a la solicitud, como en la app real.
//

import SwiftUI

/// Lo que RutaUTP le pide a la billetera.
struct SolicitudBilletera: Identifiable {
    enum Tipo {
        /// Conectar la billetera una sola vez. Incluye la primera recarga.
        case conexion
        /// Aprobar un pago suelto, que vence en `vence`.
        case pago
    }

    let id = UUID()
    let billetera: BilleteraPago
    let tipo: Tipo
    let importe: Double
    let celular: String
    var vence: Date? = nil
}

enum RespuestaBilletera {
    case aprobada
    case rechazada
}

struct SimulacionBilleteraView: View {
    let solicitud: SolicitudBilletera
    let alResponder: (RespuestaBilletera) -> Void

    @Environment(\.dismiss) private var dismiss
    @AccessibilityFocusState(for: .voiceOver) private var enfocarTitulo: Bool
    @ScaledMetric(relativeTo: .largeTitle) private var ladoLogo: CGFloat = 72
    @ScaledMetric(relativeTo: .title3) private var ladoApp: CGFloat = 44
    @State private var aprobando = false
    @State private var vencida = false

    private var billetera: BilleteraPago { solicitud.billetera }
    private var esConexion: Bool { solicitud.tipo == .conexion }
    private var nombre: String { billetera.nombre }

    var body: some View {
        VStack(spacing: 0) {
            barraSuperior
            ScrollView {
                VStack(spacing: 20) {
                    cabecera
                    tarjeta
                    if vencida {
                        Label(L.t("Esta solicitud venció. Vuelve a RutaUTP para pedir otra.",
                                  "This request expired. Go back to RutaUTP to ask for another one."),
                              systemImage: "clock.badge.xmark")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(EstiloPreferencias.texto)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    nota
                }
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 16)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .safeAreaInset(edge: .bottom) { botones }
        .background(Color(uiColor: .systemGroupedBackground).ignoresSafeArea())
        .tint(billetera.colorBoton)
        .task { await esperarVencimiento() }
        // En `onAppear` el título aún no existe para VoiceOver (`FocoAccesible`).
        .task {
            guard await FocoAccesible.esperar() else { return }
            enfocarTitulo = true
        }
        // Pantalla completa: el gesto de escape equivale a volver sin responder.
        .accessibilityAction(.escape) {
            guard !aprobando else { return }
            dismiss()
        }
    }

    // MARK: - Barra superior

    private var barraSuperior: some View {
        HStack(spacing: 12) {
            Button {
                AppHaptics.impact(.light)
                dismiss()
            } label: {
                Label {
                    Text(verbatim: "RutaUTP")
                } icon: {
                    Image(systemName: "chevron.backward")
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(billetera.colorBoton)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(aprobando)
            .accessibilityLabel(L.t("Volver a RutaUTP sin responder", "Back to RutaUTP without answering"))

            Spacer(minLength: 8)

            Text(L.t("Simulación", "Simulation"))
                .font(.caption.weight(.semibold))
                .foregroundStyle(EstiloPreferencias.texto)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(Capsule().fill(Color(uiColor: .tertiarySystemFill)))
        }
        .padding(.horizontal, 16)
        .padding(.top, 4)
    }

    // MARK: - Contenido

    private var cabecera: some View {
        VStack(spacing: 10) {
            MarcaBilletera(billetera: billetera, altura: min(ladoLogo, 120))

            Text(esConexion ? L.t("Aprobar compras", "Approve purchases")
                            : L.t("Solicitud de pago", "Payment request"))
                .font(.title2.weight(.bold))
                .foregroundStyle(EstiloPreferencias.texto)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .accessibilityFocused($enfocarTitulo)

            Text(esConexion
                 ? L.f("Revisa quién quiere conectarse a tu {0}.",
                       "Review who wants to connect to your {0}.", [nombre])
                 : L.f("{0} en la app de tu banco", "{0} in your bank's app", [nombre]))
                .font(.subheadline)
                .foregroundStyle(EstiloPreferencias.textoSecundario)
                .fixedSize(horizontal: false, vertical: true)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
    }

    private var tarjeta: some View {
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "bus.fill")
                    .font(.system(size: min(ladoApp, 64) * 0.45, weight: .semibold))
                    .foregroundStyle(Color.onPrimaryFill)
                    .frame(width: min(ladoApp, 64), height: min(ladoApp, 64))
                    .background(Color.primaryFill,
                                in: RoundedRectangle(cornerRadius: min(ladoApp, 64) * 0.24,
                                                     style: .continuous))
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 4) {
                    Text(esConexion
                         ? L.f("RutaUTP quiere conectarse a tu {0}",
                               "RutaUTP wants to connect to your {0}", [nombre])
                         : L.t("RutaUTP te pide un pago", "RutaUTP is requesting a payment"))
                        .font(.headline)
                        .foregroundStyle(EstiloPreferencias.texto)
                    Text(esConexion
                         ? L.t("Podrá cobrarte las recargas de saldo que pidas en su app.",
                               "It will be able to charge you for the balance top-ups you request in its app.")
                         : L.t("Recarga de saldo para pasajes", "Balance top-up for fares"))
                        .font(.subheadline)
                        .foregroundStyle(EstiloPreferencias.textoSecundario)
                }
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityElement(children: .combine)

                Spacer(minLength: 0)
            }
            .padding(16)

            separador
            FilaConstancia(etiqueta: L.t("Comercio", "Merchant"), valor: "RutaUTP")
            separador
            FilaConstancia(etiqueta: esConexion ? L.t("Primera recarga", "First top-up")
                                                : L.t("Monto", "Amount"),
                           valor: FormatoNumero.soles(solicitud.importe))
            separador
            if esConexion {
                FilaConstancia(etiqueta: L.t("Celular", "Phone number"),
                               valor: CelularBilletera.agrupado(solicitud.celular))
            } else {
                // Cuenta inventada: en la app real es la cuenta del banco
                // donde el usuario tiene Plun.
                FilaConstancia(etiqueta: L.t("Cuenta de cargo", "Debit account"),
                               valor: L.t("Ahorros •••• 4821", "Savings •••• 4821"),
                               valorAccesible: L.t("Ahorros terminada en 4821", "Savings ending in 4821"))
            }
            if let vence = solicitud.vence {
                separador
                TimelineView(.periodic(from: .now, by: 1)) { contexto in
                    let restante = vence.timeIntervalSince(contexto.date)
                    FilaConstancia(etiqueta: L.t("Vence en", "Expires in"),
                                   valor: CuentaRegresiva.texto(restante),
                                   valorAccesible: CuentaRegresiva.accesible(restante))
                }
            }
        }
        .background(Color(uiColor: .secondarySystemGroupedBackground),
                    in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var separador: some View {
        Divider().padding(.leading, 16)
    }

    private var nota: some View {
        VStack(spacing: 8) {
            Text(esConexion
                 ? L.f("Si apruebas, RutaUTP aparecerá en tus conexiones de {0} y podrás quitarla cuando quieras.",
                       "If you approve, RutaUTP will appear in your {0} connections and you can remove it whenever you want.",
                       [nombre])
                 : L.t("En la app real confirmarías con tu clave o token del banco.",
                       "In the real app you'd confirm with your bank PIN or token."))
            Text(L.f("Pantalla de ejemplo dentro de RutaUTP: no es la app de {0} y no mueve dinero.",
                     "Sample screen inside RutaUTP: it isn't the {0} app and it doesn't move money.",
                     [nombre]))
        }
        .font(.footnote)
        .foregroundStyle(EstiloPreferencias.textoSecundario)
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity)
    }

    // MARK: - Acciones

    private var botones: some View {
        VStack(spacing: 10) {
            Button(action: aprobar) {
                if aprobando {
                    HStack(spacing: 10) {
                        ProgressView()
                            .tint(billetera.colorSobreBoton)
                        Text(esConexion ? L.t("Conectando…", "Connecting…")
                                        : L.t("Confirmando…", "Confirming…"))
                    }
                } else {
                    Text(esConexion ? L.t("Aprobar conexión", "Approve connection")
                                    : L.t("Confirmar pago", "Confirm payment"))
                }
            }
            .buttonStyle(BotonMonederoStyle(destacado: true, marca: billetera))
            .disabled(aprobando || vencida)

            Button(L.t("Rechazar", "Decline")) {
                AppHaptics.impact(.light)
                responder(.rechazada)
            }
            .buttonStyle(BotonMonederoStyle())
            .disabled(aprobando || vencida)
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 8)
        .background(Color(uiColor: .systemGroupedBackground))
    }

    private func aprobar() {
        guard !aprobando, !vencida else { return }
        aprobando = true
        AppHaptics.impact(.medium)
        Task {
            // Pausa breve, como la respuesta de la billetera al aprobar.
            try? await Task.sleep(for: .milliseconds(900))
            responder(.aprobada)
        }
    }

    private func responder(_ respuesta: RespuestaBilletera) {
        alResponder(respuesta)
        dismiss()
    }

    /// Las solicitudes de pago vencen: pasado el plazo ya no se pueden
    /// confirmar, igual que en la app del banco.
    private func esperarVencimiento() async {
        guard let vence = solicitud.vence else { return }
        let restante = vence.timeIntervalSinceNow
        if restante > 0 { try? await Task.sleep(for: .seconds(restante)) }
        guard !Task.isCancelled, !aprobando else { return }
        vencida = true
        AppHaptics.warning()
        anunciarCambioRecarga(L.t("La solicitud venció.", "The request expired."))
    }
}
