//
//  CuponTicket.swift
//  RutaUTP
//
//  Cupón de los negocios en ruta con forma de ticket: cuerpo con la oferta,
//  perforación con muescas laterales y talón con el código. Lo comparten la
//  ficha del local (demo de seguimiento) y «Mis cupones» en Perfil.
//
//  Cada categoría tiene su paleta. El cuerpo del ticket va en un degradado
//  intenso de su color con texto blanco, como un cupón impreso; el talón es
//  neutro y lleva el código en el acento de la categoría. Todas las
//  combinaciones de texto superan 4.5:1 en claro y en oscuro.
//

import SwiftUI
import UIKit
import CoreImage.CIFilterBuiltins

// MARK: - Paleta del cupón

/// Colores del cupón y de la ficha de su local.
struct PaletaCupon {
    /// Fondo de la ficha del local, apenas teñido.
    let superficie: Color
    /// Cuerpo del ticket.
    let fondo: Color
    /// Talón del ticket: algo más intenso que el cuerpo.
    let talon: Color
    /// Perforación y contornos.
    let borde: Color
    /// Oferta, código, iconos y etiquetas de acento.
    let tinta: Color
    /// Texto secundario: condiciones, horario, vigencia.
    let texto: Color
    /// Botón principal (Guardar, Ver promoción).
    let relleno: Color
    /// Texto sobre `relleno`.
    let sobreRelleno: Color
    /// Degradado intenso del cuerpo del ticket y del botón Guardar. El blanco
    /// supera 4.5:1 sobre los dos extremos, en claro y en oscuro.
    let vivoInicio: Color
    let vivoFin: Color
    /// Código e iconos sobre el talón neutro.
    let acento: Color

    /// Talón del ticket: neutro, para que el código destaque.
    static let talonNeutro = Color(light: "#FFFFFF", dark: "#1C1C1E")

    var degradado: LinearGradient {
        LinearGradient(colors: [vivoInicio, vivoFin], startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    private init(superficie: (String, String), fondo: (String, String), talon: (String, String),
                 borde: (String, String), tinta: (String, String), texto: (String, String),
                 relleno: (String, String), sobreRelleno: (String, String),
                 vivo: (String, String), acento: (String, String)) {
        self.superficie = Color(light: superficie.0, dark: superficie.1)
        self.fondo = Color(light: fondo.0, dark: fondo.1)
        self.talon = Color(light: talon.0, dark: talon.1)
        self.borde = Color(light: borde.0, dark: borde.1)
        self.tinta = Color(light: tinta.0, dark: tinta.1)
        self.texto = Color(light: texto.0, dark: texto.1)
        self.relleno = Color(light: relleno.0, dark: relleno.1)
        self.sobreRelleno = Color(light: sobreRelleno.0, dark: sobreRelleno.1)
        self.vivoInicio = Color(hex: vivo.0)
        self.vivoFin = Color(hex: vivo.1)
        self.acento = Color(light: acento.0, dark: acento.1)
    }

    static let naranja = PaletaCupon(
        superficie: ("#FDF8F4", "#1C150F"), fondo: ("#FCEEE3", "#2D1F13"), talon: ("#F8DFCC", "#3E2B1B"),
        borde: ("#D5AF90", "#71543D"), tinta: ("#84410B", "#F9BC8B"), texto: ("#533E2D", "#E2D8CF"),
        relleno: ("#9C4D0D", "#F4B27B"), sobreRelleno: ("#FFFFFF", "#2D1A0B"),
        vivo: ("#C2410C", "#9A3412"), acento: ("#C2410C", "#FDBA74"))
    static let rojo = PaletaCupon(
        superficie: ("#FDF5F5", "#1C1110"), fondo: ("#FBE7E5", "#2B1614"), talon: ("#F5D1CE", "#3D1F1D"),
        borde: ("#D19994", "#6E433F"), tinta: ("#831B11", "#F39890"), texto: ("#51312F", "#E1D2D0"),
        relleno: ("#9E2015", "#EE8A81"), sobreRelleno: ("#FFFFFF", "#2B0F0D"),
        vivo: ("#B91C1C", "#991B1B"), acento: ("#B91C1C", "#FCA5A5"))
    static let cafe = PaletaCupon(
        superficie: ("#FBF8F7", "#191513"), fondo: ("#F5EFEA", "#261F1A"), talon: ("#ECE0D8", "#352B25"),
        borde: ("#C2AFA3", "#62544B"), tinta: ("#66442E", "#DBBDA9"), texto: ("#483E37", "#DDD8D4"),
        relleno: ("#7B5237", "#D3B29C"), sobreRelleno: ("#FFFFFF", "#241B14"),
        vivo: ("#92400E", "#78350F"), acento: ("#92400E", "#FCD34D"))
    static let ambar = PaletaCupon(
        superficie: ("#FDFBF4", "#1C180F"), fondo: ("#FCF5E3", "#2D2513"), talon: ("#F8EBCC", "#3E341B"),
        borde: ("#D5C190", "#71623D"), tinta: ("#715409", "#F9DA8B"), texto: ("#53482D", "#E2DDCF"),
        relleno: ("#84620B", "#F4D27B"), sobreRelleno: ("#FFFFFF", "#2D230B"),
        vivo: ("#A16207", "#854D0E"), acento: ("#A16207", "#FDE047"))
    static let indigo = PaletaCupon(
        superficie: ("#F5F6FC", "#11111B"), fondo: ("#E7E8F9", "#161829"), talon: ("#D1D3F2", "#1F213A"),
        borde: ("#999CCC", "#43466A"), tinta: ("#1B2179", "#989EEB"), texto: ("#31334E", "#D2D3E0"),
        relleno: ("#202892", "#8A90E5"), sobreRelleno: ("#FFFFFF", "#0F1129"),
        vivo: ("#4338CA", "#3730A3"), acento: ("#4338CA", "#A5B4FC"))
    static let turquesa = PaletaCupon(
        superficie: ("#F5FCFD", "#101A1C"), fondo: ("#E5F8FB", "#14282B"), talon: ("#CEF0F5", "#1D383D"),
        borde: ("#94C9D1", "#3F686E"), tinta: ("#0F6471", "#90E6F3"), texto: ("#2F4C51", "#D0DFE1"),
        relleno: ("#106B7A", "#81E0EE"), sobreRelleno: ("#FFFFFF", "#0D272B"),
        vivo: ("#0F766E", "#115E59"), acento: ("#0F766E", "#5EEAD4"))
    static let verde = PaletaCupon(
        superficie: ("#F7FBF6", "#131A12"), fondo: ("#EBF7E8", "#1B2818"), talon: ("#D9EFD4", "#253722"),
        borde: ("#A5C79E", "#4C6647"), tinta: ("#2C6420", "#ACE3A1"), texto: ("#384B34", "#D5DED3"),
        relleno: ("#317024", "#9FDC93"), sobreRelleno: ("#FFFFFF", "#152612"),
        vivo: ("#15803D", "#166534"), acento: ("#15803D", "#86EFAC"))
    /// Cupón vencido: sin color de categoría, para no invitar a usarlo.
    static let vencido = PaletaCupon(
        superficie: ("#F8F9F9", "#151616"), fondo: ("#EFF0F1", "#1F2021"), talon: ("#E0E2E3", "#2B2D2E"),
        borde: ("#B0B2B5", "#555759"), tinta: ("#454A4F", "#BDC2C6"), texto: ("#3E4041", "#D8D9DA"),
        relleno: ("#53595F", "#B3B8BC"), sobreRelleno: ("#FFFFFF", "#1B1C1D"),
        vivo: ("#52525B", "#3F3F46"), acento: ("#52525B", "#D4D4D8"))
}

extension CategoriaNegocio {
    /// Comida de la categoría: el dibujo de las burbujas y de la ficha.
    var emoji: String {
        switch self {
        case .polleria:    return "🍗"
        case .menu:        return "🍲"
        case .cafeteria:   return "☕️"
        case .chifa:       return "🥡"
        case .salchipapas: return "🍟"
        case .panaderia:   return "🥐"
        case .heladeria:   return "🍦"
        case .jugueria:    return "🥤"
        case .pizza:       return "🍕"
        case .burger:      return "🍔"
        case .cevicheria:  return "🐟"
        case .empanadas:   return "🥟"
        }
    }
}

extension CategoriaNegocio {
    /// Misma familia de color que `color`, en tonos legibles para texto.
    var paletaCupon: PaletaCupon {
        switch self {
        case .polleria, .burger, .pizza:   return .naranja
        case .menu, .cevicheria:           return .rojo
        case .cafeteria, .panaderia:       return .cafe
        case .chifa:                       return .ambar
        case .salchipapas, .empanadas:     return .indigo
        case .heladeria:                   return .turquesa
        case .jugueria:                    return .verde
        }
    }
}

extension Negocio {
    /// Paleta del local; un cupón vencido se muestra sin color de categoría.
    var paletaCupon: PaletaCupon {
        cupon?.vigente == false ? .vencido : categoria.paletaCupon
    }
}

// MARK: - Forma del ticket

/// Mitad de un cupón: esquinas exteriores redondeadas y muescas cóncavas en el
/// borde que comparte con la otra mitad. Al apilar las dos mitades, las muescas
/// forman los recortes laterales del ticket sin medir la altura del contenido,
/// que cambia con Dynamic Type.
struct MitadCupon: Shape {
    enum Muescas { case arriba, abajo }

    static let radioMuesca: CGFloat = 10
    static let radioEsquina: CGFloat = 18

    let muescas: Muescas
    /// true deja abierto el borde de unión: así el contorno no tapa la perforación.
    var soloContorno = false

    func path(in rect: CGRect) -> Path {
        let n = min(Self.radioMuesca, rect.height / 2, rect.width / 4)
        let r = max(0, min(Self.radioEsquina, rect.height - n, rect.width / 2 - n))
        var p = Path()
        // En el sistema de SwiftUI (y hacia abajo), clockwise: false avanza en
        // ángulo creciente y clockwise: true en ángulo decreciente.
        switch muescas {
        case .abajo:
            p.move(to: CGPoint(x: rect.minX + n, y: rect.maxY))
            p.addArc(center: CGPoint(x: rect.minX, y: rect.maxY), radius: n,
                     startAngle: .degrees(0), endAngle: .degrees(-90), clockwise: true)
            p.addLine(to: CGPoint(x: rect.minX, y: rect.minY + r))
            p.addArc(center: CGPoint(x: rect.minX + r, y: rect.minY + r), radius: r,
                     startAngle: .degrees(180), endAngle: .degrees(270), clockwise: false)
            p.addLine(to: CGPoint(x: rect.maxX - r, y: rect.minY))
            p.addArc(center: CGPoint(x: rect.maxX - r, y: rect.minY + r), radius: r,
                     startAngle: .degrees(270), endAngle: .degrees(360), clockwise: false)
            p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - n))
            p.addArc(center: CGPoint(x: rect.maxX, y: rect.maxY), radius: n,
                     startAngle: .degrees(270), endAngle: .degrees(180), clockwise: true)
        case .arriba:
            p.move(to: CGPoint(x: rect.maxX - n, y: rect.minY))
            p.addArc(center: CGPoint(x: rect.maxX, y: rect.minY), radius: n,
                     startAngle: .degrees(180), endAngle: .degrees(90), clockwise: true)
            p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - r))
            p.addArc(center: CGPoint(x: rect.maxX - r, y: rect.maxY - r), radius: r,
                     startAngle: .degrees(0), endAngle: .degrees(90), clockwise: false)
            p.addLine(to: CGPoint(x: rect.minX + r, y: rect.maxY))
            p.addArc(center: CGPoint(x: rect.minX + r, y: rect.maxY - r), radius: r,
                     startAngle: .degrees(90), endAngle: .degrees(180), clockwise: false)
            p.addLine(to: CGPoint(x: rect.minX, y: rect.minY + n))
            p.addArc(center: CGPoint(x: rect.minX, y: rect.minY), radius: n,
                     startAngle: .degrees(90), endAngle: .degrees(0), clockwise: true)
        }
        if !soloContorno { p.closeSubpath() }
        return p
    }
}

/// Línea horizontal centrada; con trazo discontinuo dibuja la perforación.
struct LineaPerforada: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.midY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        return p
    }
}

/// Las dos mitades del ticket con su perforación. El contenido decide la altura.
struct EstructuraCupon<Superior: View, Inferior: View, FondoSuperior: ShapeStyle, FondoInferior: ShapeStyle>: View {
    let fondoSuperior: FondoSuperior
    let fondoInferior: FondoInferior
    let borde: Color
    /// Contorno discontinuo: el hueco de un cupón que todavía no existe.
    var contornoDiscontinuo = false
    @ViewBuilder let superior: Superior
    @ViewBuilder let inferior: Inferior

    var body: some View {
        let trazo = StrokeStyle(lineWidth: 1, dash: contornoDiscontinuo ? [4, 4] : [])
        VStack(spacing: 0) {
            superior
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(MitadCupon(muescas: .abajo).fill(fondoSuperior))
                .overlay(MitadCupon(muescas: .abajo, soloContorno: true).stroke(borde, style: trazo))
            inferior
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(MitadCupon(muescas: .arriba).fill(fondoInferior))
                .overlay(MitadCupon(muescas: .arriba, soloContorno: true).stroke(borde, style: trazo))
                .overlay(alignment: .top) {
                    LineaPerforada()
                        .stroke(borde, style: StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [5, 6]))
                        .frame(height: 1.5)
                        .padding(.horizontal, MitadCupon.radioMuesca + 6)
                        .accessibilityHidden(true)
                }
        }
    }
}

// MARK: - Cupón

/// Ticket del cupón: oferta y condiciones arriba; código, vigencia y acciones
/// en el talón. `acciones` recibe los botones propios de cada pantalla.
struct CuponTicket<Acciones: View>: View {
    let negocio: Negocio
    let cupon: CuponNegocio
    /// Perfil muestra el local en la cabecera; la ficha del local ya lo tiene arriba.
    var mostrarNegocio = false
    /// Con valor, la cabecera del local abre la promoción.
    var alAbrir: (() -> Void)? = nil
    var alCopiar: (() -> Void)? = nil
    @ViewBuilder var acciones: () -> Acciones

    @Environment(\.colorSchemeContrast) private var contraste
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverOn
    @State private var copiado = false

    private var paleta: PaletaCupon { negocio.paletaCupon }
    private var borde: Color { contraste == .increased ? paleta.acento : Color.outlineVariant.opacity(0.6) }

    var body: some View {
        EstructuraCupon(fondoSuperior: paleta.degradado, fondoInferior: PaletaCupon.talonNeutro, borde: borde) {
            superior
                .padding(.horizontal, 16)
                .padding(.top, 16)
                .padding(.bottom, 14)
        } inferior: {
            talon
                .padding(.horizontal, 16)
                .padding(.top, 14)
                .padding(.bottom, 16)
        }
        .accessibilityElement(children: .contain)
        .task(id: copiado) {
            guard copiado else { return }
            try? await Task.sleep(for: .seconds(1.6))
            copiado = false
        }
    }

    // MARK: Cuerpo

    private var superior: some View {
        VStack(alignment: .leading, spacing: 10) {
            if mostrarNegocio { cabeceraNegocio }
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .top, spacing: 8) {
                    Label(L.t("Cupón", "Coupon"), systemImage: "ticket.fill")
                        .font(.caption.weight(.bold))
                        .textCase(.uppercase)
                        .appTracking(AppTracking.wideLabel)
                    Spacer(minLength: 4)
                    if !cupon.vigente {
                        Text(L.t("Vencido", "Expired"))
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(.white.opacity(0.22)))
                    } else if let fecha = fechaCorta {
                        // Como un pase de Wallet: la vigencia, en la cabecera.
                        VStack(alignment: .trailing, spacing: 0) {
                            Text(L.t("Válido hasta", "Valid until"))
                                .font(.caption2.weight(.bold))
                                .textCase(.uppercase)
                            Text(fecha)
                                .font(.subheadline.weight(.bold))
                        }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(L.f("Válido hasta {0}", "Valid until {0}", [fecha]))
                    }
                }
                // Lo primero es el ahorro, en grande.
                Text(cupon.detalle.texto)
                    .font(.system(.title2, design: .rounded).weight(.heavy))
                    .fixedSize(horizontal: false, vertical: true)
                // Una sola línea de condiciones: la ficha no debe leerse como un contrato.
                Text(cupon.condiciones.texto)
                    .font(.footnote.weight(.medium))
                    .lineLimit(2)
            }
            .foregroundStyle(.white)
            .accessibilityElement(children: .combine)
        }
    }

    @ViewBuilder
    private var cabeceraNegocio: some View {
        if let alAbrir {
            Button(action: alAbrir) { contenidoCabecera(conFlecha: true) }
                .buttonStyle(.plain)
                .accessibilityHint(L.t("Abre la promoción", "Opens the offer"))
        } else {
            contenidoCabecera(conFlecha: false)
        }
    }

    private func contenidoCabecera(conFlecha: Bool) -> some View {
        HStack(spacing: 10) {
            Text(negocio.categoria.emoji)
                .font(.title3)
                .frame(width: 44, height: 44)
                .background(.white.opacity(0.2), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(negocio.nombre)
                    .font(.headline)
                    .lineLimit(2)
                Text(negocio.categoria.etiqueta)
                    .font(.caption.weight(.medium))
            }
            Spacer(minLength: 0)
            if conFlecha {
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .accessibilityHidden(true)
            }
        }
        .foregroundStyle(.white)
        .contentShape(Rectangle())
    }

    // MARK: Talón

    private var talon: some View {
        VStack(alignment: .leading, spacing: 12) {
            codigoDeBarras
            HStack(spacing: 12) {
                // Cómo se canjea, dicho en el propio cupón.
                Text(cupon.vigente ? L.t("Muestra este código al pagar", "Show this code when you pay")
                                   : (textoVigencia ?? L.t("Vencido", "Expired")))
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(Color.onSurfaceVariant)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if cupon.vigente { botonCopiar }
            }
            acciones()
        }
    }

    /// El código como lo leería la caja, con el texto debajo para dictarlo o
    /// escribirlo. Siempre sobre blanco, también en modo oscuro.
    private var codigoDeBarras: some View {
        VStack(spacing: 6) {
            if let barras = CodigoBarrasCupon.imagen(cupon.codigo) {
                Image(uiImage: barras)
                    .interpolation(.none)
                    .resizable()
                    .frame(height: 52)
                    .accessibilityHidden(true)
            }
            Text(cupon.codigo)
                .font(.system(.headline, design: .monospaced).weight(.bold))
                .appTracking(2)
                .strikethrough(!cupon.vigente)
                .foregroundStyle(Color(hex: "#1F2937"))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color.black.opacity(0.08), lineWidth: 1))
        .opacity(cupon.vigente ? 1 : 0.45)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L.t("Código", "Code"))
        .accessibilityValue(cupon.codigo)
    }

    private var botonCopiar: some View {
        Button {
            UIPasteboard.general.string = cupon.codigo
            AppHaptics.impact(.light)
            copiado = true
            alCopiar?()
            if voiceOverOn { AccesibilidadIdioma.anunciar(L.t("Código copiado", "Code copied")) }
        } label: {
            Label(copiado ? L.t("Copiado", "Copied") : L.t("Copiar", "Copy"),
                  systemImage: copiado ? "checkmark" : "doc.on.doc")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(paleta.acento)
                .contentTransition(.symbolEffect(.replace))
                .padding(.horizontal, 14)
                .frame(minHeight: 44)
                .background(Capsule().fill(paleta.acento.opacity(0.12)))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L.t("Copiar código del cupón", "Copy coupon code"))
        .accessibilityValue(copiado ? L.t("Copiado", "Copied") : cupon.codigo)
        .accessibilityHint(L.t("Copia el código al portapapeles", "Copies the code to the clipboard"))
    }

    /// «31 dic» este año; «31 ene 2027» si vence el próximo.
    private var fechaCorta: String? {
        guard let fecha = cupon.fechaVencimiento else { return nil }
        let esteAnio = Calendar.current.isDate(fecha, equalTo: Date(), toGranularity: .year)
        return FormatoFecha.formateador(patron: esteAnio ? "d MMM" : "d MMM yyyy", locale: FormatoFecha.localeActivo)
            .string(from: fecha)
    }

    /// «Válido hasta 31 dic 2026» o «Venció el 31 dic 2026» en el idioma activo.
    private var textoVigencia: String? {
        guard let fecha = cupon.fechaVencimiento else { return nil }
        let texto = FormatoFecha.formateador(patron: "d MMM yyyy", locale: FormatoFecha.localeActivo)
            .string(from: fecha)
        return cupon.vigente
            ? L.f("Válido hasta {0}", "Valid until {0}", [texto])
            : L.f("Venció el {0}", "Expired on {0}", [texto])
    }
}

extension CuponTicket where Acciones == EmptyView {
    init(negocio: Negocio, cupon: CuponNegocio, mostrarNegocio: Bool = false,
         alAbrir: (() -> Void)? = nil, alCopiar: (() -> Void)? = nil) {
        self.init(negocio: negocio, cupon: cupon, mostrarNegocio: mostrarNegocio,
                  alAbrir: alAbrir, alCopiar: alCopiar) { EmptyView() }
    }
}

// MARK: - Código de barras del cupón

/// Código de barras Code 128 del cupón, como lo leería la caja del local.
/// Se genera una vez por código y se guarda en memoria.
enum CodigoBarrasCupon {
    private static let contexto = CIContext()
    private static let cache = NSCache<NSString, UIImage>()

    static func imagen(_ codigo: String) -> UIImage? {
        if let guardada = cache.object(forKey: codigo as NSString) { return guardada }
        let filtro = CIFilter.code128BarcodeGenerator()
        filtro.message = Data(codigo.utf8)
        filtro.quietSpace = 0
        filtro.barcodeHeight = 32
        guard let salida = filtro.outputImage,
              let cg = contexto.createCGImage(salida, from: salida.extent) else { return nil }
        let imagen = UIImage(cgImage: cg)
        cache.setObject(imagen, forKey: codigo as NSString)
        return imagen
    }
}

// MARK: - Vidrio y patrón de las portadas

extension View {
    /// Liquid Glass desde iOS 26; antes, el tinte sólido o un material.
    /// Para chips y controles sobre las portadas de las fichas.
    @ViewBuilder
    func vidrio<Forma: Shape>(en forma: Forma, tinte: Color? = nil, interactivo: Bool = false) -> some View {
        if #available(iOS 26.0, *) {
            glassEffect(interactivo ? Glass.regular.tint(tinte).interactive() : Glass.regular.tint(tinte), in: forma)
        } else if let tinte {
            background(tinte, in: forma)
        } else {
            background(.ultraThinMaterial, in: forma)
        }
    }
}

/// La comida de la categoría repartida por la portada, como un papel de
/// envolver. Decorativa: VoiceOver no la lee.
struct PatronComida: View {
    let emoji: String
    private static let posiciones: [(x: CGFloat, y: CGFloat, tamano: CGFloat, giro: Double)] = [
        (0.06, 0.22, 22, -18), (0.20, 0.74, 18, 12), (0.34, 0.30, 16, 24), (0.48, 0.86, 20, -10),
        (0.60, 0.16, 15, 8), (0.74, 0.60, 18, -22), (0.90, 0.24, 16, 16), (0.12, 1.0, 14, 30)]

    var body: some View {
        GeometryReader { geometria in
            ForEach(Array(Self.posiciones.enumerated()), id: \.offset) { _, punto in
                Text(emoji)
                    .font(.system(size: punto.tamano))
                    .rotationEffect(.degrees(punto.giro))
                    .position(x: geometria.size.width * punto.x, y: geometria.size.height * punto.y)
            }
        }
        .opacity(0.22)
        .accessibilityHidden(true)
    }
}

// MARK: - Distancia a un local

enum FormatoDistancia {
    /// «6 min a pie»: la distancia en línea recta más un 25 % por las calles,
    /// a 80 m por minuto.
    static func aPie(_ metros: Double) -> String {
        let minutos = max(1, Int((metros * 1.25 / 80).rounded(.up)))
        return L.f("{0} min a pie", "{0} min walk", ["\(minutos)"])
    }

    /// «a 240 m» / «a 2,3 km» en el idioma activo.
    static func cercania(_ metros: Double) -> String {
        if metros < 1000 {
            return L.f("a {0} m", "{0} m away", ["\(Int(metros.rounded()))"])
        }
        return L.f("a {0} km", "{0} km away", [FormatoNumero.decimal(metros / 1000)])
    }
}

#if DEBUG
#Preview("Cupón · claro y oscuro") {
    ScrollView {
        VStack(spacing: 24) {
            ForEach([ColorScheme.light, .dark], id: \.self) { esquema in
                CuponTicket(negocio: Negocio.negocioEjemplo, cupon: Negocio.negocioEjemplo.cupon!,
                            mostrarNegocio: true, alAbrir: {})
                    .padding(20)
                    .background(Color.appBackground)
                    .environment(\.colorScheme, esquema)
            }
        }
    }
}
#endif
