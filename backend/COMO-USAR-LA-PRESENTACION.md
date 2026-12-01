# Abrir los micros en el iPhone sin cable

Preparación del 27/10/2026. Usa tu despliegue **rutautp-broker** de EMQX:
`ce14c140.ala.us-east-1.emqxsl.com`, puerto **8883**, con TLS.
La Mac ejecuta backend y 30 balizas; EMQX transporta; el iPhone recibe diez modelos
con Vacío / Con espacio / Lleno. La nueva vista dibuja la flota vigente completa;
si no se ve entera, aleja el mapa con dos dedos. El panel de líneas mantiene su filtro.
En Ajustes → Micros en el mapa se puede limitar la cantidad visible; la opción
predeterminada es 10 desde el 01/12/2026 y quien ya eligió otra la conserva. Con
más de 10 micros (`--profile pasajeros-50` o `--micros`), elegir **Todos** para
verlos todos. El límite no elimina posiciones del receptor ni recorta
la información disponible para rutas y fichas. El micro seleccionado se mantiene
entre los visibles sin superar la cantidad elegida.
La Mac y el iPhone necesitan Internet; pueden compartir Wi-Fi como has previsto.

## Preparación inicial, una sola vez

**Estado del 27/10:** el usuario ya importó las cuentas y permisos, `comprobar`
verificó las 31 cuentas y la nueva Release quedó instalada y aprovisionada.
Para el uso diario basta la [guía corta](INICIO-RAPIDO-PRESENTACION.md).
Los pasos de preparación siguientes quedan como referencia; no hay que repetirlos.

La carpeta privada ya preparada es:

`/Users/joaquindiaz05/Library/Application Support/RutaUTP/Presentacion`

Contiene secretos: no la compartas ni la subas a Git. No ejecutes `preparar` de
nuevo sobre ella: conserva cuentas, histórico y cuota. El comando rechaza
sobrescribirla. Tu `backend/deploy/backend.env` habitual permanece intacto.

### Dar de alta las cuentas nuevas en EMQX

Se prepararon 30 usuarios `sim-001`…`sim-030` y el lector `presentation-reader`.
En Safari, abre **rutautp-broker → Access Control → Authentication → Import**.
Selecciona este archivo mediante el selector de archivos (puedes usar ⌘⇧G):

`/Users/joaquindiaz05/Library/Application Support/RutaUTP/Presentacion/EMQX-CUENTAS-IMPORTAR.csv`

Completa la importación tú mismo. No pegues sus contraseñas en el chat. Este
archivo solo crea las 31 cuentas nuevas; no contiene `backend`, `device-001`,
`device-002` ni `observer`.

En **Authorization → Username → Import**, importa los permisos de esos usuarios:

`/Users/joaquindiaz05/Library/Application Support/RutaUTP/Presentacion/EMQX-PERMISOS-IMPORTAR.csv`

Son 93 reglas de los usuarios nuevos. Los actores solo leen control y publican
su propio canal sintético. El lector solo lee control y posiciones. El deny `#`
debe quedar después de sus permisos específicos. No reemplaces reglas globales
ni las de los usuarios existentes. La importación por CSV está documentada por
[EMQX para Authentication](https://docs.emqx.com/en/cloud/latest/deployments/default_auth.html)
y [Authorization](https://docs.emqx.com/en/cloud/latest/deployments/default_authz.html).

A la cuenta `backend` hay que **añadir**, conservando sus reglas y dejando
cualquier denegación general al final:

| Permiso | Acción | Tópico |
|---|---|---|
| Allow | Subscribe | `rutautp/simulacion/+/observaciones/+/+/posicion` |
| Allow | Publish | `rutautp/simulacion/estado` |

El archivo privado `EMQX-PERMISOS-REVISAR.json` describe todo el alcance. No se
necesita otra instancia MQTT, una API key ni cambiar el límite de gasto del broker.
La importación y los dos permisos deben comprobarse antes del primer encendido.

### Comprobar cuentas y permisos

Desde Terminal:

```sh
cd /Users/joaquindiaz05/Documents/RU-IOQT/RutaUTP
backend/.venv/bin/python backend/tools/presentacion.py comprobar
```

Este comando **no inicia pasajeros ni habilita el run**. Conecta las cuentas,
comprueba lectura de control y denegaciones de escritura mediante mensajes de
validación sin coordenadas. Termina con `accountsVerified: 31` solo si las
comprobaciones pasan. Si falla, no cambies permisos a `rutautp/#`: revisaremos
el permiso exacto. El primer run comprobará además publicación del backend y
quorum real de los diez modelos.

### Instalar y configurar el iPhone

Después de compilar e instalar la nueva Release, el ingeniero ejecuta una vez:

```sh
backend/.venv/bin/python backend/tools/provisionar_presentacion_iphone.py \
  --device 00008020-000A7100227A002E
```

La contraseña pasa solo por el entorno del proceso. La app guarda la cuenta
lectora en otra entrada de Keychain y conserva la habitual; el destino y la
selección de Mapa son persistentes. No activa S10 ni su muestreo CPU.
Un resultado de apertura del comando no demuestra por sí solo conexión aceptada:
comprobarlo abriendo luego desde el icono sin Xcode. No necesitas aprovisionar
cada vez que enciendas el backend.

## Encender para presentar

No abras también el backend habitual con `run_configured.py`: este comando ya
inicia su propia copia, con control e histórico separados. Si el habitual está
activo, detenlo desde la terminal donde lo abriste antes de seguir.

```sh
cd /Users/joaquindiaz05/Documents/RU-IOQT/RutaUTP
backend/.venv/bin/python backend/tools/presentacion.py iniciar
```

Deja esa terminal abierta y la Mac encendida, con Internet. La orden mantiene
la Mac despierta mientras su servicio funciona. **No cierres la tapa.**

Abre otra terminal para consultar:

```sh
cd /Users/joaquindiaz05/Documents/RU-IOQT/RutaUTP
backend/.venv/bin/python backend/tools/presentacion.py estado
```

Espera `state: listo` y `probe.currentVehicles: 10`. La sonda confirma la recepción
en la Mac; no es una confirmación del iPhone. Después abre la app desde su icono,
sin cable. Entrará en Mapa y recibirá las siguientes posiciones frescas; no hay
que iniciar «Demo de seguimiento». Puede tardar unos segundos en conectar y
cargar. La versión corregida conserva la recepción entre pestañas y aplica el
estado vigente al volver a Mapa. Al pasar a segundo plano retira la conexión;
al regresar abre otra y espera control y posiciones vigentes, sin exigir cerrar
la app. Las pruebas manuales y su resultado se registran en `metricas`.

La sesión normal tiene un máximo de **30 minutos** (desde el 01/12/2026; antes
15), incluidos los preparativos después de habilitar el run. Para un ensayo
breve explícito:

```sh
backend/.venv/bin/python backend/tools/presentacion.py iniciar --seconds 180
```

El servicio comprueba horario y cuota agregada antes de habilitar. Una sesión
de 180 s reserva como máximo 1110. La cuota efectiva se vuelve a leer al iniciar,
incluyendo S10 y estos ensayos; el saldo de cierre queda en `metricas`.
Una sesión de 1800 s reserva 10830
bajo este límite temporal; no inicia si no caben. No se borran contadores para
permitir otro ensayo. El perfil fija los topes 12000/run y 30000/día: caben dos
sesiones completas de 30 minutos al día. Con 50 cuentas (`--profile pasajeros-50`
o `--micros`) el tope es 20000/run y una sesión completa reserva 18050.
Si no alcanza hoy, el consumo diario corresponde a la nueva fecha de Lima desde
medianoche, y el horario permite iniciar de nuevo desde las 07:00. El histórico
de días anteriores permanece guardado.

## Incidencias simuladas en el mapa

La presentación publica cambios de ruta reales o comprobados en la calle; ya no
usa motivos inventados:

- Obra en la Av. Nicolás de Piérola, desde la entrada por la Av. América Norte
  hasta el Hospital Primavera (C-01 «B»). Sol TV la confirmó el 10/11/2026. El
  aviso empieza donde la C-01 sale a su desvío: si empezara antes, la app lo
  tomaría como el cierre de ese tramo y no dibujaría el desvío.
- La MPT cerró el cruce de las avenidas Manuel Vera Enríquez, Teodoro Valcárcel y
  Nicolás de Piérola y publicó sus planos de desvío el 03/11/2026 (Facebook de la
  MPT, post 122322985742141403). La presentación desvía las líneas en los dos
  sentidos:
  - Rumbo al norte, hacia Piérola: el aviso manda ir por Vera Enríquez, Federico
    Chopin y Franz Liszt, pero los micros ya no usan Vera Enríquez (comprobado en
    la calle el 30/11/2026). Desde la Av. España doblan en la Calle Agricultura,
    suben por la Av. Salvador Lara junto al Colegio San Juan y toman la Av. Carlos
    Valderrama hasta el óvalo de la Av. Teodoro Valcárcel («óvalo Primavera»).
    Las que llegan por la Av. Mansiche van por la Av. América Norte hasta Carlos
    Valderrama. Desde el óvalo siguen el final del aviso, por Sibelius, Mercedes
    Ayarza y Dunker La Valle, y retoman Piérola pasado el cierre. Son 21 líneas:
    las 12 que también tienen desvío de bajada y las 9 que entran por la Av.
    Mansiche: C-01, C-05, C-42, CT-23 (2), CT-24, CT-25 y CT-26 (2), en sus
    variantes «B».
  - Bajando por Piérola: ingreso a la vía auxiliar hasta la Av. Mansiche. El aviso
    no dice cómo seguir hacia el centro; el regreso a la ruta por Gerónimo de la
    Torre y Vera Enríquez sigue la red de OpenStreetMap, con un giro en U en la
    Av. Mansiche porque OSM no permite doblar directo hacia el este. Lo reporta la
    M-34 «A» y lo siguen las 12 líneas que bajan por ese tramo: M-34 (2
    variantes), C-03, C-07, C-41, CT-23 (2), CT-24 (2), CT-25 y CT-26 (2).

  Los micros simulados de esas líneas recorren el desvío y el backend acepta sus
  posiciones sobre el trazo. El GPX `tools/prueba-desvio/desvio-M-34-A.gpx` sigue
  siendo solo el recorrido de prueba del iPhone (`simular-en-iphone.sh`).

Además hay cuatro «reportes en vivo»: obras reales de otras zonas que aparecen
durante la presentación como si un micro las reportara. Lo simulado es el
reporte, no la obra. Cada uno afecta a todas las líneas que recorren su tramo en
ese sentido. Son avisos de obra sin calle nueva, porque ninguna de estas obras
tiene un desvío oficial publicado: los micros siguen por la misma vía.

| Aparece | Obra real | Fuente | Líneas |
|---|---|---|---|
| 20 s | Av. América Sur, de Ricardo Palma a Gonzales Prada (MPT) | MEF, CUI 2686970; Sol TV, 06/07/2026 | 9, entre ellas C-01 «B» y C-21 «R» |
| 50 s | Av. 26 de Marzo, Florencia de Mora | MEF, CUI 2592846 (91,5 % al 19/10/2026) | 7, entre ellas C-21 «R» y M-31 |
| 90 s | Av. Miguel Grau, de El Milagro a Cuatro Suyos (Gobierno Regional) | El Búho, 05/07/2026; Congreso, 17/06/2026 | 11, entre ellas C-06 «K», C-07 y C-41 |
| 140 s | Corredor vial Trujillo – Huanchaco junto a El Trópico, paralizado | Correo, 27/10/2026 | C-27, C-28, M-05 «H» (2) y M-06 |

Las fuentes completas y el mapa de obras están en la revisión del 30/11/2026
(artefacto «Revisión de desvíos RutaUTP»). Los segundos cuentan desde que
arranca el backend (campo `afterS`), con hasta 5 s más por el ritmo del
snapshot. En el mapa, tocar un punto abre el aviso de todas las líneas de ese
lugar, y las calles nuevas siguen dibujadas dos minutos después de cerrar la
hoja.

En la app se ven como cualquier aviso, pero su detalle dice «Incidencia
simulada para la presentación» y no se pueden confirmar. No generan avisos push
y desaparecen al apagar la presentación. El backend habitual nunca las publica:
la opción `BACKEND_SIMULATION_ROUTE_CHANGES` exige la entrada sintética.

Para moverlas o cambiarlas, editar o regenerar
`simulation/incidencias-presentacion.json`. Los reportes en vivo actuales son
obras sin calle nueva: si cambian el feed o `REPORTES_EN_VIVO`, basta con volver a
generar el archivo. Solo un reporte en vivo con otro motivo necesita trazar antes
su calle nueva. El trazado usa internet (el servidor público de OSRM), tarda unos
minutos y deja los GPX en `tools/prueba-desvio/vivo-*.gpx`:

```sh
cd /Users/joaquindiaz05/Documents/RU-IOQT/RutaUTP/backend
.venv/bin/python tools/trazar_desvios_en_vivo.py
.venv/bin/python tools/generar_incidencias_presentacion.py
```

Si cambia el desvío de Piérola o el feed, volver a trazarlo antes de generar el
archivo: `trazar_desvio_pierola.py` para las líneas que suben y
`trazar_desvio_pierola_sur.py` para las que bajan.

```sh
cd /Users/joaquindiaz05/Documents/RU-IOQT/RutaUTP/backend
.venv/bin/python tools/trazar_desvio_pierola.py
.venv/bin/python tools/trazar_desvio_pierola_sur.py
.venv/bin/python tools/generar_incidencias_presentacion.py
```

El generador se detiene si un aviso de obra tapara el desvío de su misma línea.

## Apagar

En la terminal del servicio, pulsa **Control+C**. O desde otra terminal:

```sh
cd /Users/joaquindiaz05/Documents/RU-IOQT/RutaUTP
backend/.venv/bin/python backend/tools/presentacion.py detener
```

Espera a que termine y consulta `estado`. Se guarda OFF, se detienen sus procesos
y se conserva el histórico. Las cuentas permanecen para la próxima sesión; no
hay que importarlas otra vez. No borres la base ni cambies el reloj del equipo.
El servicio no se inicia automáticamente al encender la Mac.

## Perfil adicional: 50 balizas / 15 micros

Las veinte cuentas `sim-031`…`sim-050` se preparan por separado, conservando las
treinta originales y el lector. Se guardan en `actors-credentials-pasajeros-50.json`.
Los CSV adicionales contienen solo esas veinte cuentas y sus sesenta reglas.
La importación de permisos corresponde a **Authorization → Username**;
Client ID corresponde a otro tipo de identidad. No repetir la importación de
las cuentas existentes. La comprobación del perfil es explícita:

```sh
backend/.venv/bin/python backend/tools/presentacion.py comprobar --profile pasajeros-50
```

Debe confirmar 51 cuentas sin activar productores. Para el ensayo:

```sh
backend/.venv/bin/python backend/tools/presentacion.py iniciar --profile pasajeros-50 --seconds 240
```

El perfil de 50 usa quince rutas, diez grupos de tres y cinco de cuatro. Mantiene
el mínimo de dos participantes activos, la cadencia de cinco segundos y los
topes de 6000 por run / 10000 por día. Su duración máxima inicial es 300 segundos;
una sesión de 240 reserva hasta 2450 llamadas de observaciones. Los dos perfiles
comparten el mismo ledger para conservar la cuota diaria y no pueden ejecutarse
simultáneamente. `detener` apaga el servicio propio cualquiera que sea el perfil.
La configuración del iPhone es la misma; no necesita nuevas credenciales.

## Recuperar la configuración habitual del iPhone

### Ayudar con ubicaciones conservando la recepción de micros

La cuenta `presentation-reader` solo recibe. Los aportes del iPhone usan su
cuenta propia, guardada en la entrada habitual del Keychain del mismo endpoint.
La app puede conservar ambos roles sin convertir al lector en publicador.
El interruptor sigue pidiendo consentimiento y los permisos del sistema antes
de iniciar la contribución; configurar una cuenta no equivale a activarlo.

Si no hay una cuenta propia guardada, el ingeniero puede aprovisionar una
**cuenta device- ya existente** desde Terminal, con el iPhone conectado:

```sh
backend/.venv/bin/python backend/tools/provisionar_presentacion_iphone.py \
  --device 00008020-000A7100227A002E --contribution-user device-001
```

El comando pide la contraseña MQTT localmente sin mostrarla. No escribirla en
el chat. No crea ni cambia cuentas de EMQX ni sus permisos, y no activa la
contribución; después se comprueba el interruptor en Ajustes. No usar contraseñas
de `backend`, del lector ni de actores `sim-` como cuenta del teléfono.

### Salir de la configuración de presentación

Con el cable conectado y la misma identidad de app:

```sh
backend/.venv/bin/python backend/tools/provisionar_presentacion_iphone.py \
  --device 00008020-000A7100227A002E --restaurar
```

Recupera el destino y la cuenta habitual si ya existían; no borra esa entrada de
Keychain. Si nunca se había aprovisionado una cuenta habitual, debe configurarse
como se indica en `deploy/EMQX-PUESTA-EN-MARCHA.md`.

## Límites que recordar

- Ventana actual: 07:00–22:30, hora de Lima. Todavía no es una jornada continua.
- La firma instalada examinada vence el 30/10/2026 a las 15:35; renovar e instalar
  cerca de la presentación cuando sepamos la fecha.
- Sin backend, Internet, control vigente o quorum, el mapa retira los micros
  sintéticos. No mantiene coordenadas antiguas para aparentar conexión.
- Los resultados de cada ensayo quedan en `metricas`; compilar no acredita esa
  prueba. El perfil de 100 continúa sin preparar ni activar.
