#!/usr/bin/env python3
"""Traza el desvío de subida por el cierre de la Av. Nicolás de Piérola.

La MPT cerró el cruce de las avenidas Vera Enríquez, Teodoro Valcárcel y
Nicolás de Piérola y el tramo de Piérola que sube desde la Av. América Norte
(aviso del 03/11/2026, Facebook munitruGMCRR, post 122322985742141403). Para ir
de la Av. España a Piérola, el aviso manda seguir por Vera Enríquez y Federico
Chopin, y luego por Franz Liszt, Sibelius y Dunker Lavalle.

En la calle los micros ya no usan Vera Enríquez ni Chopin (observado por el
equipo el 30/11/2026 en la M-34 «A», las Z y las de Huanchaco). Desde la Av.
España doblan en la Calle Agricultura, suben por la Av. Salvador Lara junto al
Colegio Nacional San Juan y toman la Av. Carlos Valderrama hasta el óvalo de la
Av. Teodoro Valcárcel, en la urbanización Primavera («óvalo Primavera»). Desde
ahí siguen el final del desvío oficial por Sibelius, Mercedes Ayarza y Dunker
La Valle, y retoman Piérola pasado el cierre, rumbo al óvalo de la Av. América
Oeste. Las líneas que llegan por Nápoles y la Av. Mansiche siguen por la Av.
América Norte hasta Carlos Valderrama.

Para cada línea del GTFS que sube por el tramo cerrado pide a OSRM (red de
OpenStreetMap, respeta los sentidos) ese camino, con el rumbo de cada calzada
para que no tome la del otro sentido. Comprueba que pase por el óvalo y que no
recorra Piérola, Vera Enríquez ni la Valcárcel cerradas (cruzarlas sí), y guarda
tools/prueba-desvio/desvio-pierola-<routeId>.gpx con sus calles en <keywords>,
que lee generar_incidencias_presentacion.py. Borra los GPX de ese nombre que ya
no correspondan a ninguna línea. Se ejecuta a mano cuando cambie el feed o el
desvío; no forma parte del backend.

Uso, desde RutaUTP/backend:

    .venv/bin/python tools/trazar_desvio_pierola.py
    .venv/bin/python tools/generar_incidencias_presentacion.py
"""
import json
import math
from pathlib import Path
import sys
import urllib.request
from xml.sax.saxutils import escape

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "backend"))

from rutautp_backend.gtfs import load_feed  # noqa: E402

DESTINO = ROOT / "tools" / "prueba-desvio"
# Puntos según OpenStreetMap (30/11/2026).
CRUCE = (-8.10148, -79.03619)          # Piérola, Valcárcel y Vera Enríquez: cerrado
INICIO_CIERRE = (-8.10575, -79.03443)  # Piérola: entrada desde la Av. Mansiche
FIN_CIERRE = (-8.09620, -79.03830)     # Piérola: regreso por el Pasaje E. Dunker La Valle
SALIDA_ESPANA = (-8.10573, -79.02771)  # la Calle Agricultura sale de la Av. España
OVALO_PRIMAVERA = (-8.09877, -79.03434)
# Puntos de paso: ((lat, lon), rumbo de su calzada, margen en grados).
AGRICULTURA = ((-8.104947, -79.028502), 315, 30)
AMERICA_NORTE = ((-8.101595, -79.032191), 28, 30)       # calzada al noreste, pasado Vera Enríquez
CARLOS_VALDERRAMA = ((-8.099476, -79.032785), 297, 30)  # calzada al noroeste, antes del óvalo
SIBELIUS = ((-8.098396, -79.035293), 292, 45)
DUNKER = ((-8.09628, -79.037775), 246, 45)
DESDE_ESPANA = ((AGRICULTURA, CARLOS_VALDERRAMA, SIBELIUS, DUNKER),
                "Salvador Lara, Carlos Valderrama, óvalo Primavera, Sibelius y Dunker La Valle")
DESDE_MANSICHE = ((AMERICA_NORTE, CARLOS_VALDERRAMA, SIBELIUS, DUNKER),
                  "América Norte, Carlos Valderrama, óvalo Primavera, Sibelius y Dunker La Valle")
# Tramos cerrados: el desvío puede cruzarlos, no recorrerlos.
PIEROLA_CERRADA = (INICIO_CIERRE, CRUCE, FIN_CIERRE)
VERA_ENRIQUEZ = ((-8.10629, -79.02893), (-8.10513, -79.03016), (-8.10302, -79.03296),
                 (-8.10152, -79.03504), (-8.10095, -79.03548))
VALCARCEL_CERRADA = (CRUCE, (-8.10112, -79.03551), (-8.09896, -79.03437))
CERCA_M = 25  # una pasada de la línea por un punto


def metros(a, b):
    lat = math.radians((a[0] + b[0]) / 2)
    return math.hypot((a[0] - b[0]) * 110_574, (a[1] - b[1]) * 111_320 * math.cos(lat))


def rumbo(a, b):
    y = (b[1] - a[1]) * math.cos(math.radians(a[0]))
    return math.degrees(math.atan2(y, b[0] - a[0])) % 360


def a_segmento(p, a, b):
    kx, ky = 111_320 * math.cos(math.radians(p[0])), 110_574
    ax, ay, bx, by = (a[1]-p[1])*kx, (a[0]-p[0])*ky, (b[1]-p[1])*kx, (b[0]-p[0])*ky
    dx, dy = bx - ax, by - ay
    t = 0 if dx == dy == 0 else max(0, min(1, -(ax*dx + ay*dy) / (dx*dx + dy*dy)))
    return math.hypot(ax + t*dx, ay + t*dy)


def a_polilinea(p, puntos):
    return min(a_segmento(p, a, b) for a, b in zip(puntos, puntos[1:]))


def buscar(shape, desde, punto, maximo, paso):
    """Primer segmento a CERCA_M del punto, avanzando desde `desde` hasta `maximo` metros."""
    recorrido, i = 0, desde
    while 0 <= i < len(shape) - 1 and recorrido <= maximo:
        if a_segmento(punto, shape[i], shape[i + 1]) <= CERCA_M:
            return i
        recorrido += metros(shape[i], shape[i + 1])
        i += paso
    return None


def avanzar(shape, indice, distancia, paso):
    recorrido = 0
    while 0 < indice < len(shape) - 1 and recorrido < distancia:
        recorrido += metros(shape[indice], shape[indice + paso])
        indice += paso
    return indice


def subida(shape):
    """Segmentos del cruce y del regreso en la pasada que sube por el cierre."""
    for i in range(len(shape) - 1):
        if a_segmento(CRUCE, shape[i], shape[i + 1]) <= CERCA_M:
            j = buscar(shape, i, FIN_CIERRE, 1600, 1)
            if j is not None:
                return i, j
    return None


def osrm(puntos):
    """Camino por los puntos ((lat, lon), rumbo, margen); rumbo None no se restringe."""
    coordenadas = ";".join(f"{lon:.6f},{lat:.6f}" for (lat, lon), _, _ in puntos)
    rumbos = ";".join(f"{round(r) % 360},{m}" for _, r, m in puntos)
    radios = ";".join("" if i in (0, len(puntos) - 1) else "30" for i in range(len(puntos)))
    url = (f"https://router.project-osrm.org/route/v1/driving/{coordenadas}"
           f"?overview=full&geometries=geojson&continue_straight=true&bearings={rumbos}&radiuses={radios}")
    pedido = urllib.request.Request(url, headers={"User-Agent": "RutaUTP-simulacion/1.0"})
    ruta = json.load(urllib.request.urlopen(pedido, timeout=60))["routes"][0]
    return [(lat, lon) for lon, lat in ruta["geometry"]["coordinates"]]


def densificar(camino, paso=10):
    salida = [camino[0]]
    for a, b in zip(camino, camino[1:]):
        n = max(1, math.ceil(metros(a, b) / paso))
        salida += [(a[0] + (b[0] - a[0]) * k / n, a[1] + (b[1] - a[1]) * k / n) for k in range(1, n + 1)]
    return salida


def metros_sobre(camino, polilinea, lejos_de=(), margen=0, radio=15):
    """Metros del camino pegados a la polilínea, sin contar los cercanos a `lejos_de`."""
    pegado = [a_polilinea(p, polilinea) <= radio and all(metros(p, q) > margen for q in lejos_de)
              for p in camino]
    return sum(metros(camino[i], camino[i + 1]) for i in range(len(camino) - 1) if pegado[i] and pegado[i + 1])


def main():
    feed = load_feed(ROOT / "gtfs")
    generados = []
    for ruta in sorted(feed.routes_with_geometry(), key=lambda r: (r.linea, r.variante, r.route_id)):
        nombre, shape = f"{ruta.linea} {ruta.variante}".strip(), list(ruta.shape)
        pasada = subida(shape)
        if pasada is None:
            continue
        i_cruce, i_fin = pasada
        k = buscar(shape, i_cruce, SALIDA_ESPANA, 2200, -1)
        if k is not None:
            (pasos, via), inicio = DESDE_ESPANA, avanzar(shape, k, 120, -1)
        else:
            k = buscar(shape, i_cruce, INICIO_CIERRE, 900, -1)
            if k is None:
                print(f"{nombre} {ruta.route_id}: sube por el cierre desde otra calle; sin desvío")
                continue
            (pasos, via), inicio = DESDE_MANSICHE, avanzar(shape, k, 250, -1)
        fin = avanzar(shape, i_fin + 1, 150, 1)
        extremos = [(shape[inicio], rumbo(shape[inicio], shape[inicio + 1]), 60),
                    (shape[fin], rumbo(shape[fin - 1], shape[fin]), 60)]
        camino = osrm([extremos[0], *pasos, extremos[1]])
        denso = densificar(camino)
        pisa = {"Piérola": metros_sobre(denso, PIEROLA_CERRADA, (INICIO_CIERRE, FIN_CIERRE), 60),
                "Vera Enríquez": metros_sobre(denso, VERA_ENRIQUEZ),
                "Valcárcel": metros_sobre(denso, VALCARCEL_CERRADA, (OVALO_PRIMAVERA,), 45)}
        largo = sum(metros(a, b) for a, b in zip(camino, camino[1:]))
        ovalo = min(metros(p, OVALO_PRIMAVERA) for p in denso)
        if pisa["Piérola"] > 30 or pisa["Vera Enríquez"] > 60 or pisa["Valcárcel"] > 25 or ovalo > 30 or largo > 4500:
            print(f"{nombre} {ruta.route_id}: descartado ({ {k: round(v) for k, v in pisa.items()} }, "
                  f"óvalo a {ovalo:.0f} m, {largo:.0f} m)")
            continue
        DESTINO.mkdir(parents=True, exist_ok=True)
        archivo = DESTINO / f"desvio-pierola-{ruta.route_id}.gpx"
        archivo.write_text(
            '<?xml version="1.0" encoding="UTF-8"?>\n'
            '<gpx version="1.1" creator="RutaUTP trazar_desvio_pierola.py">\n'
            f'  <metadata><desc>{escape(nombre)}: desvío de subida por el cierre de la Av. Nicolás de '
            'Piérola, como lo hacen los micros (30/11/2026): sin Vera Enríquez, por Carlos Valderrama y '
            f'el óvalo de la Av. Teodoro Valcárcel.</desc><keywords>{escape(via)}</keywords></metadata>\n'
            + "".join(f'  <wpt lat="{lat:.6f}" lon="{lon:.6f}"></wpt>\n' for lat, lon in camino)
            + "</gpx>\n", encoding="utf-8")
        generados.append({"routeId": ruta.route_id, "linea": nombre, "gpx": archivo.name,
                          "metrosDesvio": round(largo), "via": via})
    for viejo in sorted(DESTINO.glob("desvio-pierola-*.gpx")):
        if viejo.name not in {g["gpx"] for g in generados}:
            viejo.unlink()
            print(f"borrado {viejo.name}: la línea ya no sube por el cierre")
    print(json.dumps(generados, ensure_ascii=False, indent=1))


if __name__ == "__main__":
    main()
