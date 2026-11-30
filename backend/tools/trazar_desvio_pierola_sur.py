#!/usr/bin/env python3
"""Traza el desvío oficial para las líneas que bajan por la Av. Nicolás de Piérola.

Fuentes, consultadas el 30/11/2026:

- Aviso de la Municipalidad Provincial de Trujillo con planos de desvío
  (Facebook munitruGMCRR, post 122322985742141403, 03/11/2026). Cierra el cruce
  de las avenidas Manuel Vera Enríquez, Teodoro Valcárcel y Nicolás de Piérola y
  dice que «para dirigirse desde la avenida Nicolás de Piérola hacia la avenida
  Mansiche, se ha establecido el ingreso a la vía auxiliar». Su plano «De Av.
  Nicolás de Piérola a Av. Mansiche» marca el ingreso a la vía auxiliar a la
  altura de la I. E. Hermanos Blanco.
- Sol TV (10/11/2026) pone la Av. Nicolás de Piérola, «desde el bypass hasta el
  Hospital Primavera», entre los tramos con más restricciones.

Las líneas que bajan por Piérola hacia el centro (M-34 «A» y las que comparten
su tramo) doblan normalmente por Teodoro Valcárcel y Vera Enríquez, justo en el
cruce cerrado. El camino entra a la vía auxiliar, como manda el aviso, hasta la
Av. Mansiche. El aviso no dice cómo seguir hacia el centro: desde la Av. Mansiche
el camino lo elige OSRM (red de OpenStreetMap, respeta sentidos y giros) hasta
retomar la ruta en la Av. España, pasando el cruce con Vera Enríquez.

En OpenStreetMap la calzada principal no tiene un giro permitido hacia la vía
auxiliar; el aviso sí lo indica, así que el camino entra a la auxiliar por su
primer tramo. Guarda tools/prueba-desvio/desvio-via-auxiliar-pierola.gpx, que lee
generar_incidencias_presentacion.py. El GPX desvio-M-34-A.gpx sigue siendo solo
el recorrido de prueba del iPhone (simular-en-iphone.sh).

Se ejecuta a mano cuando cambien el feed o el aviso; no forma parte del backend.
Uso, desde RutaUTP/backend:

    .venv/bin/python tools/trazar_desvio_pierola_sur.py
    .venv/bin/python tools/generar_incidencias_presentacion.py
"""
from __future__ import annotations

import json
import math
from pathlib import Path
import sys
import urllib.request
from xml.sax.saxutils import escape

HERRAMIENTAS = Path(__file__).resolve().parent
sys.path.insert(0, str(HERRAMIENTAS.parent))
sys.path.insert(0, str(HERRAMIENTAS))

import generar_incidencias_presentacion as gen  # noqa: E402
from rutautp_backend.gtfs import load_feed  # noqa: E402

ARCHIVO = gen.DESVIOS / "desvio-via-auxiliar-pierola.gpx"
# Primeros vértices de la vía auxiliar de Piérola en OSM (vía 519708751), donde
# el plano de la MPT marca su ingreso, y un vértice de su tramo al sur del cruce
# (vía 1188694168). OSRM no sabe del cierre: sin este punto volvería a doblar
# por Teodoro Valcárcel.
INGRESO_AUXILIAR = (-8.09531, -79.03905)
AUXILIAR_SUR = (-8.10254, -79.03581)
# Cruce de Vera Enríquez con la Av. España, según OSM. El camino retoma la ruta
# DESPUES_ESPANA_M más allá, ya sobre la Av. España.
CRUCE_VERA_ESPANA = (-8.106291, -79.029054)
DESPUES_ESPANA_M = 150
ANTES_M = 250
# Tramo cerrado de Teodoro Valcárcel, entre Piérola y Vera Enríquez: el camino
# puede cruzarlo, pero no recorrerlo.
VALCARCEL_CERRADO = ((-8.10148, -79.03619), (-8.10112, -79.03551))
VIA = "Vía auxiliar de Piérola, Avenida Mansiche y Avenida Gerónimo de la Torre"


def osrm(puntos):
    coordenadas = ";".join(f"{lon:.6f},{lat:.6f}" for lat, lon in puntos)
    url = (f"https://router.project-osrm.org/route/v1/driving/{coordenadas}"
           "?overview=full&geometries=geojson&continue_straight=true")
    pedido = urllib.request.Request(url, headers={"User-Agent": "trazador-desvios/1.0"})
    ruta = json.load(urllib.request.urlopen(pedido, timeout=60))["routes"][0]
    return [(lat, lon) for lon, lat in ruta["geometry"]["coordinates"]]


def a_segmento(p, a, b):
    kx, ky = 111_320 * math.cos(math.radians(p[0])), 110_574
    ax, ay, bx, by = (a[1]-p[1])*kx, (a[0]-p[0])*ky, (b[1]-p[1])*kx, (b[0]-p[0])*ky
    dx, dy = bx - ax, by - ay
    t = 0 if dx == dy == 0 else max(0, min(1, -(ax*dx + ay*dy) / (dx*dx + dy*dy)))
    return math.hypot(ax + t*dx, ay + t*dy)


def main():
    feed = load_feed(gen.GTFS)
    shape = list(feed.get(gen.LINEA_A).shape)
    ingreso = gen.metros_hasta(shape, INGRESO_AUXILIAR)
    retoma = gen.metros_hasta(shape, CRUCE_VERA_ESPANA) + DESPUES_ESPANA_M
    if not 0 < ingreso < retoma:
        raise SystemExit("la M-34 «A» ya no baja por Piérola hasta Vera Enríquez")
    # Antes del ingreso, el camino va por la propia ruta de la línea.
    previo = gen.tramo_de(shape, max(0.0, ingreso - ANTES_M), ingreso)[:-1]
    camino = [*previo, *osrm([INGRESO_AUXILIAR, AUXILIAR_SUR, gen.punto_en(shape, retoma)])]
    densos = gen.rellenar(camino, 10)
    sobre_valcarcel = sum(gen.haversine_m(*a, *b) for a, b in zip(densos, densos[1:])
                          if max(a_segmento(a, *VALCARCEL_CERRADO), a_segmento(b, *VALCARCEL_CERRADO)) <= 10)
    if sobre_valcarcel > 20:
        raise SystemExit(f"el camino recorre {sobre_valcarcel:.0f} m de Teodoro Valcárcel cerrada")
    largo = sum(gen.haversine_m(*a, *b) for a, b in zip(camino, camino[1:]))
    ARCHIVO.write_text(
        '<?xml version="1.0" encoding="UTF-8"?>\n'
        '<gpx version="1.1" creator="RutaUTP trazar_desvio_pierola_sur.py">\n'
        "  <metadata><desc>Desvío oficial MPT (03/11/2026) para las líneas que bajan por la Av. "
        "Nicolás de Piérola: vía auxiliar hasta la Av. Mansiche y regreso por Gerónimo de la Torre "
        f"y Vera Enríquez.</desc><keywords>{escape(VIA)}</keywords></metadata>\n"
        + "".join(f'  <wpt lat="{lat:.6f}" lon="{lon:.6f}"></wpt>\n' for lat, lon in camino)
        + "</gpx>\n", encoding="utf-8")
    print(f"{ARCHIVO.name}: {len(camino)} puntos, {largo:.0f} m")


if __name__ == "__main__":
    main()
