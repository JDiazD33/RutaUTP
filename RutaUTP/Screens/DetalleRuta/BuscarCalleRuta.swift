// BuscarCalleRuta.swift
// La búsqueda comprueba una dirección concreta. El punto que Apple Maps
// devuelve para una avenida sin número no representa todas sus cuadras.

import MapKit
import SwiftUI

struct ConsultaCalleRuta: Identifiable {
    typealias Parada = NavegacionRutaViewModel.ParadaEnRuta
    let id = UUID()
    let nombre: String
    let punto: CLLocationCoordinate2D
    let proyeccion: PolylineMatching.MatchResult
    let parada: Parada?
    let distanciaParada: Double?
    let esParadero: Bool

    @MainActor
    init?(nombre: String, punto: CLLocationCoordinate2D, modelo: NavegacionRutaViewModel,
          elegida: Parada? = nil) {
        guard let proyeccion = PolylineMatching.match(point: punto, on: modelo.shape,
                                                       thresholdMeters: RutasViewModel.radioCercaMetros) else { return nil }
        self.nombre = nombre
        self.punto = punto
        self.proyeccion = proyeccion
        esParadero = elegida != nil
        // Conservar la pasada exacta si el usuario eligió un paradero de la lista.
        // Para una dirección, preferir una bajada por delante si está cerca.
        var cercana: (parada: Parada, metros: Double)?
        var disponible: (parada: Parada, metros: Double)?
        for parada in modelo.paradas {
            let metros = PolylineMatching.distanceMeters(punto, parada.paradero.coordinate)
            if metros < (cercana?.metros ?? .infinity) { cercana = (parada, metros) }
            if metros <= RutasViewModel.radioCercaMetros, parada.fraccion > 0,
               !modelo.yaPaso(parada), metros < (disponible?.metros ?? .infinity) {
                disponible = (parada, metros)
            }
        }
        parada = elegida ?? disponible?.parada ?? cercana?.parada
        distanciaParada = elegida != nil ? 0 : disponible?.metros ?? cercana?.metros
    }

    static func distancia(_ metros: Double) -> String {
        metros >= 1000 ? FormatoNumero.decimal(metros / 1000) + " km" : "\(Int(metros.rounded())) m"
    }

    var respuesta: String {
        if esParadero { return L.t("Paradero de esta línea", "Stop on this line") }
        if proyeccion.distanceToRoute <= 30 { return L.t("La ruta pasa por aquí", "The route passes here") }
        return proyeccion.isOnRoute
            ? L.t("La ruta pasa cerca", "The route passes nearby")
            : L.t("La ruta no pasa cerca", "The route does not pass nearby")
    }
}

struct BuscarCalleRuta: View {
    @ObservedObject var modelo: NavegacionRutaViewModel
    @Binding var texto: String
    let elegir: (ConsultaCalleRuta) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var escribiendo = true
    @State private var verTodas = false
    @State private var direcciones: [Direccion] = []
    @State private var buscando = false
    @State private var fallo = false
    @State private var activa: MKLocalSearch?

    private struct Direccion: Identifiable {
        let id = UUID()
        let nombre: String
        let detalle: String
        let punto: CLLocationCoordinate2D
    }

    private var consulta: String { texto.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var soloLocal: Bool { ConectividadService.shared.usarSoloDatosLocales }
    private var locales: [ConsultaCalleRuta.Parada] {
        let palabras = IndiceLocalDestinos.normalizar(consulta).split(separator: " ")
        guard !palabras.isEmpty else { return [] }
        return modelo.paradas.filter { parada in
            let nombre = IndiceLocalDestinos.normalizar(parada.paradero.nombreVisible)
            return palabras.allSatisfy { nombre.contains($0) }
        }
    }

    var body: some View {
        NavigationStack {
            List {
                if consulta.isEmpty || (!soloLocal && consulta.count < 3 && locales.isEmpty) {
                    Section {
                        Label(soloLocal
                              ? L.t("Sin conexión puedes buscar paraderos de esta línea.",
                                    "Offline, you can search stops on this line.")
                              : L.t("Escribe la calle y el número o una intersección para comprobar esa cuadra.",
                                    "Enter a street and number or an intersection to check that block."),
                              systemImage: soloLocal ? "wifi.slash" : "mappin.and.ellipse")
                            .foregroundStyle(.secondary)
                    }
                } else {
                    let paradas = locales
                    if !paradas.isEmpty {
                        Section(L.t("Paraderos de esta línea", "Stops on this line")) {
                            ForEach(paradas.prefix(verTodas || soloLocal ? paradas.count : 3)) { parada in
                                let distancia = ConsultaCalleRuta.distancia(parada.fraccion * modelo.distanciaTotalM)
                                let detalle = L.f("Paradero {0} · {1} desde el inicio", "Stop {0} · {1} from the start",
                                                  ["\(parada.id + 1)", distancia])
                                fila(parada.paradero.nombreVisible, detalle: detalle, icono: "bus.fill") {
                                    seleccionar(parada.paradero.nombreVisible, parada.paradero.coordinate, parada)
                                }
                            }
                            if !soloLocal && paradas.count > 3 {
                                Button(verTodas ? L.t("Ver menos", "Show less") : L.t("Ver todos los paraderos", "Show all stops")) {
                                    verTodas.toggle()
                                }
                                .frame(minHeight: 44)
                            }
                        }
                    }
                    if !soloLocal && !direcciones.isEmpty {
                        Section("Apple Maps") {
                            ForEach(direcciones) { direccion in
                                fila(direccion.nombre, detalle: direccion.detalle, icono: "mappin.circle.fill") {
                                    seleccionar(direccion.nombre, direccion.punto)
                                }
                            }
                        }
                    }
                    if buscando || modelo.preparandoParaderos {
                        ProgressView().frame(maxWidth: .infinity)
                    } else if soloLocal || fallo {
                        Text(L.t("Solo se muestran paraderos. Para buscar direcciones se necesita conexión.",
                                 "Showing stops only. An internet connection is needed for addresses."))
                            .foregroundStyle(.secondary)
                    } else if direcciones.isEmpty && paradas.isEmpty {
                        Text(L.t("Sin resultados. Prueba con otra calle o añade el distrito.",
                                 "No results. Try another street or add the district."))
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle(L.t("¿Pasa por aquí?", "Does it pass here?"))
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $texto, isPresented: $escribiendo, placement: .navigationBarDrawer(displayMode: .always),
                        prompt: L.t("Calle, dirección o paradero", "Street, address or stop"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L.t("Cerrar", "Close")) { dismiss() }
                }
            }
        }
        .onChange(of: consulta) { _, _ in verTodas = false }
        .task(id: soloLocal ? "" : consulta) { await buscarDirecciones() }
        .onDisappear { activa?.cancel() }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .tint(Color.appAccent)
        .seguirTemaForzado()
    }

    private func fila(_ titulo: String, detalle: String, icono: String, accion: @escaping () -> Void) -> some View {
        Button(action: accion) {
            HStack(spacing: 12) {
                Image(systemName: icono).foregroundStyle(Color.appAccent).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(titulo).font(.body)
                    if !detalle.isEmpty { Text(detalle).font(.subheadline).foregroundStyle(.secondary) }
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary).accessibilityHidden(true)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func seleccionar(_ nombre: String, _ punto: CLLocationCoordinate2D, _ parada: ConsultaCalleRuta.Parada? = nil) {
        guard let resultado = ConsultaCalleRuta(nombre: nombre, punto: punto, modelo: modelo, elegida: parada) else { return }
        elegir(resultado)
        dismiss()
    }

    @MainActor
    private func buscarDirecciones() async {
        guard !Task.isCancelled else { return }
        activa?.cancel()
        activa = nil
        direcciones = []
        fallo = false
        buscando = false
        let texto = consulta
        guard !soloLocal, texto.count >= 3 else { return }
        buscando = true
        try? await Task.sleep(for: .milliseconds(300))
        guard !Task.isCancelled, !soloLocal else { return }

        let rect = MKPolyline(coordinates: modelo.shape, count: modelo.shape.count).boundingMapRect
        let margen = 12_000 * MKMapPointsPerMeterAtLatitude(rect.origin.coordinate.latitude)
        let zona = rect.insetBy(dx: -margen, dy: -margen)
        let solicitud = MKLocalSearch.Request()
        solicitud.naturalLanguageQuery = texto
        solicitud.region = MKCoordinateRegion(zona)
        solicitud.resultTypes = [.address, .pointOfInterest]
        let busqueda = MKLocalSearch(request: solicitud)
        activa = busqueda
        defer {
            if activa === busqueda { activa = nil; buscando = false }
        }
        do {
            let respuesta = try await busqueda.start()
            guard !Task.isCancelled, activa === busqueda, !soloLocal else { return }
            direcciones = respuesta.mapItems.compactMap { item in
                let punto = item.placemark.coordinate
                guard CLLocationCoordinate2DIsValid(punto), zona.contains(MKMapPoint(punto)) else { return nil }
                let nombre = item.name ?? texto
                let calle = [item.placemark.thoroughfare, item.placemark.subThoroughfare]
                    .compactMap { $0 }.joined(separator: " ")
                let detalle = [calle, item.placemark.subLocality, item.placemark.locality]
                    .compactMap { $0 }.filter { !$0.isEmpty && !nombre.localizedStandardContains($0) }
                    .joined(separator: ", ")
                return Direccion(nombre: nombre, detalle: detalle, punto: punto)
            }
        } catch {
            guard !Task.isCancelled, activa === busqueda else { return }
            fallo = (error as? MKError)?.code != .placemarkNotFound
        }
    }
}

struct PanelConsultaCalleRuta: View {
    let consulta: ConsultaCalleRuta
    @ObservedObject var modelo: NavegacionRutaViewModel
    let volver: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: consulta.proyeccion.isOnRoute ? "checkmark.circle.fill" : "location.slash")
                    .font(.title2)
                    .foregroundStyle(consulta.proyeccion.isOnRoute ? Color.appAccent : Color.secondary)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(consulta.respuesta).font(.headline).accessibilityAddTraits(.isHeader)
                    Text(consulta.nombre).font(.subheadline)
                    if !consulta.esParadero {
                        Text(L.f("A {0} del recorrido en línea recta", "{0} from the route in a straight line",
                                 [ConsultaCalleRuta.distancia(consulta.proyeccion.distanceToRoute)]))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            if let parada = consulta.parada, let metros = consulta.distanciaParada {
                if !consulta.esParadero {
                    Label(L.f("Paradero {0} a {1} en línea recta", "Stop {0}, {1} away in a straight line",
                              [parada.paradero.nombreVisible, ConsultaCalleRuta.distancia(metros)]),
                          systemImage: "bus.fill")
                        .font(.subheadline)
                }
                if modelo.yaPaso(parada) {
                    Text(L.t("Ya pasaste este paradero", "You already passed this stop")).foregroundStyle(.secondary)
                } else if parada.fraccion == 0 {
                    Text(L.t("Inicio del recorrido", "Route start")).foregroundStyle(.secondary)
                } else if metros <= RutasViewModel.radioCercaMetros || consulta.esParadero {
                    Button {
                        modelo.elegirDestino(parada)
                        AppHaptics.selection()
                        volver()
                    } label: {
                        Label(L.t("Elegir esta bajada", "Set as drop-off stop"), systemImage: "flag.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(BotonTracking())
                }
            }
            Button(action: volver) {
                Text(L.t("Volver al recorrido", "Back to route"))
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .font(.body.weight(.medium))
            .foregroundStyle(Color.appAccent)
            .buttonStyle(.plain)
        }
        .padding(16)
    }
}
