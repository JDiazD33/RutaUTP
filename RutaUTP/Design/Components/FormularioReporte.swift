//
//  FormularioReporte.swift
//  RutaUTP
//
//  Piezas compartidas del formulario de reporte.
//
//  `ReportarSheet` (reportar un incidente) y `PublicarComunidadSheet` (aportar
//  a la comunidad) tenían el selector de tipo, el detalle contextual, el campo
//  de descripción con contador y los chips de sugerencias DUPLICADOS casi
//  literalmente: dos copias del mismo código que había que mantener dos veces
//  y que ya habían empezado a divergir en los nombres (`FlowLayoutSugerencias`
//  frente a `chipsSugerencias`).
//
//  Se comparten aquí. Cada hoja conserva lo que de verdad la distingue: su
//  encabezado, su acento de color y sus adjuntos (foto y ubicación en el caso
//  de la comunidad).
//
//  La descripción se puede dictar por voz o escribir: el teclado solo aparece
//  al tocar el campo y un toque fuera de él lo cierra.
//

import SwiftUI
import UIKit

enum FormularioReporte {
    /// Límite de la descripción, compartido por las dos hojas.
    static let maxCaracteres = 200
}

// MARK: - Fila con menú

/// Fila de formulario cuyo valor se elige en un menú nativo de iOS.
///
/// La usan el tipo de reporte y, en una alerta, el lugar y el momento.
struct FilaMenuFormulario<Opciones: View>: View {
    let titulo: String
    let valor: String
    /// Todavía no se eligió nada: el valor es una indicación, no un dato.
    var pendiente = false
    /// Sin fondo propio cuando la fila va dentro de una tarjeta agrupada.
    var conFondo = true
    @ViewBuilder let opciones: () -> Opciones
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        Menu {
            opciones()
        } label: {
            Group {
                if dynamicTypeSize.isAccessibilitySize {
                    filaVertical
                } else {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 16) {
                            textoTitulo.fixedSize()
                            Spacer(minLength: 12)
                            textoValor.fixedSize()
                        }
                        filaVertical
                    }
                }
            }
            .font(.body)
            .padding(16)
            .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
            .background {
                if conFondo {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Color(uiColor: .secondarySystemGroupedBackground))
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .tint(Color.appAccent)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(titulo)
        .accessibilityValue(valor)
    }

    private var textoTitulo: some View {
        Text(titulo)
            .foregroundStyle(Color.onSurface)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var textoValor: some View {
        HStack(spacing: 8) {
            Text(valor)
                .foregroundStyle(pendiente ? Color.onSurfaceVariant : Color.appAccent)
                .fixedSize(horizontal: false, vertical: true)
            Image(systemName: "chevron.up.chevron.down")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
        }
    }

    private var filaVertical: some View {
        VStack(alignment: .leading, spacing: 8) {
            textoTitulo
            textoValor
        }
    }
}

// MARK: - Selector de tipo

/// Fila de formulario con selección única en un menú nativo de iOS.
struct SelectorTipoReporte: View {
    @Binding var tipo: TipoReporte
    var tiposDisponibles: [TipoReporte] = TipoReporte.allCases

    var body: some View {
        FilaMenuFormulario(titulo: L.t("Tipo de reporte", "Report type"), valor: tipo.titulo) {
            Picker(L.t("Tipo de reporte", "Report type"), selection: $tipo) {
                ForEach(tiposDisponibles) { opcion in
                    Label(opcion.titulo, systemImage: opcion.iconoContorno)
                        .tag(opcion)
                }
            }
            .pickerStyle(.inline)
        }
        .onChange(of: tipo) { _, _ in AppHaptics.selection() }
    }
}

// MARK: - Detalle contextual

/// Explica qué se espera que cuente el usuario, según el tipo elegido.
struct DetalleTipoReporte: View {
    let tipo: TipoReporte
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Text(tipo.detalle)
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: tipo)
            .id(tipo)
    }
}

// MARK: - Descripción

/// Campo de descripción con contador en vivo y sugerencias rápidas.
struct CampoDescripcionReporte: View {

    @Binding var descripcion: String
    let tipo: TipoReporte
    /// Ejemplo del campo; por defecto, el del tipo.
    var placeholder: String? = nil
    /// Frases rápidas; por defecto, las del tipo. Un arreglo vacío las oculta.
    var sugerencias: [String]? = nil
    /// La alerta ya lleva datos estructurados, así que escribir es opcional.
    var opcional = false

    @StateObject private var dictado = DictadoVozModel()
    @FocusState private var escribiendo: Bool
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var restantes: Int { FormularioReporte.maxCaracteres - descripcion.count }
    private var frases: [String] { sugerencias ?? tipo.sugerencias }
    private var acento: Color { colorScheme == .dark ? .primaryFixed : .appPrimary }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(L.t("Descripción", "Description"))
                    .font(.headline)
                    .foregroundStyle(Color.onSurface)
                    .accessibilityAddTraits(.isHeader)
                if opcional {
                    Text(L.t("Opcional", "Optional"))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Text("\(restantes)")
                    .font(.caption.weight(.semibold).monospacedDigit())
                    .foregroundStyle(restantes <= 20 ? Color.appError : Color.onSurfaceVariant)
                    .accessibilityLabel(L.f("{0} caracteres restantes", "{0} characters left", ["\(restantes)"]))
            }

            TextField(placeholder ?? tipo.placeholder, text: $descripcion, axis: .vertical)
                .font(.body)
                .foregroundStyle(Color.onSurface)
                .focused($escribiendo)
                .accessibilityLabel(L.t("Descripción del reporte", "Report description"))
                .accessibilityHint(L.f("Máximo {0} caracteres", "Maximum {0} characters", ["\(FormularioReporte.maxCaracteres)"]))
                .lineLimit(4...7)
                .padding(16)
                .background(Color(uiColor: .secondarySystemGroupedBackground),
                            in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                // Mientras se dicta, el borde indica que el micrófono escucha.
                .overlay {
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .strokeBorder(Color.appError, lineWidth: 2)
                        .opacity(dictado.escuchando ? 1 : 0)
                }
                .onChange(of: descripcion) { _, nuevo in
                    if nuevo.count > FormularioReporte.maxCaracteres {
                        descripcion = String(nuevo.prefix(FormularioReporte.maxCaracteres))
                        AppHaptics.impact(.light)
                    }
                }

            filaDictado

            if let aviso = dictado.aviso {
                Text(aviso)
                    .font(.footnote)
                    .foregroundStyle(Color.appError)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if !frases.isEmpty && descripcion.isEmpty && !dictado.escuchando {
                ChipsSugerencias(sugerencias: frases) { texto in
                    descripcion = texto
                    AppHaptics.impact(.light)
                }
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: dictado.estado)
        // Tocar el campo para escribir corta el dictado: el teclado manda.
        .onChange(of: escribiendo) { _, ahora in
            if ahora { dictado.detener() }
        }
        .onChange(of: scenePhase) { _, fase in
            if fase != .active { dictado.detener() }
        }
        .onDisappear { dictado.detener() }
    }

    // MARK: - Dictado

    private var filaDictado: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(spacing: 12))
        return layout {
            Button {
                alternarDictado()
            } label: {
                Label(dictado.escuchando ? L.t("Detener", "Stop") : L.t("Dictar", "Dictate"),
                      systemImage: dictado.escuchando ? "stop.fill" : "mic.fill")
                    .font(.subheadline.weight(.semibold))
                    .frame(minHeight: 30)
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
            .tint(dictado.escuchando ? Color.appError : acento)
            .disabled(dictado.estado == .preparando)
            .accessibilityLabel(dictado.escuchando
                ? L.t("Detener dictado", "Stop dictation")
                : L.t("Dictar descripción", "Dictate description"))

            Group {
                switch dictado.estado {
                case .escuchando:
                    Label {
                        Text(L.t("Escuchando…", "Listening…"))
                    } icon: {
                        Image(systemName: "waveform")
                            .symbolEffect(.variableColor.iterative, isActive: !reduceMotion)
                            .foregroundStyle(Color.appError)
                    }
                case .preparando:
                    ProgressView()
                        .controlSize(.small)
                case .inactivo:
                    Text(L.t("Habla y lo escribimos por ti. Para escribir, toca el campo.",
                             "Speak and we'll type it for you. To type, tap the field."))
                }
            }
            .font(.footnote)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func alternarDictado() {
        // Se dicta sin teclado: si estaba abierto, se cierra.
        escribiendo = false
        Teclado.ocultar()
        dictado.alternar(texto: descripcion, limite: FormularioReporte.maxCaracteres) { texto in
            descripcion = texto
        }
    }
}

// MARK: - Chips de sugerencias

/// Frases rápidas que el usuario puede tocar para empezar a escribir.
private struct ChipsSugerencias: View {
    let sugerencias: [String]
    let alTocar: (String) -> Void
    @Environment(\.colorScheme) private var colorScheme
    private var acento: Color { colorScheme == .dark ? .primaryFixed : .appPrimary }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(sugerencias, id: \.self) { texto in
                Button {
                    alTocar(texto)
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "plus")
                            .font(.body).foregroundStyle(acento).accessibilityHidden(true)
                        Text(texto)
                            .font(.subheadline).foregroundStyle(Color.onSurface)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                if texto != sugerencias.last { Divider().padding(.leading, 44) }
            }
        }
        .background(Color(uiColor: .secondarySystemGroupedBackground),
                    in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

// MARK: - Botón «mi ubicación»

/// Botón circular para recentrar el mapa en la posición del usuario.
///
/// Existía dos veces: en la pestaña Mapa y en el selector de ubicación de
/// Comunidad. El estado se indica con el color del icono (primario si ya hay
/// posición, gris si todavía no).
struct BotonMiUbicacion: View {

    /// true cuando ya se conoce la posición del usuario.
    let tieneUbicacion: Bool
    let action: () -> Void

    var body: some View {
        Button {
            AppHaptics.impact(.light)
            action()
        } label: {
            Image(systemName: "location.fill")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(tieneUbicacion ? Color.appAccent : Color.onSurfaceVariant)
                .frame(width: 44, height: 44)
                .background(Circle().fill(Color.surfaceContainerLowest))
                .shadow(color: .black.opacity(0.15), radius: 6, x: 0, y: 3)
        }
        .buttonStyle(PressableCapsuleStyle())
        .accessibilityLabel(L.t("Centrar en mi ubicación", "Center on my location"))
    }
}

// MARK: - Teclado

enum Teclado {
    /// Cierra el teclado, esté en el campo que esté.
    @MainActor
    static func ocultar() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }
}

extension View {
    /// Un toque fuera de un campo de texto cierra el teclado.
    ///
    /// El gesto no se queda con el toque: botones, filas y menús responden
    /// igual que siempre. Un toque dentro del campo sigue sirviendo para
    /// mover el cursor.
    func cerrarTecladoAlTocarFuera() -> some View {
        background(CierreTecladoAlTocar().allowsHitTesting(false))
    }
}

/// Instala en la ventana un reconocedor de toques que no cancela los demás.
/// Se retira solo cuando la vista sale de pantalla.
private struct CierreTecladoAlTocar: UIViewRepresentable {

    func makeUIView(context: Context) -> Instalador { Instalador() }

    func updateUIView(_ uiView: Instalador, context: Context) {}

    static func dismantleUIView(_ uiView: Instalador, coordinator: ()) {
        uiView.retirar()
    }

    final class Instalador: UIView, UIGestureRecognizerDelegate {
        private weak var ventana: UIWindow?
        private lazy var toque: UITapGestureRecognizer = {
            let gesto = UITapGestureRecognizer(target: self, action: #selector(tocado))
            gesto.cancelsTouchesInView = false
            gesto.delaysTouchesEnded = false
            gesto.delegate = self
            return gesto
        }()

        override func didMoveToWindow() {
            super.didMoveToWindow()
            retirar()
            guard let window else { return }
            window.addGestureRecognizer(toque)
            ventana = window
        }

        func retirar() {
            ventana?.removeGestureRecognizer(toque)
            ventana = nil
        }

        @objc private func tocado() {
            ventana?.endEditing(true)
        }

        /// Los toques sobre un campo de texto son para escribir, no para cerrar.
        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            var vista = touch.view
            while let actual = vista {
                if actual is UITextInput { return false }
                vista = actual.superview
            }
            return true
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
            true
        }
    }
}
