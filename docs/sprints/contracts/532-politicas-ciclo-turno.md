# Contrato #532: fronteras temporales del ciclo del turno

**Contrato completo aprobado explícitamente por el usuario: «Si, lo apruebo». Requisito normativo reconciliado localmente.** Se restringen cancelación, asistencia y ausencia según el instante real del turno, sin crear permisos ni funcionalidades nuevas. Este documento no cambia código ni acredita implementación.

## 1. Alcance y trazabilidad

- **OpenSpec:** `health-center-beta-core`; ruta `openspec/changes/health-center-beta-core/`; **scope:** Sprint 5, seguimiento del implementation slice 10 of 17.
- **Padre:** [#531](https://github.com/Team-Origen/origen/issues/531). Fases: [#532 Contrato](https://github.com/Team-Origen/origen/issues/532), [#533 Backend](https://github.com/Team-Origen/origen/issues/533), [#534 Interfaz + integración](https://github.com/Team-Origen/origen/issues/534).
- Base documental: [propuesta y Tracking](../../../openspec/changes/health-center-beta-core/proposal.md), [guía beta](../GUIA_TRABAJO_BETA.md), [contrato histórico #376/#285](../sprint-4/contrato-285-ciclo-operativo-turno.md), [backend #377](../../booking/APPOINTMENT_LIFECYCLE.md) e [integración #379](../integration/379-appointment-lifecycle-integration.md). Los resultados históricos no son ejecución nueva de #532.
- **Reconciliación normativa autorizada y realizada localmente:** requisito **[“Expiry, cancellation, attendance, and history”](../../../openspec/changes/health-center-beta-core/specs/appointment-booking-and-lifecycle/spec.md#requirement-expiry-cancellation-attendance-and-history)**. Explicita cancelación antes del inicio, asistencia desde inicio y ausencia desde fin sólo sobre confirmados, retrospectiva sin tope y sin corrección terminal, según este contrato aprobado. Es especificación normativa, no evidencia de comportamiento implementado.
- Las descripciones históricas sin corte del personal/sin ventana de asistencia en #376, `APPOINTMENT_LIFECYCLE.md` y [matriz LIFE-01–08](../../security/AUTHORIZATION_MATRIX.md#L94) se conservan como evidencia histórica, no como excepción a esta norma. Su adaptación documental junto con #533/#534 sigue pendiente, sin ampliar permisos ni reescribir resultados históricos.

## 2. Regla acordada: comparar instantes, no fechas

Sea `N` el instante confiable del servidor al decidir la mutación, `S = start_time` y `E = end_time` persistidos. Se comparan instantes completos, con igualdad explícita; no la fecha del navegador, la hora enviada por formulario ni una duración recalculada desde el catálogo. La fecha local sirve para presentar y seleccionar agenda, **no hay corte a medianoche**, D-1 ni plazo retrospectivo arbitrario.

La configuración de repositorio usa [Tzdata y `America/Argentina/Buenos_Aires`](../../../config/config.exs#L10) (`organization_timezone`, línea 20); [tests, línea 38](../../../config/test.exs#L38) sobrescriben con `Etc/UTC`. Esto verifica configuración versionada, **no el entorno desplegado**. Los ejemplos de calendario usan Buenos Aires (UTC−03 en las fechas indicadas); las pruebas futuras deben cubrir también esa zona y no depender sólo del default UTC de tests.

El reloj actual de cancelación se obtiene con `DateTime.utc_now/0` después del bloqueo de fila; los mapas externos sólo aceptan motivo y los controles de reloj quedan en opciones de infraestructura confiable ([Lifecycle:389–417](../../../lib/origen/booking/lifecycle.ex#L389)). #533 debe conservar esa frontera y aplicar el instante autoritativo también a asistencia/ausencia: revalidar al ejecutar, no confiar en el momento de renderizar el botón ni en una espera anterior al lock.

| Situación del turno | Cancelar (`requested` o `confirmed`) | Marcar `attended` (`confirmed`) | Marcar `no_show` (`confirmed`) |
| --- | --- | --- | --- |
| Futuro: `N < S` | Sí, dentro del rol/alcance permitido | No | No |
| Inicio exacto: `N = S` | No | Sí | No |
| En curso: `S < N < E` | No | Sí | No |
| Fin exacto: `N = E` | No | Sí | Sí |
| Pasado: `N > E`, hoy o días anteriores | No | Sí | Sí |

Los “sí” no son automáticos: requieren estado, sesión y alcance válidos. Asistencia significa resultado operativo registrado, no aprobación del turno. No se marca asistencia anticipada ni ausencia antes de finalizar. Se admite registro retrospectivo mientras siga `confirmed`, sin límite de días nuevo. Un resultado `attended`/`no_show` es terminal: no se intercambia, deshace ni repite como nueva operación exitosa.

## 3. Roles, entradas, guardado y efectos

| Actor revalidado | Cancelación | Asistencia/ausencia e historial |
| --- | --- | --- |
| Paciente | Sólo turnos propios `requested`/`confirmed`, `N < S`, sin motivo obligatorio | No registra resultados; consulta sólo sus turnos y el motivo/origen de cancelación del personal |
| Profesional activo | Sólo su agenda, `requested`/`confirmed`, `N < S`, motivo no vacío tras trim | Sólo confirmados de su agenda con los cortes anteriores; historial sólo de esa agenda |
| Secretaría activa | Agendas del centro, mismos estados/corte y motivo obligatorio | Confirmados de esas agendas con los mismos cortes; historial del centro |
| Administrador, anónimo, sesión inválida/revocada, cuenta inactiva o actor fuera de alcance | Denegado | Denegado; ningún permiso implícito |

- La entrada conserva identificador de turno, principal derivado del servidor, motivo para cancelar como personal y resultado permitido para asistencia. El cliente no decide rol, identidad, reloj ni horarios. Compartir paciente no autoriza al Profesional sobre otra agenda. Secretaría no gana aceptación/rechazo de solicitudes.
- Abrir/cerrar el formulario no escribe. Guardar una cancelación válida persiste `cancelled`, motivo normalizado y origen distinguible (`professional`, `secretary`, `patient`); para Paciente el motivo sigue nulo. Conserva fila, snapshots, relación e historial, libera ocupación y agrega el evento existente `appointment_cancelled` atómicamente. El paciente autorizado ve motivo/origen tras recarga; no implica notificación.
- Guardar un resultado válido cambia sólo el estado operativo a `attended`/`no_show` y agrega el evento existente `appointment_attended`/`appointment_no_show` en la misma transacción. Preserva identidad, horarios, snapshots e historial. No crea multas, avisos, reservas ni pagos.
- Rechazar por tiempo, estado, motivo, sesión o alcance no cambia datos, ocupación, relaciones, pagos ni historial, y no agrega eventos de negocio. Fallar la auditoría revierte la mutación. No se ejecuta expiry como efecto lateral de una acción rechazada: **vencimiento de pendientes sigue siendo un flujo independiente**, idempotente al llegar `S`, sin convertir la solicitud en ausencia ni confirmar automáticamente.
- Los estados distintos de `requested`/`confirmed` no habilitan cancelación; los distintos de `confirmed` no habilitan asistencia/ausencia. `expired`, `cancelled`, `attended`, `no_show` y estados legacy no adquieren transiciones nuevas.

**Errores existentes, no nombres nuevos obligatorios:** [Lifecycle:175–245](../../../lib/origen/booking/lifecycle.ex#L175) utiliza `:cancellation_reason_required`, `:appointment_not_found`, `:unauthorized`, `:invalid_status_transition`, `:patient_cancellation_not_allowed` (corte del Paciente) y `:invalid_attendance_outcome`; [auditoría:250–271](../../../lib/origen/booking/lifecycle.ex#L250) usa `:audit_unavailable`. Los nuevos rechazos temporales del personal/asistencia deben tener una respuesta clara y comprobable en #533/#534; este contrato no inventa átomos ni exige reutilizar un error específico del Paciente para otros roles.

## 4. Inventario actual y adaptación acotada

**Código encontrado y pruebas leídas, no ejecutadas en #532.** Los enlaces con línea identifican evidencia estática, no resultados observados de una suite.

| Superficie y evidencia | Estado actual / tratamiento |
| --- | --- |
| [Lifecycle:64–92](../../../lib/origen/booking/lifecycle.ex#L64), [155–173](../../../lib/origen/booking/lifecycle.ex#L155), [218–245](../../../lib/origen/booking/lifecycle.ex#L218) | Asistencia sólo sobre confirmados pero sin corte temporal; cancelación del personal sin corte. **Adaptar** esas validaciones; reutilizar bloqueo, autorización, persistencia e historial. |
| [Cancelación:104–123](../../../test/origen/booking/lifecycle_test.exs#L104) | Prueba legacy acepta cancelación profesional al/después del inicio. **Cambiar expectativa en #533**, no conservarla como regla aprobada. Casos de Paciente, motivo y alcance del mismo archivo son regresiones reutilizables. |
| [AttendanceTest:16–205](../../../test/origen/booking/attendance_test.exs#L16) | Cubre roles, estados, historial, auditoría y rollback, pero no fija una comparación temporal confiable. Adaptar fixtures y agregar fronteras exactas; las fechas fijas no prueban por sí solas “futuro”. |
| [Agenda Profesional:193–273](../../../lib/origen_web/live/professional_agenda_live.ex#L193), [545–578](../../../lib/origen_web/live/professional_agenda_live.ex#L545) | Handlers llaman Booking real; botones dependen del estado, no del tiempo. Adaptar disponibilidad de acciones y mensajes al backend sin duplicar reglas autoritativas. |
| [Agenda Secretaría:83–144](../../../lib/origen_web/live/secretary_agenda_live.ex#L83), [379–404](../../../lib/origen_web/live/secretary_agenda_live.ex#L379) | Mismo patrón real: motivo/guardado y asistencia conectados, visibilidad por estado. Reutilizar y adaptar los cortes. |
| [Mis turnos:30–124](../../../lib/origen_web/live/patient_appointments_live.ex#L30) | Cancelación real, historial recargado y `can_cancel?` ya compara `start_time > now`. Preservar y probar rechazo si cruza el inicio con la pantalla abierta. |
| [Prueba LiveView:268–303](../../../test/origen_web/live/professional_agenda_lifecycle_live_test.exs#L268) | Acepta asistencia/ausencia de turnos creados a +1/+2 horas del reloj real: contradicción explícita con la nueva política. Adaptar; conservar rechazos por estado/agenda. |
| [Integración real:34,105,195,321](../../../test/origen_web/live/appointment_lifecycle_integration_test.exs#L34) | Inventario de escenarios de reserva, cancelación, asistencia, recarga, expiry y privacidad; revisar expectativas temporales en #534. No se ejecutaron aquí. |

**Reutilizar:** Booking/Lifecycle, sesiones, formularios de motivo, historial y pruebas de aislamiento. **Adaptar:** validación temporal, presentación de acciones y expectativas legacy. **Crear:** sólo cobertura faltante y validaciones necesarias, no un subsistema nuevo. **Retirar del recorrido:** aceptación anticipada de resultados y cancelación tardía del personal, no los registros históricos. #534 trabaja con backend real de #533: no requiere etapa de mocks ni acepta simulaciones como prueba de integración. La UI informa éxito sólo tras persistir, refleja rechazos reales y refresca el estado tras operar; un botón obsoleto nunca evita la validación del servidor.

Conservar rutas, filtros y permisos según [convención de URLs](../../navigation/URL_CONVENTIONS.md); no hacen falta rutas, navbar ni pantallas nuevas para estas restricciones.

## 5. Escenarios de aceptación para #533/#534

Cada caso es una **especificación aprobada pendiente de ejecutar**, no evidencia de implementación. Usar reloj determinista de infraestructura y verificar persistencia/eventos, además de respuesta y UI. Para los rechazos comprobar la invariancia de la sección 3.

| ID | Dado / cuando | Entonces |
| --- | --- | --- |
| T1 | Confirmado 10:00–10:30 local; `N = 09:59:59`, mismo día | Personal/Paciente autorizado puede cancelar; personal no puede marcar ninguno de los resultados |
| T2 | Mismo turno, `N = 10:00:00` | Nadie puede cancelar; personal autorizado puede marcar asistencia, no ausencia |
| T3 | Mismo turno, `N = 10:15` y luego `10:29:59`, en casos independientes | Asistencia permitida, ausencia/cancelación rechazadas |
| T4 | Mismo turno, `N = 10:30:00` | Asistencia o ausencia permitida sobre confirmado, en casos independientes; cancelación rechazada |
| T5 | Confirmado terminado hoy y otro de días anteriores | Ambos admiten resultado retrospectivo sin tope artificial; ninguno admite cancelación |
| T6 | Turno 01/12/2026 23:30–02/12 00:15 Buenos Aires (`02/12 02:30–03:15Z`) | A las 23:29 local se puede cancelar aunque UTC ya sea día 2; a medianoche local sigue en curso y no admite ausencia; sólo desde 00:15 admite ausencia |
| T7 | `requested`, `expired`, `cancelled`, `attended`, `no_show` o legacy; intento de asistencia/ausencia | Rechazo por estado. Repetir resultado terminal o cambiarlo también rechaza; no se corrige historia |
| T8 | Profesional ajeno (incluso paciente compartido), Paciente que marca resultado, Administrador, sesión revocada/inactiva o identificador manipulado | Rechazo sin exposición de datos ajenos ni efectos; Secretaría conserva su alcance existente |
| T9 | Cancelación futura del personal con motivo vacío/blancos y luego válido; abrir/abandonar formulario | Primer intento y abandono no escriben; éxito guarda motivo trim/origen y se ve en historial autorizado tras recarga; Paciente sigue sin motivo obligatorio |
| T10 | Pantalla abierta antes de inicio/fin; envío después del umbral, reloj/rol/horarios forjados o espera por lock | Decide el servidor sobre estado/horarios persistidos y su instante actual; UI comunica la respuesta real, no un éxito optimista |
| T11 | Solicitud pendiente llega a `S`; intento rechazado de cancelación/asistencia y sweep separado | Rechazo no vence ni crea eventos; el flujo independiente de expiry la vuelve `expired` una sola vez y libera ocupación, sin ausencia/multa |
| T12 | Cancelación válida, resultado válido, error de auditoría o dos operaciones concurrentes | Persistencia y evento son atómicos; rollback conserva datos; tras una transición terminal no hay segunda transición exitosa ni evento duplicado |
| T13 | Turno con/sin pago pasa por operación válida o rechazo; se consulta disponibilidad, historial y resumen | Se mantienen reglas actuales de ocupación y compatibilidad financiera; ningún pago se elimina, mueve o crea por este cambio |

## 6. Regresiones, límites y aprobación

Ocupación y finanzas son **compatibilidad**, no rediseño: cancelar libera el horario; asistencia/ausencia mantienen los predicados actuales de disponibilidad. Conservar pagos existentes y su historia; el resumen sigue agrupando por fecha del turno, incluye pagos de cancelados/no-show y considera pendientes sólo confirmados/asistidos impagos según la [spec financiera](../../../openspec/changes/health-center-beta-core/specs/payments-and-period-summary/spec.md). No agregar reembolsos, multas, crédito, transferencias ni correcciones de resultado. Cancelar y reservar de nuevo sigue siendo el único reemplazo y ahora requiere que la cancelación sea temporalmente válida; no se abre una excepción para reprogramar turnos iniciados.

Ambigüedades legacy (por ejemplo `reserved`/`rejected`, diferencias de vocabulario o presentación histórica) no amplían los criterios: quedan fuera de alcance o pendientes de una decisión separada si impiden implementar. No se redefine rechazo manual, expiry, permisos, modelo de centros, datos clínicos ni notificaciones. La configuración desplegada y la ejecución real de los casos siguen sin verificar.

- **Acuerdo previo de política:** el usuario dijo «Si, estoy de acuerdo con esas reglas y de como deben compararse con el servidor.» Ese acuerdo abarcó las fronteras y autoridad temporal, no la aceptación integral en aquel momento.
- **Aceptación integral posterior:** ante «¿Aprobás el contrato completo tal como quedó?», el usuario respondió «Si, lo apruebo». Esta aceptación autoriza registrar el contrato aprobado y su reconciliación normativa; no acredita implementación ni entrega.
- [x] Obtener aceptación explícita del contrato completo y reconciliar localmente el requisito normativo identificado en sección 1 mediante el cambio autorizado.
- [ ] #533: implementar/probar reglas y regresiones; #534: adaptar UI y verificar recorridos reales después del backend terminado y aprobado, respetando dependencias del padre y la guía.
- [ ] Registrar evidencia y aceptación de implementación/integración por separado. No abrir gates, cerrar issues ni inferir entrega de #531 por redactar este contrato.

**Verificación de #532:** lectura e inspección estructural documental únicamente. Sin cambios de comportamiento no hay RED/GREEN significativo; no se ejecutaron tests, build, navegador ni verificaciones de despliegue. Los escenarios anteriores y los éxitos históricos citados no se presentan como ejecución nueva.
