# Contrato #392: Coherencia de navegación y mensajes del núcleo (#289)

**Estado: contrato aprobado explícitamente.** Véase el [registro en #392](https://github.com/Team-Origen/origen/issues/392#issuecomment-7360346485). Este documento delimita reglas y escenarios verificables para [#289](https://github.com/Team-Origen/origen/issues/289) mediante [#392](https://github.com/Team-Origen/origen/issues/392). No implementa código, no certifica funcionalidad, no acredita integración y no cierra ninguna issue.

El relevamiento toma como base `origin/develop` en `90e8891`. La prioridad de este slice no recorta la beta: sólo se documentan los criterios de la padre y las secciones aplicables de OpenSpec.

## 1. Identificación y fuentes

- **OpenSpec Change:** `health-center-beta-core`.
- **Ruta OpenSpec:** `openspec/changes/health-center-beta-core/`.
- **Scope:** Sprint 4 / parent [#289](https://github.com/Team-Origen/origen/issues/289) / implementation slice 14 of 17 / contract [#392](https://github.com/Team-Origen/origen/issues/392).
- **Mapa:** [#266](https://github.com/Team-Origen/origen/issues/266).
- **Base declarada:** `origin/develop` (`90e8891`).

| Fuente | Alcance aplicado |
| --- | --- |
| [#289](https://github.com/Team-Origen/origen/issues/289) y [#392](https://github.com/Team-Origen/origen/issues/392) | Objetivo, criterios de aceptación y alcance documental. #392 no tiene dependencias directas. |
| [Propuesta](../../../openspec/changes/health-center-beta-core/proposal.md) | `Confirmed scope`, `Product boundaries`, `Current-code reconciliation`, `Security and data impact` y `Tracking`. |
| [Diseño](../../../openspec/changes/health-center-beta-core/design.md) | Vocabulario de turnos, límites de autorización default-deny y frontera de estados. |
| [Límites beta](../../../openspec/changes/health-center-beta-core/specs/beta-boundaries/spec.md) | Prioridad no excluyente y capacidades fuera de alcance; en particular, no imponer verificación telefónica para reservar ni inventar decisiones visuales. |
| [Reserva y ciclo de vida](../../../openspec/changes/health-center-beta-core/specs/appointment-booking-and-lifecycle/spec.md) | Canales de reserva, privacidad, ocupación, aprobación, vencimiento, cancelación, asistencia, ausencia, historial y bloques puntuales. |
| [Pagos y resumen](../../../openspec/changes/health-center-beta-core/specs/payments-and-period-summary/spec.md) | Pago total, corrección, permisos, preservación al cancelar y resumen por fecha del turno. |
| [Contrato del ciclo operativo (#376)](../sprint-4/contrato-285-ciclo-operativo-turno.md) y [operaciones de ciclo](../../booking/APPOINTMENT_LIFECYCLE.md) | Fronteras existentes de transición, motivo y trazabilidad; no se redefinen en #392. |
| [Contrato de pagos (#384)](384-pagos-simples-correccion.md) y [contrato del resumen (#388)](388-resumen-economico-por-fecha-turno.md) | Elegibilidad, precio cero y significado del resumen ya acordados para sus respectivos slices. |
| [Guía de trabajo beta](../GUIA_TRABAJO_BETA.md) | Evidencia, mapa reutilizar/adaptar/crear/retirar, dependencias y aprobación explícita. |
| [Convención de URLs](../../navigation/URL_CONVENTIONS.md) y [decisiones de navegación](../../navigation/NAVIGATION_DECISIONS.md) | Rutas canónicas, compatibilidad, parámetros existentes, navbar y límites de #368–#371. |
| [Router](../../../lib/origen_web/router.ex), [navbar compartida](../../../lib/origen_web/components/role_navigation.ex) y LiveViews del recorrido | Estado real de rutas, enlaces, identidad mostrada, estados visuales y mensajes encontrados en la base. |

La padre declara que los cuatro roles recorren identidad, agenda, turnos y pagos con navegación y estados coherentes. Sus criterios son: distinguir solicitud, confirmación, vencimiento, cancelación, asistencia, ausencia y pago; mantener accesibilidad y coherencia; y no bloquear flujos por una foto profesional ausente. No se agregan reglas de negocio, permisos, aprobaciones ni copias no establecidas por esas fuentes.

## 2. Frontera del contrato

### 2.1 Recorridos y estados

La navegación debe llevar a pantallas reales o a un aviso explícito de funcionalidad futura; no debe presentar mocks, datos ficticios ni una ruta prevista como una entrega ya realizada. Los estados operativos y financieros son dimensiones distintas:

| Dimensión | Estados y significado observable |
| --- | --- |
| Turno | `requested` = solicitud pendiente de aprobación y con ocupación; `confirmed` = solicitud aprobada/turno confirmado; `expired` = solicitud no resuelta al llegar su inicio, conservada en historial y no convertida en ausencia; `cancelled` = turno cancelado, conservado en historial y sin multa; `attended` = asistencia registrada; `no_show` = ausencia registrada. |
| Pago | `pending` = pago pendiente, distinto de una solicitud `requested`; `paid` = pago total vigente. El pago no confirma ni cancela un turno. |

Los textos pueden variar por contexto sólo si mantienen una semántica inequívoca y consistente. La interfaz no debe usar «pendiente» sin aclarar si se trata de aprobación (`Pendiente de aprobación`) o de pago (`Pendiente`). «Solicitud», «Confirmado», «Vencido», «Cancelado», «Asistió», «No asistió» y «Pagado» deben poder distinguirse sin depender únicamente del color.

### 2.2 Permisos por recorrido

| Rol | Puede observar y operar | No puede hacer dentro de este contrato |
| --- | --- | --- |
| Paciente | Ingresar por el acceso passwordless existente; consultar sus propios turnos e historial; ver precio final y estado de pago; reservar para sí; cancelar sus turnos `requested` o `confirmed` estrictamente antes del inicio, sin motivo obligatorio. | Ver turnos ajenos, operar pagos, registrar asistencia/ausencia, ver historial interno de pagos o autoeditar su perfil. |
| Profesional activo | Ver y operar su agenda; resolver solicitudes propias; consultar historial operativo propio; cancelar en su agenda con motivo no vacío; registrar asistencia/ausencia cuando la frontera temporal lo permite; consultar, editar precio impago, registrar y corregir pagos de sus turnos; consultar sólo su resumen económico. | Ver actividad de otro Profesional, aceptar solicitudes ajenas, operar agendas ajenas o conceder permisos nuevos. |
| Secretaría activa | Operar las agendas y pacientes del centro; cancelar con motivo; registrar asistencia/ausencia en las agendas autorizadas; consultar, editar precio impago, registrar y corregir pagos de todos los turnos; consultar el resumen de un Profesional por vez. | Aceptar o rechazar solicitudes pendientes; acceder a ajustes profesionales o administrar cuentas internas desde su navbar. |
| Administrador activo | Gestionar exclusivamente el ciclo de cuentas de Profesionales y Secretaría según #279. | No recibe acceso operativo o financiero implícito: no pacientes, agendas, solicitudes, turnos, pagos, resúmenes ni ajustes profesionales. |

Ocultar un botón no sustituye la autorización del dominio, y una URL directa o un identificador forjado no amplía el alcance. Las sesiones deben revalidarse y las denegaciones no deben filtrar datos ni modificar turno, ocupación, relación Profesional–Paciente, precio, pago o historial.

### 2.3 Fronteras con otras iniciativas

- [#368](https://github.com/Team-Origen/origen/issues/368) y [#369](https://github.com/Team-Origen/origen/issues/369) definen la planificación de URLs; [#370](https://github.com/Team-Origen/origen/issues/370) migra rutas y compatibilidad; [#371](https://github.com/Team-Origen/origen/issues/371) integra la navbar. Este contrato reutiliza esas convenciones y no crea una segunda navbar, una segunda reserva asistida, otra ruta para una acción modal ni una nueva autorización.
- Se conserva `?date=AAAA-MM-DD` en Agenda Profesional y el comportamiento existente de filtros, acceso directo y compatibilidad. Un botón de acción no obtiene una URL propia sólo para completar el patrón.
- Los destinos sin pantalla real permanecen identificados como pendientes; no se rellenan con datos ficticios para aparentar cumplimiento.
- #286 no es un bloqueo de este contrato ni de la integración de #289 según la aclaración vigente del padre/#394. El texto histórico de #392 que lo enumera entre blockers está desactualizado y no cambia el plan actual.

## 3. Reglas observables y mensajes

### 3.1 Solicitudes, confirmaciones y vencimientos

1. En aprobación automática, las reservas de Paciente y Secretaría quedan `confirmed`. En aprobación manual, la de Paciente queda `requested` y la de Secretaría sigue la configuración acordada. La reserva creada por el Profesional queda `confirmed`. Tanto la solicitud como el turno confirmado ocupan el horario y establecen la relación Profesional–Paciente si no existía; buscar o abandonar no la crea.
2. Sólo el Profesional dueño acepta o rechaza. Aceptar cambia a `confirmed` y conserva la ocupación; rechazar libera el horario. Secretaría puede operar la agenda, pero no resolver la solicitud.
3. Cambiar la modalidad de aprobación no resuelve solicitudes existentes.
4. Una solicitud no resuelta pasa a `expired` cuando llega su instante de inicio. Debe permanecer consultable en el historial, no confirmarse, no contar como ausencia y no generar multa. El vencimiento es un flujo independiente e idempotente.
5. Los controles y mensajes deben mostrar la diferencia entre «solicitud pendiente», «turno confirmado» y «vencido». Un pago `pending` no debe aparecer como una solicitud pendiente.

### 3.2 Cancelación, asistencia y ausencia

- Paciente sólo cancela sus propios `requested`/`confirmed` antes del inicio persistido y sin motivo obligatorio.
- Profesional activo sólo cancela su agenda; Secretaría activa puede cancelar las agendas del centro. El personal debe proporcionar un motivo no vacío después de recortar espacios; se persisten motivo normalizado y origen visible en el historial autorizado.
- La cancelación libera el horario, conserva el turno y su historial y no aplica multa. No hay reprogramación directa: cambiar fecha, hora o tipo es cancelar y crear otro turno.
- Sólo Profesional dueño o Secretaría puede registrar `attended` o `no_show` desde `confirmed`, usando el reloj autoritativo del servidor. `attended` se permite desde el inicio; `no_show`, desde el fin. No hay límite arbitrario para registrar retrospectivamente mientras siga `confirmed`.
- Un estado terminal no se reabre, repite ni cambia mediante una operación exitosa. Una solicitud, vencido o cancelado no adquiere transiciones de asistencia.
- Rechazos por estado, tiempo, motivo, sesión o alcance no deben cambiar estado, ocupación, relaciones, pagos o historial ni crear un evento de negocio. Los éxitos conservan historial y agregan el evento correspondiente atómicamente.

### 3.3 Pago como dimensión independiente

- Un turno confirmado o asistido puede tener un único pago total `pending`/`paid`, en efectivo o transferencia. Registrar pago no reserva, confirma, cancela ni marca asistencia.
- Profesional opera sus turnos y Secretaría todos; Paciente sólo consulta precio final y estado; Administrador no tiene acceso financiero.
- Un `requested`, `reserved`, `expired`, `cancelled` o `no_show` impago rechaza el registro sin mutación. Un pago previo se conserva al cancelar o marcar ausencia, pero una ausencia impaga no se cobra después.
- Antes de pagar, Profesional/Secretaría pueden cambiar el precio final individual, incluido a cero, sin cambiar catálogo ni snapshot. Al pagar, el precio queda bloqueado.
- Corregir una marca pagada requiere una confirmación explícita breve, vuelve el estado a `pending`, desbloquea el precio y conserva la secuencia de acciones, actores, importes y fechas. No es devolución, crédito, pago parcial ni transferencia.
- El resumen agrupa por fecha del turno: incluye todo pago vigente, incluso cancelados y ausencias pagadas; `Pendiente` incluye sólo confirmados/asistidos impagos. `Total considerado` es `Pagado + Pendiente`, no deuda, caja, ingreso neto ni saldo disponible.

### 3.4 Navegación, accesibilidad e identidad

- Cada pantalla debe mostrar la navbar correspondiente al rol, marcar la sección activa con nombre y `aria-current="page"` cuando sea una ruta real, y conservar los destinos canónicos. El menú de cuenta debe mostrar sólo la identidad revalidada permitida: Paciente con nombre/correo, Profesional con nombre/correo, Secretaría con etiqueta/correo; no DNI, teléfono ni matrícula en ese menú.
- Paciente sale por `POST /paciente/cerrar-sesion`; los usuarios internos por `POST /logout`, ambos con CSRF. No se equiparan sus sesiones ni se convierte la salida en GET.
- Éxitos deben comunicarse con feedback dinámico identificable como `role="status"`; errores y denegaciones como `role="alert"` o equivalente accesible. Los mensajes deben explicar la acción sin filtrar átomos, excepciones o identificadores internos.
- Los controles deben ser accionables con teclado y tener nombres accesibles. Fechas y acciones de agenda deben conservar `aria-label`; formularios deben asociar `label`, ayuda y error. Los diálogos de detalle deben tener nombre, `role="dialog"`, `aria-modal`, foco recuperable y cierre por Escape. Los estados no pueden distinguirse sólo por color: el texto debe permanecer visible.
- La foto profesional es opcional. Si no existe, se muestra un fallback de identidad (por ejemplo, etiqueta o iniciales) y siguen disponibles acceso, navegación, preparación del perfil y reserva cuando los demás requisitos se cumplen. Este contrato no promete carga, almacenamiento, exposición ni validación de fotos.

Los textos literales encontrados en el código son evidencia de la base, no una aprobación de copy futuro. Cuando se use un texto nuevo sólo como ejemplo de contrato, debe rotularse como **ilustrativo** y la implementación debe conservar el significado normativo, no inventar una decisión de producto.

## 4. Escenarios verificables

Son escenarios para comprobar el comportamiento existente y los ajustes de interfaz e integración. No autorizan mover ni reimplementar operaciones de dominio en este slice, ni certifican funcionalidad por estar escritos aquí. Cada rechazo debe comprobar error observable, ausencia de fuga y ausencia de efectos sobre datos, contadores, ocupación, relaciones, pagos e historia cuando corresponda.

| ID | Dado / Cuando | Resultado observable esperado |
| --- | --- | --- |
| N1 | Paciente reserva en modo manual y la operación termina | Se observa `requested`/«Pendiente de aprobación», el horario permanece ocupado y se crea la relación Profesional–Paciente. Abandonar una búsqueda no crea la relación. |
| N2 | Profesional dueño acepta o rechaza una solicitud; Secretaría o un Profesional ajeno intenta resolverla | Aceptar muestra `confirmed` y conserva ocupación; rechazar/cancelar libera el horario y conserva historial; la operación no autorizada se rechaza sin cambiar estado, ocupación, relación ni historial. |
| N3 | Solicitud llega a su instante de inicio sin resolución | Se muestra `expired`/«Vencido», permanece en historial y libera el horario; no se confirma, no se marca ausencia, no se multa y repetir la expiración no duplica efectos. |
| N4 | Paciente cancela antes del inicio; personal cancela con motivo; se intenta cancelar al inicio o después | La cancelación autorizada conserva el turno y el evento, libera ocupación y no aplica multa. El Paciente no necesita motivo y no puede cancelar al inicio o después; si lo intenta, no hay mutación atribuible al intento. Para una cancelación por personal, el motivo no vacío y el origen son visibles al Paciente; un motivo vacío se rechaza sin cambios. |
| N5 | Profesional o Secretaría registra asistencia/ausencia en un `confirmed`; Paciente, Administrador o actor fuera de agenda lo intenta | `attended` se admite desde el inicio y `no_show` desde el fin, con etiquetas textuales y evento de historial. Los demás intentos, estados no confirmados y repeticiones se rechazan sin mutación. |
| N6 | Se muestra un `confirmed` o `attended` impago y un `requested`/cancelado/ausente impago | El primero ofrece pago total; el segundo no. Registrar un pago permitido cambia sólo la dimensión financiera a `paid`, conserva el estado operativo y guarda método, actor y fecha. |
| N7 | Se corrige una marca pagada y se cancela o se marca ausencia después de pagar | Cancelar/ausentar conserva el pago; corregir con confirmación vuelve a `pending`, habilita precio, preserva la traza y no habilita pagar de nuevo en un estado no elegible. Cancelar la confirmación no cambia nada. |
| N8 | Se consulta un período con turnos en fechas distintas y se registra un pago posterior | La suma permanece en el período de la fecha del turno, no en la fecha de cobro; `Pagado`, `Pendiente` y `Total considerado` se presentan con su significado aprobado y sin lenguaje de deuda/caja/saldo. |
| N9 | Cada rol abre sus pantallas reales, recarga, usa URL directa o vuelve con Atrás/Adelante | Se conserva la sesión, autorización, ruta canónica, parámetro `date` y sección activa; una ruta no autorizada falla cerrado. No aparecen rutas o datos ficticios como si fueran funcionales. |
| N10 | Se abre el menú de cuenta, un diálogo, un error y un éxito sin mouse | El teclado alcanza los controles, los nombres accesibles identifican acciones, el diálogo recibe/recupera foco y cierra con Escape, y los cambios dinámicos se anuncian como estado/alerta. Cada estado sigue distinguible por texto además de color. |
| N11 | Profesional sin foto guarda perfil incompleto o completo y un Paciente intenta reservar cuando los requisitos de reserva sí están disponibles | El fallback de identidad permite continuar; la ausencia de foto no bloquea acceso, navegación, agenda ni reserva. No se exige carga ni se inventa una URL de foto. |
| N12 | Administrador intenta consultar u operar paciente, agenda, turno, pago o resumen; Paciente intenta operar una función de personal | Se deniega por backend y por interfaz sin filtrar datos ni modificar registros. El Administrador conserva únicamente su recorrido de cuentas internas. |

## 5. Estado actual y mapa de preparación

### 5.1 Código encontrado

| Tratamiento | Evidencia factual | Límite o adaptación requerida |
| --- | --- | --- |
| **Reutilizar** | [`router.ex`](../../../lib/origen_web/router.ex) contiene rutas canónicas para `/paciente/turnos`, `/paciente/turnos/reservar`, agendas, historial, solicitudes, resúmenes, ajustes y `/administrador/cuentas`, además de aliases legacy y handlers de salida. | Mantener autorización, compatibilidad, `date` y semántica POST; no crear rutas duplicadas para acciones. |
| **Reutilizar** | [`role_navigation.ex`](../../../lib/origen_web/components/role_navigation.ex) centraliza navbar, identidad, sección activa, `aria-current`, avisos de futuro y formularios de logout. | Es la única base de navbar de este slice; no duplicarla desde las pantallas ni convertir visibilidad en permiso. |
| **Reutilizar** | [`PatientAppointmentsLive`](../../../lib/origen_web/live/patient_appointments_live.ex), [`ProfessionalAgendaLive`](../../../lib/origen_web/live/professional_agenda_live.ex), [`SecretaryAgendaLive`](../../../lib/origen_web/live/secretary_agenda_live.ex) y [`ProfessionalRequestsLive`](../../../lib/origen_web/live/professional_requests_live.ex) ya llaman operaciones públicas de reserva, historial, cancelación, asistencia y resolución. | Alinear mensajes y etiquetas donde la misma transición se expresa de forma distinta; preservar sus efectos y límites de dominio. |
| **Reutilizar** | [`Lifecycle`](../../../lib/origen/booking/lifecycle.ex) y [`Expiry`](../../../lib/origen/booking/expiry.ex) bloquean/revalidan, aplican alcance, conservan historial y auditan transiciones. | No mover reglas de ciclo a la interfaz ni implementar un segundo flujo de vencimiento. |
| **Reutilizar** | [`Payments`](../../../lib/origen/booking/payments.ex), [`EconomicSummary`](../../../lib/origen/booking/economic_summary.ex) y [`AppointmentPaymentComponent`](../../../lib/origen_web/live/appointment_payment_component.ex) separan pago, precio, corrección, trazabilidad y resumen; el componente restringe controles a personal. | La presentación debe conservar la separación entre estado operativo y pago y los permisos de #287/#288. |
| **Reutilizar/adaptar** | [`ProfessionalProfileLive`](../../../lib/origen_web/live/professional_profile_live.ex) declara foto opcional, sin input de archivo, y permite guardar avances sin completar todos los campos. | Conservar fallback y no inventar upload, almacenamiento, exposición o validación fotográfica. |
| **Adaptar** | La misma semántica tiene copias distintas: Paciente usa «Pendiente de aprobación», agenda usa «Solicitado»; agenda muestra «Atendido»/«Ausente» y Paciente «Asistió»/«No asistió»; las clases de estado también varían por pantalla. | Definir una taxonomía visible consistente y pruebas de mensajes. No se debe resolver cambiando los estados persistidos ni agregando estados nuevos. |
| **Adaptar** | La navbar actualmente muestra destinos conectados también para Historial, Solicitudes y Resumen; los avisos de futuro siguen siendo parte de la base de navegación para cualquier destino sin recorrido real. | Verificar cada destino contra el router y la autorización de su LiveView; no presentar el aviso como certificación de funcionalidad pendiente. |
| **Crear (documentación y pruebas futuras)** | No existe un contrato único de mensajes que cubra los cuatro roles, dimensión de pago, accesibilidad y fallback de foto. | Este documento define escenarios y límites; las pruebas futuras deben pasar por interfaces públicas y comprobar efectos y rechazos. No se crea código en #392. |
| **Retirar del recorrido** | El diseño de navegación registra mocks, avisos y alternativas transitorias; la convención de URLs registra pantallas previstas sin declarar implementación automática. | No trasladar datos ficticios, selectores de prototipo, botones deshabilitados ni rutas pendientes al producto como nueva entrega. |

### 5.2 Pruebas leídas y límites de evidencia

Se leyeron los cuerpos de pruebas siguientes para documentar el estado encontrado:

- [`RoleNavigationLiveTest`](../../../test/origen_web/live/role_navigation_live_test.exs): navbar sticky por rol, rutas/active state, identidad revalidada, logout, acceso de paciente y denegación de Secretaría/Administrador.
- [`PatientNavigationTest`](../../../test/origen_web/live/patient_navigation_test.exs) y [`AccountNavigationIdentityTest`](../../../test/origen/account_navigation_identity_test.exs): navegación Paciente hacia Mis turnos y aislamiento de la identidad interna.
- [`AppointmentLifecycleIntegrationTest`](../../../test/origen_web/live/appointment_lifecycle_integration_test.exs) y [`ProfessionalAgendaLifecycleLiveTest`](../../../test/origen_web/live/professional_agenda_lifecycle_live_test.exs): aceptación, cancelación con motivo, reemplazo por cancelar/crear, asistencia, ausencia, vencimiento, privacidad, horario local y preservación de historial.
- [`LifecycleTest`](../../../test/origen/booking/lifecycle_test.exs): límites de cancelación, alcance, motivos obligatorios, ausencia de mutación en rechazos y denegación del Administrador.
- [`PaymentRegistrationTest`](../../../test/origen/booking/payment_registration_test.exs), [`PaymentCorrectionTest`](../../../test/origen/booking/payment_correction_test.exs) y [`PaymentIntegrationLiveTest`](../../../test/origen_web/live/payment_integration_live_test.exs): elegibilidad, métodos, precio cero, una marca vigente, corrección, trazabilidad, persistencia al cancelar/ausentar y permisos.
- [`EconomicSummaryTest`](../../../test/origen/booking/economic_summary_test.exs) y [`EconomicSummaryIntegrationTest`](../../../test/origen_web/live/economic_summary_integration_test.exs): períodos por fecha del turno, pagos tardíos, límites de rango, selección por Secretaría, privacidad y navbar del resumen.
- [`ProfessionalProfileLiveTest`](../../../test/origen_web/professional_profile_live_test.exs) y [`ProfessionalProfileIntegrationTest`](../../../test/origen_web/professional_profile_integration_test.exs): foto opcional sin input de archivo, perfil incompleto, fallback de identidad y reserva real sin foto.

Estas pruebas fueron **leídas**, no ejecutadas durante este trabajo. No se presenta una prueba leída como evidencia de que la integración actual cumple todo #289. En particular, la lectura muestra cobertura separada por slice, pero no una certificación única de coherencia textual y accesibilidad entre los cuatro roles.

## 6. Diferencias, pendientes y dependencias

### Diferencias observadas

1. La nomenclatura visual no es uniforme entre pantallas aunque representa estados relacionados: «Solicitado» frente a «Pendiente de aprobación», y «Atendido/Ausente» frente a «Asistió/No asistió». El contrato exige que la distinción sea inequívoca, no que se inventen estados.
2. El router y la navbar ya contienen muchos destinos canónicos y aliases de compatibilidad, pero el inventario de URLs advierte que una ruta prevista no prueba que la funcionalidad esté completa. La evidencia debe separar enlace existente, pantalla operativa y recorrido integrado.
3. La interfaz de agenda concentra controles de ciclo y abre el detalle financiero en un diálogo para personal; Paciente sólo ve precio/estado en sus turnos. Esa separación debe permanecer; no se debe convertir el pago en una acción de Paciente ni dar al Administrador acceso operativo.
4. El perfil profesional declara la foto opcional y la carga no está disponible. La ausencia de foto no puede transformarse en bloqueo ni en un compromiso de upload.
5. Los tests leídos cubren navegaciones y slices concretos, pero no se ejecutaron aquí ni prueban por sí solos la aprobación explícita del contrato o el cierre de #289.

### Dependencias y límites

- #392 no tiene blockers directos. #393 depende de #392; #394 depende de #392 y #393 y conserva además las dependencias de la padre indicadas por el contexto: #280, #281, #282, #283, #284, #285, #287 y #288. #286 está explícitamente fuera de ese bloqueo vigente.
- #368–#371 aportan referencias de URL y navbar; no se añaden como blockers nuevos, no se cambia su dependencia y no se duplica su implementación.
- La integración final debe verificar las dependencias nativas reales de GitHub y todos los criterios de la padre. Un contrato documental no sustituye backend, interfaz, pruebas funcionales ni evidencia de navegador.
- No se deciden nombre, logo, paleta, tipografía, hosting, nuevas rutas, nuevos permisos, nuevos estados ni reglas posteriores. El logo existente y los textos actuales son evidencia, no aprobación de identidad visual futura.

### Pendientes reales

1. Definir en #393 la taxonomía final de mensajes compatible con las reglas anteriores y cubrirla con pruebas de interfaz accesible por rol.
2. Verificar en #394 los cuatro recorridos reales, permisos del Administrador, estados operativos y financieros, acceso directo, filtros, teclado y foco, anuncios dinámicos y alternativa sin foto.
3. Registrar cualquier diferencia descubierta en #393/#394 sin mover reglas de pagos o ciclo a este slice ni añadir dependencias no aprobadas.

## 7. Registro de aprobación y evidencia de este trabajo

- **Aprobación del contrato:** la persona solicitante confirmó «Apruebo el contrato #392». El [comentario en #392](https://github.com/Team-Origen/origen/issues/392#issuecomment-7360346485) identifica el borrador aprobado y registra el alcance. No implica aprobación de #289, #393 o #394 ni el cierre de ninguna issue.
- **Implementación de código:** no realizada.
- **Pruebas funcionales:** no ejecutadas por este trabajo. Las pruebas enumeradas en §5.2 fueron leídas.
- **Comprobaciones estructurales:** se cotejaron las fuentes, las rutas, las operaciones y los cuerpos de pruebas citados. Los enlaces locales y el diff se comprobaron por separado; eso no equivale a ejecutar las pruebas funcionales.
- **Registro en GitHub:** se publicó el comentario de aprobación en #392. No se cambió el estado de la issue, ni se hizo commit o push.

No se certifica que la funcionalidad esté implementada ni integrada. Los ejemplos de copy de este contrato son ilustrativos salvo cuando se señalan como textos ya encontrados en los archivos citados.
