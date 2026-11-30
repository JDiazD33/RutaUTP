//
//  RecargarSaldoSheet.swift
//  RutaUTP
//
//  Hoja de recarga simulada del monedero.
//

import SwiftUI

/// Recarga con la composición de Apple Cash: el saldo es el protagonista y
/// cada elección se lee en grupos nativos. La acción principal vive al final
/// del contenido y se desplaza con él, como el resto del formulario.
///
/// El saldo funciona como la tarjeta del Metropolitano: se recarga de vez en
/// cuando con una billetera y luego cada pasaje se paga con QR sin aprobar
/// nada más. Cada billetera enseña uno de los dos flujos reales con los que
/// las billeteras peruanas se conectan a otras apps (ver
/// `FlujoRecargaBilletera.swift`): Yapo se conecta una vez y Plun aprueba
/// cada recarga en la app del banco.
struct RecargarSaldoSheet: View {
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.accessibilityReduceMotion) private var reducirMovimiento

    private var apilarContenido: Bool { textSize >= .xxxLarge }

    @ObservedObject var store: MonederoStore
    @Environment(\.dismiss) private var dismiss
    @State private var elegido: Double = 10
    @State private var errorRecarga = false
    /// Billetera con la que se recarga. Decide qué flujo se muestra.
    ///
    /// La demostración no abre ninguna app de pagos ni mueve dinero: las
    /// pantallas de la billetera son simuladas (`SimulacionBilleteraView`).
    @State private var billetera: BilleteraPago = .yape
    /// Pasos apilados sobre el formulario: conectar, solicitar y constancia.
    @State private var ruta: [PasoRecarga] = []
    @State private var recargando = false
    @State private var confirmarDesconexion = false
    @AppStorage(LlavesBilletera.yapoConectado) private var celularYapo = ""

    private let importes: [Double] = [5, 10, 20, 50]

    private var yapoConectado: Bool { CelularBilletera.esValido(celularYapo) }

    var body: some View {
        NavigationStack(path: $ruta) {
            Form {
                Section {
                    encabezado
                        .listRowBackground(Color.clear)
                } footer: {
                    // El aviso va arriba y no escondido: la recarga no mueve dinero.
                    Text(L.t("Recarga de demostración: las pantallas de Yapo y Plun son simuladas y no se mueve dinero real. El saldo se guarda solo en este dispositivo.",
                             "Demo top-up: the Yapo and Plun screens are simulated and no real money moves. The balance is stored only on this device."))
                }

                if store.datosLocalesInvalidos {
                    Section {
                        Text(L.t("No se pudieron recuperar los datos del monedero. Las operaciones están bloqueadas y los datos originales se conservan.",
                                 "Wallet data could not be recovered. Operations are blocked and the original data has been preserved."))
                            .font(.subheadline)
                            .foregroundStyle(EstiloPreferencias.textoSecundario)
                            .fixedSize(horizontal: false, vertical: true)
                        Button(L.t("Reintentar lectura", "Retry reading")) { store.reintentarLectura() }
                    }
                }

                Section {
                    selectorImporte
                } header: {
                    Text(L.t("¿CUÁNTO QUIERES RECARGAR?", "HOW MUCH DO YOU WANT TO TOP UP?"))
                }

                Section {
                    ForEach(BilleteraPago.allCases) { opcion in
                        filaBilletera(opcion)
                    }
                } header: {
                    Text(L.t("RECARGAR CON", "TOP UP WITH"))
                } footer: {
                    Text(explicacionBilletera)
                }

                Section {
                    botonRecargar
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets())
                }

                if yapoConectado {
                    Section {
                        Button(L.t("Desconectar Yapo", "Disconnect Yapo"), role: .destructive) {
                            confirmarDesconexion = true
                        }
                        .frame(minHeight: 44)
                    } header: {
                        Text(L.t("BILLETERA CONECTADA", "CONNECTED WALLET"))
                    } footer: {
                        Text(L.t("RutaUTP solo cobra las recargas que pides. Si desconectas Yapo, tendrás que aprobar la conexión otra vez.",
                                 "RutaUTP only charges the top-ups you request. If you disconnect Yapo, you'll have to approve the connection again."))
                    }
                }

                if !store.movimientos.isEmpty {
                    Section {
                        ForEach(store.movimientos.prefix(5)) { movimiento in
                            filaMovimiento(movimiento)
                        }
                    } header: {
                        Text(L.t("MOVIMIENTOS RECIENTES", "RECENT ACTIVITY"))
                    }
                }
            }
            .estiloFormularioPreferencias()
            .navigationTitle(L.t("Recargar saldo", "Top up balance"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L.t("Cancelar", "Cancel")) { dismiss() }
                }
            }
            .navigationDestination(for: PasoRecarga.self) { paso in
                destino(paso)
            }
            .confirmationDialog(L.t("¿Desconectar Yapo?", "Disconnect Yapo?"),
                                isPresented: $confirmarDesconexion, titleVisibility: .visible) {
                Button(L.t("Desconectar", "Disconnect"), role: .destructive) { desconectarYapo() }
                Button(L.t("Cancelar", "Cancel"), role: .cancel) {}
            } message: {
                Text(L.t("RutaUTP ya no podrá cobrar recargas en tu Yapo. Tu saldo y tus movimientos no cambian.",
                         "RutaUTP will no longer be able to charge top-ups to your Yapo. Your balance and activity don't change."))
            }
        }
        .seguirTemaForzado()
        .interactiveDismissDisabled(recargando)
        .onAppear { store.reintentarLectura() }
        .alert(L.t("No se pudo recargar", "Unable to top up"), isPresented: $errorRecarga) {
            Button(L.t("Aceptar", "OK"), role: .cancel) {}
        } message: {
            Text(store.mensajeErrorRecarga)
        }
    }

    /// Saldo actual en grande y, debajo, el saldo que quedaría con el importe
    /// elegido. Es la misma tipografía del monedero del perfil.
    private var encabezado: some View {
        VStack(spacing: 6) {
            Text(L.t("SALDO DE DEMOSTRACIÓN", "DEMO BALANCE"))
                .font(.footnote.weight(.semibold))
                .foregroundStyle(EstiloPreferencias.textoSecundario)
            Text(store.saldoTexto)
                .font(.system(.largeTitle, design: .rounded).weight(.semibold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .foregroundStyle(EstiloPreferencias.texto)
            Text(L.f("Saldo tras la recarga: {0}", "Balance after top-up: {0}",
                     [FormatoNumero.soles(store.saldo + elegido)]))
                .font(.subheadline)
                .monospacedDigit()
                .foregroundStyle(EstiloPreferencias.textoSecundario)
                .contentTransition(.numericText())
                .fixedSize(horizontal: false, vertical: true)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
    }

    /// Importes rápidos en cápsulas, como en Apple Cash. El elegido se rellena
    /// con el color de etiqueta, igual que la acción destacada del monedero.
    private var selectorImporte: some View {
        let columnas = textSize.isAccessibilitySize ? 1 : (apilarContenido ? 2 : 4)
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: columnas),
                         spacing: 10) {
            ForEach(importes, id: \.self) { importe in
                botonImporte(importe)
            }
        }
        .padding(.vertical, 6)
    }

    private func botonImporte(_ importe: Double) -> some View {
        let seleccionado = elegido == importe

        return Button {
            guard !seleccionado else { return }
            AppHaptics.selection()
            withAnimation(reducirMovimiento ? nil : .snappy(duration: 0.2)) { elegido = importe }
        } label: {
            Text(FormatoNumero.soles(importe, decimales: 0))
                .font(.body.weight(.semibold))
                .monospacedDigit()
                .fixedSize(horizontal: false, vertical: true)
                .foregroundStyle(seleccionado ? Color(uiColor: .systemBackground) : EstiloPreferencias.texto)
                .padding(.horizontal, 8)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(seleccionado ? Color(uiColor: .label) : Color(uiColor: .tertiarySystemGroupedBackground),
                            in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(seleccionado ? .isSelected : [])
    }

    // MARK: - Billeteras

    /// Billeteras con las que se puede recargar.
    ///
    /// En Perú se recarga con Yape o Plin; aquí se usan marcas propias
    /// («Yapo» y «Plun») para no apoyarse en marcas registradas ajenas. El
    /// subtítulo resume cómo se usa cada una, para que la diferencia entre los
    /// dos flujos se vea antes de elegir.
    private func filaBilletera(_ opcion: BilleteraPago) -> some View {
        let seleccionada = billetera == opcion

        return Button {
            guard !seleccionada else { return }
            AppHaptics.selection()
            withAnimation(reducirMovimiento ? nil : .snappy(duration: 0.2)) { billetera = opcion }
        } label: {
            HStack(spacing: 12) {
                MarcaBilletera(billetera: opcion, altura: 36)

                VStack(alignment: .leading, spacing: 2) {
                    Text(opcion.nombre)
                        .font(.body)
                        .foregroundStyle(EstiloPreferencias.texto)
                    Text(resumen(de: opcion))
                        .font(.subheadline)
                        .foregroundStyle(EstiloPreferencias.textoSecundario)
                }
                .fixedSize(horizontal: false, vertical: true)

                Spacer(minLength: 8)

                Image(systemName: "checkmark")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.tint)
                    .opacity(seleccionada ? 1 : 0)
                    .accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L.f("Recargar con {0}", "Top up with {0}", [opcion.nombre]))
        .accessibilityValue(resumen(de: opcion, accesible: true))
        .accessibilityAddTraits(seleccionada ? [.isButton, .isSelected] : .isButton)
    }

    private func resumen(de opcion: BilleteraPago, accesible: Bool = false) -> String {
        switch opcion {
        case .yape where yapoConectado:
            let celular = accesible ? CelularBilletera.ocultoAccesible(celularYapo)
                                    : CelularBilletera.oculto(celularYapo)
            return L.f("Conectado · {0}", "Connected · {0}", [celular])
        case .yape:
            return L.t("Se conecta una vez", "Connect it once")
        case .plin:
            return L.t("Apruebas cada recarga en tu app", "You approve each top-up in your app")
        }
    }

    /// Cómo sigue la recarga con la billetera elegida.
    private var explicacionBilletera: String {
        switch billetera {
        case .yape where yapoConectado:
            return L.t("Yapo ya está conectado: la recarga se cobra al instante, sin salir de RutaUTP.",
                       "Yapo is already connected: the top-up is charged instantly, without leaving RutaUTP.")
        case .yape:
            return L.t("La primera vez apruebas la conexión en Yapo. Después recargas con un toque.",
                       "The first time, you approve the connection in Yapo. After that, you top up with one tap.")
        case .plin:
            return L.t("Te llega una solicitud a la app de tu banco y la confirmas allí. Tienes 3 minutos.",
                       "A request arrives in your bank's app and you confirm it there. You have 3 minutes.")
        }
    }

    // MARK: - Recarga

    private var botonRecargar: some View {
        Button(action: recargar) {
            if recargando {
                HStack(spacing: 10) {
                    ProgressView()
                        .tint(Color(uiColor: .systemBackground))
                    Text(L.t("Recargando con Yapo…", "Topping up with Yapo…"))
                }
            } else {
                Label(tituloBoton, systemImage: iconoBoton)
            }
        }
        .buttonStyle(BotonMonederoStyle(destacado: true))
        .disabled(store.datosLocalesInvalidos || recargando)
    }

    private var necesitaConectarYapo: Bool { billetera == .yape && !yapoConectado }

    private var tituloBoton: String {
        let monto = FormatoNumero.soles(elegido, decimales: 0)
        if necesitaConectarYapo {
            return L.f("Conectar Yapo y recargar {0}", "Connect Yapo and top up {0}", [monto])
        }
        return L.f("Recargar {0} con {1}", "Top up {0} with {1}", [monto, billetera.nombre])
    }

    private var iconoBoton: String { necesitaConectarYapo ? "link" : "plus.circle.fill" }

    private func recargar() {
        AppHaptics.impact(.light)
        switch billetera {
        case .yape where yapoConectado:
            recargarConYapoConectado()
        case .yape:
            ruta.append(.conectarYapo(importe: elegido))
        case .plin:
            ruta.append(.solicitudPlun(importe: elegido))
        }
    }

    /// Con Yapo conectado no se aprueba nada más, como en las apps que cobran
    /// a una billetera conectada. La pausa imita la respuesta del cobro.
    private func recargarConYapoConectado() {
        guard !recargando else { return }
        recargando = true
        let importe = elegido
        let celular = celularYapo
        Task {
            try? await Task.sleep(for: .milliseconds(900))
            recargando = false
            guard let recarga = store.registrarRecarga(importe, con: .yape, celular: celular) else {
                AppHaptics.warning()
                errorRecarga = true
                return
            }
            AppHaptics.success()
            mostrarConstancia(recarga)
        }
    }

    private func desconectarYapo() {
        celularYapo = ""
        AppHaptics.success()
        anunciarCambioRecarga(L.t("Yapo desconectado.", "Yapo disconnected."))
    }

    @ViewBuilder
    private func destino(_ paso: PasoRecarga) -> some View {
        switch paso {
        case .conectarYapo(let importe):
            ConectarYapoView(importe: importe, store: store, alTerminar: mostrarConstancia)
        case .solicitudPlun(let importe):
            SolicitudPlunView(importe: importe, store: store, alTerminar: mostrarConstancia)
        case .constancia(let recarga):
            ConstanciaRecargaView(recarga: recarga) { dismiss() }
        }
    }

    /// La constancia reemplaza los pasos: volver atrás no debe llevar a una
    /// solicitud ya cobrada.
    private func mostrarConstancia(_ recarga: RecargaRealizada) {
        ruta = [.constancia(recarga)]
    }

    // MARK: - Movimientos

    private func filaMovimiento(_ movimiento: MovimientoMonedero) -> some View {
        (apilarContenido ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
                          : AnyLayout(HStackLayout(spacing: 12))) {
            Group {
                if let marca = movimiento.billetera {
                    MarcaBilletera(billetera: marca, altura: 28)
                } else {
                    Image(systemName: movimiento.esRecarga ? "arrow.down.circle.fill" : "bus.fill")
                        .font(.body)
                        .foregroundStyle(movimiento.esRecarga ? AnyShapeStyle(.tint)
                                                              : AnyShapeStyle(EstiloPreferencias.textoSecundario))
                }
            }
            .frame(width: 28)
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(movimiento.descripcion)
                    .font(.body)
                    .foregroundStyle(EstiloPreferencias.texto)
                Text(FormatoFecha
                        .formateador(patron: "d MMM, HH:mm",
                                     locale: FormatoFecha.localeActivo)
                        .string(from: movimiento.fecha))
                    .font(.subheadline)
                    .foregroundStyle(EstiloPreferencias.textoSecundario)
            }
            .fixedSize(horizontal: false, vertical: true)
            if !apilarContenido { Spacer(minLength: 8) }
            Text((movimiento.importe > 0 ? "+" : "−") + FormatoNumero.soles(abs(movimiento.importe)))
                .font(.body.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(movimiento.esRecarga ? AnyShapeStyle(.tint) : AnyShapeStyle(EstiloPreferencias.texto))
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }
}
