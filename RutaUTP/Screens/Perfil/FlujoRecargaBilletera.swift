//
//  FlujoRecargaBilletera.swift
//  RutaUTP
//
//  Pasos de la recarga con una billetera digital: conectar Yapo, aprobar una
//  solicitud de Plun y la constancia final.
//
//  Reproduce los dos flujos con los que las billeteras peruanas se conectan a
//  apps de terceros (revisado en noviembre de 2026):
//
//  • Conexión una sola vez (afiliación, «Yape on File»). La app ofrece la
//    billetera en sus métodos de pago, abre la billetera y el usuario aprueba
//    la conexión en su sección de aprobar compras. Desde entonces la app cobra
//    sin volver a pedir aprobación. Yango lo activó así con Yape en marzo de
//    2026. Aquí lo hace Yapo.
//  • Solicitud de pago. La app pide el celular y envía la solicitud, que llega
//    como notificación a la app del banco. El usuario revisa el monto y
//    confirma con su clave o token; si no lo hace en 3 minutos, vence. Así
//    funciona «Págalo con Plin» de BBVA. Aquí lo hace Plun.
//
//  El tercer flujo habitual, el código de aprobación de 6 dígitos que se genera
//  en Yape y vence en unos 2 minutos, sirve para pagos sueltos y no conecta la
//  billetera, así que no se usa aquí.
//
//  Todo es simulado: no se abre ninguna app de pagos ni se mueve dinero. Las
//  pantallas de la billetera son de ejemplo y lo dicen
//  (`SimulacionBilleteraView`).
//

import SwiftUI

// MARK: - Datos

/// Claves de lo que la demo recuerda de las billeteras, solo en este
/// dispositivo.
enum LlavesBilletera {
    /// Celular de la cuenta Yapo conectada. Vacío: Yapo no está conectado.
    static let yapoConectado = "monedero.yapo.celularConectado.v1"
    /// Último celular escrito en un flujo de recarga. Es el del propio
    /// usuario, así que sirve para rellenar el siguiente.
    static let ultimoCelular = "monedero.billetera.ultimoCelular.v1"
}

/// Celular peruano de una billetera: nueve dígitos que empiezan por 9.
enum CelularBilletera {
    static let longitud = 9

    /// Deja solo dígitos ASCII, como mucho nueve.
    static func digitos(_ texto: String) -> String {
        String(texto.filter { $0.isASCII && $0.isNumber }.prefix(longitud))
    }

    static func esValido(_ digitos: String) -> Bool {
        digitos.count == longitud && digitos.first == "9"
            && digitos.allSatisfy { $0.isASCII && $0.isNumber }
    }

    /// «999888777» → «999 888 777».
    static func agrupado(_ digitos: String) -> String {
        var grupos: [String] = []
        var resto = Substring(digitos)
        while !resto.isEmpty {
            grupos.append(String(resto.prefix(3)))
            resto = resto.dropFirst(3)
        }
        return grupos.joined(separator: " ")
    }

    /// Solo los tres últimos dígitos, como los muestran las billeteras.
    static func oculto(_ digitos: String) -> String {
        "••• ••• " + String(digitos.suffix(3))
    }

    /// Lo que VoiceOver lee en lugar de los puntos de `oculto`.
    static func ocultoAccesible(_ digitos: String) -> String {
        L.f("terminado en {0}", "ending in {0}", [String(digitos.suffix(3))])
    }
}

/// Recarga ya registrada en el monedero, con lo que muestra su constancia.
struct RecargaRealizada: Hashable {
    let importe: Double
    let billetera: BilleteraPago
    let celular: String
    let fecha: Date
    /// Número de la demo: no lo emite ninguna billetera.
    let operacion: String
    let saldoFinal: Double
}

/// Pasos que la hoja de recarga apila sobre su formulario.
enum PasoRecarga: Hashable {
    case conectarYapo(importe: Double)
    case solicitudPlun(importe: Double)
    case constancia(RecargaRealizada)
}

extension MonederoStore {
    /// Registra la recarga y prepara su constancia. Devuelve `nil` si el
    /// monedero la rechaza; en ese caso no cambia nada.
    func registrarRecarga(_ importe: Double, con billetera: BilleteraPago,
                          celular: String) -> RecargaRealizada? {
        guard recargar(importe, con: billetera) else { return nil }
        return RecargaRealizada(importe: importe, billetera: billetera, celular: celular,
                                fecha: Date(),
                                operacion: String(format: "%08d", Int.random(in: 0...99_999_999)),
                                saldoFinal: saldo)
    }

    /// Mensaje cuando el monedero rechaza una recarga.
    var mensajeErrorRecarga: String {
        datosLocalesInvalidos
            ? ErrorCobroPasaje.datosLocalesInvalidos.mensaje
            : L.t("El importe debe ser válido y el saldo no puede superar S/ 1 000 000. No se hicieron cambios.",
                  "The amount must be valid and the balance cannot exceed S/ 1,000,000. No changes were made.")
    }
}

extension BilleteraPago {
    /// Relleno del botón principal en las pantallas simuladas. En modo claro
    /// es más oscuro que `colorMarca` para que el texto blanco se lea bien
    /// (contraste de 5:1 o más); en el oscuro es claro y lleva texto negro.
    /// Sirve también para textos con el color de la marca.
    var colorBoton: Color {
        switch self {
        case .yape: return Color(light: "#7C1FA0", dark: "#C77CE0")
        case .plin: return Color(light: "#00727C", dark: "#5FD9E4")
        }
    }

    /// Texto sobre `colorBoton`.
    var colorSobreBoton: Color { Color(light: "#FFFFFF", dark: "#000000") }
}

/// Cuenta atrás de una solicitud: «2:59». Nunca baja de 0:00.
enum CuentaRegresiva {
    static func texto(_ segundos: TimeInterval) -> String {
        let total = max(0, Int(segundos.rounded(.up)))
        return String(format: "%d:%02d", total / 60, total % 60)
    }

    /// «2 minutos y 59 segundos», en el idioma de la app, para VoiceOver.
    static func accesible(_ segundos: TimeInterval) -> String {
        let formateador = DateComponentsFormatter()
        formateador.allowedUnits = [.minute, .second]
        formateador.unitsStyle = .full
        var calendario = Calendar.current
        calendario.locale = FormatoFecha.localeActivo
        formateador.calendar = calendario
        return formateador.string(from: max(0, segundos.rounded(.up))) ?? texto(segundos)
    }
}

/// Lee en voz alta un cambio de estado con VoiceOver.
func anunciarCambioRecarga(_ texto: String) {
    AccessibilityNotification.Announcement(texto).post()
}

// MARK: - Piezas compartidas

/// Logo, título y explicación al principio de cada paso.
struct CabeceraBilletera: View {
    let billetera: BilleteraPago
    let titulo: String
    let detalle: String

    @ScaledMetric(relativeTo: .largeTitle) private var lado: CGFloat = 56

    var body: some View {
        VStack(spacing: 10) {
            MarcaBilletera(billetera: billetera, altura: min(lado, 96))
            Text(titulo)
                .font(.title3.weight(.semibold))
                .foregroundStyle(EstiloPreferencias.texto)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Text(detalle)
                .font(.subheadline)
                .foregroundStyle(EstiloPreferencias.textoSecundario)
                .fixedSize(horizontal: false, vertical: true)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
    }
}

/// Campo del celular de la billetera. Solo admite dígitos.
struct CampoCelularBilletera: View {
    @Binding var celular: String
    let etiqueta: String

    var body: some View {
        TextField(text: Binding(get: { celular },
                                set: { celular = CelularBilletera.digitos($0) }),
                  prompt: Text(L.t("9 dígitos, empieza con 9", "9 digits, starts with 9"))) {
            Text(etiqueta)
        }
        .keyboardType(.numberPad)
        .textContentType(.telephoneNumber)
        .font(.body.monospacedDigit())
        .frame(minHeight: 44)
    }
}

/// Pie del campo del celular: una ayuda o, si se intentó seguir con un número
/// incompleto, el error.
struct PieCelular: View {
    let celular: String
    let mostrarError: Bool
    let ayuda: String

    var body: some View {
        if mostrarError && !CelularBilletera.esValido(celular) {
            Label(L.t("Escribe los 9 dígitos de tu celular. Empieza con 9.",
                      "Enter the 9 digits of your phone number. It starts with 9."),
                  systemImage: "exclamationmark.circle")
                .foregroundStyle(Color.appError)
        } else {
            Text(ayuda)
        }
    }
}

/// Fila con un símbolo y una explicación corta.
struct FilaExplicacion: View {
    let texto: String
    let simbolo: String

    var body: some View {
        Label {
            Text(texto)
                .foregroundStyle(EstiloPreferencias.texto)
                .fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: simbolo)
                .foregroundStyle(.tint)
        }
        .frame(minHeight: 44, alignment: .leading)
    }
}

/// Fila «etiqueta — valor» de una constancia o de una solicitud. Con tamaños
/// de accesibilidad, etiqueta y valor van uno bajo el otro.
struct FilaConstancia: View {
    let etiqueta: String
    let valor: String
    /// Lo que lee VoiceOver si el valor visible no se entiende en voz alta.
    var valorAccesible: String? = nil
    /// VoiceOver lo lee dígito a dígito, como se dicta un número de operación.
    var deletrear = false

    @Environment(\.dynamicTypeSize) private var textSize

    private var apilar: Bool { textSize.isAccessibilitySize }

    var body: some View {
        (apilar ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
                : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 12))) {
            Text(etiqueta)
                .font(.subheadline)
                .foregroundStyle(EstiloPreferencias.textoSecundario)
            if !apilar { Spacer(minLength: 8) }
            Text(valor)
                .font(.body.weight(.medium))
                .monospacedDigit()
                .foregroundStyle(EstiloPreferencias.texto)
                .multilineTextAlignment(apilar ? .leading : .trailing)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(etiqueta)
        .accessibilityValue(deletrear ? Text(valor).speechSpellsOutCharacters()
                                      : Text(valorAccesible ?? valor))
    }
}

// MARK: - Yapo: conectar una vez

/// Primer uso de Yapo. Se pide el celular, se abre la simulación de Yapo para
/// aprobar la conexión y, si se aprueba, se cobra ahí mismo la primera recarga.
struct ConectarYapoView: View {
    let importe: Double
    @ObservedObject var store: MonederoStore
    let alTerminar: (RecargaRealizada) -> Void

    @AppStorage(LlavesBilletera.yapoConectado) private var celularConectado = ""
    @AppStorage(LlavesBilletera.ultimoCelular) private var ultimoCelular = ""
    @State private var celular = ""
    @State private var mostrarError = false
    @State private var solicitud: SolicitudBilletera?
    @State private var respuesta: RespuestaBilletera?
    @State private var rechazada = false
    @State private var errorRecarga = false

    var body: some View {
        Form {
            Section {
                CabeceraBilletera(
                    billetera: .yape,
                    titulo: L.t("Conecta tu Yapo", "Connect your Yapo"),
                    detalle: L.t("Lo haces una sola vez. Después, cada recarga se cobra con un toque y sin salir de RutaUTP.",
                                 "You only do this once. After that, each top-up is charged with one tap, without leaving RutaUTP."))
                    .listRowBackground(Color.clear)
            }

            if rechazada {
                Section {
                    FilaExplicacion(texto: L.t("Rechazaste la conexión en Yapo. No se cobró nada.",
                                               "You declined the connection in Yapo. Nothing was charged."),
                                    simbolo: "xmark.circle")
                }
            }

            Section {
                CampoCelularBilletera(celular: $celular,
                                      etiqueta: L.t("Celular de Yapo", "Yapo phone number"))
            } header: {
                Text(L.t("CELULAR DE YAPO", "YAPO PHONE NUMBER"))
            } footer: {
                PieCelular(celular: celular, mostrarError: mostrarError,
                           ayuda: L.t("Es el número con el que entras a Yapo.",
                                      "It's the number you use to sign in to Yapo."))
            }

            Section {
                FilaExplicacion(texto: L.t("RutaUTP solo cobra las recargas que tú pides.",
                                           "RutaUTP only charges the top-ups you request."),
                                simbolo: "checkmark.shield")
                FilaExplicacion(texto: L.t("Yapo te avisa de cada cobro.",
                                           "Yapo notifies you of every charge."),
                                simbolo: "bell")
                FilaExplicacion(texto: L.t("Puedes desconectarlo cuando quieras.",
                                           "You can disconnect it whenever you want."),
                                simbolo: "xmark.circle")
            } header: {
                Text(L.t("AL CONECTAR YAPO", "WHEN YOU CONNECT YAPO"))
            }

            Section {
                Button(action: continuar) {
                    Label(L.t("Continuar en Yapo", "Continue in Yapo"),
                          systemImage: "arrow.up.forward.app")
                }
                .buttonStyle(BotonMonederoStyle(destacado: true))
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            } footer: {
                Text(L.f("Primera recarga: {0}. Simulación: se abre una pantalla de ejemplo de Yapo dentro de RutaUTP y no se mueve dinero.",
                         "First top-up: {0}. Simulation: a sample Yapo screen opens inside RutaUTP and no money moves.",
                         [FormatoNumero.soles(importe)]))
            }
        }
        .estiloFormularioPreferencias()
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle(L.t("Conectar Yapo", "Connect Yapo"))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { if celular.isEmpty { celular = ultimoCelular } }
        // La respuesta se procesa al cerrarse la simulación, no durante su
        // animación de salida, para no apilar la constancia a la vez.
        .fullScreenCover(item: $solicitud, onDismiss: resolver) { solicitud in
            SimulacionBilleteraView(solicitud: solicitud) { respuesta = $0 }
                .seguirTemaForzado()
        }
        .alert(L.t("No se pudo recargar", "Unable to top up"), isPresented: $errorRecarga) {
            Button(L.t("Aceptar", "OK"), role: .cancel) {}
        } message: {
            Text(store.mensajeErrorRecarga)
        }
    }

    private func continuar() {
        guard CelularBilletera.esValido(celular) else {
            mostrarError = true
            AppHaptics.warning()
            return
        }
        ultimoCelular = celular
        rechazada = false
        AppHaptics.impact(.light)
        solicitud = SolicitudBilletera(billetera: .yape, tipo: .conexion,
                                       importe: importe, celular: celular)
    }

    private func resolver() {
        // Volver con «RutaUTP» sin responder no cambia nada, como en la app real.
        guard let respuesta else { return }
        self.respuesta = nil

        switch respuesta {
        case .rechazada:
            rechazada = true
            AppHaptics.warning()
            anunciarCambioRecarga(L.t("Rechazaste la conexión en Yapo. No se cobró nada.",
                                      "You declined the connection in Yapo. Nothing was charged."))
        case .aprobada:
            // Yapo queda conectado solo si la recarga entra: si el monedero
            // la rechaza, el aviso dice que no hubo cambios y es verdad.
            guard let recarga = store.registrarRecarga(importe, con: .yape, celular: celular) else {
                AppHaptics.warning()
                errorRecarga = true
                return
            }
            celularConectado = celular
            AppHaptics.success()
            alTerminar(recarga)
        }
    }
}

// MARK: - Plun: solicitud de pago

/// Recarga con Plun. Se envía una solicitud de pago al celular, llega como
/// aviso a la app del banco y se confirma allí. Cada recarga se aprueba por
/// separado y la solicitud vence a los 3 minutos.
struct SolicitudPlunView: View {
    let importe: Double
    @ObservedObject var store: MonederoStore
    let alTerminar: (RecargaRealizada) -> Void

    private enum Estado: Equatable {
        case celular
        case esperando(vence: Date)
        case vencida
        case rechazada
    }

    /// Plazo que dan los bancos para confirmar una solicitud de Plun.
    private static let plazo: TimeInterval = 180

    @Environment(\.accessibilityReduceMotion) private var reducirMovimiento
    @AppStorage(LlavesBilletera.ultimoCelular) private var ultimoCelular = ""
    @State private var celular = ""
    @State private var estado: Estado = .celular
    @State private var avisoRecibido = false
    @State private var mostrarError = false
    @State private var solicitud: SolicitudBilletera?
    @State private var respuesta: RespuestaBilletera?
    @State private var errorRecarga = false

    private var montoTexto: String { FormatoNumero.soles(importe) }
    private var animacion: Animation? { reducirMovimiento ? nil : .snappy }

    var body: some View {
        Form {
            Section {
                CabeceraBilletera(billetera: .plin, titulo: titulo, detalle: detalle)
                    .listRowBackground(Color.clear)
            }

            switch estado {
            case .celular:
                seccionesCelular
            case .esperando(let vence):
                seccionesEspera(vence: vence)
            case .vencida, .rechazada:
                seccionReintento
            }
        }
        .estiloFormularioPreferencias()
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle(L.t("Recargar con Plun", "Top up with Plun"))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { if celular.isEmpty { celular = ultimoCelular } }
        .task(id: estado) { await seguirSolicitud() }
        .fullScreenCover(item: $solicitud, onDismiss: resolver) { solicitud in
            SimulacionBilleteraView(solicitud: solicitud) { respuesta = $0 }
                .seguirTemaForzado()
        }
        .alert(L.t("No se pudo recargar", "Unable to top up"), isPresented: $errorRecarga) {
            Button(L.t("Aceptar", "OK"), role: .cancel) {}
        } message: {
            Text(store.mensajeErrorRecarga)
        }
    }

    private var titulo: String {
        switch estado {
        case .celular: return L.t("Paga desde la app de tu banco", "Pay from your bank's app")
        case .esperando: return L.t("Aprueba la recarga en Plun", "Approve the top-up in Plun")
        case .vencida: return L.t("La solicitud venció", "The request expired")
        case .rechazada: return L.t("Rechazaste la solicitud", "You declined the request")
        }
    }

    private var detalle: String {
        switch estado {
        case .celular:
            return L.f("Te enviaremos una solicitud de pago de {0}. La confirmas en Plun, dentro de la app de tu banco.",
                       "We'll send you a payment request for {0}. You confirm it in Plun, inside your bank's app.",
                       [montoTexto])
        case .esperando:
            return L.f("Enviamos la solicitud al {0}. Tienes 3 minutos para confirmarla.",
                       "We sent the request to {0}. You have 3 minutes to confirm it.",
                       [CelularBilletera.agrupado(celular)])
        case .vencida:
            return L.t("Pasaron 3 minutos sin confirmarla. No se cobró nada.",
                       "3 minutes passed without confirming it. Nothing was charged.")
        case .rechazada:
            return L.t("No se cobró nada. Puedes enviar otra solicitud cuando quieras.",
                       "Nothing was charged. You can send another request whenever you want.")
        }
    }

    // MARK: Secciones

    @ViewBuilder
    private var seccionesCelular: some View {
        Section {
            CampoCelularBilletera(celular: $celular,
                                  etiqueta: L.t("Celular afiliado a Plun", "Phone number linked to Plun"))
        } header: {
            Text(L.t("CELULAR AFILIADO A PLUN", "PHONE NUMBER LINKED TO PLUN"))
        } footer: {
            PieCelular(celular: celular, mostrarError: mostrarError,
                       ayuda: L.t("Es el número que registraste en Plun, dentro de la app de tu banco.",
                                  "It's the number you registered in Plun, inside your bank's app."))
        }

        Section {
            Button(action: enviar) {
                Label(L.f("Enviar solicitud de {0}", "Send request for {0}", [montoTexto]),
                      systemImage: "paperplane.fill")
            }
            .buttonStyle(BotonMonederoStyle(destacado: true))
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets())
        } footer: {
            Text(L.t("Simulación: la solicitud y la pantalla de Plun son de ejemplo y no se mueve dinero.",
                     "Simulation: the request and the Plun screen are samples and no money moves."))
        }
    }

    @ViewBuilder
    private func seccionesEspera(vence: Date) -> some View {
        Section {
            TimelineView(.periodic(from: .now, by: 1)) { contexto in
                let restante = vence.timeIntervalSince(contexto.date)
                LabeledContent {
                    Text(CuentaRegresiva.texto(restante))
                        .font(.body.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(EstiloPreferencias.texto)
                } label: {
                    Label(L.t("Vence en", "Expires in"), systemImage: "clock")
                        .foregroundStyle(EstiloPreferencias.texto)
                }
                .frame(minHeight: 44)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(L.t("Vence en", "Expires in"))
                .accessibilityValue(CuentaRegresiva.accesible(restante))
            }
        }

        if avisoRecibido {
            Section {
                avisoPlun
            } header: {
                Text(L.t("ASÍ TE LLEGA EL AVISO", "THIS IS HOW THE ALERT ARRIVES"))
            }
        }

        Section {
            FilaExplicacion(texto: L.t("Abre el aviso de Plun o entra a Plun en la app de tu banco.",
                                       "Open the Plun alert or go to Plun in your bank's app."),
                            simbolo: "1.circle.fill")
            FilaExplicacion(texto: L.f("Revisa que el monto sea {0} y que lo pida RutaUTP.",
                                       "Check that the amount is {0} and that RutaUTP is requesting it.",
                                       [montoTexto]),
                            simbolo: "2.circle.fill")
            FilaExplicacion(texto: L.t("Confírmalo con tu clave o token.",
                                       "Confirm it with your PIN or token."),
                            simbolo: "3.circle.fill")
        } header: {
            Text(L.t("EN LA APP DE TU BANCO", "IN YOUR BANK'S APP"))
        }

        Section {
            VStack(spacing: 10) {
                Button(action: abrirPlun) {
                    Label(L.t("Abrir Plun (simulación)", "Open Plun (simulation)"),
                          systemImage: "arrow.up.forward.app")
                }
                .buttonStyle(BotonMonederoStyle(destacado: true))

                Button(L.t("Cancelar solicitud", "Cancel request"), action: cancelar)
                    .buttonStyle(BotonMonederoStyle())
            }
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets())
        }
    }

    private var seccionReintento: some View {
        Section {
            VStack(spacing: 10) {
                Button(action: enviar) {
                    Label(L.t("Enviar otra solicitud", "Send another request"),
                          systemImage: "arrow.clockwise")
                }
                .buttonStyle(BotonMonederoStyle(destacado: true))

                Button(L.t("Cambiar celular", "Change phone number")) {
                    AppHaptics.impact(.light)
                    withAnimation(animacion) { estado = .celular }
                }
                .buttonStyle(BotonMonederoStyle())
            }
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets())
        }
    }

    /// Imita la notificación de iOS que manda el banco. Tocarla abre la
    /// simulación de Plun, como abriría la app del banco.
    private var avisoPlun: some View {
        Button(action: abrirPlun) {
            HStack(alignment: .top, spacing: 12) {
                MarcaBilletera(billetera: .plin, altura: 38)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(BilleteraPago.plin.nombre)
                            .font(.footnote.weight(.semibold))
                        Spacer(minLength: 8)
                        Text(L.t("ahora", "now"))
                            .font(.footnote)
                    }
                    .foregroundStyle(EstiloPreferencias.textoSecundario)
                    Text(L.t("Solicitud de pago", "Payment request"))
                        .font(.subheadline.weight(.semibold))
                    Text(L.f("RutaUTP te pide {0}. Toca para revisarla.",
                             "RutaUTP is requesting {0}. Tap to review it.", [montoTexto]))
                        .font(.subheadline)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(EstiloPreferencias.texto)
            .padding(.vertical, 4)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L.f("Aviso de ejemplo de Plun: RutaUTP te pide {0}",
                                "Sample Plun alert: RutaUTP is requesting {0}", [montoTexto]))
        .accessibilityHint(L.t("Abre la simulación de Plun", "Opens the Plun simulation"))
        .accessibilityAddTraits(.isButton)
    }

    // MARK: Acciones

    private func enviar() {
        guard CelularBilletera.esValido(celular) else {
            mostrarError = true
            AppHaptics.warning()
            return
        }
        ultimoCelular = celular
        avisoRecibido = false
        AppHaptics.impact(.light)
        withAnimation(animacion) {
            estado = .esperando(vence: Date().addingTimeInterval(Self.plazo))
        }
        anunciarCambioRecarga(L.t("Solicitud enviada a Plun.", "Request sent to Plun."))
    }

    private func abrirPlun() {
        guard case .esperando(let vence) = estado else { return }
        AppHaptics.impact(.light)
        solicitud = SolicitudBilletera(billetera: .plin, tipo: .pago, importe: importe,
                                       celular: celular, vence: vence)
    }

    private func cancelar() {
        AppHaptics.impact(.light)
        withAnimation(animacion) { estado = .celular }
        anunciarCambioRecarga(L.t("Solicitud cancelada. No se cobró nada.",
                                  "Request canceled. Nothing was charged."))
    }

    /// Lo que pasa fuera de la app mientras la solicitud espera: el aviso
    /// llega poco después y, si nadie la confirma, vence a los 3 minutos.
    private func seguirSolicitud() async {
        guard case .esperando(let vence) = estado else { return }

        try? await Task.sleep(for: .seconds(1.5))
        guard !Task.isCancelled else { return }
        withAnimation(animacion) { avisoRecibido = true }
        AppHaptics.impact(.light)
        anunciarCambioRecarga(L.t("Llegó el aviso de Plun.", "The Plun alert arrived."))

        let restante = vence.timeIntervalSinceNow
        if restante > 0 { try? await Task.sleep(for: .seconds(restante)) }
        guard !Task.isCancelled, estado == .esperando(vence: vence) else { return }
        withAnimation(animacion) { estado = .vencida }
        AppHaptics.warning()
        anunciarCambioRecarga(L.t("La solicitud venció. No se cobró nada.",
                                  "The request expired. Nothing was charged."))
    }

    private func resolver() {
        guard let respuesta else { return }
        self.respuesta = nil
        // Una respuesta que llega con la solicitud vencida o cancelada no cobra.
        guard case .esperando = estado else { return }

        switch respuesta {
        case .rechazada:
            withAnimation(animacion) { estado = .rechazada }
            AppHaptics.warning()
            anunciarCambioRecarga(L.t("Rechazaste la solicitud. No se cobró nada.",
                                      "You declined the request. Nothing was charged."))
        case .aprobada:
            guard let recarga = store.registrarRecarga(importe, con: .plin, celular: celular) else {
                AppHaptics.warning()
                estado = .celular
                errorRecarga = true
                return
            }
            AppHaptics.success()
            alTerminar(recarga)
        }
    }
}

// MARK: - Constancia

/// Constancia de la recarga, con el estilo de la del pago con QR: monto,
/// billetera, fecha, número de operación y el saldo que queda.
struct ConstanciaRecargaView: View {
    let recarga: RecargaRealizada
    let alTerminar: () -> Void

    @AccessibilityFocusState(for: .voiceOver) private var enfocarTitulo: Bool
    @ScaledMetric(relativeTo: .largeTitle) private var tamanoIcono: CGFloat = 56

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                encabezado
                detalles

                Text(L.t("Es una demostración: no se movió dinero real y esta pantalla no sirve como comprobante de pago.",
                         "This is a demo: no real money moved and this screen is not proof of payment."))
                    .font(.footnote)
                    .foregroundStyle(EstiloPreferencias.textoSecundario)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 20)
            .padding(.top, 24)
            .padding(.bottom, 16)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom) { boton }
        .background(Color(uiColor: .systemGroupedBackground).ignoresSafeArea())
        .navigationTitle(L.t("Constancia", "Receipt"))
        .navigationBarTitleDisplayMode(.inline)
        // Volver atrás llevaría a una solicitud ya cobrada.
        .navigationBarBackButtonHidden(true)
        // En `onAppear` el título aún no existe para VoiceOver (`FocoAccesible`).
        .task {
            guard await FocoAccesible.esperar() else { return }
            enfocarTitulo = true
        }
    }

    private var encabezado: some View {
        VStack(spacing: 10) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: min(tamanoIcono, 96), weight: .semibold))
                .foregroundStyle(Color.appAccent)
                .accessibilityHidden(true)

            Text(L.t("Recarga simulada", "Simulated top-up"))
                .font(.title2.weight(.semibold))
                .foregroundStyle(EstiloPreferencias.texto)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .accessibilityFocused($enfocarTitulo)

            Text(FormatoNumero.soles(recarga.importe))
                .font(.system(.largeTitle, design: .rounded).weight(.bold))
                .monospacedDigit()
                .foregroundStyle(EstiloPreferencias.texto)
                .lineLimit(1)
                .minimumScaleFactor(0.5)

            Text(L.f("Recargado con {0}", "Topped up with {0}", [recarga.billetera.nombre]))
                .font(.subheadline)
                .foregroundStyle(EstiloPreferencias.textoSecundario)

            // Junto al monto, para que se vea aunque nadie lea el pie.
            Label(L.t("Sin dinero real", "No real money"), systemImage: "info.circle")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(EstiloPreferencias.texto)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Capsule().fill(Color(uiColor: .tertiarySystemFill)))
        }
        .frame(maxWidth: .infinity)
    }

    private var detalles: some View {
        VStack(spacing: 0) {
            FilaConstancia(etiqueta: L.t("Billetera", "Wallet"), valor: recarga.billetera.nombre)
            separador
            FilaConstancia(etiqueta: L.t("Celular", "Phone number"),
                           valor: CelularBilletera.oculto(recarga.celular),
                           valorAccesible: CelularBilletera.ocultoAccesible(recarga.celular))
            separador
            FilaConstancia(etiqueta: L.t("Fecha y hora", "Date and time"),
                           valor: FormatoFecha.fecha(recarga.fecha, plantilla: "d MMM y j mm"))
            separador
            FilaConstancia(etiqueta: L.t("N.º de operación", "Transaction no."),
                           valor: recarga.operacion, deletrear: true)
            separador
            FilaConstancia(etiqueta: L.t("Nuevo saldo", "New balance"),
                           valor: FormatoNumero.soles(recarga.saldoFinal))
        }
        .background(Color(uiColor: .secondarySystemGroupedBackground),
                    in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var separador: some View {
        Divider().padding(.leading, 16)
    }

    private var boton: some View {
        Button {
            AppHaptics.impact(.light)
            alTerminar()
        } label: {
            Text(L.t("Listo", "Done"))
        }
        .buttonStyle(BotonMonederoStyle(destacado: true))
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 8)
        .background(Color(uiColor: .systemGroupedBackground))
    }
}
