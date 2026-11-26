//
//  CuponTicket.swift
//  RutaUTP
//
//  Cupón de los negocios en ruta con forma de ticket: cuerpo con la oferta,
//  perforación con muescas laterales y talón con el código. Lo comparten la
//  ficha del local (demo de seguimiento) y «Mis cupones» en Perfil.
//
//  Cada categoría tiene su paleta, como un pase de Wallet: fondo teñido y
//  tinta propia en claro y en oscuro, en lugar de superficies blancas o grises.
//  Todas las combinaciones de texto superan 4.5:1.
//

import SwiftUI
import UIKit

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

    private init(superficie: (String, String), fondo: (String, String), talon: (String, String),
                 borde: (String, String), tinta: (String, String), texto: (String, String),
                 relleno: (String, String), sobreRelleno: (String, String)) {
        self.superficie = Color(light: superficie.0, dark: superficie.1)
        self.fondo = Color(light: fondo.0, dark: fondo.1)
        self.talon = Color(light: talon.0, dark: talon.1)
        self.borde = Color(light: borde.0, dark: borde.1)
        self.tinta = Color(light: tinta.0, dark: tinta.1)
        self.texto = Color(light: texto.0, dark: texto.1)
        self.relleno = Color(light: relleno.0, dark: relleno.1)
        self.sobreRelleno = Color(light: sobreRelleno.0, dark: sobreRelleno.1)
    }

    static let naranja = PaletaCupon(
        superficie: ("#FDF8F4", "#1C150F"), fondo: ("#FCEEE3", "#2D1F13"), talon: ("#F8DFCC", "#3E2B1B"),
        borde: ("#D5AF90", "#71543D"), tinta: ("#84410B", "#F9BC8B"), texto: ("#533E2D", "#E2D8CF"),
        relleno: ("#9C4D0D", "#F4B27B"), sobreRelleno: ("#FFFFFF", "#2D1A0B"))
    static let rojo = PaletaCupon(
        superficie: ("#FDF5F5", "#1C1110"), fondo: ("#FBE7E5", "#2B1614"), talon: ("#F5D1CE", "#3D1F1D"),
        borde: ("#D19994", "#6E433F"), tinta: ("#831B11", "#F39890"), texto: ("#51312F", "#E1D2D0"),
        relleno: ("#9E2015", "#EE8A81"), sobreRelleno: ("#FFFFFF", "#2B0F0D"))
    static let cafe = PaletaCupon(
        superficie: ("#FBF8F7", "#191513"), fondo: ("#F5EFEA", "#261F1A"), talon: ("#ECE0D8", "#352B25"),
        borde: ("#C2AFA3", "#62544B"), tinta: ("#66442E", "#DBBDA9"), texto: ("#483E37", "#DDD8D4"),
        relleno: ("#7B5237", "#D3B29C"), sobreRelleno: ("#FFFFFF", "#241B14"))
    static let ambar = PaletaCupon(
        superficie: ("#FDFBF4", "#1C180F"), fondo: ("#FCF5E3", "#2D2513"), talon: ("#F8EBCC", "#3E341B"),
        borde: ("#D5C190", "#71623D"), tinta: ("#715409", "#F9DA8B"), texto: ("#53482D", "#E2DDCF"),
        relleno: ("#84620B", "#F4D27B"), sobreRelleno: ("#FFFFFF", "#2D230B"))
    static let indigo = PaletaCupon(
        superficie: ("#F5F6FC", "#11111B"), fondo: ("#E7E8F9", "#161829"), talon: ("#D1D3F2", "#1F213A"),
        borde: ("#999CCC", "#43466A"), tinta: ("#1B2179", "#989EEB"), texto: ("#31334E", "#D2D3E0"),
        relleno: ("#202892", "#8A90E5"), sobreRelleno: ("#FFFFFF", "#0F1129"))
    static let turquesa = PaletaCupon(
        superficie: ("#F5FCFD", "#101A1C"), fondo: ("#E5F8FB", "#14282B"), talon: ("#CEF0F5", "#1D383D"),
        borde: ("#94C9D1", "#3F686E"), tinta: ("#0F6471", "#90E6F3"), texto: ("#2F4C51", "#D0DFE1"),
        relleno: ("#106B7A", "#81E0EE"), sobreRelleno: ("#FFFFFF", "#0D272B"))
    static let verde = PaletaCupon(
        superficie: ("#F7FBF6", "#131A12"), fondo: ("#EBF7E8", "#1B2818"), talon: ("#D9EFD4", "#253722"),
        borde: ("#A5C79E", "#4C6647"), tinta: ("#2C6420", "#ACE3A1"), texto: ("#384B34", "#D5DED3"),
        relleno: ("#317024", "#9FDC93"), sobreRelleno: ("#FFFFFF", "#152612"))
    /// Cupón vencido: sin color de categoría, para no invitar a usarlo.
    static let vencido = PaletaCupon(
        superficie: ("#F8F9F9", "#151616"), fondo: ("#EFF0F1", "#1F2021"), talon: ("#E0E2E3", "#2B2D2E"),
        borde: ("#B0B2B5", "#555759"), tinta: ("#454A4F", "#BDC2C6"), texto: ("#3E4041", "#D8D9DA"),
        relleno: ("#53595F", "#B3B8BC"), sobreRelleno: ("#FFFFFF", "#1B1C1D"))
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
struct EstructuraCupon<Superior: View, Inferior: View>: View {
    let fondoSuperior: Color
    let fondoInferior: Color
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
    private var borde: Color { contraste == .increased ? paleta.tinta : paleta.borde }

    var body: some View {
        EstructuraCupon(fondoSuperior: paleta.fondo, fondoInferior: paleta.talon, borde: borde) {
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
                HStack(spacing: 8) {
                    Label(L.t("Cupón", "Coupon"), systemImage: "ticket.fill")
                        .font(.caption.weight(.bold))
                        .textCase(.uppercase)
                        .appTracking(AppTracking.wideLabel)
                        .foregroundStyle(paleta.tinta)
                    Spacer(minLength: 4)
                    if !cupon.vigente {
                        Text(L.t("Vencido", "Expired"))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(paleta.texto)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(paleta.talon))
                    }
                }
                Text(cupon.detalle.texto)
                    .font(.title3.weight(.bold))
                    .foregroundStyle(paleta.tinta)
                    .fixedSize(horizontal: false, vertical: true)
                Text(cupon.condiciones.texto)
                    .font(.footnote)
                    .foregroundStyle(paleta.texto)
                    .lineSpacing(1)
                    .fixedSize(horizontal: false, vertical: true)
            }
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
            NegocioIcono(categoria: negocio.categoria, size: 22)
                .foregroundStyle(paleta.tinta)
                .frame(width: 44, height: 44)
                .background(paleta.talon, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(negocio.nombre)
                    .font(.headline)
                    .foregroundStyle(Color.onSurface)
                    .lineLimit(2)
                Text(negocio.categoria.etiqueta)
                    .font(.caption)
                    .foregroundStyle(paleta.texto)
            }
            Spacer(minLength: 0)
            if conFlecha {
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(paleta.texto)
                    .accessibilityHidden(true)
            }
        }
        .contentShape(Rectangle())
    }

    // MARK: Talón

    private var talon: some View {
        VStack(alignment: .leading, spacing: 12) {
            botonCodigo
            if let vigencia = textoVigencia {
                Label(vigencia, systemImage: cupon.vigente ? "calendar" : "clock.badge.exclamationmark")
                    .font(.caption)
                    .foregroundStyle(paleta.texto)
                    .fixedSize(horizontal: false, vertical: true)
            }
            acciones()
        }
    }

    private var botonCodigo: some View {
        Button {
            UIPasteboard.general.string = cupon.codigo
            AppHaptics.impact(.light)
            copiado = true
            alCopiar?()
            if voiceOverOn { AccesibilidadIdioma.anunciar(L.t("Código copiado", "Code copied")) }
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(copiado ? L.t("Código copiado", "Code copied") : L.t("Código", "Code"))
                        .font(.caption)
                        .foregroundStyle(paleta.texto)
                    Text(cupon.codigo)
                        .font(.system(.title3, design: .monospaced).weight(.bold))
                        .foregroundStyle(paleta.tinta)
                        .strikethrough(!cupon.vigente)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                if cupon.vigente {
                    Image(systemName: copiado ? "checkmark" : "doc.on.doc")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(paleta.tinta)
                        .contentTransition(.symbolEffect(.replace))
                        .frame(width: 44, height: 44)
                        .background(Circle().fill(paleta.fondo))
                        .accessibilityHidden(true)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!cupon.vigente)
        .accessibilityLabel(L.t("Copiar código del cupón", "Copy coupon code"))
        .accessibilityValue(copiado ? L.t("Copiado", "Copied") : cupon.codigo)
        .accessibilityHint(L.t("Copia el código al portapapeles", "Copies the code to the clipboard"))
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

// MARK: - Distancia a un local

enum FormatoDistancia {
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
