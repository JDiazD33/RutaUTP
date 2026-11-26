import SwiftUI
import RealityKit
import Combine
import simd

struct VisorTransporte3D: UIViewRepresentable {
    let tipo: TipoTransporte3D
    let variante: VarianteTransporte3D
    let color: UIColor
    let intento: Int
    let orden: OrdenTransporte3D?
    let identificacion: IdentificacionRuta3D?
    @Binding var estado: EstadoTransporte3D

    @MainActor
    final class Coordinator {
        var estado: Binding<EstadoTransporte3D>
        var generacion: UUID?

        init(estado: Binding<EstadoTransporte3D>) { self.estado = estado }

        @discardableResult
        func publicar(_ nuevo: EstadoTransporte3D, generacion: UUID) -> Task<Void, Never> {
            // SwiftUI no debe mutarse dentro de updateUIView. Al entregar el
            // aviso diferido, comprobar de nuevo que aun pertenece a esta carga.
            Task { @MainActor [weak self] in
                guard let self, self.generacion == generacion else { return }
                self.estado.wrappedValue = nuevo
            }
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(estado: $estado) }

    func makeUIView(context: Context) -> VistaTransporte3D {
        // Reutiliza la vista de otra línea si queda una: su motor ya está en marcha.
        let view = ReservaVisor3D.tomar()
        view.cambioEstado = { [weak coordinator = context.coordinator] nuevo, generacion in
            coordinator?.publicar(nuevo, generacion: generacion)
        }
        return view
    }

    func updateUIView(_ view: VistaTransporte3D, context: Context) {
        context.coordinator.estado = $estado
        view.actualizar(tipo: tipo, variante: variante, color: color, intento: intento, orden: orden, identificacion: identificacion)
        context.coordinator.generacion = view.generacionActual
    }

    static func dismantleUIView(_ view: VistaTransporte3D, coordinator: Coordinator) {
        coordinator.generacion = nil
        ReservaVisor3D.devolver(view)
    }
}

/// Visor nativo sin sesion AR ni acceso a la camara del telefono.
final class VistaTransporte3D: UIView, UIGestureRecognizerDelegate {
    var cambioEstado: ((EstadoTransporte3D, UUID) -> Void)?
    var generacionActual: UUID { generacion }
    private let render = ARView(frame: .zero, cameraMode: .nonAR, automaticallyConfigureSession: false)
    private let ancla = AnchorEntity(world: .zero)
    private let camara = PerspectiveCamera()
    private var modelo: Entity?
    private var contornos: [(Entity, [Int])] = []
    private var carrocerias: [(Entity, [Int])] = []
    private var identificacion: IdentificacionRuta3D?
    private var carga: Task<Void, Never>?
    private var generacion = UUID()
    private var recurso: String?
    private var ultimaOrden: UUID?
    private var colorContorno = UIColor.red
    private var yaw: Float = -.pi / 6
    private var pitch: Float = .pi / 8
    private var distancia: Float = 6
    private var distanciaInicial: Float = 6
    private var objetivo = SIMD3<Float>.zero
    private var radio: Float = 1.5
    private var tamanoAnterior = CGSize.zero

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .white
        render.environment.background = .color(.white)
        render.renderOptions = [.disableMotionBlur, .disableDepthOfField]
        addSubview(render)
        render.scene.addAnchor(ancla)
        camara.camera.fieldOfViewInDegrees = 36
        camara.camera.near = 0.01
        camara.camera.far = 100
        ancla.addChild(camara)
        let luz = DirectionalLight()
        luz.light.intensity = 2200
        luz.look(at: .zero, from: [3, 5, 4], relativeTo: nil)
        ancla.addChild(luz)
        let relleno = DirectionalLight()
        relleno.light.intensity = 1300
        relleno.look(at: .zero, from: [-4, 3, -2], relativeTo: nil)
        ancla.addChild(relleno)

        let giro = UIPanGestureRecognizer(target: self, action: #selector(arrastrar(_:)))
        giro.maximumNumberOfTouches = 2
        giro.delegate = self
        render.addGestureRecognizer(giro)
        let zoom = UIPinchGestureRecognizer(target: self, action: #selector(ampliar(_:)))
        zoom.delegate = self
        render.addGestureRecognizer(zoom)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) no disponible") }

    override func layoutSubviews() {
        super.layoutSubviews()
        render.frame = bounds
        if bounds.size != tamanoAnterior, bounds.width > 0, bounds.height > 0 {
            tamanoAnterior = bounds.size
            encuadrar()
        }
    }

    func actualizar(tipo: TipoTransporte3D, variante: VarianteTransporte3D, color: UIColor, intento: Int, orden: OrdenTransporte3D?, identificacion: IdentificacionRuta3D?) {
        self.identificacion = identificacion
        if !colorContorno.isEqual(color) {
            colorContorno = color
            colorear()
        }
        let clave = "\(tipo.rawValue)-\(variante.rawValue)-\(intento)-\(identificacion?.claveModelo ?? "galeria")"
        if recurso != clave {
            recurso = clave
            ultimaOrden = orden?.id
            cargar(tipo, variante: variante)
        }
        if let orden, orden.id != ultimaOrden {
            ultimaOrden = orden.id
            ejecutar(orden.accion)
        }
    }

    private func cargar(_ tipo: TipoTransporte3D, variante: VarianteTransporte3D) {
        generacion = UUID()
        carga?.cancel()
        modelo?.removeFromParent()
        modelo = nil
        contornos.removeAll()
        carrocerias.removeAll()
        // Ya leído en esta sesión: el modelo se presenta en este mismo
        // fotograma, sin pasar por «Cargando modelo…».
        if let copia = CatalogoModelos3D.compartido.copiaInmediata(tipo, variante) {
            presentar(copia, tipo: tipo, variante: variante)
            return
        }
        let solicitud = generacion
        publicarEstado(.cargando)
        carga = Task { @MainActor [weak self] in
            do {
                let entidad = try await CatalogoModelos3D.compartido.copia(tipo, variante)
                guard !Task.isCancelled, let self, self.generacion == solicitud else { return }
                self.presentar(entidad, tipo: tipo, variante: variante)
            } catch {
                guard !Task.isCancelled, let self, self.generacion == solicitud else { return }
                self.publicarEstado(.fallo)
            }
        }
    }

    private func presentar(_ entidad: Entity, tipo: TipoTransporte3D, variante: VarianteTransporte3D) {
        let caja = entidad.visualBounds(relativeTo: nil)
        let extensionMayor = max(caja.extents.x, caja.extents.y, caja.extents.z)
        guard extensionMayor.isFinite, extensionMayor > 0 else {
            publicarEstado(.fallo)
            return
        }
        registrarContornos(entidad)
        guard !contornos.isEmpty else {
            publicarEstado(.fallo)
            return
        }
        if let identificacion, identificacion.tipoModelo == tipo {
            // Los dos juegos de USDZ declaran unidades distintas. Los adornos se
            // anclan al mesh autorado en metros y heredan sus transformaciones.
            guard let carroceria = carrocerias.first?.0 else {
                publicarEstado(.fallo)
                return
            }
            aplicarPinturaReferencia(a: carroceria, colores: identificacion.colores?.colores ?? [], tipo: tipo, variante: variante)
            agregarCartel(a: carroceria, identificacion: identificacion, tipo: tipo, variante: variante)
        }
        // Un mismo encuadre para las seis formas, manteniendo sus proporciones.
        let escala: Float = 2.6 / extensionMayor
        entidad.scale *= escala
        entidad.position -= caja.center * escala
        modelo = entidad
        ancla.addChild(entidad)
        radio = simd_length(caja.extents * escala) / 2
        colorear()
        restablecer()
        publicarEstado(.listo(tipo, variante))
    }

    private func publicarEstado(_ nuevo: EstadoTransporte3D) {
        cambioEstado?(nuevo, generacion)
    }

    private func registrarContornos(_ entidad: Entity) {
        if let componente = entidad.components[ModelComponent.self] {
            let indices = componente.materials.enumerated().compactMap { indice, material -> Int? in
                if entidad.name == "ContornoMarca" { return indice }
                if #available(iOS 18.0, *), material.name == "ContornoMarca" { return indice }
                return nil
            }
            if !indices.isEmpty { contornos.append((entidad, indices)) }
            let indicesCarroceria = componente.materials.enumerated().compactMap { indice, material -> Int? in
                if entidad.name == "Carroceria" { return indice }
                if #available(iOS 18.0, *), material.name == "Carroceria" { return indice }
                return nil
            }
            if !indicesCarroceria.isEmpty { carrocerias.append((entidad, indicesCarroceria)) }
        }
        for hijo in entidad.children { registrarContornos(hijo) }
    }

    private func colorear() {
        for (entidad, indices) in contornos {
            guard var componente = entidad.components[ModelComponent.self] else { continue }
            for indice in indices {
                componente.materials[indice] = UnlitMaterial(color: colorContorno)
            }
            entidad.components.set(componente)
        }
    }

    private func aplicarPinturaReferencia(a entidad: Entity, colores: [ColorTransporteReferencia], tipo: TipoTransporte3D, variante: VarianteTransporte3D) {
        guard let principal = colores.first else { return }
        for (parte, indices) in carrocerias {
            guard var componente = parte.components[ModelComponent.self] else { continue }
            for indice in indices {
                componente.materials[indice] = SimpleMaterial(color: UIColor(principal.color), roughness: 0.6, isMetallic: false)
            }
            parte.components.set(componente)
        }
        // Bandas dentro de la zona recta de cada carroceria, sobre los arcos de
        // rueda y bajo el cristal. El sedan detallado se estrecha hacia el capo:
        // su franja termina antes para seguir apoyada en el costado.
        let mitadAncho: Float
        let largo: Float
        let z: Float
        let banda: ClosedRange<Float>
        switch (variante, tipo) {
        case (.original, .micro):
            mitadAncho = 1.17; largo = 6.5; z = -0.45; banda = 1.20...1.48
        case (.detallado, .micro):
            mitadAncho = 1.17; largo = 6.4; z = -0.50; banda = 1.20...1.48
        case (.original, .combi):
            mitadAncho = 0.98; largo = 3.9; z = -0.45; banda = 0.93...1.19
        case (.detallado, .combi):
            mitadAncho = 0.97; largo = 3.3; z = -0.45; banda = 0.90...1.06
        case (.original, .colectivo):
            mitadAncho = 0.91; largo = 4.0; z = 0; banda = 0.79...0.95
        case (.detallado, .colectivo):
            mitadAncho = 0.90; largo = 2.15; z = -0.425; banda = 0.79...0.88
        }
        let paso = (banda.upperBound - banda.lowerBound) / Float(max(colores.count - 1, 1))
        for (indice, color) in colores.dropFirst().enumerated() {
            for lado in [Float(-1), Float(1)] {
                let franja = ModelEntity(mesh: .generateBox(size: [0.012, paso * 0.80, largo]),
                                         materials: [SimpleMaterial(color: UIColor(color.color), roughness: 0.6, isMetallic: false)])
                franja.name = "FranjaReferencia" + String(indice)
                franja.position = [lado * mitadAncho, banda.lowerBound + (Float(indice) + 0.5) * paso, z]
                entidad.addChild(franja)
            }
        }
    }

    private func agregarCartel(a entidad: Entity, identificacion: IdentificacionRuta3D, tipo: TipoTransporte3D, variante: VarianteTransporte3D) {
        guard !identificacion.letra.isEmpty else { return }
        let posicion: SIMD3<Float>
        let tamano: SIMD2<Float>
        let inclinacion: Float
        // Coordenadas del cristal de cada recurso, en el espacio local de Carroceria.
        // -X es el acompanante: todo el cartel queda bajo y dentro de esa mitad
        // del parabrisas. No hay copias sobre carroceria, conductor o ventanas laterales.
        switch (variante, tipo) {
        case (.original, .micro):
            posicion = [-0.60, 1.801, 4.331]
            tamano = [0.56, 0.34]
            inclinacion = -atan(0.14 / 1.5)
        case (.original, .combi):
            posicion = [-0.48, 1.612, 2.583]
            tamano = [0.44, 0.30]
            inclinacion = -atan(0.97 / 0.91)
        case (.original, .colectivo):
            posicion = [-0.42, 1.200, 0.891]
            tamano = [0.34, 0.24]
            inclinacion = -atan(0.673 / 0.481)
        case (.detallado, .micro):
            posicion = [-0.60, 1.7983, 4.2398]
            tamano = [0.56, 0.34]
            inclinacion = -0.152454
        case (.detallado, .combi):
            posicion = [-0.48, 1.39379, 1.94615]
            tamano = [0.44, 0.30]
            inclinacion = -0.631219
        case (.detallado, .colectivo):
            posicion = [-0.42, 1.09999, 0.77982]
            tamano = [0.34, 0.24]
            inclinacion = -1.057528
        }
        let cartel = Entity()
        cartel.name = "CartelDeRuta"
        cartel.addChild(ModelEntity(mesh: .generateBox(size: [tamano.x, tamano.y, 0.006], cornerRadius: 0.003),
                                    materials: [UnlitMaterial(color: .white)]))
        cartel.addChild(textoCartel(identificacion.codigo, ancho: tamano.x * 0.84,
                                   alto: tamano.y * 0.16, y: tamano.y * 0.31))
        let letra = textoCartel(identificacion.letraPrincipal,
                               ancho: tamano.x * (identificacion.distintivoLetra == nil ? 0.86 : 0.56),
                               alto: tamano.y * 0.54, y: -tamano.y * 0.12)
        if let distintivo = identificacion.distintivoLetra {
            letra.position.x -= tamano.x * 0.15
            let marca = textoCartel(distintivo, ancho: tamano.x * 0.24,
                                    alto: tamano.y * 0.20, y: -tamano.y * 0.29)
            marca.position.x += tamano.x * 0.32
            cartel.addChild(marca)
        }
        cartel.addChild(letra)
        cartel.position = posicion
        cartel.orientation = simd_quatf(angle: inclinacion, axis: [1, 0, 0])
        entidad.addChild(cartel)
    }

    private func textoCartel(_ texto: String, ancho: Float, alto: Float, y: Float) -> Entity {
        let malla = MeshResource.generateText(texto, extrusionDepth: 0.001,
                                             font: .systemFont(ofSize: 1, weight: .heavy),
                                             containerFrame: .zero, alignment: .center, lineBreakMode: .byClipping)
        let letras = ModelEntity(mesh: malla, materials: [UnlitMaterial(color: .black)])
        let caja = letras.visualBounds(relativeTo: nil)
        let escala = min(ancho / max(caja.extents.x, 0.001), alto / max(caja.extents.y, 0.001))
        letras.scale = SIMD3(repeating: escala)
        letras.position = [-caja.center.x * escala, y - caja.center.y * escala, 0.004]
        return letras
    }

    private func encuadrar() {
        let aspecto = Float(max(bounds.width, 1) / max(bounds.height, 1))
        let mitadVertical = Float.pi / 10
        let mitadHorizontal = atan(tan(mitadVertical) * aspecto)
        distanciaInicial = radio / sin(min(mitadVertical, mitadHorizontal)) * 1.1
        distancia = distanciaInicial
        actualizarCamara()
    }

    private func restablecer() {
        // Mostrar de entrada el parabrisas y la esquina del acompanante (-X).
        yaw = -.pi / 6
        pitch = .pi / 8
        objetivo = .zero
        encuadrar()
    }

    private func actualizarCamara() {
        let desplazamiento = SIMD3<Float>(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)) * distancia
        camara.look(at: objetivo, from: objetivo + desplazamiento, relativeTo: nil)
    }

    private func ejecutar(_ accion: AccionTransporte3D) {
        guard modelo != nil else { return }
        switch accion {
        case .izquierda: yaw -= .pi / 9
        case .derecha: yaw += .pi / 9
        case .acercar: aplicarZoom(0.82)
        case .alejar: aplicarZoom(1.22)
        case .restablecer: restablecer()
        case .moverIzquierda: mover(x: -0.15, y: 0)
        case .moverDerecha: mover(x: 0.15, y: 0)
        case .moverArriba: mover(x: 0, y: 0.15)
        case .moverAbajo: mover(x: 0, y: -0.15)
        }
        actualizarCamara()
    }

    private func aplicarZoom(_ factor: Float) {
        distancia = min(max(distancia * factor, radio * 1.25), distanciaInicial * 2.5)
    }

    private func mover(x: Float, y: Float) {
        objetivo += camara.orientation.act(SIMD3<Float>(x, y, 0))
        let limite = radio * 2
        objetivo = simd_clamp(objetivo, SIMD3(repeating: -limite), SIMD3(repeating: limite))
    }

    @objc private func arrastrar(_ gesto: UIPanGestureRecognizer) {
        guard modelo != nil else { return }
        let cambio = gesto.translation(in: render)
        gesto.setTranslation(.zero, in: render)
        if gesto.numberOfTouches >= 2 {
            let unidad = distancia * 2 * tan(Float.pi / 10) / Float(max(bounds.height, 1))
            mover(x: -Float(cambio.x) * unidad, y: Float(cambio.y) * unidad)
        } else {
            yaw -= Float(cambio.x) * 0.009
            pitch = min(max(pitch + Float(cambio.y) * 0.007, -.pi / 12), .pi / 2.3)
        }
        actualizarCamara()
    }

    @objc private func ampliar(_ gesto: UIPinchGestureRecognizer) {
        guard modelo != nil, gesto.scale.isFinite, gesto.scale > 0 else { return }
        aplicarZoom(1 / Float(gesto.scale))
        gesto.scale = 1
        actualizarCamara()
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                           shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
        gestureRecognizer.view === render && otherGestureRecognizer.view === render
    }

    /// Deja la vista vacía para otra pantalla. Conserva la cámara, las luces
    /// y el motor de RealityKit; descarta el modelo y los avisos pendientes.
    func reiniciar() {
        generacion = UUID()
        carga?.cancel()
        carga = nil
        modelo?.removeFromParent()
        modelo = nil
        contornos.removeAll()
        carrocerias.removeAll()
        identificacion = nil
        recurso = nil
        ultimaOrden = nil
        cambioEstado = nil
        // La siguiente pantalla puede tener otro tamaño: se vuelve a encuadrar.
        tamanoAnterior = .zero
    }

    /// Vacía también la escena antes de soltar la vista.
    func liberar() {
        reiniciar()
        render.scene.anchors.removeAll()
    }
}

/// Cada USDZ se lee una sola vez por sesión. El visor recibe copias: comparten
/// las mallas con la plantilla y llevan sus propios materiales, pintura y
/// cartel, así que cambiarlos no altera la plantilla.
@MainActor
final class CatalogoModelos3D {
    static let compartido = CatalogoModelos3D()

    private struct Clave: Hashable {
        let tipo: TipoTransporte3D
        let variante: VarianteTransporte3D
    }

    private var plantillas: [Clave: Entity] = [:]
    private var lecturas: [Clave: Task<Entity, Error>] = [:]
    private var suscripciones: [Clave: AnyCancellable] = [:]
    private var precarga: Task<Void, Never>?

    private init() {}

    /// Copia lista para presentar sin esperar, si el modelo ya se leyó.
    func copiaInmediata(_ tipo: TipoTransporte3D, _ variante: VarianteTransporte3D) -> Entity? {
        plantillas[Clave(tipo: tipo, variante: variante)]?.clone(recursive: true)
    }

    /// Copia del modelo; lo lee si aún no está en memoria. Varias peticiones
    /// del mismo modelo comparten una sola lectura.
    func copia(_ tipo: TipoTransporte3D, _ variante: VarianteTransporte3D) async throws -> Entity {
        try await plantilla(Clave(tipo: tipo, variante: variante)).clone(recursive: true)
    }

    /// Lee los seis modelos de uno en uno, empezando por la variante elegida.
    /// La lectura ocurre fuera del hilo principal.
    func precargar(primero elegida: VarianteTransporte3D) {
        guard precarga == nil else { return }
        let variantes = [elegida] + VarianteTransporte3D.allCases.filter { $0 != elegida }
        precarga = Task {
            for variante in variantes {
                for tipo in TipoTransporte3D.allCases {
                    _ = try? await plantilla(Clave(tipo: tipo, variante: variante))
                }
            }
            precarga = nil
        }
    }

    /// Ante un aviso de memoria: los modelos se vuelven a leer cuando se pidan.
    func vaciar() {
        plantillas.removeAll()
    }

    private func plantilla(_ clave: Clave) async throws -> Entity {
        if let plantilla = plantillas[clave] { return plantilla }
        if let lectura = lecturas[clave] { return try await lectura.value }
        let lectura = Task { try await leer(clave) }
        lecturas[clave] = lectura
        // Un fallo no se guarda: «Reintentar» vuelve a leer el archivo.
        defer { lecturas[clave] = nil }
        let plantilla = try await lectura.value
        plantillas[clave] = plantilla
        return plantilla
    }

    private func leer(_ clave: Clave) async throws -> Entity {
        guard let url = Bundle.main.url(forResource: clave.tipo.rawValue, withExtension: "usdz",
                                        subdirectory: clave.variante.subdirectorioRecurso) else {
            throw CocoaError(.fileNoSuchFile)
        }
        if #available(iOS 18.0, *) {
            return try await Entity(contentsOf: url)
        }
        // La version asincrona de Combine mantiene compatibilidad con iOS 17.5.
        return try await withCheckedThrowingContinuation { continuacion in
            var entregada = false
            suscripciones[clave] = Entity.loadAsync(contentsOf: url)
                .receive(on: DispatchQueue.main)
                .sink { [weak self] resultado in
                    self?.suscripciones[clave] = nil
                    if case let .failure(error) = resultado {
                        continuacion.resume(throwing: error)
                    } else if !entregada {
                        continuacion.resume(throwing: CocoaError(.fileReadCorruptFile))
                    }
                } receiveValue: { entidad in
                    entregada = true
                    continuacion.resume(returning: entidad)
                }
        }
    }
}

/// Una vista de RealityKit ya creada para la siguiente pantalla que la pida.
///
/// Cada `ARView` arranca su propio motor gráfico al crearse y lo apaga al
/// destruirse. Era la mayor parte de la espera al abrir cualquier línea: el
/// visor se destruía al salir del detalle y se creaba otra vez en la siguiente.
/// Ahora, al cerrarse, la vista se guarda vacía y la siguiente línea la usa.
///
/// Se libera en segundo plano, ante un aviso de memoria y tras un minuto sin
/// uso, para que el motor no siga en marcha mientras se usan otras pantallas.
@MainActor
enum ReservaVisor3D {
    private static let caducidad: Duration = .seconds(60)
    private static var reservada: VistaTransporte3D?
    /// Vistas montadas ahora. Referencias débiles: una vista que SwiftUI suelte
    /// sin `dismantleUIView` no bloquea la precarga para siempre.
    private static let enUso = NSHashTable<VistaTransporte3D>.weakObjects()
    private static var expiracion: Task<Void, Never>?
    private static var precalentado: Task<Void, Never>?
    private static var observadores: [NSObjectProtocol] = []

    /// Hay una vista con el motor en marcha: montar el visor es barato.
    static var hayVistaLista: Bool { reservada != nil }

    static func tomar() -> VistaTransporte3D {
        observarSistema()
        expiracion?.cancel()
        expiracion = nil
        let vista = reservada ?? VistaTransporte3D()
        reservada = nil
        enUso.add(vista)
        return vista
    }

    static func devolver(_ vista: VistaTransporte3D) {
        enUso.remove(vista)
        vista.reiniciar()
        guard reservada == nil, UIApplication.shared.applicationState != .background else {
            vista.liberar()
            return
        }
        reservada = vista
        programarCaducidad()
    }

    /// Crea la vista de antemano, cuando la pantalla lleva un momento quieta,
    /// para que la primera línea que se abra no tenga que arrancar el motor.
    static func precalentar() {
        guard reservada == nil, enUso.allObjects.isEmpty, precalentado == nil else { return }
        observarSistema()
        precalentado = Task {
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            // En el modo por defecto el bloque no se ejecuta mientras se
            // arrastra o desliza un scroll: espera a que termine.
            RunLoop.main.perform(inModes: [.default]) {
                MainActor.assumeIsolated {
                    precalentado = nil
                    guard reservada == nil, enUso.allObjects.isEmpty,
                          UIApplication.shared.applicationState == .active else { return }
                    reservada = VistaTransporte3D()
                    programarCaducidad()
                }
            }
        }
    }

    private static func vaciar() {
        precalentado?.cancel()
        precalentado = nil
        expiracion?.cancel()
        expiracion = nil
        reservada?.liberar()
        reservada = nil
    }

    private static func programarCaducidad() {
        expiracion?.cancel()
        expiracion = Task {
            try? await Task.sleep(for: caducidad)
            guard !Task.isCancelled else { return }
            expiracion = nil
            reservada?.liberar()
            reservada = nil
        }
    }

    private static func observarSistema() {
        guard observadores.isEmpty else { return }
        let centro = NotificationCenter.default
        observadores.append(centro.addObserver(forName: UIApplication.didEnterBackgroundNotification,
                                               object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { vaciar() }
        })
        observadores.append(centro.addObserver(forName: UIApplication.didReceiveMemoryWarningNotification,
                                               object: nil, queue: .main) { _ in
            MainActor.assumeIsolated {
                vaciar()
                CatalogoModelos3D.compartido.vaciar()
            }
        })
    }
}

/// Lo que necesita el visor antes de abrir una línea: los modelos en memoria
/// y una vista de RealityKit con su motor en marcha.
enum PrecargaTransportes3D {
    @MainActor
    static func preparar() {
        let elegida = UserDefaults.standard.string(forKey: VarianteTransporte3D.claveGuardada)
            .flatMap(VarianteTransporte3D.init(rawValue:)) ?? .original
        CatalogoModelos3D.compartido.precargar(primero: elegida)
        ReservaVisor3D.precalentar()
    }
}
