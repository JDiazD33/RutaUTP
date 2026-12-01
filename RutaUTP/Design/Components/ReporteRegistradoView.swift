//
//  ReporteRegistradoView.swift
//  RutaUTP
//
//  Pantalla final de Reportar. Sustituye a la alerta «Reporte registrado».
//
//  Conserva el mensaje honesto: la versión de prueba no envía el reporte a
//  ningún servidor. En una alerta de seguridad, además, resume lo reportado,
//  permite compartirlo (con alguien de confianza o para la denuncia) y
//  sugiere qué hacer ahora: llamar, bloquear el celular o las tarjetas…
//

import SwiftUI
import UIKit

struct ReporteRegistradoView: View {

    /// Una fila del resumen.
    struct Dato: Identifiable {
        let id: String
        let icono: String
        let texto: String
    }

    let resumen: [Dato]
    let pasos: [PasoSeguridad]
    let textoCompartir: String?
    let acento: Color
    /// Pide confirmar una llamada; la hoja muestra la alerta y marca.
    let alLlamar: (LineaAyuda) -> Void
    let alTerminar: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var mostrado = false

    private var superficie: Color { Color(uiColor: .secondarySystemGroupedBackground) }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 24) {
                cabecera
                if !resumen.isEmpty { seccionResumen }
                if !pasos.isEmpty { seccionPasos }
            }
            .padding(20)
        }
        .background(Color.appBackground.ignoresSafeArea())
        .safeAreaInset(edge: .bottom, spacing: 0) {
            botonListo
                .background(Color.appSurface)
                .overlay(alignment: .top) { Divider() }
        }
        .onAppear {
            if !reduceMotion { mostrado = true }
            // VoiceOver: el contenido cambió por completo dentro de la misma hoja.
            UIAccessibility.post(notification: .screenChanged,
                                 argument: L.t("Reporte registrado", "Report recorded"))
        }
    }

    // MARK: - Cabecera

    private var cabecera: some View {
        VStack(spacing: 12) {
            Image(systemName: "checkmark.circle.fill")
                .font(.largeTitle)
                .imageScale(.large)
                .foregroundStyle(acento)
                .symbolEffect(.bounce, value: mostrado)
                .accessibilityHidden(true)
            Text(L.t("Reporte registrado", "Report recorded"))
                .font(.title2.weight(.semibold))
                .foregroundStyle(Color.onSurface)
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            Text(L.t("Gracias por colaborar. En esta versión de prueba el reporte no se envía a ningún servidor.",
                     "Thanks for helping. In this trial version the report isn't sent to any server."))
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity)
        .padding(.top, 12)
    }

    // MARK: - Resumen

    private var seccionResumen: some View {
        VStack(alignment: .leading, spacing: 8) {
            encabezado(L.t("Tu reporte", "Your report"))
            VStack(alignment: .leading, spacing: 0) {
                ForEach(resumen) { dato in
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Image(systemName: dato.icono)
                            .foregroundStyle(acento)
                            .frame(minWidth: 24)
                            .accessibilityHidden(true)
                        Text(dato.texto)
                            .font(.subheadline)
                            .foregroundStyle(Color.onSurface)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    if dato.id != resumen.last?.id {
                        Divider().padding(.leading, 52)
                    }
                }
            }
            .background(superficie, in: RoundedRectangle(cornerRadius: 16, style: .continuous))

            if let textoCompartir {
                ShareLink(item: textoCompartir) {
                    Label(L.t("Compartir reporte", "Share report"), systemImage: "square.and.arrow.up")
                        .font(.body.weight(.medium))
                        .frame(maxWidth: .infinity, minHeight: 32)
                }
                .buttonStyle(.bordered)
                .buttonBorderShape(.roundedRectangle(radius: 12))
                .controlSize(.large)
                .tint(acento)
                .padding(.top, 4)
                Text(L.t("Sirve para la denuncia o para avisar a alguien de confianza.",
                         "Useful for a police report or to tell someone you trust."))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: - Qué hacer ahora

    private var seccionPasos: some View {
        VStack(alignment: .leading, spacing: 8) {
            encabezado(L.t("Qué hacer ahora", "What to do now"))
            VStack(alignment: .leading, spacing: 0) {
                ForEach(pasos) { paso in
                    filaPaso(paso)
                    if paso.id != pasos.last?.id {
                        Divider().padding(.leading, 52)
                    }
                }
            }
            .background(superficie, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
    }

    private func filaPaso(_ paso: PasoSeguridad) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: paso.icono)
                .font(.body)
                .foregroundStyle(acento)
                .frame(minWidth: 24)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(paso.titulo)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Color.onSurface)
                    .accessibilityAddTraits(.isHeader)
                Text(paso.detalle)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                if let llamada = paso.llamada {
                    Button {
                        AppHaptics.impact(.medium)
                        alLlamar(llamada)
                    } label: {
                        Label(llamada.tituloLlamar, systemImage: "phone.fill")
                            .font(.subheadline.weight(.semibold))
                            .frame(minHeight: 30)
                    }
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.capsule)
                    .tint(llamada == .contacto ? acento : Color.appError)
                    .padding(.top, 6)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(16)
    }

    // MARK: - Listo

    private var botonListo: some View {
        Button(action: alTerminar) {
            Text(L.t("Listo", "Done"))
                .font(.headline)
                .foregroundStyle(Color.onPrimaryFill)
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
                .frame(maxWidth: .infinity, minHeight: 54)
                .background(Color.primaryFill, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
    }

    private func encabezado(_ texto: String) -> some View {
        Text(texto)
            .font(.headline)
            .foregroundStyle(Color.onSurface)
            .accessibilityAddTraits(.isHeader)
    }
}
