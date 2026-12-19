# Historial de cambios de RutaUTP

Registro de los cambios de RutaUTP desde el primer commit (13/06/2026) hasta el
06/12/2026, con el motivo de cada uno. Se elaboró a partir de los 502 commits
de la rama `main` y de la revisión de las 27 ramas del repositorio.

- **Alcance:** este repositorio, con la app iOS, el backend en Python y la
  configuración del broker MQTT (EMQX). El monorepo `RutaUTP-Rust`, que
  incluye la app Android, tiene su propio historial y no se cubre aquí.
- **Cómo leerlo:** las etapas van en orden cronológico. Cada punto dice qué
  cambió y por qué, y cita entre paréntesis el commit corto. El comando
  `git show <commit>` muestra el detalle completo.
- **De dónde sale el «por qué»:** del mensaje de cada commit. Hasta agosto los
  mensajes eran breves («avance», «ga», «finish»), así que el motivo de esa
  etapa se deduce de los archivos que cambiaron y se indica como tal.

## Índice

1. [Resumen](#resumen)
2. [Etapa 1 · Prototipo (junio–agosto)](#etapa-1--prototipo-junioagosto)
3. [Etapa 2 · Primeras funciones (1–15 de septiembre)](#etapa-2--primeras-funciones-115-de-septiembre)
4. [Etapa 3 · Reorganización y calidad (16–19 de septiembre)](#etapa-3--reorganización-y-calidad-1619-de-septiembre)
5. [Etapa 4 · Canal IoT, viajes y pagos (20–30 de septiembre)](#etapa-4--canal-iot-viajes-y-pagos-2030-de-septiembre)
6. [Etapa 5 · Corrección de errores y personalización (1–12 de octubre)](#etapa-5--corrección-de-errores-y-personalización-112-de-octubre)
7. [Etapa 6 · Diseño Apple, planificador y 3D (17–30 de octubre)](#etapa-6--diseño-apple-planificador-y-3d-1730-de-octubre)
8. [Etapa 7 · Robustez, backend y comercio en ruta (noviembre)](#etapa-7--robustez-backend-y-comercio-en-ruta-noviembre)
9. [Etapa 8 · Viaje seguro y accesibilidad (1–6 de diciembre)](#etapa-8--viaje-seguro-y-accesibilidad-16-de-diciembre)
10. [Ramas del repositorio](#ramas-del-repositorio)
11. [Pendientes y límites conocidos](#pendientes-y-límites-conocidos)
12. [Cómo mantener este historial](#cómo-mantener-este-historial)

## Resumen

### En cifras

| Dato | Valor |
| --- | --- |
| Periodo | 13/06/2026 – 06/12/2026 |
| Commits en `main` | 502: junio 1, julio 10, agosto 10, septiembre 141, octubre 264, noviembre 59 y diciembre 17 |
| Autores en `main` | JDiazD33 (497 commits) y stefanods29 (5) |
| Ramas | 27, incluida `main`. Todas están dentro de `main` salvo tres (ver [Ramas](#ramas-del-repositorio)) |
| Código actual | 256 archivos Swift (unas 59 000 líneas) y 96 archivos Python del backend |
| Pruebas | 26 archivos de pruebas unitarias, 2 de pruebas de interfaz y un flujo de GitHub Actions |
| Idiomas | Español, inglés, francés, portugués de Brasil, alemán y chino simplificado |

### Lo principal del avance

1. **Micros en vivo en el mapa.** El mapa muestra las posiciones que el
   backend estima a partir de los teléfonos de los pasajeros, marcadas como
   **EN VIVO**.
2. **Planificador de viajes.** Calcula viajes directos y con un transbordo y
   ofrece tres opciones. La recomendada es la que menos camina en total. A
   1 km o menos propone ir a pie, y las rutas evitan obras, cierres y desvíos
   confirmados.
3. **Viaje acompañado.** Incluye «Estoy en un micro», el punto de subida, el
   paradero de bajada con aviso y la llamada al 105 o a contactos de
   emergencia. También se puede compartir la ubicación en vivo y, si la
   persona lo autoriza, seguir aportando en segundo plano.
4. **Seguridad y comunidad.** Hay un reporte de seguridad guiado y avisos de
   las líneas de la persona. Comunidad usa fotos de Trujillo con su fuente.
   Comisarías, salud y bomberos se ven en un mapa.
5. **Backend y EMQX.** El backend valida contra el GTFS y exige un quórum de
   observadores. También gestiona la ocupación y publica los cambios de ruta
   que confirman varias cuentas.
6. **Accesibilidad e idiomas.** VoiceOver tiene un orden y un foco cuidados, y
   la app respeta Dynamic Type y Reducir movimiento. Incluye un modo de señas
   con videos y seis idiomas.
7. **Calidad.** Los datos usan persistencia versionada con respaldos. Hay
   pruebas unitarias y de interfaz, integración continua, un planificador
   optimizado y los archivos grandes quedaron divididos.

---

## Etapa 1 · Prototipo (junio–agosto)

Primeras versiones de la app. Los mensajes de esta etapa son breves; el motivo
se deduce de los archivos tocados.

- **Proyecto base** (`cce8574`, 13/06). Creación del proyecto de Xcode.
- **Primera versión completa** (`84f64cb`, `828840a`, 17/07). Llegaron las
  pantallas de Mapa, Perfil y Seguridad con el diseño base, y los servicios de
  seguimiento, ubicación y cálculo de rutas. Era la base sobre la que creció
  el resto.
- **Recorridos dibujados en el mapa** (`7d264fb`, 23/07). El mapa y Rutas
  pasaron a trazar los recorridos con `MapPolyline`.
- **Ventana de detalle del micro** (`14ba198`, 24/07, stefanods29). Al tocar
  un micro en el mapa se abre una ventana con su información.
- **Correcciones del menú lateral y de Perfil** (`27ddcca`, `f75b037`, 14/08).
- **Catálogo GTFS y detalle de ruta** (`98554b4`, `7e3cae8`, 27–28/08). La app
  empezó a leer el catálogo de transporte y se corrigieron Mapa y Guardado
  para tener una versión funcional.
- **Feed GTFS de Trujillo dentro de la app** (`950427c`, 29/08). Se añadieron
  102 rutas con recorridos, paraderos, frecuencias y tarifas como recurso del
  bundle. Así la app trabaja con el transporte real de Trujillo desde el
  propio teléfono. También se creó el `.gitignore` para no subir archivos del
  sistema ni de Xcode.
- **Seguridad y primer cambio de idioma** (`34f4ec9`, `15d3e10`, `49a4fba`,
  `70714c9`, 29–31/08). Seguridad ganó tarjetas tocables y un banner, y la app
  empezó a cambiar entre español e inglés.

## Etapa 2 · Primeras funciones (1–15 de septiembre)

- **Modo oscuro** (`3f25691`, `bc1445e`, `9ab3d04`). Se añadió la paleta
  oscura. Al volver a claro el tema se quedaba pegado: ahora un solo punto de
  la app escribe el tema y las hojas lo respetan.
- **Modo de señas** (`f0a6243`, `86bf6fe`, `a5eaf5c`, `ac749f0`). Videos
  cortos en lengua de señas explican cada sección. Los clips se comprimieron
  con AVFoundation para que pesaran menos, y se corrigieron su reproducción y
  el orden de las acciones.
- **Archivos registrados en el proyecto** (`f7b051a`, `a3e373e`). Un clon nuevo
  del repositorio no compilaba porque faltaban archivos en el target. También
  se sacó `.DS_Store` del repositorio.
- **Negocios, cupones e iconos** (`7de290f`, `2893dde`, `b6a1be7`). Primer
  catálogo de negocios con cupones en Perfil y adopción de iconos de Flaticon.
- **Fotos en Comunidad y carnés** (`577b558`, `dc0f83b`). Las publicaciones
  admiten fotos, y mejoraron los carnés, el encuadre de fotos y el uso sin
  conexión.

## Etapa 3 · Reorganización y calidad (16–19 de septiembre)

Se ordenó el código antes de sumar funciones grandes, para que la app fuera más
fácil de mantener y de probar.

- **Código muerto fuera** (`9cbd7d6`). Se borraron vistas que nunca se usaban,
  como `TopAppBar` y `CarPlayNavegacionView`. `Info.plist` declaraba ocho
  fuentes que no existían en el repositorio, así que se adoptó la del sistema.
- **Núcleo más sólido** (`994c103`). Que un lugar fuera fijo dependía de su
  nombre: al renombrarlo se volvía borrable. Ahora es un dato guardado, con
  migración para los datos anteriores. Además, los formateadores de fecha se
  comparten en lugar de crearse en cada dibujo.
- **Persistencia versionada** (`cd3539e`). Hay una versión de esquema única con
  migraciones que se pueden repetir sin daño. Los lugares guardados se
  mantienen en memoria, porque antes se decodificaban en el hilo principal en
  cada lectura.
- **Componentes compartidos** (`c1dbd6e`). Reportar y Publicar en Comunidad
  repetían el mismo formulario casi literalmente y ya empezaban a diferir. Pasó
  a ser un componente común, igual que los hápticos y el botón de ubicación.
- **Idioma sin reiniciar la navegación** (`ade3647`). Cambiar de idioma
  devolvía a la Bienvenida porque se reconstruía todo el árbol de vistas.
- **Guardado y seguimiento más claros** (`521d667`). `GuardadoView` bajó de
  1477 a 731 líneas con un ViewModel. Los temporizadores pasaron a tareas que
  se cancelan solas.
- **Primeras pruebas** (`35d6b93`). 36 casos cubren la lógica que no depende de
  la interfaz: GTFS, recorridos, cupones y orden de los accesos de Seguridad.
- **Ajustes de varias pantallas** (`b8b14df` a `36eaf98`, 17–18/09). El GPS se
  apaga al salir del mapa y Guardado valida coordenadas. El monedero recibió un
  saldo de prueba. El carné se identifica como muestra, para no hacerlo
  pasar por una credencial real. Además, volvió Dynamic Type a los estilos
  compartidos.
- **Integración continua** (`3b3dab7` a `0a89023`, 19–20/09). Un flujo de
  GitHub Actions compila y prueba la app en cada push o pull request a `main`.
  Se corrigió un tiempo de espera del compilador en el CI.

## Etapa 4 · Canal IoT, viajes y pagos (20–30 de septiembre)

### Canal IoT: de los pasajeros al mapa

El trabajo empezó en la rama `feature/iot-mqtt-eta` (KQuirosA, 02–09/09). Esa
rama traía la detección pasiva del viaje con GPS y Core Motion, el
emparejamiento con el GTFS y la recepción por MQTT. Siguió en
`feature/iot-mqtt-eta-J` (JDiazD33, 09–19/09), que añadió TLS, permisos del
broker, el quórum de observadores y el backend con validación y persistencia.
El 20/09 se integró en `main` por capas, para no romper lo que ya funcionaba.

- **Backend y broker** (`0e49af1`). Primera capa, solo aditiva: el backend
  valida cada observación contra el recorrido GTFS, agrupa las de una misma
  unidad y publica la posición del vehículo.
- **Servicios y registro en Xcode** (`c95aad0`, `98163c2`). Llegó el módulo de
  seguimiento a la app. El único archivo que las dos líneas de trabajo habían
  tocado de forma incompatible se reconstruyó a mano.
- **Contrato de `linea`** (`5a0ed1c`). Si la app y el backend nombran distinto
  una línea, el backend rechaza la observación (`LINE_MISMATCH`) y el canal se
  cae sin ningún síntoma visible. Una prueba vigila esa paridad.
- **Vehículos reales en el mapa** (`371d0cf`, `3ffc6c0`, `0cbf339`). El mapa
  dibuja las posiciones que publica el backend, con su tiempo de llegada, y
  los identificadores de los vehículos no chocan.
- **Aporte del pasajero con consentimiento** (`28ec64c`, `32144e4`,
  `8f9d0d5`). El teléfono solo publica observaciones si la persona lo autoriza
  en Ajustes, y la contribución no se activa sin canal MQTT.
- **Seguridad del canal** (`ec292d9`, `6232a2a`). El backend limita cuánto
  tiempo guarda las trayectorias, y las credenciales MQTT viven en el llavero
  de iOS.
- **Tiempos de llegada realistas** (`b06ae90`). La estimación respeta el
  tráfico lento y no calcula nada sin rumbo.
- **Reportes de ruta y ocupación** (`fd7d66e`, `489afbb`, `5416028`,
  `357727f`, `082794e`, `99465ad`). El backend corrobora reportes de obras,
  cierres y desvíos, y valida la ocupación que declaran los pasajeros de cada
  unidad. La app los envía y los muestra en un mapa ampliable.
- **Documentación del canal** (`cba02de`, `3855b39`, `e4e13ce`, `5737b59`,
  `2d7192c`). Explica los contratos, los permisos de EMQX y cómo encender,
  apagar y diagnosticar el backend.

### Viajes y planificación

- **Viaje declarado** (`d8b37c8`, `f854a84`, `d1fa08b`). Se puede elegir la
  línea, terminar el viaje y guardar o marcar el punto de subida.
- **Puntos en el mapa** (`63030fa`, `0a61576`). Un pin colocado en el mapa
  sirve como destino para calcular la ruta.
- **Viajes con un transbordo** (`2c83cb6`, `01099e8`, `809f3bb`). El
  planificador combina dos líneas y las dibuja en el mapa. Al calcular, el
  buscador y los paneles se retiran para dejar ver la ruta.
- **Búsqueda más amplia y más rápida** (`2f2c389`, `6a53940`, `34b7671`,
  `4f7c614`, `d101ebd`). El radio pasó a 1600 m. Con ese radio se construían
  miles de trazados que luego se descartaban, así que ahora la geometría se
  reutiliza y los candidatos se ordenan antes. Las caminatas se guardan en
  caché con un plazo, porque una respuesta lenta de Apple bloqueaba toda la
  búsqueda. Si Apple no responde, la caminata se estima en línea recta y la
  app lo indica.
- **Reportar con el GPS compartido** (`33ea0c9`, `65258f6`). El reporte valida
  el punto elegido y usa la misma lectura de GPS que el resto de la app.

### Monedero, señas y bienvenida

- **Pagos con QR** (`9bd6506`, `e496b12`, `769da89`, `396837e`, `4a28010`).
  Llegaron la recarga, el cobro con QR y el lector con cámara. El QR se
  rediseñó para que se lea bien y su contenido va sin tildes.
- **Más clips de señas** (`3595c69` a `8a2770c`). Guardado, Seguridad y Perfil,
  en español e inglés.
- **Micro que gira con su rumbo** (`889779b` a `41c1eab`). El marcador del bus
  usa una tira de fotogramas y muestra el que corresponde a su dirección.
- **Carrusel de novedades en la Bienvenida** (`a089398`).

## Etapa 5 · Corrección de errores y personalización (1–12 de octubre)

### Auditoría de errores E01–E23 (05/10)

Una revisión encontró 23 errores; estos commits los corrigen con pruebas.

- **GTFS** (`d360a15`). El lector de CSV respeta BOM, CRLF y comillas. Además,
  un fallo de carga ya no se guarda como catálogo vacío y se puede reintentar.
- **Lugares guardados** (`88a48b8`). Si falla la lectura o la migración, no se
  sobrescriben el original ni los respaldos.
- **Micros y GPS** (`d295b98`). Al cambiar de destino, el mapa conserva las
  posiciones reales de los micros. Las pantallas comparten lecturas de GPS
  que se pueden cancelar.
- **Seguimiento** (`022cc5e`). Una lectura repetida o vieja ya no cuenta como
  evidencia de viaje.
- **Pagos** (`ad3c771`). Se rechaza un QR sin contrato de pago, se validan
  moneda e importe y una misma lectura no se puede cobrar dos veces.
- **Consentimiento** (`d60a9f0`). El texto explica la cuenta, la sesión, los
  datos enviados y su conservación, sin prometer anonimato ni borrado.
- **Backend y MQTT** (`e84bb79`, `2140d29`). El backend normaliza rumbos,
  mantiene la continuidad ante mensajes atrasados, exige identificadores
  canónicos y rechaza latidos inválidos. Las pruebas de MQTT quedaron
  aisladas.
- **Texto grande** (`3a40d40`). Negocios y líneas guardadas ya no recortan
  información con tamaños de accesibilidad.

### Empresas, sedes y marcas

- **Temáticas de empresa** (`f0ded34`, `1b16e20`, `4a05259`). La app puede
  tomar los colores de Interbank, Popeyes o Plaza Vea, aparte del modo claro u
  oscuro, y luego se ampliaron las paletas y las sedes. Desde Ajustes se elige
  la temática y la sede de trabajo, que el mapa usa como referencia.
- **Logos** (`581e691` a `66e6949`, `dc35a14`). Bembos, Cineplanet, Don
  Belisario, Inkafarma, Innova Schools, Mifarma y UTP, con su procedencia
  documentada.
- **Carnés por empresa** (`5b201bb`, `05ceb5d`, `26db65c`). Cada empresa
  guarda sus fotos y credenciales por separado.
- **Contraste con las paletas** (`aeefbf3`). Formularios y reportes se ajustan
  para leerse bien con cualquier temática.

### Rutas, Comunidad y Guardado

- **Letra del transporte** (`f7e25a3`, `8a69a31`, `9d2f505`). Cada línea se
  identifica por su letra y conserva su color.
- **Datos del transporte** (`fc931ec`, `22fdc3e`). Se corrigió la nomenclatura
  de las rutas California y se unificaron las tarifas en S/ 2.50.
- **Lista de rutas renovada** (`259dafc`, `2c2905a`, `70b2b3b`). La búsqueda
  usa un índice por letra y combina el catálogo con la cercanía. La lista
  perdió su mapa decorativo.
- **Fotos reales de Trujillo en Comunidad** (`28023eb` a `ddc9c5e`, `10de3d4`,
  `0f40b86`). Se incorporaron 20 fotos locales de obras y calles con sus
  fuentes y créditos, para que las publicaciones de ejemplo fueran
  verificables.
- **Paraderos guardados con su categoría** (`5d9c581`, `4bf5408`, `5e4f5bc`).
  Guardado distingue lugares de paraderos, también en registros anteriores.

### Idiomas, accesibilidad y respaldos

- **Seis idiomas** (`7db800d`, `18e0cd1`, `3b81c69` y siguientes, 11/10). La
  app se puede usar en seis idiomas y el idioma se elige desde la propia app.
  Los avisos de voz declaran su idioma para que VoiceOver los lea con la voz
  correcta.
- **Controles accesibles** (`2ea9ae6`, `36e0367`, `36d3c9c`, `d087b61`). Los
  mapas tienen alternativas accesibles. VoiceOver mejora en la ayuda, el
  escáner, los cupones y Seguridad, y los controles pequeños crecen con el
  texto.
- **Respaldos consultables** (`7b33364`, `c29c640`). Perfil muestra y comparte
  las copias de seguridad. Si un dato no se puede leer, se conserva el
  original y se ofrece respaldarlo y reiniciarlo con confirmación.
- **CI más completo** (`a4b98b1`). El flujo compila también Release y prueba el
  backend en Python.

## Etapa 6 · Diseño Apple, planificador y 3D (17–30 de octubre)

### Rediseño con las guías de Apple

La interfaz se rehízo siguiendo las Human Interface Guidelines de Apple, con
controles nativos, filas agrupadas y tipografía del sistema, para que la app se
sienta propia de iOS.

- **Añadir lugar y Añadir líneas** (`64ae1a0`, `385f4f4`). Mejores categorías y
  ubicación, con el mismo diseño de Rutas.
- **Seguridad** (`1739456`, `cdae579`, `29719e4`, `5b351d7`). Nuevas pestañas,
  comentarios en Comunidad y un solo contacto de emergencia compartido con
  Perfil.
- **Avisos de tus líneas** (`54c6833`, `e7615cf`). Seguridad muestra las
  incidencias de las líneas que usa la persona, con su mapa.
- **Sobre Nosotros, Soporte y Guardado** (`8142de0` a `8d76f79`). Filas
  nativas, cabeceras y búsqueda del sistema.
- **Rutas** (`cf5c747`, `b6ec2d9`, `902c045`). Cabecera y resultados más
  simples; el acceso 3D se adapta al texto grande.
- **Mapa y menú** (`2601a47`, `0643a11`, `e9165ad`, `1e59f31`). Búsqueda y
  accesos más limpios, y un botón de menú compartido. El menú lateral pasó a
  una lista nativa.
- **Notificaciones y Ajustes** (`9b1cd0e`, `6f400e0`, `d16b1f7`). Filas nativas
  agrupadas con el mismo estilo visual.
- **Monedero y Perfil** (`adb7379`, `2dde5cf`, `dab8d39`, `c562542`). Billetera
  más simple con saldo que se puede ocultar, y cabecera sin degradados.
- **Transiciones al elegir destino** (`ba3cbc1`). Cualquier forma de elegir un
  destino mueve la cámara y los paneles de la misma manera, y respeta Reducir
  movimiento.

### Planificador de viajes

- **Tres opciones de viaje** (`a73bd41`, `295da97`, `b9ec36c`). El planificador
  prioriza tres opciones, comprueba los paraderos de cada una y las presenta en
  un carrusel.
- **Mejores sugerencias** (`4264423`, `7c68315`, `8d5a698`, `6b490b8`). Se
  evitan los transbordos cortos que no ganan frente a un directo. Además, se
  recomienda la subida más cercana y esa prioridad se mantiene al reintentar.
- **Lugares cercanos antes de salir** (`1fba04f`).
- **Tarjeta del mapa más pequeña** (`6304391`, `e1dcf2c`). Las instrucciones se
  abren solo cuando se piden.
- **Optimización T01–T12** (`c8971e8` a `f1210a4`, 21/10). Doce cambios hacen
  más rápida la búsqueda sin alterar resultados, orden ni desempates. Por
  ejemplo, se reutilizan planes y distancias, las métricas se calculan una vez
  y la búsqueda comprueba si se canceló en los recorridos largos.

### Transporte en 3D y colores reales

- **Visor 3D en Rutas** (`fc1755c`, `a22b696`, `0d512e9`, `2ed1100`,
  `2823473`, `0714e37`). Micro, combi y colectivo en 3D, con un modelo original
  y uno detallado que la app recuerda. Las letras y franjas se ajustan a cada
  carrocería y los cambios de modelo son fiables.
- **Colores verificados** (`72479f8`, `f732413`, `10a14ec`, `1e8b440`,
  `6faabee` a `a1f7152`). Micros, combis y colectivos usan los colores de cada
  línea. Los de las líneas CT se verificaron; los de colectivos son
  orientativos.

### Viaje, subida y mapa

- **Confirmar la subida** (`a7ce3fd`, `3413690`, `8cdb04c`, `fb3a819`,
  `1126f88`). La confirmación es más compacta y prepara los transbordos. El
  mapa se centra en la persona y guarda el punto de subida, y hay un botón
  visible para terminar el viaje con confirmación.
- **Nombres de paraderos** (`07d9105`, `fd681d8`). Se normalizaron los nombres,
  y los paraderos sin nombre muestran una etiqueta traducida sin tocar el GTFS.
- **Límite de micros en Ajustes** (`beb6ea0`). Se puede elegir cuántos micros
  se ven, y la elección se recuerda.

### Estructura y pruebas

- **Pestañas y menú** (`cf5d629`, `12334cb`, `d9f214a`, `e5f79d4`). Se
  conservan las cinco pestañas con una sola barra inferior, porque iOS 17
  reactivaba una barra nativa vacía. El menú se abre sin desplazar el mapa.
- **Pruebas de interfaz** (`bdd5d69`, `d876f28`, `a38fafd`). Un nuevo target
  prueba con toques reales las pestañas, el menú, los viajes y que el GPS no
  se reinicie.
- **Archivos grandes divididos** (`fb97796` a `5b9ceb0`, 27/10). Dieciséis
  vistas y modelos se separaron en piezas sin cambiar su comportamiento, para
  que fueran más fáciles de leer y compilar.
- **Calidad de compilación** (`4bb1af2`, `65326cc`, `978a4a9`). Se corrigieron
  aserciones del CI y se activó el análisis de Xcode que detecta textos no
  localizables. También se simplificó una vista que tardaba en compilar.
- **Explorador de rutas y selector de lugares** (`d351b61`, `e15bec9`,
  `82e946d`, `5a4146e` a `67a1903`). Diseño nativo, ubicación con permisos y
  admisión de la ubicación aproximada al añadir lugares.
- **Entrada al detalle y mapa de subida** (`876eff4`, `33b7b22`). El visor 3D
  se difiere para que la entrada al detalle sea fluida, y el mapa de subida se
  centra en el GPS.

## Etapa 7 · Robustez, backend y comercio en ruta (noviembre)

### Plan de limpieza y robustez (08–09/11)

- **Backend endurecido** (`89a9bb9`, `f0e447a`). El backend rechaza números
  JSON que no se pueden representar. Antes, un `OverflowError` podía detener
  el bucle MQTT. Tampoco deja tokens en los registros, y estos casos tienen
  pruebas de regresión.
- **Mejoras de la app por lotes** (`371f7d1`, `bbd1774`). Se aplicaron los
  lotes L03–L07, L10 y A03 del plan, con sus regresiones.
- **Contratos y pruebas estables** (`f6c35d7`, `b0a7472`). El
  tópico de observaciones vuelve a aceptar lo que dicen el README y las
  pruebas. Una prueba de reconexión deja de fallar cuando el backend arranca
  lento.
- **ViewModels divididos** (`404e4a9`, `fd069ac`, `c07cc58`). Tres modelos de
  unas 1000 líneas bajaron a 426–542, separados por responsabilidad y sin
  cambios de código.
- **Monedero nativo** (`e0e55f8`, `92ba3ff`). Recargar saldo y Pagar con QR
  pasaron a formularios nativos.
- **Detalle de ruta sin tirones** (`b7c91c1`, `5a5f0b5`). El mapa y el visor 3D
  se crean después de la animación de entrada, que antes se entrecortaba.

### Nuevas funciones del viaje y del mapa (17/11)

- **«Seguir en segundo plano»** (`5a73c56`). Es una opción, desactivada por
  defecto y con su propio consentimiento, para seguir aportando durante un
  viaje con la app en segundo plano.
- **Modo offline** (`f772150`, `1cd59d6`). La app conoce el estado de la red.
  Sin conexión, no espera a Apple y busca destinos entre paraderos y lugares
  guardados.
- **Cambios de ruta en el mapa** (`fc0cdc1`, `5438b8c`, `4f8d491`). Los avisos
  que alcanzan el quórum del servidor se dibujan sobre el recorrido. Siguen
  destacados tras cerrar su hoja, y un toque muestra el cambio en todas las
  líneas afectadas.
- **Comunidad y zonas de Seguridad** (`206cc2d`). Las publicaciones se pueden
  reportar y sus fotos se abren en un visor. Aparecen las zonas de comisarías,
  salud y bomberos.
- **Respaldos manuales** (`2623a83`). La persona puede crear, importar,
  restaurar y compartir copias de sus datos. Un archivo importado solo puede
  escribir claves conocidas, nunca credenciales.
- **Paradero de bajada** (`7b5acfe`). La navegación permite elegir dónde bajar
  y avisa si el micro ya pasó ese paradero.
- **Mapa despejado** (`b9fffe9`, `b9ae51b`). Se quitó el botón «N micros» y el
  mapa admite hasta 25 micros. La tarjeta de ruta bajó de unos 330 a 200 pt.
- **Ficha y micro 3D rehechos** (`3739cf8`, `c807f7c`, `2fc25f3`). La ficha
  del micro es más legible y entra completa, sin que el texto aparezca tarde.
  El micro del mapa se volvió a dibujar con sombra, cristales y faros.
- **Traducciones y orientación** (`e4eb89b`, `1fa4228`, `18cbd39`). Se
  tradujeron los textos nuevos, la app quedó solo en vertical y la ayuda de
  VoiceOver explica las funciones recientes.

### Backend (17/11)

- **Quórum configurable** (`b198501`). Un cambio de ruta solo se publica si
  coinciden varias cuentas distintas, como mínimo dos. Solo obras, cierres y
  desvíos generan aviso.

### Comercio en ruta y monedero (26–30/11)

Este bloque se trabajó en la rama `feature/promociones-en-ruta`, que se unió a
`main` el 30/11. Desde entonces se trabaja directamente en `main`.

- **Promociones en la ruta** (`4279d2a`). En cuanto el mapa muestra la ruta a
  un destino, y durante el viaje, los locales con cupón a 180 m o menos del
  recorrido aparecen como burbujas.
- **Negocios de Apple Maps** (`b0c6dff`). Los locales de comida cercanos a la
  ruta tienen su ficha, con accesos para llegar a pie, llamar o abrir Mapas.
  Nunca muestran un cupón que el local no ofreció.
- **Cupones raspables** (`86364f9`, `345065e`). Las burbujas con cupón vigente
  se balancean, salvo con Reducir movimiento o VoiceOver.
- **Monedero como las billeteras reales** (`1c6c024`). La recarga con Yapo se
  conecta una vez. Plun envía una solicitud que vence a los 3 minutos.
  Todavía no mueve dinero real.
- **Rutas que respetan obras y desvíos** (`67dfb16`). La app aplica el mismo
  cálculo de desvíos que el backend y siempre sugiere una opción.
- **Búsqueda de destinos** (`334d7d9`). Hoja propia con sugeridos, guardados e
  historial que se conserva entre sesiones.
- **Detalles que se arreglaron** (`fd8bfce`, `f3e15a8`, `1106f27`, `58fab1b`,
  `fc8563a`, `48f27d7`). La hoja de cambios es más clara y el contacto de
  emergencia acepta números de la agenda con símbolos invisibles. Los modelos
  3D aparecen sin esperar y cada sección de Seguridad conserva su
  desplazamiento. Además, el mapa tiene una leyenda y dibuja una sola vez cada
  trazo que comparten varias líneas en un desvío.

## Etapa 8 · Viaje seguro y accesibilidad (1–6 de diciembre)

- **VoiceOver ordenado** (`fe6f5c5`, `54543bf`). En el mapa, el botón de menú
  se lee primero y recupera el foco al cerrar. En el resto de mapas, cabeceras
  y controles van antes que los paraderos, y el gesto de escape funciona.
- **10 micros por defecto** (`8d3985e`). Una instalación nueva llenaba el mapa
  con todos los micros. Quien ya eligió un número lo conserva.
- **Emergencia desde el mapa** (`beacb63`). Durante el viaje hay un botón que
  llama al 105 y otro para los contactos de emergencia, que ahora pueden ser
  hasta tres.
- **Punto de subida automático** (`00603f1`, `d2a5fed`). La ubicación actual
  queda como punto de subida. Si no sirve, por imprecisa, lejana o sin
  permiso, se usa el paradero del viaje planificado.
- **Reporte de seguridad guiado** (`a6e75ab`). Empieza por «¿Qué pasó?» y
  basta elegir una opción para enviar. Admite dictado por voz, llamada al 105
  y envío anónimo.
- **Ir caminando** (`300efc8`). Si el destino está a 1 km o menos, la guía
  propone ir a pie con el tiempo y la distancia.
- **Compartir ubicación en vivo** (`e9de001`). Durante el viaje se genera un
  enlace temporal. Quien lo recibe solo puede ver la posición, y las
  credenciales vencen con la sesión.
- **Correcciones** (`a1d10e5`, `1a3ada6`). Se arreglaron los toques en
  la tarjeta del Modo Señas. El punto de ubicación queda encima de buses y
  paraderos, porque antes podían taparlo.
- **Mejor recomendación** (`fed6874`). La recomendada es la que menos camina en
  total. Por ejemplo, hacia Popeyes Mallplaza gana la M-06, que baja frente al
  mall, y no la M-20, que bajaba a más de 1,3 km.
- **Detalles de experiencia** (`acd3afd`, `a27ac4e`, `aa4462d`). Ajustes abre a
  pantalla completa, y un micro pixelado acompaña las búsquedas que tardan.
  Además, la cámara se acerca sola a la caminata de subida.
- **Comisarías, salud y bomberos en un mapa completo** (`f70e32b`). Antes era
  una hoja con un mapa pequeño. Ahora cada lugar es una burbuja y su ficha
  aparece arriba con «Ir a esta zona» y «Puedes ir caminando». El mapa arranca
  cerca de la persona, a media distancia (2,5 km), y tiene la flecha de
  ubicación.

---

## Ramas del repositorio

Hay 27 ramas, incluida `main`. Hasta el 30/11 cada bloque de trabajo iba en
una rama; desde entonces se trabaja directamente en `main`. Todas están
contenidas en `main` salvo las tres marcadas con ⚠️.

| Rama | Último commit | Contenido |
| --- | --- | --- |
| `main` | 06/12 | Rama principal, con todo lo de este documento |
| `main-backup-antiguo` | 17/07 | Copia de la primera versión completa |
| `New`, `New-Upgrade` | 19–23/07 | Prototipo de julio y primeros recorridos con `MapPolyline` |
| `FinalCreo` | 24/07 | Ventana de detalle del micro |
| `Alpha-1` a `Alpha-4` | 14/08–02/09 | Correcciones de Perfil, Mapa, Guardado y Seguridad |
| `feature/modo-senas` | 15/09 | Modo de señas, carnés y uso sin conexión |
| `Limpieza` | 19/09 | Reorganización y limpieza de la etapa 3 |
| `MainAntiguo2` | 20/09 | Corrección del tiempo de espera del compilador en el CI |
| `Implementacion` | 23/09 | Integración del canal IoT y clips de señas |
| `3D-BUS` | 25/09 | Micro que gira, reportes de ruta y ocupación |
| `Final3D` | 28/09 | Puntos de subida, transbordos y carrusel de bienvenida |
| `Limpieza3D` | 30/09 | Rapidez del planificador |
| `MainA-3` | 01/10 | Ajustes del flujo de CI |
| `Clean` | 10/10 | Errores E01–E23, temáticas, marcas y fotos de Comunidad |
| `MainA-4` | 20/10 | Seis idiomas, planificador de tres opciones, visor 3D y rediseño con las guías de Apple |
| `TRANSITPLANNER`, `TRANSITPLANNER2` | 26–28/10 | Planificador optimizado, colores de las líneas y modelos 3D detallados |
| `MainA-5` | 30/10 | Explorador de rutas y selector de lugares |
| `Organizacion` | 09/11 | Plan de limpieza y división de archivos |
| `feature/promociones-en-ruta` | 30/11 | Funciones de noviembre, comercio en ruta y monedero |
| ⚠️ `feature/iot-mqtt-eta` | 09/09 (remota: 03/10) | Base del canal IoT de KQuirosA. Se integró en `main` el 20/09 por capas, con commits nuevos; quedan 14 commits originales fuera |
| ⚠️ `feature/iot-mqtt-eta-J` | 19/09 | Endurecimiento del canal IoT antes de integrarlo. Su contenido entró en `main` el 20/09; quedan 51 commits originales fuera |
| ⚠️ `Vivos` | 12/10 | Fotos de micros reales y dos herramientas para prepararlas y validarlas. No está en `main` |

## Pendientes y límites conocidos

- **Probar en el iPhone XR el último cambio** (`f70e32b`). Hay que revisar el
  mapa de comisarías, salud y bomberos: la cámara inicial, las burbujas, la
  ficha y la flecha de ubicación.
- **Funciones sin backend.** Las publicaciones de Comunidad y los pagos
  todavía no se guardan ni se cobran en un servidor. El carné no tiene
  verificación real.

## Cómo mantener este historial

Es la práctica habitual en equipos profesionales: cada cambio queda explicado
en el commit y, de forma resumida, en este archivo.

1. **Mensaje del commit.** Asunto con el área y el cambio, por ejemplo
   `Mapa: la cámara se acerca sola a la caminata de subida`. En el cuerpo, en
   viñetas, va qué cambió y por qué.
2. **Una entrada por cambio visible.** Al terminar una función o corrección, se
   añade una línea en la etapa en curso con el qué, el porqué y el commit.
3. **Sin datos privados.** No se anotan contraseñas, tokens, identificadores
   de teléfonos ni datos personales.
4. **Pendientes al día.** Lo que falta probar o confirmar va en
   [Pendientes](#pendientes-y-límites-conocidos) y se retira cuando se cumple.
