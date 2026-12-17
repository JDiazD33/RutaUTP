// MapaNavegacionRepresentable.swift
// Mapa de la navegación: recorrido, paraderos, paradero de bajada, posición
// y cambios de ruta confirmados que afectan a la línea.

import SwiftUI
import MapKit
import UIKit

enum EncuadreNavegacion {
    case seguir, recorrido, consulta, libre
}

/// Se prepara una sola vista en el detalle, sin delegados, GPS ni paraderos.
/// La navegación la consume una vez para no reutilizar anotaciones de otro viaje.
@MainActor
final class ReservaMapaNavegacion {
    private var disponible: MapaRecorridoView?

    func preparar(inicio: CLLocationCoordinate2D, tamano: CGSize) {
        guard disponible == nil, tamano.width > 0, tamano.height > 0 else { return }
        let mapa = MapaRecorridoView(frame: CGRect(origin: .zero, size: tamano))
        mapa.pointOfInterestFilter = .excludingAll
        mapa.setRegion(MKCoordinateRegion(center: inicio, latitudinalMeters: 850, longitudinalMeters: 460),
                       animated: false)
        disponible = mapa
    }

    func tomar() -> MapaRecorridoView? {
        defer { disponible = nil }
        return disponible
    }
}

/// El mismo vehículo del mapa principal. En UIKit basta con recortar la
/// tira en el fotograma elegido por BusEn3D, sin montar otra vista de SwiftUI.
private final class MicroNavegacionView: MKAnnotationView {
    private static let tira = UIImage(named: "bus-giros")?.cgImage
    private var fotograma: Int?

    func orientar(rumbo: Double) {
        let micro = BusEn3D(rumbo: rumbo)
        guard fotograma != micro.indice else { return }
        fotograma = micro.indice
        guard let tira = Self.tira else {
            image = UIImage(systemName: "bus.fill")
            return
        }
        let lado = CGFloat(tira.width / BusEn3D.fotogramas)
        let recorte = CGRect(x: CGFloat(micro.indice) * lado, y: 0, width: lado, height: lado)
        if let cuadro = tira.cropping(to: recorte) {
            image = UIImage(cgImage: cuadro, scale: lado / micro.lado, orientation: .up)
        }
    }
}

/// La etiqueta queda por encima del micro. El centro del círculo permanece
/// anclado al primer punto, también cuando el vehículo sale y el círculo se reduce.
private final class InicioNavegacionView: MKAnnotationView {
    private let etiqueta = UILabel()
    private let circulo = UIView()
    private var colorLinea: UIColor = .systemBlue
    private var conMicro = false

    override init(annotation: MKAnnotation?, reuseIdentifier: String?) {
        super.init(annotation: annotation, reuseIdentifier: reuseIdentifier)
        displayPriority = .required
        isAccessibilityElement = true
        accessibilityTraits = .image
        etiqueta.backgroundColor = .systemBackground
        etiqueta.textColor = .label
        etiqueta.textAlignment = .center
        etiqueta.clipsToBounds = true
        addSubview(etiqueta)
        addSubview(circulo)
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.22
        layer.shadowRadius = 2
        layer.shadowOffset = CGSize(width: 0, height: 1)
        registerForTraitChanges([UITraitPreferredContentSizeCategory.self, UITraitUserInterfaceStyle.self]) {
            (vista: InicioNavegacionView, _) in vista.distribuir()
        }
    }

    required init?(coder: NSCoder) { nil }

    func configurar(color: UIColor, nombre: String, conMicro: Bool) {
        colorLinea = color
        etiqueta.text = L.t("Inicio", "Start")
        accessibilityLabel = L.t("Inicio del recorrido", "Route start") + ", " + nombre
        self.conMicro = conMicro
        distribuir()
    }

    private func distribuir() {
        etiqueta.font = .preferredFont(forTextStyle: .caption1, compatibleWith: traitCollection)
        let texto = etiqueta.intrinsicContentSize
        let alto = ceil(texto.height) + 8
        let diametro: CGFloat = conMicro ? 58 : 16
        let ancho = max(ceil(texto.width) + 20, diametro)
        let separacion: CGFloat = 4
        bounds.size = CGSize(width: ancho, height: alto + separacion + diametro)
        centerOffset = CGPoint(x: 0, y: -(alto + separacion) / 2)
        etiqueta.frame = CGRect(x: 0, y: 0, width: ancho, height: alto)
        etiqueta.layer.cornerRadius = alto / 2
        circulo.frame = CGRect(x: (ancho - diametro) / 2, y: alto + separacion, width: diametro, height: diametro)
        circulo.layer.cornerRadius = diametro / 2
        circulo.backgroundColor = conMicro ? .systemBackground : colorLinea
        circulo.layer.borderWidth = 3
        circulo.layer.borderColor = (conMicro ? colorLinea : UIColor.white).resolvedColor(with: traitCollection).cgColor
    }
}

private final class EnlaceConsultaRuta: MKPolyline {}

/// Paradero donde termina el viaje de la persona.
private final class DestinoNavegacionAnnotation: MKPointAnnotation {}

/// Cambio de ruta confirmado por la comunidad.
private final class CambioNavegacionAnnotation: NSObject, MKAnnotation {
    let coordinate: CLLocationCoordinate2D
    let motivo: MotivoCambioRuta
    let title: String?

    init(_ cambio: CambioRutaEnMapa) {
        coordinate = cambio.aviso.coordenada
        motivo = cambio.aviso.motivo
        title = cambio.aviso.motivo.tituloAviso
    }
}

/// Tramo que la línea deja de recorrer (punteado) o calle por la que va ahora.
private final class TrazoCambioNavegacion: MKPolyline {
    var punteado = false
    var color = UIColor.systemBlue
}

// MARK: - Mapa de navegación
struct MapaNavegacionRepresentable: UIViewRepresentable {
    let shape: [CLLocationCoordinate2D]
    let paraderos: [ParaderoGTFS]
    let colorLinea: UIColor
    let rumbo: Double
    let mostrarUsuario: Bool
    let posicion: CLLocationCoordinate2D?
    let microEnInicio: Bool
    let nombreInicio: String
    /// Punto donde la persona baja y su nombre visible.
    let destino: CLLocationCoordinate2D?
    let nombreDestino: String
    let cambios: [CambioRutaEnMapa]
    let consulta: ConsultaCalleRuta?
    let reserva: ReservaMapaNavegacion?
    @Binding var encuadre: EncuadreNavegacion
    let nombreMicro: String
    /// Espacio que ocupan la cabecera y el panel sobre el mapa.
    var margenes = UIEdgeInsets(top: 110, left: 32, bottom: 360, right: 72)
    var reducirMovimiento = false
    var alTocarCambio: () -> Void = {}
    var primeraLectura: ((CLLocation) -> Void)?

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeUIView(context: Context) -> MKMapView {
        let mapView = reserva?.tomar() ?? MapaRecorridoView()
        mapView.alCambiarTamano = { [weak coordinator = context.coordinator] mapa in
            coordinator?.actualizarCamara(mapa)
        }
        mapView.delegate = context.coordinator
        mapView.pointOfInterestFilter = .excludingAll
        mapView.userTrackingMode = .none
        mapView.isRotateEnabled = false
        mapView.showsCompass = false

        if shape.count >= 2 {
            let polyline = MKPolyline(coordinates: shape, count: shape.count)
            mapView.addOverlay(polyline)
            context.coordinator.limites = polyline.boundingMapRect
            let inicio = context.coordinator.inicio
            inicio.coordinate = shape[0]
            inicio.title = nombreInicio
            mapView.addAnnotation(inicio)
        }

        // El paradero siguiente cambia con el avance, así que aquí solo van
        // los puntos del recorrido. El de bajada tiene su propio marcador.
        context.coordinator.actualizarCamara(mapView)
        let puntos = MapaExploradorRepresentable.paraderosVisibles(paraderos).compactMap { parada -> ParaderoExploraAnnotation? in
            // Una línea puede volver al mismo paradero. No duplicar el punto de salida.
            if let inicio = shape.first, parada.lat == inicio.latitude, parada.lon == inicio.longitude { return nil }
            return ParaderoExploraAnnotation(coordinate: parada.coordinate, nombre: parada.nombreVisible)
        }
        mapView.addAnnotations(puntos)
        return mapView
    }

    func updateUIView(_ mapView: MKMapView, context: Context) {
        let coordinator = context.coordinator
        let cambioSalida = coordinator.parent.microEnInicio != microEnInicio
        coordinator.parent = self
        if cambioSalida, let vista = mapView.view(for: coordinator.inicio) as? InicioNavegacionView {
            vista.configurar(color: colorLinea, nombre: nombreInicio, conMicro: microEnInicio)
        }
        if mapView.showsUserLocation != mostrarUsuario {
            mapView.showsUserLocation = mostrarUsuario
        }
        let micro = coordinator.micro
        if !mostrarUsuario, let punto = posicion ?? shape.first {
            if micro.title != nombreMicro { micro.title = nombreMicro }
            if micro.coordinate.latitude != punto.latitude || micro.coordinate.longitude != punto.longitude {
                micro.coordinate = punto
            }
            if !coordinator.microVisible {
                mapView.addAnnotation(micro)
                coordinator.microVisible = true
            }
            if let vista = mapView.view(for: micro) as? MicroNavegacionView {
                vista.orientar(rumbo: rumbo)
                vista.accessibilityLabel = nombreMicro
            }
        } else if coordinator.microVisible {
            mapView.removeAnnotation(micro)
            coordinator.microVisible = false
        }
        coordinator.actualizarConsulta(mapView)
        actualizarDestino(mapView, coordinator)
        actualizarCambios(mapView, coordinator)
        coordinator.actualizarCamara(mapView)
    }

    static func dismantleUIView(_ mapView: MKMapView, coordinator: Coordinator) {
        mapView.delegate = nil
        (mapView as? MapaRecorridoView)?.alCambiarTamano = nil
        mapView.showsUserLocation = false
    }

    private func actualizarDestino(_ mapView: MKMapView, _ coordinator: Coordinator) {
        guard let destino else {
            if coordinator.destinoVisible { mapView.removeAnnotation(coordinator.destinoPin) }
            coordinator.destinoVisible = false
            return
        }
        let pin = coordinator.destinoPin
        if pin.coordinate.latitude != destino.latitude || pin.coordinate.longitude != destino.longitude {
            pin.coordinate = destino
        }
        if pin.title != nombreDestino {
            pin.title = nombreDestino
            mapView.view(for: pin)?.accessibilityLabel = L.t("Bajas en", "You get off at") + " " + nombreDestino
        }
        if !coordinator.destinoVisible {
            mapView.addAnnotation(pin)
            coordinator.destinoVisible = true
        }
    }

    /// Los avisos cambian pocas veces en un viaje; el mapa solo se toca entonces.
    private func actualizarCambios(_ mapView: MKMapView, _ coordinator: Coordinator) {
        let firma = cambios.map { "\($0.id)|\($0.tramo.count)|\($0.calleNueva.count)" }.joined(separator: ",")
        guard coordinator.firmaCambios != firma else { return }
        coordinator.firmaCambios = firma
        mapView.removeOverlays(mapView.overlays.filter { $0 is TrazoCambioNavegacion })
        mapView.removeAnnotations(mapView.annotations.filter { $0 is CambioNavegacionAnnotation })
        for cambio in cambios {
            let color = UIColor(cambio.aviso.motivo.tinta)
            if cambio.tramo.count >= 2 {
                let tramo = TrazoCambioNavegacion(coordinates: cambio.tramo, count: cambio.tramo.count)
                tramo.punteado = true
                tramo.color = color
                mapView.addOverlay(tramo)
            }
            if cambio.calleNueva.count >= 2 {
                let calle = TrazoCambioNavegacion(coordinates: cambio.calleNueva, count: cambio.calleNueva.count)
                calle.color = color
                mapView.addOverlay(calle)
            }
            mapView.addAnnotation(CambioNavegacionAnnotation(cambio))
        }
    }

    final class Coordinator: NSObject, MKMapViewDelegate {
        var parent: MapaNavegacionRepresentable
        let inicio = MKPointAnnotation()
        let micro = MKPointAnnotation()
        var microVisible = false
        fileprivate let destinoPin = DestinoNavegacionAnnotation()
        var destinoVisible = false
        var limites = MKMapRect.null
        var firmaCambios = ""
        private let lugar = MKPointAnnotation()
        private let bajada = MKPointAnnotation()
        private var enlace: EnlaceConsultaRuta?
        private var consultaID: UUID?
        private var ultimoEncuadre: EncuadreNavegacion?
        private var ultimoCentro: CLLocationCoordinate2D?
        private var ultimoTamano: CGSize = .zero
        private var ultimosMargenes: UIEdgeInsets = .zero
        private var seguiaUsuario = false
        private var enInicio = false

        init(_ parent: MapaNavegacionRepresentable) {
            self.parent = parent
        }

        func actualizarConsulta(_ mapa: MKMapView) {
            guard consultaID != parent.consulta?.id else { return }
            if let enlace { mapa.removeOverlay(enlace) }
            enlace = nil
            mapa.removeAnnotations([lugar, bajada])
            consultaID = parent.consulta?.id
            ultimoEncuadre = nil
            guard let consulta = parent.consulta else { return }
            lugar.coordinate = consulta.punto
            lugar.title = consulta.nombre
            mapa.addAnnotation(lugar)
            if let parada = consulta.parada, let metros = consulta.distanciaParada,
               metros > 35, metros <= RutasViewModel.radioCercaMetros {
                bajada.coordinate = parada.paradero.coordinate
                bajada.title = parada.paradero.nombreVisible
                mapa.addAnnotation(bajada)
            }
            if consulta.proyeccion.distanceToRoute > 30 {
                let puntos = [consulta.punto, consulta.proyeccion.snapped]
                let linea = EnlaceConsultaRuta(coordinates: puntos, count: puntos.count)
                enlace = linea
                mapa.addOverlay(linea)
            }
        }

        func actualizarCamara(_ mapa: MKMapView) {
            let margenes = parent.margenes
            guard parent.encuadre != .libre, !limites.isNull,
                  mapa.bounds.width > margenes.left + margenes.right,
                  mapa.bounds.height > margenes.top + margenes.bottom,
                  let centro = parent.posicion ?? parent.shape.first else { return }

            let cambioTamano = ultimoTamano != mapa.bounds.size || ultimosMargenes != margenes
            let volvioAlInicio = parent.microEnInicio && !enInicio
            let cambioModo = ultimoEncuadre != parent.encuadre || seguiaUsuario != parent.mostrarUsuario || volvioAlInicio
            let animar = !parent.reducirMovimiento && !cambioTamano && ultimoEncuadre != nil
                && !volvioAlInicio && !(parent.mostrarUsuario && !seguiaUsuario)
            let rect: MKMapRect
            if parent.encuadre == .consulta, let consulta = parent.consulta {
                guard cambioTamano || cambioModo else { return }
                let punto = MKMapPoint(consulta.punto)
                let margen = 140 * MKMapPointsPerMeterAtLatitude(consulta.punto.latitude)
                var zona = MKMapRect(origin: punto, size: .init(width: 1, height: 1))
                zona = zona.union(MKMapRect(origin: MKMapPoint(consulta.proyeccion.snapped),
                                            size: .init(width: 1, height: 1)))
                if let parada = consulta.parada, let metros = consulta.distanciaParada,
                   metros <= RutasViewModel.radioCercaMetros {
                    zona = zona.union(MKMapRect(origin: MKMapPoint(parada.paradero.coordinate),
                                                size: .init(width: 1, height: 1)))
                }
                rect = zona.insetBy(dx: -margen, dy: -margen)
            } else if parent.encuadre == .recorrido {
                guard cambioTamano || cambioModo else { return }
                rect = limites
            } else {
                guard !parent.mostrarUsuario || parent.posicion != nil else { return }
                // Dejar avanzar el micro dentro de la zona visible evita
                // interrumpir una animación de cámara en cada paso del reloj.
                if !cambioTamano, !cambioModo, let ultimoCentro,
                   PolylineMatching.distanceMeters(ultimoCentro, centro) < (parent.mostrarUsuario ? 12 : 48) {
                    return
                }
                let lado = (parent.mostrarUsuario ? 700 : 460) * MKMapPointsPerMeterAtLatitude(centro.latitude)
                let punto = MKMapPoint(centro)
                rect = MKMapRect(x: punto.x - lado / 2, y: punto.y - lado / 2, width: lado, height: lado)
                ultimoCentro = centro
            }
            ultimoEncuadre = parent.encuadre
            enInicio = parent.microEnInicio
            ultimoTamano = mapa.bounds.size
            ultimosMargenes = margenes
            seguiaUsuario = parent.mostrarUsuario
            mapa.setVisibleMapRect(rect, edgePadding: margenes, animated: animar)
        }

        func mapView(_ mapView: MKMapView, didUpdate userLocation: MKUserLocation) {
            guard parent.mostrarUsuario, parent.primeraLectura != nil, let lectura = userLocation.location else { return }
            DispatchQueue.main.async { [weak self] in self?.parent.primeraLectura?(lectura) }
        }

        func mapView(_ mapView: MKMapView, regionWillChangeAnimated animated: Bool) {
            let gestures = (mapView.gestureRecognizers ?? []) + mapView.subviews.flatMap { $0.gestureRecognizers ?? [] }
            if gestures.contains(where: { $0.state == .began || $0.state == .changed }) {
                // Evita que la siguiente actualización de GPS interrumpa la exploración.
                ultimoEncuadre = .libre
                parent.encuadre = .libre
            }
        }

        func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
            if let enlace = overlay as? EnlaceConsultaRuta {
                let renderer = MKPolylineRenderer(polyline: enlace)
                renderer.strokeColor = .systemIndigo
                renderer.lineDashPattern = [4, 6]
                renderer.lineWidth = 3
                return renderer
            }
            if let cambio = overlay as? TrazoCambioNavegacion {
                let renderer = MKPolylineRenderer(polyline: cambio)
                renderer.strokeColor = cambio.color
                renderer.lineWidth = cambio.punteado ? 5 : 6
                renderer.lineCap = .round
                renderer.lineJoin = .round
                if cambio.punteado { renderer.lineDashPattern = [2, 9] }
                return renderer
            }
            if let polyline = overlay as? MKPolyline {
                let renderer = MKPolylineRenderer(polyline: polyline)
                renderer.strokeColor = parent.colorLinea
                renderer.lineWidth = 6
                renderer.lineCap = .round
                renderer.lineJoin = .round
                return renderer
            }
            return MKOverlayRenderer(overlay: overlay)
        }

        func mapView(_ mapView: MKMapView, didSelect annotation: MKAnnotation) {
            guard annotation is CambioNavegacionAnnotation else { return }
            mapView.deselectAnnotation(annotation, animated: false)
            parent.alTocarCambio()
        }

        func mapView(_ mapView: MKMapView, viewFor annotation: MKAnnotation) -> MKAnnotationView? {
            if annotation is MKUserLocation { return nil }
            if annotation === lugar || annotation === bajada {
                let view = (mapView.dequeueReusableAnnotationView(withIdentifier: "consulta") as? MKMarkerAnnotationView)
                    ?? MKMarkerAnnotationView(annotation: annotation, reuseIdentifier: "consulta")
                view.annotation = annotation
                view.markerTintColor = annotation === lugar ? .systemIndigo : .systemTeal
                view.glyphImage = UIImage(systemName: annotation === lugar ? "magnifyingglass" : "bus.fill")
                view.titleVisibility = .adaptive
                view.displayPriority = .required
                view.zPriority = .max
                view.isAccessibilityElement = true
                view.accessibilityLabel = (annotation as? MKPointAnnotation)?.title
                return view
            }
            if annotation === inicio {
                let vista = (mapView.dequeueReusableAnnotationView(withIdentifier: "inicio") as? InicioNavegacionView)
                    ?? InicioNavegacionView(annotation: annotation, reuseIdentifier: "inicio")
                vista.annotation = annotation
                vista.configurar(color: parent.colorLinea, nombre: parent.nombreInicio, conMicro: parent.microEnInicio)
                return vista
            }
            if annotation === micro {
                let view = (mapView.dequeueReusableAnnotationView(withIdentifier: "micro") as? MicroNavegacionView)
                    ?? MicroNavegacionView(annotation: annotation, reuseIdentifier: "micro")
                view.annotation = annotation
                view.orientar(rumbo: parent.rumbo)
                view.layer.shadowColor = UIColor.black.cgColor
                view.layer.shadowOpacity = 0.24
                view.layer.shadowRadius = 2
                view.layer.shadowOffset = CGSize(width: 0, height: 2)
                view.displayPriority = .required
                view.zPriority = .max
                view.isAccessibilityElement = true
                view.accessibilityTraits = .image
                view.accessibilityLabel = parent.nombreMicro
                return view
            }
            if let destino = annotation as? DestinoNavegacionAnnotation {
                let view = (mapView.dequeueReusableAnnotationView(withIdentifier: "destino")
                            as? MKMarkerAnnotationView)
                            ?? MKMarkerAnnotationView(annotation: nil, reuseIdentifier: "destino")
                view.annotation = destino
                view.markerTintColor = .systemRed
                view.glyphImage = UIImage(systemName: "flag.fill")
                view.glyphTintColor = .white
                view.titleVisibility = .visible
                // En una línea circular el final no debe tapar al micro.
                view.displayPriority = .defaultHigh
                view.animatesWhenAdded = false
                view.isAccessibilityElement = true
                view.accessibilityLabel = L.t("Bajas en", "You get off at") + " " + (destino.title ?? "")
                return view
            }
            if let cambio = annotation as? CambioNavegacionAnnotation {
                let view = (mapView.dequeueReusableAnnotationView(withIdentifier: "cambio")
                            as? MKMarkerAnnotationView)
                            ?? MKMarkerAnnotationView(annotation: nil, reuseIdentifier: "cambio")
                view.annotation = cambio
                view.markerTintColor = UIColor(cambio.motivo.tinta)
                view.glyphImage = UIImage(systemName: cambio.motivo.icono)
                view.glyphTintColor = .systemBackground
                view.titleVisibility = .adaptive
                view.displayPriority = .defaultHigh
                view.canShowCallout = false
                view.isAccessibilityElement = true
                view.accessibilityLabel = cambio.motivo.tituloAviso
                view.accessibilityTraits = .button
                return view
            }
            guard let paradero = annotation as? ParaderoExploraAnnotation else { return nil }
            let id = "paradero"
            let view = mapView.dequeueReusableAnnotationView(withIdentifier: id)
                        ?? MKAnnotationView(annotation: nil, reuseIdentifier: id)
            view.annotation = paradero
            // Punto oscuro con borde claro: se distingue en mapa claro y oscuro.
            let config = UIImage.SymbolConfiguration(pointSize: 8, weight: .bold)
            view.image = UIImage(systemName: "circle.fill", withConfiguration: config)?
                .withTintColor(.black, renderingMode: .alwaysOriginal)
            view.layer.shadowColor = UIColor.white.cgColor
            view.layer.shadowOpacity = 1
            view.layer.shadowRadius = 1
            view.layer.shadowOffset = .zero
            view.displayPriority = .defaultLow
            return view
        }
    }
}
