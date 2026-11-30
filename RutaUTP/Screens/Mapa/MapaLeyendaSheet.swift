//
//  MapaLeyendaSheet.swift
//  RutaUTP
//
//  Leyenda del Mapa: qué significa cada símbolo, color y trazo. Se abre con el
//  botón «?» que va encima de los botones de marcador y de ubicación.
//

import SwiftUI
import MapKit

/// Explica lo que se ve en el mapa con los mismos dibujos del mapa. Los colores
/// cambian con la temática de la empresa, por eso las filas muestran los
/// marcadores reales en vez de nombrar colores.
struct MapaLeyendaSheet: View {
    let vm: MapaViewModel
    @Environment(\.dismiss) private var dismiss
    @AppStorage(SeniasService.llaveModo) private var modoSenias = false


    var body: some View {
        NavigationStack {
            List {
                seccionTuDestino
                seccionTransporte
                seccionRuta
                seccionAvisos
                seccionNegocios
                seccionBotones
            }
            .navigationTitle(L.t("Leyenda del mapa", "Map legend"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(L.t("Cerrar", "Close")) { dismiss() }
                }
            }
        }
        .tint(Color.appAccent)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .seguirTemaForzado()
    }

    // MARK: - Secciones

    private var seccionTuDestino: some View {
        Section(L.t("Tú y tu destino", "You and your destination")) {
            FilaLeyenda(titulo: L.t("Tu ubicación", "Your location"),
                        detalle: L.t("Se mueve contigo.", "It moves with you.")) {
                PulsingUserMarker()
            }
            FilaLeyenda(titulo: L.t("Destino", "Destination"),
                        detalle: L.t("El lugar que buscaste.", "The place you searched for.")) {
                MarcadorDestinoBuscado(titulo: L.t("Destino", "Destination"))
            }
            FilaLeyenda(titulo: L.t("Mi punto", "My point"),
                        detalle: L.t("Lo pones con el botón de marcador. Tócalo para quitarlo.",
                                     "You drop it with the marker button. Tap it to remove it.")) {
                MarcadorPin()
            }
            // La misma referencia que dibuja el mapa: el campus o la sede.
            if vm.utpComoReferencia {
                FilaLeyenda(titulo: L.t("Campus UTP Trujillo", "UTP Trujillo campus"),
                            detalle: L.t("Referencia para tus rutas.", "Reference point for your routes.")) {
                    MarcadorCampusUTP(busesUTPActivos: vm.busesUTPActivos)
                }
            } else if let sede = vm.sedeTrabajo {
                FilaLeyenda(titulo: sede.nombre,
                            detalle: L.t("Tu sede de trabajo.", "Your workplace.")) {
                    MarcadorSedeTrabajo(sede: sede)
                }
            }
        }
    }

    private var seccionTransporte: some View {
        Section(L.t("Transporte", "Transport")) {
            FilaLeyenda(titulo: L.t("Micro o combi", "Bus or minibus"),
                        detalle: L.t("La franja es el color de su línea y la flecha, hacia dónde va. Tócalo para ver su ficha.",
                                     "The stripe is its line's color and the arrow shows where it's heading. Tap it to see its details.")) {
                EtiquetaBus(linea: "M-34", color: .appPrimary, heading: 45)
            }
            FilaLeyenda(titulo: L.t("Ocupación", "Occupancy"),
                        detalle: L.f("En las tarjetas: {0}, {1} o {2}. El rojo indica que va lleno.",
                                     "On the cards: {0}, {1} or {2}. Red means it's full.",
                                     [BusOccupancyState.empty.title, BusOccupancyState.space.title,
                                      BusOccupancyState.full.title])) {
                Image(systemName: "person.2.fill")
                    .font(.title3)
                    .foregroundStyle(Color.red)
            }
        }
    }

    private var seccionRuta: some View {
        Section(L.t("Tu ruta", "Your route")) {
            FilaLeyenda(titulo: L.t("Tramo en micro", "Bus leg"),
                        detalle: L.t("Línea continua del color de la línea.", "Solid line in the line's color.")) {
                MuestraLinea(punteada: false, tinta: .appPrimary)
            }
            FilaLeyenda(titulo: L.t("Tramo a pie", "Walking leg"),
                        detalle: L.t("Línea punteada.", "Dotted line.")) {
                MuestraLinea(punteada: true, tinta: .secondary)
            }
            FilaLeyenda(titulo: L.t("Sube aquí", "Board here"),
                        detalle: L.t("Paradero donde tomas el micro.", "Stop where you take the bus.")) {
                TransitStopMarker(number: "1", title: L.t("SUBE", "BOARD"), color: .secondary)
            }
            FilaLeyenda(titulo: L.t("Baja aquí", "Get off here"),
                        detalle: L.t("Paradero donde bajas. Es naranja si luego cambias de línea.",
                                     "Stop where you get off. It's orange if you change lines next.")) {
                TransitStopMarker(number: "2", title: L.t("BAJA", "EXIT"), color: .appPrimary)
            }
            FilaLeyenda(titulo: L.t("Cambia de línea", "Change lines"),
                        detalle: L.t("Paradero donde subes a la segunda línea. Lleva su color.",
                                     "Stop where you board the second line. It has that line's color.")) {
                TransitStopMarker(number: "3", title: L.t("CAMBIA", "CHANGE"), color: .indigo)
            }
        }
    }

    private var seccionAvisos: some View {
        Section {
            ForEach(MotivoCambioRuta.allCases) { motivo in
                FilaLeyenda(titulo: motivo.tituloAviso) {
                    MarcadorCambioRuta(motivo: motivo)
                }
            }
            FilaLeyenda(titulo: L.t("Aviso con el mapa alejado", "Report when zoomed out"),
                        detalle: L.t("Acerca el mapa para ver su icono.", "Zoom in to see its icon.")) {
                PuntoCambioRuta(motivo: .desvio)
            }
            FilaLeyenda(titulo: L.t("Calle por la que va ahora", "Street it now takes")) {
                MuestraLinea(punteada: false)
            }
            FilaLeyenda(titulo: L.t("Tramo que deja de recorrer", "Stretch it no longer covers")) {
                MuestraLinea(punteada: true)
            }
        } header: {
            Text(L.t("Avisos de la comunidad", "Community reports"))
        } footer: {
            Text(L.t("Tócalos para ver qué líneas cambian.", "Tap them to see which lines change."))
        }
    }

    private var seccionNegocios: some View {
        Section(L.t("Negocios y lugares", "Businesses and places")) {
            FilaLeyenda(titulo: L.t("Negocio con cupón", "Business with a coupon"),
                        detalle: L.t("Lleva un ticket y se balancea mientras el cupón de demostración está vigente.",
                                     "It has a ticket and sways while the demo coupon is valid.")) {
                NegocioBubbleMarker(negocio: negocioMuestra(conCupon: true))
            }
            FilaLeyenda(titulo: L.t("Negocio sin cupón", "Business without a coupon"),
                        detalle: L.t("Ahora no tiene un cupón vigente.", "It has no valid coupon right now.")) {
                NegocioBubbleMarker(negocio: negocioMuestra(conCupon: false))
            }
            FilaLeyenda(titulo: L.t("Lugar de Apple Maps", "Apple Maps place"),
                        detalle: L.t("Local cerca de tu ruta. Es más pequeño y no se mueve.",
                                     "A place near your route. It's smaller and doesn't move.")) {
                LugarBubbleMarker(lugar: lugarMuestra)
            }
        }
    }

    private var seccionBotones: some View {
        Section(L.t("Botones del mapa", "Map buttons")) {
            FilaLeyenda(titulo: L.t("Reportar", "Report"),
                        detalle: L.t("Avisa a la comunidad de alertas, tráfico o cambios en una línea.",
                                     "Tell the community about alerts, traffic or changes on a line.")) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.onPrimaryFill)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 9)
                    .background(Capsule().fill(Color.primaryFill))
            }
            FilaLeyenda(titulo: L.t("Colocar un marcador en el mapa", "Drop a marker on the map"),
                        detalle: L.t("Mueve el mapa. El punto se selecciona tras un segundo sin moverlo",
                                     "Move the map. The point is selected after one second without movement")) {
                IconoControlMapa(simbolo: "mappin.and.ellipse")
            }
            FilaLeyenda(titulo: L.t("Centrar en mi ubicación", "Center on my location"),
                        detalle: L.t("En gris, aún no hay ubicación.", "Gray means there's no location yet.")) {
                BotonMiUbicacion(tieneUbicacion: true) {}
                    .allowsHitTesting(false)
            }
            if modoSenias {
                FilaLeyenda(titulo: L.t("Video en lengua de señas", "Sign language video"),
                            detalle: L.t("Toca el elemento para ver su seña.", "Tap the item to see its sign.")) {
                    Image(systemName: "hand.raised.fill")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Color.appAccent)
                        .padding(5)
                        .background(
                            Circle()
                                .fill(Color(.systemBackground))
                                .shadow(color: .black.opacity(0.18), radius: 2, x: 0, y: 1)
                        )
                }
            }
        }
    }

    // MARK: - Muestras

    /// Negocio de ejemplo para dibujar la burbuja; no aparece en el mapa.
    private func negocioMuestra(conCupon: Bool) -> Negocio {
        let vacio = TextoBilingue(es: "", en: nil)
        return Negocio(id: conCupon ? "leyenda-con-cupon" : "leyenda-sin-cupon",
                       nombre: "", categoria: conCupon ? .cafeteria : .menu,
                       latitud: 0, longitud: 0, direccion: "", distrito: "",
                       promoCorta: vacio, promoDetalle: vacio,
                       cupon: conCupon ? CuponNegocio(codigo: "", detalle: vacio,
                                                      condiciones: vacio, vence: nil) : nil,
                       horario: vacio, telefono: nil, patrocinado: false, calificacion: nil)
    }

    /// Lugar de ejemplo para dibujar su burbuja; no consulta Apple Maps.
    private var lugarMuestra: LugarEnRuta {
        LugarEnRuta(id: "leyenda-lugar", nombre: "", categoria: .menu, tipo: "",
                    coordinate: CLLocationCoordinate2D(latitude: 0, longitude: 0),
                    desvioM: 0, mapItem: MKMapItem.forCurrentLocation())
    }
}

/// Círculo de los controles del mapa. Lo comparten la leyenda, el marcador y la
/// muestra de la leyenda para que se lean como un solo grupo.
struct IconoControlMapa: View {
    let simbolo: String

    var body: some View {
        Image(systemName: simbolo)
            .font(.system(size: 18, weight: .semibold))
            .foregroundStyle(Color.onSurface)
            .frame(width: 44, height: 44)
            .background(
                Circle().fill(Color.surfaceContainerLow)
            )
            .overlay(
                Circle().stroke(Color.outlineVariant.opacity(0.4), lineWidth: 0.5)
            )
            .shadow(color: .black.opacity(0.08), radius: 4)
    }
}

/// Fila de la leyenda: el dibujo del mapa a la izquierda y qué significa.
/// El dibujo es decorativo; VoiceOver lee el título y la explicación juntos.
private struct FilaLeyenda<Muestra: View>: View {
    let titulo: String
    var detalle: String? = nil
    @ViewBuilder let muestra: () -> Muestra

    var body: some View {
        HStack(spacing: 14) {
            muestra()
                // El texto crece con Dynamic Type; el dibujo conserva el tamaño
                // del mapa para no empujar la explicación fuera de la fila.
                .dynamicTypeSize(...DynamicTypeSize.large)
                .frame(width: 104)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(titulo)
                    .font(.body)
                    .foregroundStyle(Color.onSurface)
                if let detalle {
                    Text(detalle)
                        .font(.footnote)
                        .foregroundStyle(Color.onSurfaceVariant)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}
