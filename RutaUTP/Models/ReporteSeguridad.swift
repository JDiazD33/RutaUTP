//
//  ReporteSeguridad.swift
//  RutaUTP
//
//  Reporte de seguridad estructurado: qué pasó, qué se llevaron, dónde y
//  cuándo. Lo usa el tipo «Alerta» de Reportar, que se abre desde Mapa y
//  desde Seguridad.
//
//  Antes la alerta solo ofrecía tres frases rápidas que rellenaban la
//  descripción («Robo en el paradero», «Persona sospechosa», «Acoso»). El
//  reporte no decía dónde ni cuándo, obligaba a escribir aunque la persona
//  acabara de sufrir un robo y no orientaba sobre qué hacer después. Ahora
//  basta con elegir qué pasó; el resto es opcional y decide los pasos que se
//  sugieren al terminar.
//

import Foundation
import CoreLocation

// MARK: - Qué pasó

enum IncidenteSeguridad: String, CaseIterable, Identifiable {
    case robo
    case acoso
    case sospechoso
    case agresion
    case zonaInsegura
    case otro

    var id: String { rawValue }

    var titulo: String {
        switch self {
        case .robo:         return L.t("Robo o arrebato", "Theft or snatching")
        case .acoso:        return L.t("Acoso", "Harassment")
        case .sospechoso:   return L.t("Persona sospechosa", "Suspicious person")
        case .agresion:     return L.t("Agresión o pelea", "Assault or fight")
        case .zonaInsegura: return L.t("Zona oscura o insegura", "Dark or unsafe area")
        case .otro:         return L.t("Otro peligro", "Other danger")
        }
    }

    var detalle: String {
        switch self {
        case .robo:
            return L.t("Te quitaron algo o lo intentaron", "Someone took something from you or tried to")
        case .acoso:
            return L.t("Comentarios, tocamientos o te siguieron", "Comments, groping or being followed")
        case .sospechoso:
            return L.t("Alguien vigila o sigue a la gente", "Someone is watching or following people")
        case .agresion:
            return L.t("Golpes, amenazas o violencia", "Blows, threats or violence")
        case .zonaInsegura:
            return L.t("Paradero sin luz o calle peligrosa", "Unlit stop or dangerous street")
        case .otro:
            return L.t("Algo que pone en riesgo a otros", "Something that puts others at risk")
        }
    }

    var icono: String {
        switch self {
        case .robo:         return "handbag.fill"
        case .acoso:        return "hand.raised.fill"
        case .sospechoso:   return "eye.fill"
        case .agresion:     return "exclamationmark.triangle.fill"
        case .zonaInsegura: return "lightbulb.slash.fill"
        case .otro:         return "ellipsis.circle.fill"
        }
    }

    /// Ejemplo del campo de descripción para este incidente.
    var placeholder: String {
        switch self {
        case .robo:
            return L.t("Ej. Dos personas en moto me arrancharon el celular y huyeron hacia la avenida…",
                       "e.g. Two people on a motorbike snatched my phone and fled towards the avenue…")
        case .acoso:
            return L.t("Ej. Una persona me siguió desde el paradero y me hizo comentarios…",
                       "e.g. Someone followed me from the stop and made comments…")
        case .sospechoso:
            return L.t("Ej. Alguien lleva rato mirando los celulares de la gente en el paradero…",
                       "e.g. Someone has been watching people's phones at the stop for a while…")
        case .agresion:
            return L.t("Ej. Hubo una pelea dentro del micro y golpearon a un pasajero…",
                       "e.g. There was a fight on the bus and a passenger was hit…")
        case .zonaInsegura:
            return L.t("Ej. El paradero no tiene luz y de noche queda vacío…",
                       "e.g. The stop has no lights and is empty at night…")
        case .otro:
            return L.t("¿Qué sucede?", "What's happening?")
        }
    }

    /// Qué conviene contar con palabras propias.
    var guiaDescripcion: String {
        switch self {
        case .robo, .acoso, .sospechoso, .agresion:
            return L.t("Si puedes, describe a la persona (ropa, rasgos) y hacia dónde se fue.",
                       "If you can, describe the person (clothes, features) and where they went.")
        case .zonaInsegura:
            return L.t("Cuenta qué hace inseguro el lugar y a qué hora lo notaste.",
                       "Explain what makes the place unsafe and when you noticed it.")
        case .otro:
            return L.t("Cuenta qué pasa para que otros estudiantes puedan evitarlo.",
                       "Explain what's happening so other students can avoid it.")
        }
    }
}

// MARK: - Qué se llevaron

/// Solo se pregunta en un robo; decide qué bloqueos se sugieren después.
enum ObjetoRobado: String, CaseIterable, Identifiable {
    case celular
    case billetera
    case tarjetas
    case mochila
    case laptop
    case documentos
    case otro

    var id: String { rawValue }

    var titulo: String {
        switch self {
        case .celular:    return L.t("Celular", "Phone")
        case .billetera:  return L.t("Billetera o dinero", "Wallet or cash")
        case .tarjetas:   return L.t("Tarjetas", "Cards")
        case .mochila:    return L.t("Mochila o bolso", "Backpack or bag")
        case .laptop:     return L.t("Laptop o tablet", "Laptop or tablet")
        case .documentos: return L.t("DNI o carné", "ID or student card")
        case .otro:       return L.t("Otra cosa", "Something else")
        }
    }

    var icono: String {
        switch self {
        case .celular:    return "iphone"
        case .billetera:  return "banknote"
        case .tarjetas:   return "creditcard"
        case .mochila:    return "backpack"
        case .laptop:     return "laptopcomputer"
        case .documentos: return "person.text.rectangle"
        case .otro:       return "ellipsis.circle"
        }
    }
}

// MARK: - Dónde y cuándo

/// Dónde ocurrió respecto del viaje.
enum LugarIncidente: String, CaseIterable, Identifiable {
    case paradero
    case micro
    case calle

    var id: String { rawValue }

    var titulo: String {
        switch self {
        case .paradero: return L.t("En el paradero", "At the stop")
        case .micro:    return L.t("Dentro del micro", "On the bus")
        case .calle:    return L.t("En la calle", "On the street")
        }
    }

    var icono: String {
        switch self {
        case .paradero: return "signpost.right"
        case .micro:    return "bus"
        case .calle:    return "figure.walk"
        }
    }
}

/// Cuándo ocurrió. Valores relativos: quien reporta rara vez sabe la hora exacta.
enum MomentoIncidente: String, CaseIterable, Identifiable {
    case ahora
    case menosDeUnaHora
    case hoy
    case otroDia

    var id: String { rawValue }

    var titulo: String {
        switch self {
        case .ahora:          return L.t("Ahora mismo", "Right now")
        case .menosDeUnaHora: return L.t("Hace menos de una hora", "Less than an hour ago")
        case .hoy:            return L.t("Hoy, más temprano", "Earlier today")
        case .otroDia:        return L.t("Otro día", "Another day")
        }
    }
}

// MARK: - Números de ayuda

/// Números de emergencia de Perú que la hoja ofrece llamar.
enum LineaAyuda: Equatable {
    /// Policía Nacional del Perú.
    case policia
    /// SAMU, ambulancias del Ministerio de Salud.
    case samu
    /// Línea 100 del MIMP: violencia familiar y sexual.
    case linea100
    /// Contacto de emergencia guardado en Perfil o Seguridad.
    case contacto

    /// Número fijo; el del contacto lo resuelve la hoja con sus ajustes.
    var numero: String? {
        switch self {
        case .policia:  return "105"
        case .samu:     return "106"
        case .linea100: return "100"
        case .contacto: return nil
        }
    }

    var tituloLlamar: String {
        switch self {
        case .policia:  return L.t("Llamar al 105", "Call 105")
        case .samu:     return L.t("Llamar al 106", "Call 106")
        case .linea100: return L.t("Llamar a la Línea 100", "Call Línea 100")
        case .contacto: return L.t("Llamar a mi contacto", "Call my contact")
        }
    }

    /// Explica qué pasará al confirmar. El contacto muestra su nombre y número.
    var mensajeConfirmacion: String? {
        switch self {
        case .policia:
            return L.t("Se abrirá la aplicación de teléfono para llamar a la central de emergencias.",
                       "The Phone app will open to call emergency services.")
        case .samu:
            return L.t("Se abrirá la aplicación de teléfono para pedir una ambulancia al SAMU.",
                       "The Phone app will open to request an ambulance from SAMU.")
        case .linea100:
            return L.t("Se abrirá la aplicación de teléfono para llamar a la Línea 100.",
                       "The Phone app will open to call Línea 100.")
        case .contacto:
            return nil
        }
    }
}

// MARK: - Pasos sugeridos

/// Algo concreto que conviene hacer después de reportar.
struct PasoSeguridad: Identifiable, Equatable {
    let id: String
    let icono: String
    let titulo: String
    let detalle: String
    var llamada: LineaAyuda? = nil
}

// MARK: - Borrador

/// Datos del reporte mientras se completa la hoja.
struct ReporteSeguridad {
    /// Único dato obligatorio: con él ya se puede enviar.
    var incidente: IncidenteSeguridad?
    var objetos: Set<ObjetoRobado> = []
    var lugar: LugarIncidente?
    /// Línea o placa, solo cuando pasó dentro del micro.
    var detalleMicro = ""
    var momento: MomentoIncidente = .ahora
    var coordenada: CLLocationCoordinate2D?
    var anonimo = true

    static let maxDetalleMicro = 40

    /// Objetos que cuentan para el reporte: solo se preguntan en un robo.
    var objetosReportados: [ObjetoRobado] {
        guard incidente == .robo else { return [] }
        return ObjetoRobado.allCases.filter(objetos.contains)
    }

    /// Lugar con la línea o placa, si se indicó.
    var lugarDescrito: String? {
        guard let lugar else { return nil }
        let detalle = detalleMicro.trimmingCharacters(in: .whitespacesAndNewlines)
        guard lugar == .micro, !detalle.isEmpty else { return lugar.titulo }
        return lugar.titulo + " · " + detalle
    }

    /// Pasos en orden de urgencia según lo reportado.
    ///
    /// - Parameter nombreContacto: `nil` si no hay contacto de emergencia
    ///   válido; vacío si hay número pero no nombre.
    func pasos(nombreContacto: String?) -> [PasoSeguridad] {
        guard let incidente else { return [] }
        var pasos: [PasoSeguridad] = []
        let objetos = Set(objetosReportados)
        let personal: Set<IncidenteSeguridad> = [.robo, .acoso, .agresion]

        if momento == .ahora {
            pasos.append(PasoSeguridad(
                id: "salvo", icono: "shield.lefthalf.filled",
                titulo: L.t("Ponte a salvo", "Get to safety"),
                detalle: L.t("Busca un lugar con gente y luz. Si sigues en peligro, llama a la Policía al 105.",
                             "Find a busy, well-lit place. If you're still in danger, call the police at 105."),
                llamada: .policia))
        }
        if incidente == .agresion {
            pasos.append(PasoSeguridad(
                id: "herido", icono: "staroflife.fill",
                titulo: L.t("Si alguien está herido", "If someone is hurt"),
                detalle: L.t("Llama al SAMU al 106 para pedir una ambulancia.",
                             "Call SAMU at 106 for an ambulance."),
                llamada: .samu))
        }
        if incidente == .acoso {
            pasos.append(PasoSeguridad(
                id: "linea100", icono: "phone.fill",
                titulo: L.t("Pide orientación", "Get support"),
                detalle: L.t("La Línea 100 atiende gratis casos de violencia y acoso sexual, las 24 horas.",
                             "Línea 100 offers free 24-hour support for violence and sexual harassment."),
                llamada: .linea100))
        }
        if objetos.contains(.celular) {
            pasos.append(PasoSeguridad(
                id: "celular", icono: "lock.iphone",
                titulo: L.t("Bloquea tu celular", "Block your phone"),
                detalle: L.t("Pide a tu operador bloquear la línea y el equipo (IMEI). Si es un iPhone, márcalo como perdido en icloud.com/find.",
                             "Ask your carrier to block the line and the device (IMEI). If it's an iPhone, mark it as lost at icloud.com/find.")))
        }
        if !objetos.isDisjoint(with: [.billetera, .tarjetas]) {
            pasos.append(PasoSeguridad(
                id: "tarjetas", icono: "creditcard.trianglebadge.exclamationmark",
                titulo: L.t("Bloquea tus tarjetas", "Block your cards"),
                detalle: L.t("Hazlo desde la app o la central telefónica de tu banco.",
                             "Do it from your bank's app or phone line.")))
        }
        if let nombreContacto, personal.contains(incidente) {
            let nombre = nombreContacto.trimmingCharacters(in: .whitespacesAndNewlines)
            pasos.append(PasoSeguridad(
                id: "contacto", icono: "person.fill",
                titulo: nombre.isEmpty
                    ? L.t("Avisa a tu contacto", "Tell your contact")
                    : L.f("Avisa a {0}", "Tell {0}", [nombre]),
                detalle: L.t("Cuéntale dónde estás y cómo te encuentras.",
                             "Tell them where you are and how you're doing."),
                llamada: .contacto))
        }
        if personal.contains(incidente) {
            pasos.append(PasoSeguridad(
                id: "denuncia", icono: "building.columns.fill",
                titulo: L.t("Haz la denuncia", "File a police report"),
                detalle: incidente == .robo
                    ? L.t("Acércate a la comisaría más cercana. La denuncia te servirá para seguros y trámites.",
                          "Go to the nearest police station. You'll need the report for insurance and paperwork.")
                    : L.t("Acércate a la comisaría más cercana; puedes ir con alguien de confianza.",
                          "Go to the nearest police station; you can bring someone you trust.")))
        }
        if objetos.contains(.documentos) {
            pasos.append(PasoSeguridad(
                id: "documentos", icono: "person.text.rectangle",
                titulo: L.t("Recupera tus documentos", "Replace your documents"),
                detalle: L.t("Pide un duplicado del DNI en RENIEC. Si era tu carné de la UTP, avisa en tu campus.",
                             "Request a duplicate ID from RENIEC. If it was your UTP card, let your campus know.")))
        }
        if incidente == .sospechoso {
            pasos.append(PasoSeguridad(
                id: "compania", icono: "person.2.fill",
                titulo: L.t("Busca compañía", "Stay with others"),
                detalle: L.t("Espera el micro cerca de otras personas y guarda el celular mientras esperas.",
                             "Wait for the bus near other people and keep your phone out of sight.")))
        }
        if incidente == .zonaInsegura {
            pasos.append(PasoSeguridad(
                id: "luz", icono: "lightbulb.fill",
                titulo: L.t("Prefiere un paradero con luz", "Choose a well-lit stop"),
                detalle: L.t("De noche, espera en paraderos iluminados y con gente.",
                             "At night, wait at well-lit, busy stops.")))
        }
        return pasos
    }

    /// Texto para compartir el reporte (con un familiar o para la denuncia).
    func textoCompartir(descripcion: String, direccion: String?, fecha: Date) -> String? {
        guard let incidente else { return nil }
        var lineas = [L.t("Reporte de seguridad", "Safety report"),
                      L.f("Qué pasó: {0}", "What happened: {0}", [incidente.titulo])]
        let objetos = objetosReportados
        if !objetos.isEmpty {
            lineas.append(L.f("Se llevaron: {0}", "Taken: {0}",
                              [objetos.map(\.titulo).joined(separator: ", ")]))
        }
        if let lugarDescrito {
            lineas.append(L.f("Lugar: {0}", "Place: {0}", [lugarDescrito]))
        }
        lineas.append(L.f("Cuándo: {0}", "When: {0}", [momento.titulo]))
        if let coordenada {
            let texto = direccion ?? String(format: "%.5f, %.5f", coordenada.latitude, coordenada.longitude)
            lineas.append(L.f("Ubicación: {0}", "Location: {0}", [texto]))
            lineas.append(String(format: "https://maps.apple.com/?ll=%.6f,%.6f", coordenada.latitude, coordenada.longitude))
        }
        let detalle = descripcion.trimmingCharacters(in: .whitespacesAndNewlines)
        if !detalle.isEmpty {
            lineas.append(detalle)
        }
        lineas.append(L.f("Reportado: {0}", "Reported: {0}",
                          [FormatoFecha.fecha(fecha, plantilla: "d MMM jmm")]))
        return lineas.joined(separator: "\n")
    }
}
