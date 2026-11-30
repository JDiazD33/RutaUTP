//
//  BotonMonedero.swift
//  RutaUTP
//
//  Estilo compartido por las acciones de las hojas del monedero.
//

import SwiftUI

/// Mismo aspecto que los accesos de `MonederoCard`: el botón destacado usa el
/// color de etiqueta, negro o blanco según el tema, y el secundario el relleno
/// agrupado del sistema. Así la hoja de Recargar continúa la tarjeta del perfil
/// sin introducir un color nuevo.
///
/// `marca` solo se usa en las pantallas simuladas de Yapo y Plun: ahí el botón
/// principal lleva el color de la billetera, como en su propia app.
struct BotonMonederoStyle: ButtonStyle {
    var destacado = false
    var marca: BilleteraPago? = nil

    func makeBody(configuration: Configuration) -> some View {
        Contenido(configuration: configuration, destacado: destacado, marca: marca)
    }

    private struct Contenido: View {
        let configuration: ButtonStyleConfiguration
        let destacado: Bool
        let marca: BilleteraPago?
        @Environment(\.isEnabled) private var habilitado

        private var texto: Color {
            if let marca { return marca.colorSobreBoton }
            return destacado ? Color(uiColor: .systemBackground) : Color.onSurface
        }

        private var fondo: Color {
            if let marca { return marca.colorBoton }
            return destacado ? Color(uiColor: .label) : Color(uiColor: .tertiarySystemGroupedBackground)
        }

        var body: some View {
            configuration.label
                .font(.headline)
                .foregroundStyle(texto)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
                .frame(maxWidth: .infinity, minHeight: 50)
                .background(fondo, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .opacity(habilitado ? (configuration.isPressed ? 0.7 : 1) : 0.4)
        }
    }
}
