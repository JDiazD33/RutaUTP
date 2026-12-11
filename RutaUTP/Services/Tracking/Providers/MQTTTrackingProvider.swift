import Foundation
import CocoaMQTT
import UIKit

@MainActor
final class MQTTTrackingProvider: VehicleTrackingProviding {

    let source: VehicleTrackingSource = .real
    var keepsConnectionWhileMapHidden: Bool { configuration.isReadOnly }

    private var mqtt: CocoaMQTT?
    private let configuration: MQTTConfiguration
    private let conectar: @MainActor (CocoaMQTT) -> Bool
    private var generation = UUID()
    private let topic = "rutautp/vehiculos/+/posicion"
    private let clock: @MainActor () -> TimeInterval
    private var isForeground = true
    private var lifecycleObservers: [NSObjectProtocol] = []

    private var continuation:
        AsyncStream<[VehiclePosition]>.Continuation?

    private var stream: AsyncStream<[VehiclePosition]>?

    private var positionsByID: [String: VehiclePosition] = [:]

    private(set) var currentPositions: [VehiclePosition] = []

    /// Cada cuánto se revisa si algún vehículo dejó de transmitir.
    ///
    /// El límite de obsolescencia es 45 s; barrer cada 10 s acota el
    /// retraso máximo con el que un vehículo desaparece del mapa.
    private static let stalenessSweepInterval: TimeInterval = 10

    private var stalenessTimer: Timer?

    /// Indica si el proveedor está en marcha.
    ///
    /// Los callbacks de CocoaMQTT llegan por su propio hilo y pueden quedar en
    /// vuelo cuando se llama a `stop()`. Sin esta bandera, un mensaje tardío
    /// repoblaba el estado justo después de detenerse y la siguiente sesión
    /// arrancaba con vehículos fantasma.
    private var isRunning = false

    /// Reconstruye el snapshot descartando vehículos obsoletos.
    ///
    /// **Retira además las entradas del diccionario.** Antes solo se filtraba
    /// la lista visible y `positionsByID` conservaba todo lo visto desde el
    /// arranque: en una conexión larga, los identificadores caducados se
    /// acumulaban sin límite, y bastaba con que un mensaje cualquiera llegara
    /// para que la reconstrucción los volviera a considerar.
    private func refreshCurrentPositions(now: TimeInterval) {
        let limite = VehiclePositionSanitizer.stalenessLimit

        positionsByID = positionsByID.filter {
            now - $0.value.timestamp <= limite
        }

        currentPositions = positionsByID
            .values
            .sorted {
                $0.id < $1.id
            }
    }

    /// Arranca el barrido periódico de posiciones obsoletas.
    ///
    /// Sin este temporizador la poda dependía de que llegara un mensaje
    /// cualquiera: si todas las balizas callaban a la vez, las últimas
    /// posiciones conocidas se quedaban dibujadas indefinidamente.
    private func startStalenessSweep() {
        guard stalenessTimer == nil else {
            return
        }

        let token = generation
        stalenessTimer = Timer.scheduledTimer(
            withTimeInterval: Self.stalenessSweepInterval,
            repeats: true
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.isRunning, self.generation == token else { return }
                self.sweepStalePositions()
            }
        }
    }

    private func stopStalenessSweep() {
        stalenessTimer?.invalidate()
        stalenessTimer = nil
    }

    /// Retira del mapa los vehículos que dejaron de transmitir.
    ///
    /// Solo emite cuando el snapshot cambia, para no despertar al
    /// consumidor en cada tick sin motivo.
    private func sweepStalePositions() {
        let previous = currentPositions

        refreshCurrentPositions(now: clock())

        guard currentPositions != previous else {
            return
        }

        #if DEBUG
        print(
            "[MQTT] Barrido: \(previous.count) → " +
            "\(currentPositions.count) vehículos"
        )
        #endif

        continuation?.yield(currentPositions)
    }

    init(configuration: MQTTConfiguration,
         clock: @escaping @MainActor () -> TimeInterval = { Date().timeIntervalSince1970 },
         conectar: @escaping @MainActor (CocoaMQTT) -> Bool = { $0.connect() }) {
        self.configuration = configuration
        self.clock = clock
        self.conectar = conectar
    }

    private func makeClient() -> CocoaMQTT {
        let clientID = "rutautp-ios-\(UUID().uuidString)"

        let mqtt = CocoaMQTT(
            clientID: clientID,
            host: configuration.host,
            port: configuration.port
        )

        mqtt.username = configuration.username
        mqtt.password = configuration.password
        mqtt.keepAlive = 30
        mqtt.cleanSession = true
        mqtt.autoReconnect = true
        // Entrega serial y síncrona al MainActor: no crear Tasks que permitan
        // reordenar posición y desconexión al salir de la cola MQTT.
        mqtt.delegateQueue = .main
        mqtt.enableSSL = configuration.useTLS

        // Con una CA propia (Mosquitto con certificado autofirmado) el
        // certificado no está en el almacén del sistema y el handshake
        // falla. Se declara la CA en lugar de desactivar la validación.
        if !configuration.trustedCACertificates.isEmpty {
            mqtt.trustedServerCertificates =
                configuration.trustedCACertificates
        }

        return mqtt
    }

    func start() {
        guard !isRunning else { return }
        isForeground = UIApplication.shared.applicationState != .background

        prepareStreamIfNeeded()
        generation = UUID()
        let client = makeClient()
        mqtt = client
        configureCallbacks(for: client)
        isRunning = true
        startStalenessSweep()
        observeLifecycle()

        if configuration.isReadOnly && !isForeground {
            retireReaderSocket()
            return
        }

        #if DEBUG
        print("[MQTT] Intentando conectar con el broker...")
        #endif

        let aceptado = conectar(client)
        guard isRunning, mqtt === client else { return }
        if !aceptado {
            // Un fallo al iniciar el socket no debe bloquear un start posterior.
            mqtt = nil
            if configuration.isReadOnly {
                client.autoReconnect = false
                client.disconnect()
                return // Conservar stream y observadores para el siguiente foreground.
            }
            isRunning = false
            generation = UUID()
            client.autoReconnect = false
            client.disconnect()
            stopStalenessSweep()
            stopObservingLifecycle()
        }
    }

    func stop() {
        isRunning = false
        generation = UUID()
        let previous = mqtt
        mqtt = nil
        previous?.autoReconnect = false
        previous?.disconnect()

        stopStalenessSweep()
        stopObservingLifecycle()

        continuation?.yield([])
        continuation?.finish()
        continuation = nil
        stream = nil

        positionsByID.removeAll()
        currentPositions = []
    }

    func positions() -> AsyncStream<[VehiclePosition]> {
        prepareStreamIfNeeded()

        guard let stream else {
            return AsyncStream { continuation in
                continuation.finish()
            }
        }

        return stream
    }

    func positionsForPresentation() -> [VehiclePosition] {
        guard isRunning else { return [] }
        publishIfChanged(now: clock())
        return currentPositions
    }

    private func prepareStreamIfNeeded() {
        guard stream == nil else {
            return
        }

        // Cada emisión contiene toda la flota actual: un lector retrasado
        // necesita el último snapshot, sin acumular estados intermedios.
        stream = AsyncStream<[VehiclePosition]>(bufferingPolicy: .bufferingNewest(1)) { [weak self] continuation in
            guard let self else {
                continuation.finish()
                return
            }

            self.continuation = continuation
            continuation.yield(self.currentPositions)
        }
    }

    private func configureCallbacks(for mqtt: CocoaMQTT) {
        let token = generation
        mqtt.didConnectAck = { [weak self] client, acknowledgment in
            MainActor.assumeIsolated {
                guard let self, self.isCurrent(client, token: token) else { return }
                self.publishIfChanged(now: self.clock())
                guard acknowledgment == .accept else { return }
                client.subscribe(self.topic, qos: .qos1)
            }
        }
        mqtt.didReceiveMessage = { [weak self] client, message, _ in
            // CocoaMQTT entrega en delegateQueue=.main; procesar aquí conserva
            // el orden y evita una Task vieja que reaparezca tras stop.
            MainActor.assumeIsolated {
                guard let self, self.isCurrent(client, token: token) else { return }
                guard message.payload.count <= VehicleTrackingWire.maximumBytes, message.qos == .qos1 else { return }
                if let position = VehicleTrackingWire.position(data: Data(message.payload), topic: message.topic,
                                                               retained: message.retained) {
                    self.process(position: position, now: self.clock())
                }
            }
        }
        mqtt.didDisconnect = { [weak self] client, _ in
            MainActor.assumeIsolated {
                guard let self, self.isCurrent(client, token: token) else { return }
                self.publishIfChanged(now: self.clock())
            }
        }
    }

    private func isCurrent(_ client: CocoaMQTT, token: UUID) -> Bool {
        isRunning && generation == token && mqtt === client
    }

    private func process(position: VehiclePosition, now: TimeInterval) {
        // Evaluar caducidad incluso si esta posición se descarta.
        publishIfChanged(now: now)
        guard let position = VehiclePositionSanitizer.sanitize(position, now: now) else { return }
        if let known = positionsByID[position.id], position.timestamp <= known.timestamp { return }
        positionsByID[position.id] = position
        publishIfChanged(now: now)
    }

    private func publishIfChanged(now: TimeInterval) {
        let previous = currentPositions
        refreshCurrentPositions(now: now)
        if currentPositions != previous {
            continuation?.yield(currentPositions)
        }
    }

    private func observeLifecycle() {
        guard lifecycleObservers.isEmpty else { return }
        let token = generation
        var names = [UIApplication.didEnterBackgroundNotification, UIApplication.willEnterForegroundNotification]
        if configuration.isReadOnly {
            names += [UIApplication.didBecomeActiveNotification,
                      UIScene.didEnterBackgroundNotification, UIScene.willEnterForegroundNotification,
                      UIScene.didActivateNotification]
        }
        for name in names {
            lifecycleObservers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) {
                [weak self] notification in
                MainActor.assumeIsolated {
                    guard let self, self.isRunning, self.generation == token else { return }
                    if self.configuration.isReadOnly {
                        switch notification.name {
                        case UIApplication.didEnterBackgroundNotification, UIScene.didEnterBackgroundNotification:
                            self.enterReaderBackground()
                        case UIApplication.willEnterForegroundNotification, UIScene.willEnterForegroundNotification,
                             UIApplication.didBecomeActiveNotification, UIScene.didActivateNotification:
                            self.resumeReaderConnection()
                        default: break
                        }
                        return
                    }
                    self.publishIfChanged(now: self.clock())
                }
            })
        }
    }

    private func retireReaderSocket() {
        let previous = mqtt
        // Invalidar la identidad antes de disconnect: callbacks pendientes del
        // socket retirado no pueden revocar ni repoblar la conexión siguiente.
        mqtt = nil
        previous?.autoReconnect = false
        previous?.disconnect()
    }

    private func enterReaderBackground() {
        guard isForeground || mqtt != nil else { return }
        isForeground = false
        stopStalenessSweep()
        retireReaderSocket()
        publishIfChanged(now: clock())
    }

    private func resumeReaderConnection() {
        // UIKit y UIScene pueden emitir el mismo cambio. Abrir un solo socket.
        let needsConnection = !isForeground || mqtt == nil
        isForeground = true
        guard needsConnection else { return }
        retireReaderSocket()
        publishIfChanged(now: clock())
        startStalenessSweep()
        let client = makeClient()
        mqtt = client
        configureCallbacks(for: client)
        if !conectar(client), mqtt === client {
            retireReaderSocket()
        }
        // No terminar AsyncStream: Mapa conserva su consumidor al volver.
    }

    private func stopObservingLifecycle() {
        lifecycleObservers.forEach(NotificationCenter.default.removeObserver)
        lifecycleObservers.removeAll()
    }
}
