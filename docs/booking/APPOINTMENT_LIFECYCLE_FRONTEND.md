# Interfaz del ciclo de vida de turnos — Paciente

Esta pantalla implementa el alcance Paciente de #378 sobre las operaciones reales
entregadas por #377. No agrega reglas de autorización: la sesión de Paciente se
valida con `PatientSessionAuthLive` y el servidor vuelve a validar identidad,
alcance, estado y límite temporal en cada operación.

## Recorrido

- `/paciente/turnos` y `/paciente/turnos/historial` cargan el historial
  persistente con `Origen.Booking.list_appointment_history/2` cada vez que se
  ingresa a la pantalla. Incluyen `requested`, `confirmed`, `expired`,
  `cancelled`, `attended` y `no_show`, pero cada URL sólo renderiza su grupo.
- Mis turnos (`/paciente/turnos`) muestra «Consultas pendientes» y enlaza a
  «Ver historial». El historial (`/paciente/turnos/historial`) muestra
  «Historial de consultas» y enlaza a «Volver a Mis turnos»; ambos enlaces
  siguen disponibles con una lista vacía o un error de carga. La clasificación
  acordada usa la instantánea de reloj de la pantalla: «Consultas pendientes»
  contiene solicitudes (`requested`) y confirmados (`confirmed`) cuyo inicio
  todavía no llegó; «Historial de consultas» contiene los demás estados,
  incluidos los confirmados desde la hora de inicio (inclusive), los confirmados
  pasados sin asistencia registrada y los cancelados aunque su fecha sea futura.
- Las tarjetas de ambas secciones no muestran números de turno en sus textos y
  presentan el profesional con el formato «Profesional: Nombre». Los
  identificadores internos de las tarjetas y de las operaciones no cambian.
- La navegación de Paciente usa la navbar compartida de `RoleNavigation`, con
  «Mis turnos» como única sección. El botón «Crear turno» del encabezado de
  `/paciente/turnos` abre `/paciente/turnos/crear`, incluso con historial existente
  o error de carga. El historial separado no agrega una entrada a la navbar y
  conserva «Mis turnos» como sección activa. No hay un enlace de reserva
  independiente en la navbar. La identidad cargada por `PatientSessionAuthLive` conserva el nombre de cuenta,
  correo y el cierre de sesión de Paciente (`POST /paciente/cerrar-sesion`)
  tanto en el historial como en la reserva.
- La disponibilidad de `/paciente/turnos/crear` se actualiza periódicamente
  mientras la sesión LiveView está conectada. Conserva la selección si el
  horario sigue libre y la descarta si deja de estar disponible; no hace falta
  cambiar la fecha o el filtro para ver las tarjetas actuales.
- Un Paciente puede cancelar sus solicitudes y turnos confirmados sólo si el
  inicio todavía no llegó. La interfaz oculta la acción fuera de esa frontera,
  pero la garantía efectiva es `Origen.Booking.cancel_appointment/3`.
- Si el servidor rechaza una cancelación, se conserva el mensaje de error y
  se vuelve a cargar el historial autorizado mediante el cargador existente de
  `Booking`. Así, un turno que cambió mientras la pantalla estaba abierta deja
  de ofrecer acciones incompatibles con el estado actualizado. Si falla la
  carga, se muestra el error de historial sin conservar tarjetas desactualizadas.
  Una cancelación exitosa en Mis turnos conserva el feedback, quita la tarjeta
  de esa pantalla y la muestra en Historial después de navegar.
- Las cancelaciones realizadas por Profesional o Secretaría muestran origen y
  motivo cuando el historial los contiene. El nombre del Profesional se toma
  del listado seguro existente; si no está disponible, se muestra una etiqueta
  genérica y no un identificador de cuenta. Las fechas y horas se presentan en
  la zona horaria de la organización. No se envían notificaciones desde esta
  pantalla.

La pantalla no permite asistencia, ausencia, pagos ni reprogramación directa.
Cambiar fecha, hora o tipo requiere el flujo existente de cancelar y reservar
nuevamente.

## Crear turno en cuatro pasos (#551)

1. **Profesional:** listado de filas con nombre y especialidad y botón «Elegir»,
   reutilizando el mismo componente de listado que usa Profesional para elegir
   pacientes. La fila seleccionada queda resaltada; sólo incluye profesionales
   elegibles. No hay búsqueda textual nueva ni selección de otro paciente:
   la identidad es la de la sesión autenticada.
2. **Consulta:** tarjetas con nombre, color, precio ARS y duración. El círculo usa
   el color guardado para ese tipo de consulta, expuesto por la proyección pública
   existente del catálogo. Cambiar el profesional recarga su catálogo; cambiar
   la consulta descarta el horario.
3. **Fecha y horario:** seleccionar una fecha y un horario disponible, luego
   continuar. Elegir un horario no lo bloquea. El refresco cada cinco segundos
   conserva la selección si sigue libre; si desaparece durante la revisión,
   vuelve a este paso.
4. **Confirmación:** revisar profesional, consulta, importe, fecha y horario.
   «Volver» permite corregir; «Cancelar y volver a mis turnos» abandona el recorrido.
   Confirmar invoca `Origen.Appointments.BookingService.reserve/2`, con sus
   validaciones y transacción existentes. Muestra «Turno confirmado» o «Solicitud
   enviada» según el modo de aprobación, sin duplicar una confirmación exitosa.

Se reutilizan `selection_list`, `progress`, `consultation`, `schedule` y `confirmation` de
`ProfessionalBookingDemoSteps`; sus valores por defecto conservan el recorrido
Profesional y el modo demo. Paciente aporta proyecciones de catálogo/horarios y
contexto propio, sin copiar búsqueda por DNI, alta asistida ni permisos internos.
No se creó un segundo motor ni se cambiaron contratos del dominio.

Las entradas anteriores `/paciente/turnos/reservar` y `/patient/calendar`
redirigen al asistente conservando la cadena de consulta. La ruta nueva mantiene
los controles de sesión existentes. Los pasos preparatorios no crean turnos ni
relaciones; consultar disponibilidad sí puede expirar solicitudes vencidas, tal
como ya hacía el backend. Recargar reinicia el asistente sin crear una reserva.

### Evidencia de #551

- Ajuste de listado y colores: RED observado (32/35 aprobadas, tres regresiones
  esperadas); GREEN de catálogo real, Paciente, Profesional y demo: 101 aprobadas.
  Las pruebas verifican el listado y la selección con controles renderizados,
  ausencia de reserva/relación durante selección y dos colores persistidos
  distintos en el paso de consulta. Dos aserciones anteriores de `<option>`
  se migraron a los botones del listado. Tidewave confirmó la elección de ambos
  profesionales del entorno de prueba, vuelta al listado y círculos con colores
  distintos realmente pintados; se comprobaron escritorio y viewport angosto sin
  desborde horizontal medido. Esta revisión no creó otro turno.
- La revisión independiente del ajuste de listado/color no encontró bloqueos en
  código, pero no pudo ejecutar sus pruebas ni comprobar formato: Hex no estaba
  disponible en su entorno aislado (salida 1 antes de compilar). Es evidencia
  independiente estática, no una ejecución aprobada. Tras validar visualmente
  la implementación de forma manual, el usuario aceptó cerrar el ajuste con esa
  salvedad y los tres fallos preexistentes de pruebas documentados abajo.
  No se instalaron dependencias ni se reintentó la comprobación; el cierre por
  aceptación humana no convierte las verificaciones no ejecutadas en aprobadas.

- Se observó el recorrido Profesional real en Tidewave hasta el paso 4 antes de
  implementar, sin confirmar un turno. También se revisaron Mis turnos y la
  reserva anterior de Paciente. No se publican datos personales ni tokens.
- Pruebas directas de Paciente/Profesional y persistencia: 53 aprobadas. La
  verificación independiente añadió un caso de catálogo modificado entre revisión
  y confirmación: 54 aprobadas con el probe adicional. El resumen exitoso usa el
  nombre, duración y precio realmente devueltos por la reserva.
- Suite completa aislada tras el ajuste de listado/color
  (`MIX_TEST_PARTITION=_issue551`): 1397 de 1400 aprobadas,
  35 omitidas y 8 excluidas; salida 2. Los tres fallos de `AppointmentTest`
  (`changing the date/hour/consultation type`, `:cancellation_not_allowed`) se
  reprodujeron también en HEAD sin la implementación. No se corrigieron como
  parte de #551.
- Formato y `git diff --check`: salida 0. Verificación independiente del bloqueo
  de snapshot y su corrección: aprobada. RDD desactivado, sin revisión nativa.
- **Navegador real (Tidewave):** con sesión de un paciente ficticio se recorrieron
  los cuatro pasos, estado sin horarios, vuelta entre pasos y cambios de consulta
  y profesional. Esos cambios limpiaron el horario previo y deshabilitaron
  Continuar hasta elegir otro. Se revisó a 1280 × 900 y en viewport angosto
  de aproximadamente 390 × 844, sin desborde horizontal medido en selección
  de horarios, revisión y resultado. La evidencia es snapshot del navegador y
  medición DOM; no se adjuntaron imágenes ni se afirma una auditoría pixel a pixel.
- La confirmación real creó el turno ficticio `#101` (04/12/2026, 09:30–10:00,
  ARS 15.000,00), mostrado como confirmado en el resultado y en Mis turnos incluso
  después de recargar. Se conservó ese registro de prueba; no se eliminaron datos.
  La confirmación manual quedó cubierta por las pruebas automatizadas, no por
  una segunda reserva en navegador.
- En navegador, ambas entradas antiguas conservaron exactamente
  `?from=issue551%2Fbrowser&flag` al llegar a `/paciente/turnos/crear` y reiniciaron
  el paso 1. Cancelar regresó a Mis turnos. La navbar no mostró reserva y el botón
  Crear turno permaneció dentro de Mis turnos. No quedan comprobaciones finales
  de navegador pendientes para este alcance.

## Verificación

Las pruebas LiveView usan `test/support/appointment_lifecycle_fixtures.ex` con
PostgreSQL real y operaciones públicas del dominio; no usan mocks para la
persistencia del historial o la cancelación. Cubren reingreso e historial
privado, estados vencido/cancelado, origen y motivo, cancelación propia de
solicitudes y confirmados antes del inicio, rechazo de identificadores ajenos,
eventos de asistencia desconocidos sin mutación y rechazo de la frontera al
inicio o después.

La prueba de integración existente conserva el recorrido real de reserva de
Paciente contra `DatabaseCalendar` y `DatabaseCatalog`. La verificación final
depende de una base de pruebas aislada disponible según `config/test.exs`.

## Recorrido del Profesional

La Agenda del Profesional conserva la ruta `/profesional/agenda` y el filtro
existente `?date=AAAA-MM-DD`. Cada ingreso reutiliza la sesión interna vigente y
carga la agenda propia mediante `Origen.Booking.get_professional_agenda/2`; el
historial operativo se consulta por separado con
`Origen.Booking.list_appointment_history/2`, que vuelve a validar la sesión y
aplica el alcance de la agenda en el servidor.

La agenda diaria y el historial operativo presentan el inicio y el fin en la
misma zona horaria de la organización. Por ejemplo, un intervalo persistido
como `15:30–16:00 UTC` se muestra como `12:30–13:00` en Buenos Aires en ambos
bloques. Esta conversión es de presentación: no altera el instante persistido
ni la reserva original.

- Las solicitudes `requested` y los turnos `confirmed` de la agenda muestran
  cancelación con motivo obligatorio sólo antes del inicio persistido del turno.
  El motivo se valida en el formulario y
  nuevamente en `Origen.Booking.cancel_appointment/3`; una denegación conserva
  estado, ocupación e historial.
- Sólo los turnos `confirmed` muestran los controles compartidos de
  `AgendaAttendance`: están presentes pero deshabilitados antes de sus límites.
  Permiten marcar `attended` desde el inicio del turno (inclusive) o `no_show`
  desde su fin (inclusive).
  La operación real es `Origen.Booking.record_attendance/4`, por lo
  que un intento forjado sobre una solicitud, un vencido o una agenda ajena no
  cambia datos ni revela historia.
- El historial propio permanece visible después de cancelar o registrar un
  resultado. Expone estado, fecha, tipo, origen y motivo de cancelación cuando
  corresponden, sin notas clínicas, notificaciones automáticas, multas ni
  reprogramación directa. El bloque compartido de origen y motivo fija texto
  oscuro sobre la tarjeta blanca, incluidos los valores, para evitar heredar
  un texto claro del tema en las vistas que lo utilizan.
- `expired` se presenta como vencido y no como ausencia. Cambiar fecha, hora o
  tipo exige cancelar el original y crear otro turno por el flujo autorizado.
- La interfaz mantiene acciones con botones y formularios navegables por
  teclado, foco visible, etiquetas asociadas, mensajes `role="alert"`/`status`
  y composición adaptable a pantallas angostas. Los campos de motivo fijan
  fondo claro, texto oscuro y placeholder legible para no depender del color
  heredado del tema. No se agrega una ruta ni un filtro nuevo para estas
  acciones.

## Verificación del alcance Profesional

Las pruebas LiveView de `test/origen_web/live/professional_agenda_lifecycle_live_test.exs`
usan PostgreSQL real y `AppointmentLifecycleFixtures`; no usan mocks para
historial, cancelación ni asistencia. Cubren historial persistente al
reingresar, motivo obligatorio sin mutación, cancelación de solicitudes y
confirmados, ambos resultados de asistencia, rechazo de estados no confirmados
o vencidos y rechazo de un identificador de otra agenda sin fuga de historial.
La regresión horaria compara la tarjeta diaria y el historial del mismo turno:
`15:30–16:00 UTC` debe verse como `12:30–13:00` en Buenos Aires, sin cambiar
los datos del historial. También conserva la presentación original en UTC.
Las pruebas existentes de `professional_agenda_live_test.exs` conservan
aceptación/rechazo #284 y el parámetro de fecha. La prueba de dominio
`request_resolution_test.exs` permanece incluida como regresión del recorrido
anterior.

La evidencia de este slice es funcional sobre la base desechable indicada por
la tarea; no certifica la suite completa ni la verificación independiente de
privacidad/seguridad, que pertenecen al T4.

## Recorrido de Secretaría

La ruta canónica `/secretaria/agenda` ofrece a Secretaría la operación de todas
las agendas del centro. Reutiliza la sesión interna revalidada y consulta
`Booking.list_appointment_history/1`; la lista segura de profesionales sólo
identifica la agenda en la presentación.

- Presenta `requested`, `confirmed`, `expired`, `cancelled`, `attended` y
  `no_show`, junto con fecha, tipo, origen y motivo cuando corresponden.
- Permite cancelar solicitudes y confirmados sólo antes del inicio persistido,
  con motivo obligatorio mediante `Booking.cancel_appointment/3`. Sobre
  confirmados permite registrar asistencia desde el inicio (inclusive) y
  ausencia desde el fin (inclusive), mediante `Booking.record_attendance/3`.
- No ofrece aceptar/rechazar solicitudes, reprogramación, notificaciones,
  multas ni otras operaciones fuera del contrato. Los identificadores inválidos,
  sesiones vencidas y denegaciones del servidor no autorizan cambios en los
  turnos. Ante un rechazo operativo se recarga el historial autorizado y se
  conserva el mensaje de error; la vista puede reflejar cambios ya persistidos.

La navegación de Secretaría usa la navbar compartida de `RoleNavigation`: conserva
el enlace funcional a `/secretaria/pacientes`, marca como activa la agenda actual y
habilita la entrada a `/secretaria/agenda`, de acuerdo con
`docs/navigation/URL_CONVENTIONS.md`. El menú de cuenta conserva el cierre de sesión
interno y muestra la identidad de Secretaría obtenida por
`Origen.Accounts.get_own_navigation_identity/1`, sin cambiar autorización. La pantalla
de Pacientes conserva sus controles de búsqueda, registro y reserva asistida sin
reemplazar el recorrido existente. La pantalla de Agenda identifica cada turno en
formularios e historial con el `patient_profile_id` que ya forma parte de la
proyección pública autorizada de historial; no realiza búsquedas adicionales de
perfiles ajenos ni expone datos clínicos o credenciales. La agrupación y el botón
«Hoy» convierten los instantes UTC a la zona horaria de la organización antes de
comparar fechas. El control de fecha fija fondo claro, texto oscuro y
`color-scheme: light` para que el valor y los controles nativos sigan siendo
legibles en temas oscuros. El parámetro de fecha de Agenda no se agrega ni se modifica.

La prueba
`test/origen_web/live/secretary_agenda_live_test.exs` usa PostgreSQL real y
fixtures persistentes para verificar autorización, los seis estados, cancelación
en múltiples agendas, motivo en blanco sin mutación, asistencia/ausencia,
identificadores forjados, identificación segura del paciente, agrupación por
zona horaria y visibilidad del origen Secretaría en la historia pública del
Paciente. La prueba `test/origen_web/live/secretary_patient_live_test.exs`
verifica la entrada funcional a Agenda sin perder los controles existentes.
La prueba de controlador verifica que el inicio autenticado de Paciente enlace
a `/paciente/turnos`, no a un aviso de sección pendiente. Es evidencia de
LiveView y dominio real, no una prueba de navegador, despliegue o integración
final de #285; la verificación independiente queda a cargo de T4.

## Pantallas abiertas y límites horarios — #534

Tras integrar `develop`, las agendas de Profesional y Secretaría usan
`AgendaAttendance`: en turnos `confirmed`, los controles de asistencia y ausencia
están presentes pero deshabilitados antes del inicio y del fin, respectivamente.
Las agendas abiertas se actualizan automáticamente al alcanzar esas fronteras
para habilitar la acción correspondiente. Este temporizador tiene alcance de
asistencia/ausencia; no implica un temporizador de cancelación.

La cancelación se vuelve a comprobar al interactuar o recargar. Al abrir una
cancelación o enviar una operación se vuelve a comprobar la situación; el
servidor decide siempre con el estado y los horarios persistidos. Un botón
visible en una pantalla desactualizada no garantiza que la operación siga permitida.

Los rechazos de cancelación o asistencia recargan los datos autorizados y
mantienen el mensaje explicativo. Si el turno cambió de estado o cruzó el límite
horario, los controles se ajustan a la nueva carga. Esto no amplía permisos ni
convierte un turno vencido en ausencia. El historial de Paciente también se
recarga tras el rechazo de una cancelación, sin ocultar el motivo del rechazo.

## Evidencia actual de #534

**La prueba histórica de navegador U4 y la resolución local verificada de U5
están registradas; la entrega sigue pendiente.** Esta sección separa lo reportado
por el dueño antes de integrar `develop`, la lectura de DB del padre y los
resultados automatizados anteriores y posteriores a la integración. No hubo
una nueva verificación de navegador del build integrado. Aplica el
[contrato #532](../sprints/contracts/532-politicas-ciclo-turno.md), sin ampliar
permisos. El recorrido de Administrador no acredita permisos operativos sobre
el ciclo del turno.

### Recorridos reportados por el dueño

El dueño informó recorridos reales con cuentas ficticias de Administrador,
Profesional, Secretaría y Paciente en el entorno de navegador aislado,
exclusivamente por HTTPS. El bloqueo previo por falta de cuentas ya no está
vigente. No se recopilaron capturas de pantalla.

| Turno | Resultado reportado |
| --- | --- |
| 08:00 | Cancelado por Profesional |
| 08:30 | `attended`, visible en Profesional, Secretaría y Paciente tras recarga |
| 09:00 | `no_show`, visible en Profesional, Secretaría y Paciente tras recarga |
| 09:30 | Cancelado por Secretaría |
| 10:00 | Cancelado por Paciente |
| 10:30 | Sigue `confirmed` |

Paciente ve origen y motivo de las cancelaciones del personal; no se inventa
un motivo para la cancelación propia. Antes de integrar `develop`, se reportó
ausencia de controles de asistencia/ausencia antes del inicio: es evidencia
histórica, no del build integrado, donde los controles de confirmados están
presentes pero deshabilitados antes de sus límites. Estos recorridos fueron
realizados y reportados por el dueño, no observados directamente por este
redactor ni por el verificador de DB.

### Corroboración y evidencia previa

- **DB, sólo lectura por el padre:** corroboró los estados indicados y tres
  eventos de cancelación, uno de asistencia y uno de ausencia, todos exitosos.
  La persistencia y auditoría corroboran los resultados, no la presentación visual.
- **Automatización histórica de #534, previa a integrar `develop`:** antes de los commits se verificó la
  configuración efectiva de Repo y se ejecutó una sola vez `mix test --seed 534`
  sobre la base aislada `origen_533_test`: **1.407 aprobadas, 35 omitidas,
  8 excluidas, 0 fallidas, exit 0** (110,7 s). `mix format --check-formatted`
  en los 11 archivos Elixir modificados y `git diff --check` pasaron. Las
  omisiones/exclusiones no se presentan como ejecutadas; las pruebas no
  sustituyen los recorridos reales de navegador.
- **Automatización tras integrar `develop`, verificada independientemente:**
  la primera pasada focal obtuvo **93/96**, con tres aserciones obsoletas sobre
  texto y ausencia de controles confirmados. Se corrigieron preservando las
  comprobaciones de rechazo sin mutación ni nuevos eventos de auditoría y de
  visibilidad según estado. La reverificación focal aprobó **96/96**.
  La suite completa `mix test --seed 534` obtuvo **1.433 aprobadas, 35 omitidas,
  8 excluidas, 0 fallidas**. Se verificó la DB efectiva
  `127.0.0.1:5433/origen_533_test`. El control de formato de los nueve archivos
  modificados de conflictos/pruebas y `git diff --cached --check` finalizaron
  con **exit 0**. Las omisiones y exclusiones no cuentan como ejecutadas.
  Estos resultados son locales: no acreditan CI ni un nuevo recorrido de
  navegador. La identidad del commit de merge queda pendiente de registro
  por el padre; el merge sigue sin commit.
- **Correspondencia histórica del candidato previo a la integración:** el padre comprobó igualdad byte a byte
  de los 12 archivos seguidos del parche con el worktree de navegador, ambos
  sobre `ac09671`, antes de esta actualización documental. La auditoría estática
  de ese parche (+777/−54, **831 líneas cambiadas**) no encontró defectos
  accionables de comportamiento o privacidad causados por el candidato; no
  sustituye pruebas exhaustivas ni constituye aprobación final.

### Límites y atención de revisión

Los recorridos UI con reloj en movimiento **no prueban la igualdad exacta** en
inicio/fin ni el comportamiento en medianoche de Buenos Aires. La evidencia
determinista del backend #533 es separada y no se atribuye al navegador. El build
integrado incorpora actualización automática en las fronteras de asistencia y
ausencia de las agendas abiertas; no fue recorrido nuevamente en navegador.
No se promete actualización por temporizador de cancelación: ésta conserva la
comprobación al interactuar/recargar y la decisión autoritativa del backend.

Revisar explícitamente la excepción funcional en
`test/origen/bootstrap_admin_test.exs`: el uso de `Repo.config()` es ajeno al
comportamiento del ciclo del turno, pero necesario para tomar la configuración
efectiva de la DB aislada en runtime. No se oculta dentro de una descripción de
cambios exclusivamente visuales.

El usuario acepta una sola PR con excepción de tamaño si la calidad es buena.
La PR #598 está abierta; su actualización y sus checks siguen pendientes.
No se declara aprobación final, PR fusionada, CI verde ni cierre de issue.
Los documentos no seguidos de #532/#533 y `test/ci/__pycache__/` deben quedar
fuera del staging de #534. El seguimiento de entrega está en
[la tarea #534](../../odd/tasks/534-appointment-lifecycle-ui.md).

Los apartados siguientes conservan la evidencia histórica de #378 y sus
limitaciones en cada etapa; no son resultados nuevos de #534 ni se reescriben
por los recorridos actuales.

## Evidencia de integración T4 y limitaciones conocidas

La regresión focal autorizada para esta integración observó `37 passed` en la
base aislada UTF-8, incluyendo Agenda de Secretaría, Pacientes de Secretaría,
navegación de Paciente y `PageController`. La ejecución no demuestra por sí
sola una prueba de navegador ni una aprobación independiente de privacidad.

Se conservan explícitamente los dos intentos de suite completa ejecutados por
el padre y no se presentan como suite verde ni como prueba de una línea base
completamente probada:

- Job-4: `981/986 passed`, `32 skip`, `8 exclude`; cuatro fallos de bootstrap
  por configuración de base ausente cuando sólo se usó URL y un fallo de
  migración Unicode SQLASCII. Después se reparó la preparación a UTF-8 con
  claves de configuración explícitas; no se modificó `config/test.exs`.
- Job-5: `885/986 passed`, `101 failures`; se observó una caída de
  `ExpiryWorker` (`:sweep` después de 60 s) por pérdida de ownership del
  sandbox, seguida por errores de Repo no iniciado. T5 corrigió ese fallo de
  runtime de forma acotada: sólo se difiere y registra el `OwnershipError`
  conocido, se conserva la programación periódica y los demás fallos de base
  siguen propagándose. Una prueba con ownership explícito observó una solicitud
  vencida persistida como `expired` después de enviar `:sweep` al proceso; esto
  prueba el barrido, no el disparo autónomo del temporizador. No se detuvo ni
  deshabilitó el worker para hacer pasar la suite.
- Verificación independiente: preparación fallida antes de las pruebas,
  **cero tests y cero probes ejecutados**. El verificador buscó `initdb` y
  `pg_ctl` en `PATH`, aunque el servidor aislado ya estaba preparado. Los
  ejecutables existen en `/usr/lib/postgresql/18/bin/`; se comprobó su
  disponibilidad sin relanzar el intento. No hubo copia aislada ni una base
  nueva del verificador, ni aprobación funcional independiente.

T4 permanece pendiente de la suite global posterior a T5, de la prueba
independiente y de la evidencia visual: la autorización S3 permite que el padre
repita esa suite, pero este worker sólo ejecutó la regresión focal autorizada.
La prueba independiente previa y la comparación contra `5284df1` se conservan
como evidencia histórica; no se declaran reemplazadas por la prueba focal. No
se ejecutaron comprobaciones visuales en navegador ni integración en nube. La
aprobación de #378 y el cierre de #285 no se declaran.

### Segundo intento independiente autorizado

El usuario autorizó «Autorizo un nuevo intento.». El servidor PostgreSQL aislado
respondió correctamente y `template1` tenía UTF-8, pero la preparación volvió a
fallar: el verificador usó `README.md` en vez del archivo seguido `readme.md`
al crear el archivo de baseline y el `HOME` aislado dejó inutilizable el shim
de `mix` de asdf. **Cero tests y cero probes de aplicación ejecutados**; no se
creó ni migró una base de prueba nueva. No se repitió el intento ni se modificó
la aplicación para sortearlo.

Se observó igualdad del código de `ExpiryWorker` entre `5284df1` y el frontend
actual (SHA-256 `8c6c28c14cc541973b446041e84871cbf1e19b021a7769e3a23d57d5b6cb421c`).
Esto no reemplaza el diagnóstico de comportamiento pendiente. Se identificaron
los binarios reales de Elixir y Erlang, evitando depender de shims bajo un
`HOME` aislado; cualquier intento posterior necesita autorización explícita.
T4 sigue bloqueada y los resultados fallidos anteriores se conservan.

### Tercer intento independiente: pruebas ejecutadas

Autorización del usuario: «Autorizo otro intento independiente con el archivo
correcto.». La preparación con `readme.md`, PATH real de Elixir/Erlang y archivos
de runtime de Hex funcionó. En una copia aislada y dos bases UTF-8 nuevas
(`origen_test378verify3` y `origen_test378verify3base`), el verificador ejecutó
una sola vez las once suites focalizadas de interfaz y dominio:
**107/110 passed, tres fallos, exit 2, seed 232781**.

- `professional_agenda_lifecycle_live_test.exs:63` y `:92`: no aparecieron los
  controles `cancel-appointment-ID`; los turnos estaban en historial pero no
  en la agenda diaria. Falta diagnosticar si la causa está en las fechas de
  fixtures o en el comportamiento de la pantalla; no se afirma una causa.
- `patient_appointments_live_test.exs:66`: falló la búsqueda del identificador
  ajeno como substring del HTML completo. La aserción es frágil y no demuestra
  por sí misma una filtración; debe comprobarse la identidad exacta de la
  tarjeta de turno mediante el DOM y la consulta pública autorizada.

El diagnóstico de baseline `5284df1` se ejecutó: con sandbox manual, enviar
`:sweep` al worker monitorizado produjo `DOWN` con `DBConnection.OwnershipError`
en `expiry_worker.ex:23`. Esa condición ya existe antes del frontend. Esto no
certifica que los 101 fallos anteriores tengan una única causa ni convierte la
suite completa en satisfactoria. El verificador no informó el exit code exacto
del comando baseline; no se inventa ese dato.

No hubo correcciones ni reintentos automáticos. La verificación usa fixtures
sintéticos y PostgreSQL real, no navegador ni nube. T4 permanece bloqueada por
los tres fallos y la prueba integral incompleta; una corrección acotada requiere
una decisión explícita. No se declara aceptación de #378 ni cierre de #285.

### Corrección acotada y reverificación de los tres bloqueos

El usuario autorizó «Autorizo la corrección». Se ejecutó una sola tanda de
correcciones, sin cambios de producción:

- Los dos casos profesionales usan fixtures UTC deterministas para el
  `2099-01-15` y abren explícitamente `?date=2099-01-15`. Los fixtures anteriores
  sumaban minutos a la hora actual y podían caer en el día siguiente, fuera
  del día UTC consultado por la agenda.
- La prueba de privacidad del Paciente usa IDs exactos de tarjetas DOM propias
  y ajenas y conserva la comprobación de identidad mediante
  `Booking.list_appointment_history/1`; no se eliminó ni debilitó esa regla.

Se conserva el RED original independiente de `107/110`. La reproducción local
previa a la corrección observó `109/110` (exit 2): persistía el falso positivo
numérico de privacidad, mientras los dos fallos de fecha no reaparecieron
tras cambiar el día de ejecución. No se afirma haber reproducido localmente
esos dos fallos por segunda vez. Tras la corrección, el comando focalizado de
once archivos con `--seed 232781` obtuvo **110 passed, exit 0**. Formato y
whitespace también pasaron; un error de formato se corrigió antes del resultado
final.

La reverificación independiente usó otra copia y base aisladas
(`origen_test378recheck1`) y ejecutó una sola vez los tres casos originales:

```sh
mix test \
  test/origen_web/live/professional_agenda_lifecycle_live_test.exs:63 \
  test/origen_web/live/professional_agenda_lifecycle_live_test.exs:97 \
  test/origen_web/live/patient_appointments_live_test.exs:30 \
  --seed 232781
```

Resultado: **3 passed, 8 excluded, exit 0**. Los tres bloqueos quedaron
satisfechos: motivo obligatorio/rechazo sin mutación, cancelación de solicitudes
y confirmados, e identidad privada del historial del Paciente. No se tocaron
backend, runtime ni autorización ni se deshabilitó el worker.

Esto verifica la corrección acotada, no una nueva suite completa. Los fallos
integrales anteriores, el problema baseline del sandbox y la ausencia de
validación visual en navegador/nube se conservan como limitaciones. No se
infiere aprobación de #378 ni cierre de #285.

### Corrección del runtime y suite global autorizadas — estado vigente

Autorización: «Te autorizo a corregir el runtime y repetir la suite global».
Se reprodujo el fallo de `ExpiryWorker` sin ownership del sandbox (RED, exit 2).
La corrección sólo rescata y registra `DBConnection.OwnershipError`; conserva
la programación del próximo barrido y no rescata otros errores de base. No se
cambiaron configuración, autorizaciones ni reglas del ciclo operativo.

- Regresión focal del worker y del backend: **13 passed, exit 0, seed 0**.
- Suite global sobre el código corregido real: **990 passed, 32 skipped,
  8 excluded, exit 0, seed 232781**, en 56,1 segundos. Se ejecutó con PostgreSQL
  UTF-8 aislado en `55439`, `MIX_TEST_PARTITION=378runtimeglobal1` y sin
  `ORIGEN_DATABASE_URL`. Las ocho exclusiones son `postgres_security` y no se
  presentan como ejecutadas.
- Persisten warnings de OTP 28.0/regex, helper legado deprecado y redefinición
  de una migración; se registró además el warning esperado del barrido diferido
  por falta de ownership. No hubo caída de Repo ni tests fallidos en esta suite.

La verificación independiente del runtime **no quedó validada**. Su copia
contenía el worker anterior: ejecutó 13 pruebas con exit 2 (primer fallo de
ownership y doce fallos por Repo no iniciado). Son pruebas ejecutadas sobre un
payload incorrecto, no evidencia contra la corrección actual. No se repitió el
intento ni se cuentan esos resultados como aprobación.

El diagnóstico de preparación comprobó que Git dentro del scratch heredaba
la raíz del repositorio padre. Se preservó esa copia fallida y se preparó un
payload nuevo mediante archivo de HEAD y copias explícitas del código actual,
con igualdad de bytes comprobada. Falta un nuevo intento independiente,
expresamente solicitado, para probar inicialización sin ownership, recuperación
mediante temporizador y propagación de errores inesperados. La suite global
exitosa no reemplaza esa prueba requerida.

Los apartados anteriores conservan la secuencia histórica, incluidos todos los
fallos y sus correcciones; este apartado registra el estado vigente. Se usaron
fixtures sintéticos con PostgreSQL real: no se declara verificación visual en
navegador, integración en nube, aprobación de #378 ni cierre de #285.

### Nueva verificación independiente autorizada — prueba parcial vigente

El usuario autorizó «Autorizo la nueva verificación independiente.». Esta vez
el snapshot de `bd7fa0b` contenía la corrección: los hashes y la igualdad de bytes
del worker y de su prueba se comprobaron antes de ejecutar. El comando focal
independiente obtuvo **13 passed, exit 0, seed 0**.

El probe aislado comprobó el arranque sin ownership y dos barridos reales del
temporizador sin ownership, con reprogramación conservada. Después falló en
`Sandbox.allow/3`: `:not_found`, `MatchError`, **exit 1**. El propio probe había
cambiado de sandbox compartido a manual después de crear el owner; ese cambio
devuelve su checkout y lo invalida. Es un fallo recuperable de preparación del
probe, no un fallo demostrado del código de producción.

No se alcanzaron las fases de expiración persistida por temporizador con
ownership ni de `DOWN` por un error inesperado. Esas dos pruebas siguen
pendientes; tampoco se acepta una aserción que sólo descarte una excepción
sin validar su forma dentro del motivo de `DOWN`. No hubo reintento automático,
cambios de producción ni repetición de la suite global ya aprobada. Una
continuación acotada debe corregir sólo el setup y las aserciones del probe y
ejecutar únicamente esas dos fases, con autorización explícita. Los resultados
anteriores y las limitaciones de navegador/nube/aprobación se conservan.

### Continuación acotada — preparación reparada, dos casos aún pendientes

El usuario indicó «Prosigue con lo que me dijiste de la continuación acotada con
gentle-ai-verify». El verificador preparó una versión scratch-only del probe y
consumió su única ejecución. No había creado ni migrado la base de su nueva
partición: el arranque falló con `3D000`, base inexistente, y terminó con exit 1.
**Ninguno de los dos casos pendientes se ejecutó.** No se repitieron las 13
pruebas focales, la prueba sin ownership ni la suite global.

El padre creó y migró únicamente `origen_test378runtimeverify3` en el PostgreSQL
UTF-8 aislado de `55439`: exit 0, tabla `appointments` presente y 22 migraciones.
No ejecutó el probe después. Una revisión estática detectó además dos aserciones
incorrectas en el nuevo probe: vuelve a exigir `:ok` para una autorización del
caller que `start_owner!(shared: false)` ya concedió, y exige un motivo `DOWN`
de tres elementos en lugar de `{exception, stacktrace}`. No se tocaron esas
aserciones fuera del límite autorizado ni se presentan como fallos observados
del backend; necesitan una nueva autorización de corrección del probe.

La continuación propuesta queda limitada a una tanda para esas dos aserciones
y una ejecución de los dos casos, con `gentle-ai-verify`, reutilizando la base
ya creada y migrada. No requiere otra suite global, fixtures de otras bases,
cambios de producción ni publicación. La evidencia previa sigue válida, pero
la verificación independiente del runtime continuaba incompleta en esa etapa.

### Verificación técnica del runtime completada — estado vigente

La autorización siguiente permitió una tanda para las dos aserciones y una
única ejecución de los dos casos. `gentle-ai-verify` preparó `probe.final.exs`
sin sobrescribir los intentos anteriores. Antes de ejecutarlo, el padre confirmó
la base existente en UTF-8, la tabla `appointments` y las 22 migraciones, y leyó
el helper corregido completo. La validación de sintaxis pasó.

La ejecución independiente terminó con **exit 0** y ambos casos aprobados:

- **Expiración por temporizador con ownership:** verificó el estado persistido
  `requested` antes de permitir acceso al worker; observó un mensaje real del
  temporizador y luego `expired` persistido. No envió `:sweep` manualmente ni
  consultó un historial que pudiera producir vencimiento por sí mismo.
- **Propagación de errores inesperados:** el monitor recibió exactamente
  `{%RuntimeError{message: mensaje_del_repo_inexistente}, stacktrace}`, con el
  mensaje comprobado y stacktrace lista. La caída del proceso anónimo fue el
  resultado esperado del caso, no un fallo ocultado.

Se conservó un fallo auxiliar de metadata del hijo: intentó usar la función
inexistente `pg_database_encoding()`. No se repitió esa consulta ni se presenta
como aprobada. La consulta válida del padre ya había comprobado esa misma base
antes del arranque; los dos casos runtime sí se ejecutaron y pasaron. También
se conservan los warnings de OTP, ownership diferido y el log intencional de
terminación por `RuntimeError`.

Con las **13 pruebas focales independientes** y las pruebas previas de arranque
y dos timers sin ownership, queda completa la prueba técnica requerida del
runtime. La suite global anterior sigue en **990 passed, 32 skipped, 8 excluded,
exit 0**; no se repitió y las exclusiones no se cuentan como ejecutadas. No hubo
cambios de producción, dependencias ni tests durante esta verificación. Los
fallos anteriores quedan como historia, no como bloqueos técnicos vigentes.
La aprobación humana de #378, navegador/nube, publicación y cierre de #285
siguen sin declararse.

## Correcciones operativas verificadas

El seguimiento de estas correcciones está en
`odd/tasks/378-appointment-lifecycle-bugfix.md`. Se partió de `a987668` y se
preservaron el servidor, la base local, las cuentas y los turnos manuales.
La verificación utilizó exclusivamente un snapshot aislado y una base de
pruebas UTF-8 con las 22 migraciones, sin provisioning ni cambios históricos.

- Reserva e historial conservan el mismo instante: horario local en las
  tarjetas y agendas, UTC persistido. La agenda diaria del Profesional y su
  historial aplican la misma zona horaria de la organización.
- El mensaje de horario ocupado se limpia al cambiar la selección. La
  disponibilidad se refresca cada cinco segundos mientras LiveView está
  conectado, conserva selecciones válidas y elimina las que quedan ocupadas.
- Motivo, origen y sus valores tienen contraste explícito sobre la tarjeta
  blanca; también lo tienen los campos de cancelación y la fecha de Secretaría.
- El deslogueo dejó de reproducirse y el dueño confirmó que las sesiones se
  conservan. Se agregó una regresión; no se modificó la autenticación.

La pasada independiente aprobó **56 pruebas focales**. Su único caso pendiente
se aprobó después en una ejecución exclusiva del timer: dos esperas reales de
5,5 segundos, sin enviar eventos de refresh manualmente, verificaron tarjetas,
selección válida y selección invalidada. La comprobación puntual del padre
aprobó además el recorrido real tarjeta → UTC persistido → historial.
Formato, comparación de 19 paths del snapshot y whitespace también pasaron.

Los fallos auxiliares de resolución de Mix y de expectativa de duración del
probe se conservaron antes de corregirlos; no se cuentan como ejecuciones
aprobadas. La evidencia local está en
`tmp/378-bugfix-independent.35vZwM/final-verification/`.

La comprobación de contraste es DOM/CSS, no visual en navegador. La suite
global y la carrera profesional optativa no se reejecutaron para estas
correcciones; sus cifras anteriores son históricas. No se publicaron cambios
ni se cerraron issues, ni se infiere aceptación humana integral.
