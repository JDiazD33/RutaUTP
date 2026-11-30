import SwiftUI

/// La franja deja una muestra del código al entrar. El dedo retira la tinta
/// restante y la capa desaparece cuando se descubre suficiente superficie.
struct LaminaRaspableCupon: View {
    let alDescubrir: () -> Void
    @State private var muestraInicial = false
    @State private var raspado = TrazosDeRaspado()
    @State private var anterior: CGPoint?

    var body: some View {
        GeometryReader { geometria in
            Canvas { contexto, tamano in
                let rect = CGRect(origin: .zero, size: tamano)
                contexto.fill(Path(rect), with: .color(Color(light: "#C7C8C3", dark: "#878984")))
                var rayado = Path()
                for x in stride(from: -tamano.height, to: tamano.width, by: 5) {
                    rayado.move(to: CGPoint(x: x, y: tamano.height))
                    rayado.addLine(to: CGPoint(x: x + tamano.height, y: 0))
                }
                contexto.stroke(rayado, with: .color(.white.opacity(0.28)), lineWidth: 1)
                contexto.blendMode = .destinationOut
                let trazo = raspado.trazo.applying(CGAffineTransform(scaleX: tamano.width, y: tamano.height))
                contexto.stroke(trazo, with: .color(.white),
                                style: StrokeStyle(lineWidth: raspado.radio(en: tamano) * 2,
                                                   lineCap: .round, lineJoin: .round))
            }
            .mask(BordeDeRaspado(avance: muestraInicial ? 0.10 : 0))
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 3)
                .onChanged { gesto in
                    raspado.borrar(desde: anterior ?? gesto.startLocation, hasta: gesto.location,
                                   en: geometria.size)
                    anterior = gesto.location
                    if raspado.suficiente { alDescubrir() }
                }
                .onEnded { _ in anterior = nil })
        }
        .accessibilityHidden(true)
        .onAppear {
            withAnimation(.easeOut(duration: 0.40)) { muestraInicial = true }
        }
    }
}

/// El trazo dibuja el raspado continuo. La cuadrícula mide área nueva y acota
/// los segmentos que retenemos aunque el dedo repase el mismo sitio.
private struct TrazosDeRaspado {
    private let columnas = 32
    private let filas = 12
    private var celdas = Set<Int>()
    private(set) var trazo = Path()

    var suficiente: Bool { celdas.count * 100 >= columnas * filas * 38 }

    func radio(en tamano: CGSize) -> CGFloat { min(27, max(15, tamano.height * 0.20)) }

    mutating func borrar(desde a: CGPoint, hasta b: CGPoint, en tamano: CGSize) {
        guard tamano.width > 0, tamano.height > 0 else { return }
        let radio = radio(en: tamano)
        let dx = b.x - a.x, dy = b.y - a.y
        let longitud2 = max(dx * dx + dy * dy, 0.001)
        let anteriores = celdas.count
        for fila in 0..<filas {
            let y = (CGFloat(fila) + 0.5) * tamano.height / CGFloat(filas)
            guard y >= min(a.y, b.y) - radio, y <= max(a.y, b.y) + radio else { continue }
            for columna in 0..<columnas {
                let x = (CGFloat(columna) + 0.5) * tamano.width / CGFloat(columnas)
                let t = min(1, max(0, ((x - a.x) * dx + (y - a.y) * dy) / longitud2))
                let ex = x - (a.x + t * dx), ey = y - (a.y + t * dy)
                if ex * ex + ey * ey <= radio * radio { celdas.insert(fila * columnas + columna) }
            }
        }
        guard celdas.count > anteriores else { return }
        trazo.move(to: CGPoint(x: a.x / tamano.width, y: a.y / tamano.height))
        trazo.addLine(to: CGPoint(x: b.x / tamano.width, y: b.y / tamano.height))
    }
}

private struct BordeDeRaspado: Shape {
    var avance: CGFloat
    var animatableData: CGFloat {
        get { avance }
        set { avance = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let x = rect.minX - 16 + avance * (rect.width + 32)
        var borde = Path()
        borde.move(to: CGPoint(x: rect.maxX, y: rect.minY))
        borde.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        for fila in 0...16 {
            let diente = CGFloat((fila * 7) % 13)
            borde.addLine(to: CGPoint(x: min(rect.maxX, x + diente),
                                      y: rect.maxY - rect.height * CGFloat(fila) / 16))
        }
        borde.closeSubpath()
        return borde
    }
}

/// Un único impulso al descubrirlo. El boleto vuelve a su tamaño y posición.
struct ReboteDelBoleto: GeometryEffect {
    var avance: CGFloat
    var animatableData: CGFloat {
        get { avance }
        set { avance = newValue }
    }

    func effectValue(size: CGSize) -> ProjectionTransform {
        let t = min(1, avance / 0.58)
        let sacudida = 7 * sin(6 * .pi * t) * (1 - t)
        let escala = 1 + 0.045 * sin(.pi * t)
        return ProjectionTransform(CGAffineTransform(translationX: size.width / 2 + sacudida, y: size.height / 2)
            .scaledBy(x: escala, y: escala)
            .translatedBy(x: -size.width / 2, y: -size.height / 2))
    }
}

/// Dos ráfagas de papel salen a los lados del código. Comparten el progreso
/// del boleto para detener el dibujo al terminar la celebración.
struct ConfetiCupon: View, Animatable {
    var avance: CGFloat
    let acento: Color
    var animatableData: CGFloat {
        get { avance }
        set { avance = newValue }
    }

    var body: some View {
        Canvas { contexto, tamano in
            guard avance > 0, avance < 1 else { return }
            let tintas: [Color] = [acento, .appAccent, .orange, .mint]
            for i in 0..<48 {
                // Una segunda tanda despega cuando la primera ya está en el aire.
                let retraso: CGFloat = i.isMultiple(of: 3) ? 0.20 : 0
                guard avance > retraso else { continue }
                let vuelo = (avance - retraso) / (1 - retraso)
                let lado: CGFloat = i.isMultiple(of: 2) ? 1 : -1
                let alcance = CGFloat(25 + (i * 17) % 70) / 100
                let altura = CGFloat(76 + (i * 23) % 64)
                let x = (lado > 0 ? 0 : tamano.width) + lado * tamano.width * alcance * vuelo
                let y = tamano.height * 0.65 - altura * sin(.pi * vuelo) + 42 * vuelo * vuelo
                var papel = contexto
                papel.opacity = min(1, Double(1 - vuelo) * 4)
                papel.translateBy(x: x, y: y)
                papel.rotate(by: .degrees(Double(i * 29) + Double(vuelo * lado) * 210))
                papel.fill(Path(roundedRect: CGRect(x: -2, y: -4, width: 4, height: 8),
                                cornerRadius: 1), with: .color(tintas[i % tintas.count]))
            }
        }
    }
}
