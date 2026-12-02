# #529 — Cómo verificar la gestión de pacientes desde el frontend

**Alcance:** interfaz de Profesional y Secretaría para [#529](https://github.com/Team-Origen/origen/issues/529), según el [contrato #527](../contracts/527-gestion-de-pacientes.md) y sobre las operaciones ya incorporadas en [#528](../integration/528-patient-management-backend.md). Esto no aprueba el frontend ni reemplaza la aceptación integrada de [#530](https://github.com/Team-Origen/origen/issues/530).

## Antes de empezar

Usá la última rama de la cadena de PRs y un ambiente **local o de revisión con datos ficticios**, nunca una base real. Arrancá la aplicación con `mix phx.server` si tu entorno local ya está configurado. Abrí `/login` en dos perfiles de navegador separados. En local, usá `http://localhost:4000/login` sólo si el entorno permite HTTP para autenticación interna; si está configurado para exigir TLS, usá su URL HTTPS de revisión. Necesitás un Profesional activo con disponibilidad y tipo de consulta, una Secretaría activa, un paciente completo con turno de ese Profesional, otro paciente completo sin relación, y un paciente de prueba sin correo de acceso. Anotá el DNI ficticio y la fecha del turno existente. Usá dos casillas de prueba distintas para verificar operaciones de correo.

## Profesional: listado, detalle y Agenda

1. Iniciá sesión como Profesional. Abrí **Pacientes** desde la barra. Debe aparecer el paciente relacionado, con nombre, apellido y DNI, sin teléfono ni correo. El paciente sin relación no debe aparecer.
2. Abrí **Ver detalle**. Confirmá que estén los tres datos de identidad, el teléfono, el correo de acceso y su estado; no debe aparecer fecha de nacimiento ni un editor de identidad. Recargá: el detalle debe seguir funcionando. La URL sólo usa la clave opaca del perfil.
3. Abrí **Reemplazar correo de acceso**. Primero cancelá y recargá: el correo no debe cambiar. Volvé a abrir, probá el mismo correo o un motivo vacío, y confirmá que no se aplica el cambio. Después usá otra casilla ficticia y un motivo: debe verse el nuevo correo con estado pendiente de verificación. Si el ambiente permite comprobar el enlace anterior y el nuevo, confirmá que el anterior ya no sirve; no uses correos reales.
4. Desde ese Profesional, pegá la URL profesional de un perfil que sólo figure en Secretaría. Debe rechazarse igual que una URL con ID inexistente, sin abrir el detalle. Probá ambas también tras recargar.
5. Abrí **Agenda** en la fecha del turno. El paciente y los datos y acciones del turno siguen visibles; no deben aparecer los controles de cuenta trasladados. En **Crear turno**, buscá otro paciente por DNI, seleccionalo y continuá el flujo de reserva en un horario de prueba. El resumen de creación sigue mostrando la identificación necesaria pero no abre la gestión administrativa.

## Secretaría: búsqueda, alta, reserva y correo

1. Iniciá sesión como Secretaría y abrí **Pacientes**. El mismo destino muestra el listado de perfiles completos de la instalación, incluido el paciente que no figura para el Profesional. Probá **Buscar por DNI**: el resultado mantiene **Ver detalle** y el inicio de reserva, sin controles de correo de acceso en el resumen.
2. Buscá un DNI ficticio no registrado. Hacé el **alta asistida** con datos ficticios y revisá que el perfil aparezca en el listado. No agregues correo en el alta si querés probar la vinculación. Buscá el perfil, elegí **Hacer turno** y completá una reserva con Profesional, consulta, fecha y horario disponibles.
3. Abrí **Ver detalle**. Elegí **Vincular correo de acceso**, comprobá que cancelar no cambia los datos y que un correo inválido o ya usado se rechaza. Enviá el formulario con una casilla ficticia disponible y verificá que el correo cambie a **Pendiente de verificación** sin cambiar el DNI ni perder el turno. El bloque local de copiar/abrir aparece sólo cuando el ambiente ya tiene activado el modo académico; no hace falta activarlo para la revisión normal.
4. Volvé a **Pacientes**. Comprobá que tanto la búsqueda como la lista siguen accesibles. Repetí la navegación en un viewport móvil y verificá que las acciones se puedan usar sin desplazamiento horizontal. Desde esta sesión, abrir una URL profesional de gestión no debe mostrar datos.

## Qué se reutilizó y qué quedó afuera

- La página dedicada reúne la presentación de teléfono y estado, los formularios, mensajes y confirmaciones de correo que antes se mostraban en el recorrido de turnos. Invoca `Origen.Patients.PatientManagement`; el frontend no vuelve a implementar normalización, permisos, auditoría, invalidación ni envío.
- Profesional gana la entrada **Pacientes** que #472 dejó pendiente hasta que hubiera un destino funcional. Secretaría conserva el enlace que ya tenía. Agenda, Solicitudes, Ajustes, filtros y accesos de reserva se mantienen.
- No se encontró un editor existente de identidad de personal en el contrato ni se agregó uno. Tampoco se agregan historia clínica, historial por paciente ni permisos nuevos.

## Evidencia

- Suite local estándar con PostgreSQL aislado y fixtures ficticios: **1.292 aprobadas, 35 omitidas y 8 excluidas** (`postgres_security`), salida 0. Compilación con advertencias como errores, formato y `git diff --check` aprobados.
- Verificación independiente de interfaz: **122 aprobadas**, salida 0. Cubre lista y detalle, accesos cruzados y manipulados, sesión revocada, eventos obsoletos, correo, modo académico y regresiones de reserva. Usa cuentas y pacientes de prueba con las operaciones reales del dominio en la base aislada; no prueba entrega externa de correo ni un despliegue compartido.
- Chromium, con datos ficticios y Phoenix en loopback: Profesional (1300 × 920) pasó listado, detalle, cancelación del formulario, rechazo de un perfil ajeno y Agenda. Secretaría (390 × 850) pasó listado, detalle, cancelación, búsqueda por DNI y apertura de la reserva asistida. La prueba en navegador no envió correos ni confirmó un turno; esos comportamientos se cubrieron en las pruebas de interfaz con fixtures.
- La aprobación humana de #529 queda pendiente de este recorrido y de la revisión de PRs. No se cierra #471 ni se declara la aceptación de #530.

| Rol | Listado | Detalle con formulario | Turnos sin mantenimiento de acceso |
| --- | --- | --- | --- |
| Profesional | [Escritorio](evidence/529/professional-list.png) | [Escritorio](evidence/529/professional-detail.png) | [Agenda](evidence/529/professional-agenda.png) |
| Secretaría | [Móvil](evidence/529/secretary-list.png) | [Móvil](evidence/529/secretary-detail.png) | [Reserva asistida](evidence/529/secretary-booking.png) |
