import SwiftUI
import UIKit

struct DatosPersonalesSheet: View {
    let empresa: TematicaEmpresa
    private let cuenta = CuentaPerfil.muestra

    @AppStorage("perfil_telefono") private var telefono = "999888777"
    @AppStorage("perfil_correoPersonal") private var correoPersonal = ""
    private var contactos = ContactosEmergenciaGuardados()

    @State private var editandoDatos = false
    @State private var contactoEditado: RanuraEditable?
    @State private var perfilImage: UIImage?
    @State private var showFuenteFoto = false
    @State private var showGaleria = false
    @State private var ajustarFoto = false
    @State private var showCamera = false

    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var textSize
    private var acento: Color { colorScheme == .dark ? .primaryFixed : .appPrimary }
    private var correoUTP: String? { empresa == .utp ? cuenta.correoUTP : nil }

    init(empresa: TematicaEmpresa) {
        self.empresa = empresa
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    cabecera
                        .listRowBackground(LinearGradient(
                            colors: [acento.opacity(0.14), Color(uiColor: .secondarySystemGroupedBackground)],
                            startPoint: .topLeading, endPoint: .bottomTrailing
                        ))
                }
                datosInstitucion
                Section {
                    fila(L.t("Teléfono", "Phone"), valor: telefono, icono: "phone")
                    fila(correoUTP == nil ? L.t("Correo personal", "Personal email") : L.t("Correo UTP de muestra", "Sample UTP email"),
                         valor: correoUTP ?? correoPersonal, icono: correoUTP == nil ? "envelope" : "lock")
                    Button {
                        AppHaptics.impact(.light)
                        editandoDatos = true
                    } label: {
                        Label(L.t("Editar datos personales", "Edit personal details"), systemImage: "pencil")
                    }
                } header: {
                    Text(L.t("Datos de contacto", "Contact details"))
                }
                contactoEmergencia
            }
            .listStyle(.insetGrouped)
            .navigationTitle(L.t("Datos personales", "Personal details"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(L.t("Cerrar", "Close")) { dismiss() }
                }
            }
        }
        .tint(acento)
        .task {
            guard perfilImage == nil else { return }
            let foto = await ProfileImageStore.load()
            guard !Task.isCancelled, perfilImage == nil else { return }
            perfilImage = foto
        }
        .confirmationDialog(L.t("Foto de perfil", "Profile photo"), isPresented: $showFuenteFoto, titleVisibility: .visible) {
            if UIImagePickerController.isSourceTypeAvailable(.camera) {
                Button(L.t("Tomar foto", "Take photo")) { showCamera = true }
            }
            Button(L.t("Elegir de la galería / biblioteca de fotos", "Choose from photo library")) { showGaleria = true }
            if perfilImage != nil {
                Button(L.t("Ajustar foto actual", "Adjust current photo")) { ajustarFoto = true }
            }
            Button(L.t("Cancelar", "Cancel"), role: .cancel) { }
        }
        .modifier(EditorFotoPerfilModifier(camara: $showCamera, galeria: $showGaleria, ajustar: $ajustarFoto) { img in
            perfilImage = img
        })
        .sheet(isPresented: $editandoDatos) {
            EditorDatosPersonales(telefono: telefono, correoPersonal: correoPersonal, correoUTP: correoUTP) { numero, correo in
                telefono = numero
                if let correo { correoPersonal = correo }
            }
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
            .seguirTemaForzado()
        }
        .sheet(item: $contactoEditado) { editado in
            ContactoEmergenciaSheet(ranura: editado.ranura)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
    }

    private var cabecera: some View {
        let layout = textSize >= .xxxLarge
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 14))
            : AnyLayout(HStackLayout(spacing: 16))
        return layout {
            Button {
                AppHaptics.impact(.light)
                showFuenteFoto = true
            } label: {
                ZStack {
                    Circle().fill(Color(uiColor: .secondarySystemGroupedBackground))
                    if let perfilImage {
                        Image(uiImage: perfilImage).resizable().scaledToFill()
                    } else {
                        Text(cuenta.iniciales)
                            .font(.title2.weight(.semibold))
                            .lineLimit(1).minimumScaleFactor(0.5)
                            .foregroundStyle(acento)
                    }
                }
                .frame(width: 76, height: 76)
                .clipShape(Circle())
                .overlay(alignment: .bottomTrailing) {
                    Image(systemName: "camera.fill")
                        .font(.caption.weight(.semibold))
                        .padding(6)
                        .foregroundStyle(Color.onPrimaryFill)
                        .background(Color.primaryFill, in: Circle())
                }
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(L.t("Cambiar foto de perfil", "Change profile photo"))

            VStack(alignment: .leading, spacing: 6) {
                LogoEmpresa(empresa: empresa).frame(maxWidth: 96, maxHeight: 24, alignment: .leading)
                Text(cuenta.nombre).font(.title2.weight(.semibold))
                Text(empresa.afiliacionPerfil).font(.subheadline).foregroundStyle(.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .combine)
        }
        .padding(.vertical, 10)
    }

    private var datosInstitucion: some View {
        Section {
            if empresa == .utp {
                fila(L.t("Carrera", "Degree program"), valor: L.t("Ingeniería de Software", "Software Engineering"), icono: "graduationcap")
                fila(L.t("Código UTP", "UTP code"), valor: "1234567", icono: "number")
                fila(L.t("Modalidad", "Study mode"), valor: L.t("Presencial", "In person"), icono: "person.2")
            }
            fila(L.t("DNI", "ID number"), valor: "76543210", icono: "person.text.rectangle")
            fila(tituloSede, valor: nombreSede, icono: "mappin.and.ellipse")
        } header: {
            Text(tituloInstitucion)
        }
    }

    private var tituloInstitucion: String {
        switch empresa {
        case .utp: return L.t("Datos académicos", "Academic details")
        case .innovaSchools: return L.t("Datos del colegio", "School details")
        default: return L.t("Datos laborales", "Employment details")
        }
    }

    private var tituloSede: String {
        switch empresa {
        case .utp: return L.t("Campus", "Campus")
        case .innovaSchools: return L.t("Sede escolar", "School location")
        default: return L.t("Mi sede de trabajo", "My workplace")
        }
    }

    private var nombreSede: String {
        guard let sede = TransporteApp.sedeSeleccionada, sede.empresa == empresa else {
            return L.t("Sin sede elegida", "No workplace selected")
        }
        return sede.empresa == .utp ? L.t("Campus UTP Trujillo", "UTP Trujillo campus") : sede.nombre
    }

    private var contactoEmergencia: some View {
        let lista = contactos.lista
        return Section {
            ForEach(lista) { contacto in
                Button {
                    AppHaptics.impact(.light)
                    contactoEditado = RanuraEditable(ranura: contacto.ranura)
                } label: {
                    HStack(spacing: 12) {
                        Label {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(contacto.nombreVisible).font(.body).foregroundStyle(Color.onSurface)
                                Text([contacto.relacion, contacto.numeroGuardado.isEmpty ? nil : contacto.numeroGuardado]
                                        .compactMap { $0 }.joined(separator: " · "))
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            .fixedSize(horizontal: false, vertical: true)
                        } icon: {
                            Image(systemName: "person.crop.circle").foregroundStyle(acento)
                        }
                        Spacer(minLength: 8)
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
                            .accessibilityHidden(true)
                    }
                    .padding(.vertical, 3)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint(L.t("Editar contacto", "Edit contact"))
            }
            if let libre = ContactoEmergencia.siguienteRanuraLibre() {
                Button {
                    AppHaptics.impact(.light)
                    contactoEditado = RanuraEditable(ranura: libre)
                } label: {
                    Label(lista.isEmpty ? L.t("Añadir contacto", "Add contact")
                                        : L.t("Añadir otro contacto", "Add another contact"),
                          systemImage: "person.crop.circle.badge.plus")
                }
            }
        } header: {
            Text(L.t("Contactos de emergencia", "Emergency contacts"))
        } footer: {
            Text(L.t("Hasta 3 contactos. Los mismos en Perfil, Seguridad y durante el viaje.",
                     "Up to 3 contacts. The same in Profile, Safety and during your trip."))
        }
    }

    private func fila(_ titulo: String, valor: String, icono: String) -> some View {
        Label {
            VStack(alignment: .leading, spacing: 3) {
                Text(titulo).font(.caption).foregroundStyle(.secondary)
                Text(valor.isEmpty ? L.t("Sin especificar", "Not specified") : valor).font(.body)
            }
            .fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: icono).foregroundStyle(acento)
        }
        .padding(.vertical, 3)
        .accessibilityElement(children: .combine)
    }
}
