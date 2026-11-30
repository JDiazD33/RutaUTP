//
//  CuponTicket.swift
//  RutaUTP
//
//  Cupón de los negocios en ruta con forma de ticket: cuerpo con la oferta,
//  perforación con muescas laterales y talón con el código. Lo comparten la
//  ficha del local (demo de seguimiento) y «Mis cupones» en Perfil.
//
//  El beneficio y la vigencia se imprimen sobre papel neutro. El talón conserva
//  un fondo blanco para la lectura del código de barras.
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
    let acento: Color

    static let papel = Color(light: "#FCFAF5", dark: "#242421")

    private init(superficie: (String, String), fondo: (String, String), talon: (String, String),
                 borde: (String, String), tinta: (String, String), texto: (String, String),
                 relleno: (String, String), sobreRelleno: (String, String),
                 acento: (String, String)) {
        self.superficie = Color(light: superficie.0, dark: superficie.1)
        self.fondo = Color(light: fondo.0, dark: fondo.1)
        self.talon = Color(light: talon.0, dark: talon.1)
        self.borde = Color(light: borde.0, dark: borde.1)
        self.tinta = Color(light: tinta.0, dark: tinta.1)
        self.texto = Color(light: texto.0, dark: texto.1)
        self.relleno = Color(light: relleno.0, dark: relleno.1)
        self.sobreRelleno = Color(light: sobreRelleno.0, dark: sobreRelleno.1)
        self.acento = Color(light: acento.0, dark: acento.1)
    }

    static let naranja = PaletaCupon(
        superficie: ("#FDF8F4", "#1C150F"), fondo: ("#FCEEE3", "#2D1F13"), talon: ("#F8DFCC", "#3E2B1B"),
        borde: ("#D5AF90", "#71543D"), tinta: ("#84410B", "#F9BC8B"), texto: ("#533E2D", "#E2D8CF"),
        relleno: ("#9C4D0D", "#F4B27B"), sobreRelleno: ("#FFFFFF", "#2D1A0B"),
        acento: ("#C2410C", "#FDBA74"))
    static let rojo = PaletaCupon(
        superficie: ("#FDF5F5", "#1C1110"), fondo: ("#FBE7E5", "#2B1614"), talon: ("#F5D1CE", "#3D1F1D"),
        borde: ("#D19994", "#6E433F"), tinta: ("#831B11", "#F39890"), texto: ("#51312F", "#E1D2D0"),
        relleno: ("#9E2015", "#EE8A81"), sobreRelleno: ("#FFFFFF", "#2B0F0D"),
        acento: ("#B91C1C", "#FCA5A5"))
    static let cafe = PaletaCupon(
        superficie: ("#FBF8F7", "#191513"), fondo: ("#F5EFEA", "#261F1A"), talon: ("#ECE0D8", "#352B25"),
        borde: ("#C2AFA3", "#62544B"), tinta: ("#66442E", "#DBBDA9"), texto: ("#483E37", "#DDD8D4"),
        relleno: ("#7B5237", "#D3B29C"), sobreRelleno: ("#FFFFFF", "#241B14"),
        acento: ("#92400E", "#FCD34D"))
    static let ambar = PaletaCupon(
        superficie: ("#FDFBF4", "#1C180F"), fondo: ("#FCF5E3", "#2D2513"), talon: ("#F8EBCC", "#3E341B"),
        borde: ("#D5C190", "#71623D"), tinta: ("#715409", "#F9DA8B"), texto: ("#53482D", "#E2DDCF"),
        relleno: ("#84620B", "#F4D27B"), sobreRelleno: ("#FFFFFF", "#2D230B"),
        acento: ("#A16207", "#FDE047"))
    static let indigo = PaletaCupon(
        superficie: ("#F5F6FC", "#11111B"), fondo: ("#E7E8F9", "#161829"), talon: ("#D1D3F2", "#1F213A"),
        borde: ("#999CCC", "#43466A"), tinta: ("#1B2179", "#989EEB"), texto: ("#31334E", "#D2D3E0"),
        relleno: ("#202892", "#8A90E5"), sobreRelleno: ("#FFFFFF", "#0F1129"),
        acento: ("#4338CA", "#A5B4FC"))
    static let turquesa = PaletaCupon(
        superficie: ("#F5FCFD", "#101A1C"), fondo: ("#E5F8FB", "#14282B"), talon: ("#CEF0F5", "#1D383D"),
        borde: ("#94C9D1", "#3F686E"), tinta: ("#0F6471", "#90E6F3"), texto: ("#2F4C51", "#D0DFE1"),
        relleno: ("#106B7A", "#81E0EE"), sobreRelleno: ("#FFFFFF", "#0D272B"),
        acento: ("#0F766E", "#5EEAD4"))
    static let verde = PaletaCupon(
        superficie: ("#F7FBF6", "#131A12"), fondo: ("#EBF7E8", "#1B2818"), talon: ("#D9EFD4", "#253722"),
        borde: ("#A5C79E", "#4C6647"), tinta: ("#2C6420", "#ACE3A1"), texto: ("#384B34", "#D5DED3"),
        relleno: ("#317024", "#9FDC93"), sobreRelleno: ("#FFFFFF", "#152612"),
        acento: ("#15803D", "#86EFAC"))
    /// Cupón vencido: sin color de categoría, para no invitar a usarlo.
    static let vencido = PaletaCupon(
        superficie: ("#F8F9F9", "#151616"), fondo: ("#EFF0F1", "#1F2021"), talon: ("#E0E2E3", "#2B2D2E"),
        borde: ("#B0B2B5", "#555759"), tinta: ("#454A4F", "#BDC2C6"), texto: ("#3E4041", "#D8D9DA"),
        relleno: ("#53595F", "#B3B8BC"), sobreRelleno: ("#FFFFFF", "#1B1C1D"),
        acento: ("#52525B", "#D4D4D8"))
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
    var alCerrar: (() -> Void)? = nil
    var animarApertura = false
    @ViewBuilder var acciones: () -> Acciones

    @Environment(\.colorSchemeContrast) private var contraste
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverOn
    @State private var copiado = false
    @State private var descubierto = false
    @State private var avanceFiesta: CGFloat = 0

    private var esRaspable: Bool { animarApertura && cupon.vigente }
    private var accesoDirecto: Bool { reduceMotion || voiceOverOn }
    private var cubierto: Bool { esRaspable && !descubierto && !accesoDirecto }

    private var paleta: PaletaCupon { negocio.paletaCupon }
    private var borde: Color { contraste == .increased ? paleta.acento : Color.outlineVariant.opacity(0.6) }

    var body: some View {
        EstructuraCupon(fondoSuperior: PaletaCupon.papel, fondoInferior: PaletaCupon.papel, borde: borde) {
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
        .modifier(ReboteDelBoleto(avance: accesoDirecto ? 0 : avanceFiesta))
        .accessibilityElement(children: .contain)
        .onChange(of: accesoDirecto, initial: true) { _, directo in
            if directo, esRaspable { descubierto = true }
        }
        .task(id: copiado) {
            guard copiado else { return }
            try? await Task.sleep(for: .seconds(1.6))
            copiado = false
        }
    }

    // MARK: Cuerpo

    private var superior: some View {
        VStack(alignment: .leading, spacing: 12) {
            if mostrarNegocio {
                HStack(alignment: .top, spacing: 6) {
                    if let alAbrir {
                        Button(action: alAbrir) { cabeceraNegocio }
                            .buttonStyle(.plain)
                            .accessibilityHint(L.t("Abre la promoción", "Opens the offer"))
                    } else { cabeceraNegocio }
                    if let alCerrar {
                        Button(action: alCerrar) {
                            Image(systemName: "xmark.circle.fill")
                                .font(.title2)
                                .foregroundStyle(.secondary)
                                .frame(width: 44, height: 44)
                        }
                        .accessibilityLabel(L.t("Cerrar", "Close"))
                    }
                }
            }
            Text(cupon.detalle.texto)
                .font(.system(.title, design: .serif, weight: .semibold))
                .foregroundStyle(.primary)
                .accessibilityAddTraits(.isHeader)
            Label(textoVigencia ?? L.t("Sin vencimiento", "No expiration date"),
                  systemImage: cupon.vigente ? "calendar" : "calendar.badge.exclamationmark")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var cabeceraNegocio: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(negocio.nombre).font(.headline)
            EtiquetasOferta(negocio: negocio).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .contentShape(Rectangle())
    }

    // MARK: Talón

    private var talon: some View {
        VStack(alignment: .leading, spacing: 12) {
            if esRaspable { mensajeDeApertura }
            codigoDeBarras
                .accessibilityHidden(cubierto)
                .overlay {
                    if cubierto {
                        LaminaRaspableCupon(alDescubrir: descubrir)
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                }
                .overlay {
                    if esRaspable, !accesoDirecto {
                        ConfetiCupon(avance: avanceFiesta, acento: paleta.acento)
                            .frame(height: 190)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                }
            if cubierto {
                Button(L.t("Revelar sin raspar", "Reveal without scratching"), action: descubrir)
                    .frame(minHeight: 44)
            } else {
                let instrucciones = textSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                    : AnyLayout(HStackLayout(spacing: 12))
                instrucciones {
                    Text(cupon.vigente ? L.t("Muestra este código al pagar", "Show this code when you pay")
                                       : L.t("Vencido", "Expired"))
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(Color.onSurfaceVariant)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if cupon.vigente { botonCopiar }
                }
                acciones()
            }
            if !cupon.condiciones.texto.isEmpty {
                Divider()
                VStack(alignment: .leading, spacing: 4) {
                    Text(L.t("Condiciones", "Terms")).font(.subheadline.weight(.semibold))
                    Text(cupon.condiciones.texto).font(.footnote).foregroundStyle(.secondary)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var mensajeDeApertura: some View {
        HStack(alignment: .top, spacing: 10) {
            NegocioIcono(categoria: negocio.categoria, size: 22)
                .foregroundStyle(paleta.acento)
            VStack(alignment: .leading, spacing: 3) {
                Text(cubierto ? L.t("Raspa para descubrir tu cupón", "Scratch to reveal your coupon")
                              : L.t("¡Felicidades!", "Congratulations!"))
                    .font(.headline)
                if !cubierto {
                    Text(felicitacion)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }

    private var felicitacion: String {
        let empresa = TematicaEmpresaStore.shared.seleccion
        return empresa == .utp
            ? L.t("Ganaste un cupón demo para estudiantes de la UTP.", "You won a demo coupon for UTP students.")
            : L.f("Ganaste un cupón demo para el equipo de {0}.", "You won a demo coupon for the {0} team.", [empresa.nombre])
    }

    private func descubrir() {
        guard cubierto else { return }
        descubierto = true
        AppHaptics.success()
        if !accesoDirecto {
            withAnimation(.linear(duration: 0.95)) { avanceFiesta = 1 }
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
        .background(Color.white, in: RoundedRectangle(cornerRadius: 10))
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
                .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace))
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
