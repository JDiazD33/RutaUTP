import SwiftUI
import Contacts
import ContactsUI

/// Las claves históricas siguen siendo la fuente compartida de Perfil y Seguridad.
enum ContactoEmergencia {
    static let claveNombre = "emergencia_nombre"
    static let claveParentesco = "emergencia_parentesco"
    static let claveNumero = "emergencia_numero"
    static let claveAlternativo = "emergencia_numeroAlternativo"

    /// Contactos que se pueden guardar. El primero conserva las claves
    /// históricas; los demás añaden «_2» y «_3».
    static let maximo = 3

    /// Clave de un campo para la ranura indicada (0 = contacto principal).
    static func clave(_ base: String, ranura: Int) -> String {
        ranura == 0 ? base : base + "_\(ranura + 1)"
    }

    /// Campos de cada ranura. Sus claves figuran también en `RespaldoDatos.catalogo`.
    private static let campos = [claveNombre, claveParentesco, claveNumero, claveAlternativo]

    /// Una ranura cuenta como ocupada si tiene nombre o teléfono.
    static func ranuraOcupada(_ ranura: Int, en defaults: UserDefaults = .standard) -> Bool {
        [claveNombre, claveNumero].contains {
            !(defaults.string(forKey: clave($0, ranura: ranura)) ?? "")
                .trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }

    /// Las ranuras se mantienen contiguas: la siguiente libre es la primera vacía.
    static func siguienteRanuraLibre(en defaults: UserDefaults = .standard) -> Int? {
        (0..<maximo).first { !ranuraOcupada($0, en: defaults) }
    }

    /// Quita un contacto y sube los siguientes para no dejar huecos.
    static func quitar(ranura: Int, en defaults: UserDefaults = .standard) {
        guard (0..<maximo).contains(ranura) else { return }
        for destino in ranura..<maximo {
            for campo in campos {
                let origen = clave(campo, ranura: destino + 1)
                if destino + 1 < maximo, let valor = defaults.string(forKey: origen) {
                    defaults.set(valor, forKey: clave(campo, ranura: destino))
                } else {
                    defaults.removeObject(forKey: clave(campo, ranura: destino))
                }
            }
        }
    }

    static func telefonoValido(_ valor: String) -> String? {
        let limpio = valor.trimmingCharacters(in: .whitespacesAndNewlines)
        guard limpio.allSatisfy({ "0123456789+()- .".contains($0) || $0 == "\u{00a0}" }),
              limpio.filter({ $0 == "+" }).count <= 1,
              !limpio.contains("+") || limpio.hasPrefix("+") else { return nil }
        let digitos = limpio.filter { $0 >= "0" && $0 <= "9" }
        guard (7...15).contains(digitos.count) else { return nil }
        return limpio.hasPrefix("+") ? "+" + digitos : digitos
    }

    /// Número elegido en Contactos, listo para `telefonoValido`.
    ///
    /// La agenda puede guardar marcas invisibles de dirección, espacios
    /// especiales, guiones tipográficos, dígitos de otros alfabetos o una
    /// extensión. Con ellos el número no pasaba la validación y «Guardar
    /// contacto» quedaba desactivado. Se conservan los dígitos y el «+»
    /// inicial; una pausa o extensión (letra, «,», «;», «#» o «*») corta el número.
    static func numeroDeAgenda(_ valor: String) -> String {
        var resultado = ""
        for caracter in valor {
            if caracter.isNumber, let digito = caracter.wholeNumberValue, (0...9).contains(digito) {
                resultado += String(digito)
            } else if caracter == "+" || caracter == "＋" {
                if resultado.isEmpty { resultado = "+" }
            } else if resultado.contains(where: \.isNumber),
                      caracter.isLetter || ",;#*".contains(caracter) {
                break
            }
        }
        return resultado
    }
}

/// Campos guardados de una ranura; SwiftUI redibuja la vista al cambiar.
struct RanuraContactoEmergencia: DynamicProperty {
    let ranura: Int
    @AppStorage private var nombre: String
    @AppStorage private var parentesco: String
    @AppStorage private var numero: String
    @AppStorage private var alternativo: String

    init(_ ranura: Int) {
        self.ranura = ranura
        _nombre = AppStorage(wrappedValue: "", ContactoEmergencia.clave(ContactoEmergencia.claveNombre, ranura: ranura))
        _parentesco = AppStorage(wrappedValue: "", ContactoEmergencia.clave(ContactoEmergencia.claveParentesco, ranura: ranura))
        _numero = AppStorage(wrappedValue: "", ContactoEmergencia.clave(ContactoEmergencia.claveNumero, ranura: ranura))
        _alternativo = AppStorage(wrappedValue: "", ContactoEmergencia.clave(ContactoEmergencia.claveAlternativo, ranura: ranura))
    }

    var contacto: ContactoEmergenciaGuardado? {
        let nombreLimpio = nombre.trimmingCharacters(in: .whitespacesAndNewlines)
        let numeroLimpio = numero.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !nombreLimpio.isEmpty || !numeroLimpio.isEmpty else { return nil }
        let principal = ContactoEmergencia.telefonoValido(numero)
        let otro = ContactoEmergencia.telefonoValido(alternativo)
        return ContactoEmergenciaGuardado(ranura: ranura, nombre: nombreLimpio, parentesco: parentesco,
                                          numeroGuardado: numeroLimpio, numero: principal,
                                          alternativo: otro == principal ? nil : otro)
    }
}

struct ContactoEmergenciaGuardado: Identifiable, Equatable {
    let ranura: Int
    let nombre: String
    let parentesco: String
    /// Texto tal como se guardó, aunque no sea un número válido.
    let numeroGuardado: String
    /// Número listo para llamar, o nil si no es válido.
    let numero: String?
    let alternativo: String?

    var id: Int { ranura }
    var nombreVisible: String { nombre.isEmpty ? L.t("Mi contacto", "My contact") : nombre }
    var relacion: String? {
        guard !parentesco.isEmpty else { return nil }
        return Parentesco(rawValue: parentesco)?.label ?? parentesco
    }
    var iniciales: String {
        nombre.split(whereSeparator: \.isWhitespace).prefix(2)
            .compactMap(\.first).map(String.init).joined().uppercased()
    }
}

/// Los contactos guardados, en orden, con redibujo automático al editarlos.
struct ContactosEmergenciaGuardados: DynamicProperty {
    private var primero = RanuraContactoEmergencia(0)
    private var segundo = RanuraContactoEmergencia(1)
    private var tercero = RanuraContactoEmergencia(2)

    var lista: [ContactoEmergenciaGuardado] {
        [primero.contacto, segundo.contacto, tercero.contacto].compactMap { $0 }
    }

    /// Los que se pueden llamar ahora mismo.
    var llamables: [ContactoEmergenciaGuardado] { lista.filter { $0.numero != nil } }
}

/// Ranura que abre el editor; sirve de elemento para `.sheet(item:)`.
struct RanuraEditable: Identifiable {
    let ranura: Int
    var id: Int { ranura }
}

enum Parentesco: String, CaseIterable, Identifiable {
    // Los rawValue ya persistidos se conservan, incluidos su escritura y acentos.
    case padreMadre = "Padre/Madre"
    case tutorApoderado = "Tutor/Apoderado"
    case conyugePareja = "Conyuge/Pareja de hecho"
    case hermano = "Hermano(a)"
    case hijo = "Hijo(a)"
    case amistad = "Amigo(a)"
    case abuelo = "Abuelo(a)"
    case tio = "Tío(a)"
    case primo = "Primo(a)"
    case otro = "Otro"

    var id: String { rawValue }
    var label: String {
        switch self {
        case .padreMadre: return L.t("Padre/Madre", "Parent")
        case .tutorApoderado: return L.t("Tutor/Apoderado", "Guardian")
        case .conyugePareja: return L.t("Conyuge/Pareja de hecho", "Spouse/Partner")
        case .hermano: return L.t("Hermano(a)", "Sibling")
        case .hijo: return L.t("Hijo(a)", "Child")
        case .amistad: return L.t("Amigo(a)", "Friend")
        case .abuelo: return L.t("Abuelo(a)", "Grandparent")
        case .tio: return L.t("Tío(a)", "Aunt/Uncle")
        case .primo: return L.t("Primo(a)", "Cousin")
        case .otro: return L.t("Otro", "Other")
        }
    }
}

/// Un solo editor, abierto tanto desde Datos personales como desde Seguridad.
struct ContactoEmergenciaSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var textSize
    /// 0 es el contacto principal; 1 y 2, los adicionales.
    private let ranura: Int
    @AppStorage private var nombreGuardado: String
    @AppStorage private var parentescoGuardado: String
    @AppStorage private var numeroGuardado: String
    @AppStorage private var alternativoGuardado: String
    @State private var nombre = ""
    @State private var parentesco = ""
    @State private var numero = ""
    @State private var alternativo = ""
    @State private var cargado = false
    @State private var mostrarAgenda = false
    @State private var confirmarEliminar = false
    @FocusState private var campo: Campo?

    private enum Campo: Hashable { case nombre, numero, alternativo }

    init(ranura: Int = 0) {
        let ranura = min(max(ranura, 0), ContactoEmergencia.maximo - 1)
        self.ranura = ranura
        _nombreGuardado = AppStorage(wrappedValue: "", ContactoEmergencia.clave(ContactoEmergencia.claveNombre, ranura: ranura))
        _parentescoGuardado = AppStorage(wrappedValue: "", ContactoEmergencia.clave(ContactoEmergencia.claveParentesco, ranura: ranura))
        _numeroGuardado = AppStorage(wrappedValue: "", ContactoEmergencia.clave(ContactoEmergencia.claveNumero, ranura: ranura))
        _alternativoGuardado = AppStorage(wrappedValue: "", ContactoEmergencia.clave(ContactoEmergencia.claveAlternativo, ranura: ranura))
    }

    private var acento: Color { colorScheme == .dark ? .primaryFixed : .appPrimary }
    private var nombreLimpio: String { nombre.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var numeroValido: String? { ContactoEmergencia.telefonoValido(numero) }
    private var alternativoLimpio: String { alternativo.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var errorAlternativo: String? {
        guard !alternativoLimpio.isEmpty else { return nil }
        guard let otro = ContactoEmergencia.telefonoValido(alternativo) else {
            return L.t("Usa entre 7 y 15 dígitos, con código de país si hace falta.",
                       "Use 7 to 15 digits, with a country code if needed.")
        }
        return otro == numeroValido
            ? L.t("Usa un número diferente al principal.", "Use a different number from the primary one.") : nil
    }
    private var puedeGuardar: Bool { !nombreLimpio.isEmpty && numeroValido != nil && errorAlternativo == nil }
    private var hayContacto: Bool {
        !nombreGuardado.isEmpty || !numeroGuardado.isEmpty || !alternativoGuardado.isEmpty || !parentescoGuardado.isEmpty
    }
    private var relacion: String {
        Parentesco(rawValue: parentesco)?.label ?? (parentesco.isEmpty ? L.t("Sin especificar", "Not specified") : parentesco)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    vistaPrevia
                    Button {
                        campo = nil
                        mostrarAgenda = true
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "person.crop.rectangle.stack")
                            Text(L.t("Elegir de Contactos", "Choose from Contacts"))
                            Spacer(minLength: 0)
                            Image(systemName: "chevron.right").font(.caption.weight(.semibold))
                        }
                        .font(.bodyMd)
                        .foregroundStyle(acento)
                        .padding(16)
                        .frame(minHeight: 56)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .background(superficie, in: RoundedRectangle(cornerRadius: 18, style: .continuous))

                    VStack(spacing: 0) {
                        VStack(alignment: .leading, spacing: 6) {
                            etiqueta(L.t("Nombre", "Name"))
                            TextField(L.t("Nombre y apellido", "Full name"), text: $nombre)
                                .textContentType(.name)
                                .textInputAutocapitalization(.words)
                                .autocorrectionDisabled()
                                .focused($campo, equals: .nombre)
                                .submitLabel(.next)
                                .onSubmit { campo = .numero }
                                .accessibilityLabel(L.t("Nombre del contacto", "Contact name"))
                        }
                        .padding(16)
                        // Un contacto de la agenda sin nombre deja el botón
                        // desactivado: se explica qué falta.
                        if nombreLimpio.isEmpty, numeroValido != nil {
                            errorTelefono(L.t("Escribe un nombre para guardar el contacto.",
                                               "Enter a name to save the contact."))
                        }
                        separador
                        VStack(alignment: .leading, spacing: 4) {
                            etiqueta(L.t("Parentesco", "Relationship"))
                            Menu {
                                Picker(L.t("Parentesco", "Relationship"), selection: $parentesco) {
                                    Text(L.t("Sin especificar", "Not specified")).tag("")
                                    ForEach(Parentesco.allCases) { opcion in
                                        Text(opcion.label).tag(opcion.rawValue)
                                    }
                                    if !parentesco.isEmpty, Parentesco(rawValue: parentesco) == nil {
                                        Text(parentesco).tag(parentesco)
                                    }
                                }
                                .pickerStyle(.inline)
                            } label: {
                                HStack {
                                    Text(relacion).fixedSize(horizontal: false, vertical: true)
                                    Spacer(minLength: 8)
                                    Image(systemName: "chevron.up.chevron.down")
                                        .font(.caption.weight(.semibold)).foregroundStyle(acento)
                                }
                                .frame(minHeight: 44)
                                .contentShape(Rectangle())
                            }
                            .accessibilityLabel(L.t("Parentesco del contacto", "Relationship of the contact"))
                            .accessibilityValue(relacion)
                        }
                        .padding(.horizontal, 16).padding(.vertical, 12)
                        separador
                        campoTelefono(L.t("Teléfono principal", "Primary phone"), texto: $numero, foco: .numero)
                        if !numero.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, numeroValido == nil {
                            errorTelefono(L.t("Usa entre 7 y 15 dígitos, con código de país si hace falta.",
                                               "Use 7 to 15 digits, with a country code if needed."))
                        }
                        separador
                        campoTelefono(L.t("Teléfono alternativo (opcional)", "Alternate phone (optional)"),
                                      texto: $alternativo, foco: .alternativo)
                        if let errorAlternativo { errorTelefono(errorAlternativo) }
                    }
                    .font(.bodyMd).foregroundStyle(Color.onSurface)
                    .background(superficie, in: RoundedRectangle(cornerRadius: 18, style: .continuous))

                    if hayContacto {
                        Button(role: .destructive) {
                            campo = nil
                            confirmarEliminar = true
                        } label: {
                            Label(L.t("Quitar contacto", "Remove contact"), systemImage: "person.crop.circle.badge.minus")
                                .font(.bodyMd).frame(maxWidth: .infinity, minHeight: 48)
                        }
                        .buttonStyle(.plain).foregroundStyle(Color.appError)
                    }
                }
                .padding(20)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Color.appBackground)
            .background {
                PresentadorAgenda(activo: $mostrarAgenda) { nombreElegido, telefono in
                    nombre = nombreElegido
                    parentesco = ""
                    alternativo = ""
                    numero = ContactoEmergencia.numeroDeAgenda(telefono)
                }
                .accessibilityHidden(true)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) { guardar }
            .navigationTitle(L.t("Mi contacto", "My contact"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L.t("Cancelar", "Cancel")) { dismiss() }
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button(L.t("Listo", "Done")) { campo = nil }
                }
            }
            .confirmationDialog(L.t("¿Quitar contacto de emergencia?", "Remove emergency contact?"),
                                isPresented: $confirmarEliminar, titleVisibility: .visible) {
                Button(L.t("Quitar contacto", "Remove contact"), role: .destructive) {
                    // Sube los contactos siguientes para no dejar huecos.
                    ContactoEmergencia.quitar(ranura: ranura)
                    dismiss()
                }
                Button(L.t("Cancelar", "Cancel"), role: .cancel) {}
            } message: {
                Text(L.t("Se quitará de Perfil, Seguridad y del viaje.", "It will be removed from Profile, Safety and your trip."))
            }
        }
        .tint(acento)
        .seguirTemaForzado()
        .onAppear {
            guard !cargado else { return }
            nombre = nombreGuardado; parentesco = parentescoGuardado
            numero = numeroGuardado; alternativo = alternativoGuardado
            cargado = true
        }
    }

    private var superficie: Color { Color(uiColor: .secondarySystemGroupedBackground) }
    private var separador: some View { Divider().padding(.leading, 16).accessibilityHidden(true) }

    private var vistaPrevia: some View {
        VStack(alignment: .leading, spacing: 14) {
            (textSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
                                         : AnyLayout(HStackLayout(spacing: 14))) {
                ZStack {
                    Circle().fill(Color(uiColor: .tertiarySystemGroupedBackground))
                    if nombreLimpio.isEmpty {
                        Image(systemName: "person.fill").font(.title2)
                    } else {
                        Text(nombreLimpio.split(whereSeparator: \.isWhitespace).prefix(2)
                            .compactMap(\.first).map(String.init).joined().uppercased())
                            .font(.title3.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.5)
                    }
                }
                .foregroundStyle(acento).frame(width: 56, height: 56).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(nombreLimpio.isEmpty ? L.t("Mi contacto", "My contact") : nombreLimpio)
                        .font(.title3.weight(.semibold)).foregroundStyle(Color.onSurface)
                    if !parentesco.isEmpty {
                        Text(relacion).font(.bodySm).foregroundStyle(Color.onSurfaceVariant)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                if !textSize.isAccessibilitySize { Spacer(minLength: 0) }
            }
            Label(L.t("El mismo contacto en Perfil, Seguridad y durante el viaje",
                      "The same contact in Profile, Safety and during your trip"),
                  systemImage: "link")
                .font(.footnote).foregroundStyle(Color.onSurfaceVariant)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func etiqueta(_ texto: String) -> some View {
        Text(texto).font(.caption).foregroundStyle(Color.onSurfaceVariant)
    }

    private func campoTelefono(_ titulo: String, texto: Binding<String>, foco: Campo) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            etiqueta(titulo)
            TextField(L.t("Ej. +51 999 888 777", "E.g. +51 999 888 777"), text: texto)
                .keyboardType(.phonePad).textContentType(.telephoneNumber)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
                .focused($campo, equals: foco)
                .accessibilityLabel(titulo)
        }
        .padding(16)
    }

    private func errorTelefono(_ texto: String) -> some View {
        Text(texto).font(.footnote).foregroundStyle(Color.appError)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 16).padding(.bottom, 12)
    }

    private var guardar: some View {
        Button {
            guard puedeGuardar, let telefono = numeroValido else { return }
            nombreGuardado = nombreLimpio
            parentescoGuardado = parentesco
            numeroGuardado = telefono
            alternativoGuardado = ContactoEmergencia.telefonoValido(alternativo) ?? ""
            AppHaptics.success()
            dismiss()
        } label: {
            Text(L.t("Guardar contacto", "Save contact"))
                .font(.bodyMdMedium).frame(maxWidth: .infinity, minHeight: 52)
                .foregroundStyle(puedeGuardar ? Color.onPrimaryFill : Color.onSurfaceVariant)
                .background(puedeGuardar ? Color.primaryFill : Color.surfaceContainerHigh,
                            in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain).disabled(!puedeGuardar)
        .padding(.horizontal, 20).padding(.vertical, 12)
        .background(Color.appSurface)
    }
}

/// Presenta el selector de Contactos del sistema desde UIKit. Solo entrega la
/// selección hecha por la persona.
///
/// Antes era el contenido de una hoja de SwiftUI. El selector se cierra solo
/// al elegir o cancelar, y luego SwiftUI intentaba cerrar su hoja otra vez:
/// ese segundo cierre podía llevarse la hoja de «Mi contacto» sin guardar.
/// Presentado desde UIKit, solo se cierra el selector y el formulario se
/// queda con el contacto elegido, listo para «Guardar contacto».
private struct PresentadorAgenda: UIViewControllerRepresentable {
    @Binding var activo: Bool
    let seleccionar: (String, String) -> Void

    func makeCoordinator() -> Coordinador { Coordinador() }

    func makeUIViewController(context: Context) -> UIViewController {
        let controlador = UIViewController()
        controlador.view.backgroundColor = .clear
        controlador.view.isUserInteractionEnabled = false
        return controlador
    }

    func updateUIViewController(_ controlador: UIViewController, context: Context) {
        context.coordinator.activo = $activo
        context.coordinator.seleccionar = seleccionar
        guard activo, controlador.presentedViewController == nil else { return }
        guard controlador.view.window != nil else {
            // Sin ventana no se puede presentar: el botón vuelve a quedar disponible.
            DispatchQueue.main.async { activo = false }
            return
        }
        let picker = CNContactPickerViewController()
        picker.delegate = context.coordinator
        picker.displayedPropertyKeys = [CNContactPhoneNumbersKey]
        picker.predicateForEnablingContact = NSPredicate(format: "phoneNumbers.@count > 0")
        picker.predicateForSelectionOfContact = NSPredicate(format: "phoneNumbers.@count == 1")
        picker.predicateForSelectionOfProperty = NSPredicate(format: "key == %@", CNContactPhoneNumbersKey)
        controlador.present(picker, animated: true)
    }

    final class Coordinador: NSObject, CNContactPickerDelegate {
        var activo: Binding<Bool>?
        var seleccionar: ((String, String) -> Void)?

        func contactPickerDidCancel(_ picker: CNContactPickerViewController) {
            activo?.wrappedValue = false
        }

        func contactPicker(_ picker: CNContactPickerViewController, didSelect contact: CNContact) {
            defer { activo?.wrappedValue = false }
            guard let telefono = contact.phoneNumbers.first?.value.stringValue else { return }
            seleccionar?(Self.nombre(de: contact), telefono)
        }

        func contactPicker(_ picker: CNContactPickerViewController, didSelect contactProperty: CNContactProperty) {
            defer { activo?.wrappedValue = false }
            guard let telefono = contactProperty.value as? CNPhoneNumber else { return }
            seleccionar?(Self.nombre(de: contactProperty.contact), telefono.stringValue)
        }

        /// Nombre completo; si la tarjeta no tiene, el de la empresa.
        private static func nombre(de contacto: CNContact) -> String {
            if let completo = CNContactFormatter.string(from: contacto, style: .fullName), !completo.isEmpty {
                return completo
            }
            return contacto.isKeyAvailable(CNContactOrganizationNameKey) ? contacto.organizationName : ""
        }
    }
}
