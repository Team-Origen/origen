# #536 — Separación del historial operativo

[Issue #536](https://github.com/Team-Origen/origen/issues/536) · Antecedente del ciclo: [#285](https://github.com/Team-Origen/origen/issues/285) · Navegación general fuera de alcance: [#289](https://github.com/Team-Origen/origen/issues/289).

## Inventario previo al traslado

| | Profesional | Secretaría |
| --- | --- | --- |
| Consulta y alcance | `Booking.list_appointment_history/1` con la sesión interna; sólo turnos del Profesional autenticado. | La misma consulta con sesión de Secretaría; turnos de todas las agendas del centro. La Agenda diaria de Secretaría también usa el resultado para proyectar el día seleccionado. |
| Datos visibles | Paciente, consulta, estado, fecha/horario local, origen y motivo cuando corresponda. | Paciente, Profesional, consulta, estado, fecha/horario local, origen y motivo cuando corresponda. El número del turno sigue oculto en la tarjeta. |
| Orden y filtros | Fecha/hora de inicio y luego ID; sin filtros propios de historial. Agenda conserva `?date=AAAA-MM-DD`. | Mismo orden y ausencia de filtros de historial. La fecha de Agenda se mantiene en el estado de la pantalla, sin parámetro nuevo. |
| Acciones | «Ver turno» abre el detalle y el componente de pagos según los permisos existentes. Cancelación y asistencia/ausencia siguen en Agenda. | Igual, con el alcance de Secretaría. Historial no agrega acciones de ciclo ni permite aceptar o rechazar solicitudes. |

Las dos rutas reutilizan el [historial del ciclo de turno](../../lib/origen/booking/lifecycle.ex), las [tarjetas de ciclo](../../lib/origen_web/components/appointment_lifecycle.ex) y el [detalle de turno y pagos](../../lib/origen_web/live/appointment_payment_component.ex). La consulta vuelve a autorizar el principal interno, y la pantalla sólo abre detalles de los turnos que devolvió esa consulta. No se agregaron eventos, auditoría, filtros ni permisos.

## Recorrido y capturas

| Rol | Antes: bloque en Agenda | Después: Agenda sin el bloque | Después: pantalla accesible desde «Historial» |
| --- | --- | --- | --- |
| Profesional | [Agenda anterior](536/profesional-antes.png) | [Agenda](536/profesional-agenda.png) | [`/profesional/agenda/historial`](536/profesional-historial.png) |
| Secretaría | [Agenda anterior](536/secretaria-antes.png) | [Agenda](536/secretaria-agenda.png) | [`/secretaria/agenda/historial`](536/secretaria-historial.png) |

Chromium de escritorio ejecutó los recorridos antes y después contra Phoenix LiveView y PostgreSQL locales y aislados. Se generaron dos turnos de Profesionales distintos con datos ficticios y se usaron sesiones internas reales de prueba ya iniciadas (no se probó el formulario de inicio de sesión). Se comprobó que Profesional ve un solo turno propio y Secretaría los dos; que el enlace de la barra abre el historial, que «Ver turno» abre el detalle, y que al recargar y volver con Atrás se conservan la navegación, el día visible y la URL de Agenda de Profesional. También se comprobaron accesos directos sin sesión, como Administrador y con los roles cruzados. No se usaron datos reales ni se capturaron credenciales o tokens.

## Verificación

- **RED:** 0 de 5 pruebas pasaron sobre la base `e2d7763`: las rutas todavía no existían y Agenda aún mostraba el historial.
- **GREEN enfocado:** 82 pruebas pasaron con PostgreSQL 16 aislado, incluidas Agenda, navegación, ciclo, historial, pagos y aislamiento de sesiones. En las primeras ejecuciones, dos pruebas de integración buscaban estados del historial en Agenda. Se mantuvieron las comprobaciones de Agenda y de sesión y se verificaron esos estados en la ruta nueva, con las mismas etiquetas (por ejemplo «Asistió»).
- **Suite completa:** 1264 aprobadas, 1 fallida, 35 omitidas y 8 excluidas (`postgres_security`); salida 2. La única falla, `test/origen/booking/economic_summary_test.exs:49`, se reproduce en `e2d7763` con `:appointment_expired`: la fecha fija del turno ya venció. No se modificó esa prueba ni el Resumen Económico. En la primera corrida completa también falló la expectativa de aislamiento de sesión descrita arriba; pasó en la corrida final.
- **Acceso directo:** Profesional conserva las respuestas HTTP de su Agenda (`401` sin sesión, `403` para otros roles); Secretaría conserva la redirección de su Agenda a `/` mediante el control de sesión/rol de LiveView. Ambos mecanismos se verificaron sin renderizar el historial para esos accesos.
- **Incidencias de entorno:** PostgreSQL no estaba disponible en el puerto de pruebas por defecto; se levantó una instancia local aislada sin tocar la base existente. El primer recorrido Chromium usó `127.0.0.1`, que Phoenix rechazó como origen WebSocket; pasó usando el origen configurado `localhost`, sin cambiar la configuración del proyecto.
- **Revisión independiente:** comprobó estáticamente la identidad del principal, el alcance de la consulta y la selección de detalle. Su copia de ejecución no disponía de un Mix/Hex funcional y no ejecutó ExUnit. La diferencia de respuesta HTTP entre roles no introduce acceso: reproduce los rechazos de las rutas de Agenda, comprobados en ExUnit y Chromium.
