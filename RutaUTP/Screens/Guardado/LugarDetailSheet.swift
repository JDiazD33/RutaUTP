//
//  LugarDetailSheet.swift
//  RutaUTP
//
//  Mapa a pantalla completa de un lugar guardado.
//
//  Muestra el mapa, las acciones para planear la visita y la opción de
//  quitarlo de guardados.
//

import SwiftUI
import MapKit
import CoreLocation

// MARK: - Lugar Detail Sheet
struct LugarDetailSheet: View {
    let lugar: LugarGuardado
    let locationService: LocationServiceProtocol
    let onEliminar: () -> Bool
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var router: AppRouter
    @Environment(\.accessibilityReduceMotion) private var reducirMovimiento
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @StateObject private var ubicacion = UbicacionMapaLugar()
    @State private var mostrarUsuario = false
    @State private var estilo: EstiloMapa = .estandar
    @State private var fichaExpandida = true
    @State private var lugarCoord: CLLocationCoordinate2D?
    @State private var buscandoCoord = true
    @State private var intento = 0
    @State private var geocoder = CLGeocoder()
    @State private var navegando = false
    @State private var confirmarEliminar = false
    @State private var errorAlEliminar = false
    @State private var camera: MapCameraPosition = .automatic

    private enum EstiloMapa: CaseIterable {
        case estandar, satelital, hibrido

        var nombre: String {
            switch self {
            case .estandar: L.t("Estándar", "Standard")
            case .satelital: L.t("Satelital", "Satellite")
            case .hibrido: L.t("Híbrido", "Hybrid")
            }
        }

        var estilo: MapStyle {
            switch self {
            case .estandar: .standard(elevation: .flat)
            case .satelital: .imagery(elevation: .flat)
            case .hibrido: .hybrid(elevation: .flat)
            }
        }
    }

    var body: some View {
        GeometryReader { geometria in
            Group {
                if let coord = lugarCoord {
                    Map(position: $camera, interactionModes: .all) {
                        Marker(lugar.nombre, systemImage: lugar.icono, coordinate: coord)
                            .tint(Color.primaryFill)
                        if mostrarUsuario { UserAnnotation() }
                    }
                    .mapStyle(estilo.estilo)
                    .mapControls { MapCompass() }
                    .onMapCameraChange(frequency: .continuous) { _ in
                        if ubicacion.buscando && camera.positionedByUser { ubicacion.interactuar() }
                    }
                } else {
                    estadoDireccion
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .safeAreaInset(edge: .top, spacing: 0) { controlesMapa }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                let limite = geometria.size.height * 0.46
                ViewThatFits(in: .vertical) {
                    ficha.fixedSize(horizontal: false, vertical: true)
                    ScrollView { ficha }.frame(height: limite)
                }
                .frame(maxHeight: limite)
                .fixedSize(horizontal: false, vertical: true)
                .background(.regularMaterial)
                .overlay(alignment: .top) { Divider() }
            }
        }
        .foregroundStyle(Color.onSurface)
        .seguirTemaForzado()
        .task(id: intento) { await resolverCoordenadas() }
        .onReceive(locationService.authorizationPublisher) { mostrarUsuario = $0.isAuthorized }
        .onChange(of: ubicacion.revisionCamara) {
            if let centro = ubicacion.centro, locationService.authorizationStatus.isAuthorized {
                moverCamara(a: centro)
            }
        }
        .onDisappear {
            geocoder.cancelGeocode()
            ubicacion.cancelar()
        }
        .confirmationDialog(L.t("¿Quitar este lugar de guardados?", "Remove this saved place?"),
                            isPresented: $confirmarEliminar, titleVisibility: .visible) {
            Button(L.t("Quitar lugar", "Remove place"), role: .destructive) {
                if onEliminar() {
                    dismiss()
                } else {
                    errorAlEliminar = true
                }
            }
            Button(L.t("Cancelar", "Cancel"), role: .cancel) { }
        }
        .alert(L.t("No se pudo quitar el lugar", "Unable to remove place"), isPresented: $errorAlEliminar) {
            Button(L.t("Aceptar", "OK"), role: .cancel) { }
        } message: {
            Text(L.t("Los datos guardados se conservaron. Revisa tus lugares en Guardado antes de volver a intentarlo.",
                     "Your saved data was preserved. Check your places in Saved before trying again."))
        }
    }

    private var controlesMapa: some View {
        HStack(alignment: .top) {
            Button { dismiss() } label: {
                iconoControl("xmark").background(.regularMaterial, in: Circle())
            }
            .accessibilityLabel(L.t("Cerrar", "Close"))
            Spacer()
            if let coord = lugarCoord {
                HStack(spacing: 0) {
                    Menu {
                        Picker(L.t("Cambiar tipo de mapa", "Change map style"), selection: $estilo) {
                            ForEach(EstiloMapa.allCases, id: \.self) { opcion in
                                Text(opcion.nombre).tag(opcion)
                            }
                        }
                    } label: { iconoControl("square.3.layers.3d") }
                    .accessibilityLabel(L.t("Cambiar tipo de mapa", "Change map style"))
                    .accessibilityValue(estilo.nombre)

                    Divider().frame(height: 20)
                    Button {
                        ubicacion.buscar(desde: locationService)
                    } label: {
                        if ubicacion.buscando {
                            ProgressView().frame(minWidth: 44, minHeight: 44)
                        } else {
                            iconoControl("location")
                        }
                    }
                    .accessibilityLabel(L.t("Mi ubicación", "My location"))
                    .disabled(ubicacion.buscando)

                    Divider().frame(height: 20)
                    Button {
                        ubicacion.interactuar()
                        moverCamara(a: coord)
                    } label: { iconoControl("mappin.and.ellipse") }
                    .accessibilityLabel(L.t("Centrar en el lugar guardado", "Center on saved place"))
                }
                .background(.regularMaterial, in: Capsule())
            }
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
    }

    private func iconoControl(_ simbolo: String) -> some View {
        Image(systemName: simbolo)
            .font(.body.weight(.semibold))
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
    }

    private var estadoDireccion: some View {
        VStack(spacing: 10) {
            if buscandoCoord {
                ProgressView(L.t("Localizando el lugar…", "Locating this place…"))
            } else {
                Image(systemName: "mappin.slash.circle").font(.title).accessibilityHidden(true)
                Text(L.t("No pudimos localizar esta dirección.", "We could not locate this address."))
                Button(L.t("Reintentar", "Try again")) { intento += 1 }
                    .frame(minHeight: 44)
                    .tint(Color.appAccent)
            }
        }
        .font(.subheadline)
        .multilineTextAlignment(.center)
        .padding(.horizontal)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.appBackground)
    }

    private var ficha: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let aviso = ubicacion.aviso {
                Text(aviso).font(.footnote).foregroundStyle(.secondary)
            }
            HStack(spacing: 8) {
                Button {
                    withAnimation(reducirMovimiento ? nil : .easeInOut(duration: 0.2)) {
                        fichaExpandida.toggle()
                    }
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: lugar.icono)
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(Color.appAccent)
                            .frame(minWidth: 44, minHeight: 44)
                            .background(Color.appAccent.opacity(0.12), in: Circle())
                        VStack(alignment: .leading, spacing: 3) {
                            Text(lugar.nombre).font(.title3.bold())
                            if fichaExpandida && !lugar.direccion.isEmpty {
                                Text(lugar.direccion).font(.subheadline).foregroundStyle(.secondary)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        Image(systemName: fichaExpandida ? "chevron.down" : "chevron.up")
                            .font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
                    }
                    .multilineTextAlignment(.leading)
                    .contentShape(Rectangle())
                }
                .accessibilityHint(fichaExpandida ? L.t("Ocultar detalles", "Hide details")
                                                  : L.t("Mostrar detalles", "Show details"))
                if !lugar.esFijo {
                    Button(role: .destructive) { confirmarEliminar = true } label: {
                        iconoControl("trash").foregroundStyle(.secondary)
                    }
                    .accessibilityLabel(L.t("Quitar de mis lugares", "Remove from my places"))
                }
            }
            .buttonStyle(.plain)

            if fichaExpandida {
                let layout = dynamicTypeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
                    : AnyLayout(HStackLayout(spacing: 12))
                if lugar.esFijo || lugar.esFrecuente {
                    layout {
                        if lugar.esFijo {
                            Label(L.t("Mi sede de trabajo", "My workplace"), systemImage: "pin.fill")
                        }
                        if lugar.esFrecuente {
                            Label(L.t("Frecuente", "Frequent"), systemImage: "star.fill")
                        }
                    }
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                }
                layout {
                    Button { abrirDestino(transporte: false) } label: {
                        Label(L.t("Cómo llegar", "How to get there"), systemImage: "arrow.turn.up.right")
                            .frame(maxWidth: .infinity, minHeight: 32)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Color.primaryFill)
                    .foregroundStyle(Color.onPrimaryFill)

                    Button { abrirDestino(transporte: true) } label: {
                        Label(L.t("Transporte cercano", "Nearby transit"), systemImage: "bus.fill")
                            .frame(maxWidth: .infinity, minHeight: 32)
                    }
                    .buttonStyle(.bordered)
                    .tint(Color.appAccent)
                    .accessibilityHint(L.t("Líneas con paradero a menos de 300 m del lugar.",
                                           "Routes with a stop within 300 m of this place."))
                }
                .font(.subheadline.weight(.semibold))
                .buttonBorderShape(.roundedRectangle(radius: 14))
                .disabled(lugarCoord == nil || navegando)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private func abrirDestino(transporte: Bool) {
        guard let coord = lugarCoord, !navegando else { return }
        navegando = true
        let destino = DestinoPendiente(titulo: lugar.nombre, lat: coord.latitude, lon: coord.longitude)
        if transporte {
            router.lugarCercanoPendiente = destino
        } else {
            router.destinoPendiente = destino
        }
        dismiss()
        router.navigate(to: transporte ? .rutas : .mapaPrincipal)
    }

    @MainActor
    private func resolverCoordenadas() async {
        buscandoCoord = true
        defer { buscandoCoord = false }
        if let coord = lugar.coordinate, CLLocationCoordinate2DIsValid(coord) {
            mostrarLugar(coord)
            return
        }
        guard !lugar.direccion.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        do {
            let resultados = try await geocoder.geocodeAddressString("\(lugar.direccion), Trujillo, Perú")
            guard !Task.isCancelled,
                  let coord = resultados.first?.location?.coordinate,
                  CLLocationCoordinate2DIsValid(coord) else { return }
            mostrarLugar(coord)
        } catch {
            // Sin ubicación válida, las acciones permanecen deshabilitadas.
        }
    }

    private func mostrarLugar(_ coord: CLLocationCoordinate2D) {
        lugarCoord = coord
        camera = .region(regionCercana(a: coord))
    }

    private func moverCamara(a coord: CLLocationCoordinate2D) {
        withAnimation(reducirMovimiento ? nil : .easeInOut(duration: 0.3)) {
            camera = .region(regionCercana(a: coord))
        }
    }

    private func regionCercana(a coord: CLLocationCoordinate2D) -> MKCoordinateRegion {
        MKCoordinateRegion(center: coord, latitudinalMeters: 450, longitudinalMeters: 450)
    }
}
