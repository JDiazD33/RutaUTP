import Foundation

/// Identidad de muestra que utiliza la app hasta integrar el inicio de sesión UTP.
struct CuentaPerfil {
    let nombre: String
    let correoUTP: String

    static let muestra = CuentaPerfil(nombre: "Joaquín Díaz", correoUTP: "joaquin.diaz@utp.edu.pe")

    var iniciales: String {
        nombre.split(whereSeparator: \.isWhitespace).prefix(2).compactMap(\.first).map(String.init).joined()
    }
}

extension TematicaEmpresa {
    var afiliacionPerfil: String {
        switch self {
        case .utp:
            return L.t("Estudiante UTP", "UTP student")
        case .innovaSchools:
            return L.f("Comunidad escolar · {0}", "School community · {0}", [nombre])
        default:
            return L.f("Colaborador · {0}", "Employee · {0}", [nombre])
        }
    }
}
