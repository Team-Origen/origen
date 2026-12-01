# Contrato #527: Gestión de pacientes para Profesional y Secretaría (#471)

**Estado: entrega y cierre del contrato autorizados explícitamente, sujetos a CI verde y merge en `develop`.**

Este documento prepara [#471](https://github.com/Team-Origen/origen/issues/471) mediante [#527](https://github.com/Team-Origen/origen/issues/527). No implementa código, no habilita permisos y no certifica integración. La evidencia de entrega y cierre se registra en GitHub.

## 1. Identificación, alcance y fuentes

- **OpenSpec Change:** `health-center-beta-core`.
- **Ruta:** `openspec/changes/health-center-beta-core/`.
- **Scope:** Sprint 5 / parent #471 / implementation slice 1 of 4 / contract #527.
- **Mapa:** [#266](https://github.com/Team-Origen/origen/issues/266).
- **Contrato y padre:** [#527](https://github.com/Team-Origen/origen/issues/527) → [#471](https://github.com/Team-Origen/origen/issues/471).
- **Base contextual:** `origin/develop` (`e2d7763`), rama `docs/527-patient-management-contract`.

| Fuente | Alcance aplicable |
| --- | --- |
| [#471](https://github.com/Team-Origen/origen/issues/471) y [#527](https://github.com/Team-Origen/origen/issues/527) | Reorganizar la consulta y gestión sin rediseñar las pantallas, conservar los recorridos de reserva y no ampliar permisos. |
| [Propuesta](../../../openspec/changes/health-center-beta-core/proposal.md) | Identidad única por DNI, acceso por correo vinculado, alcance de roles, exclusiones beta y conservación de historia. |
| [Diseño](../../../openspec/changes/health-center-beta-core/design.md) | Default-deny, Profesional limitado a pacientes relacionados, Secretaría con alcance compartido de la instalación y obligaciones futuras de autorización. |
| [Identidad y acceso](../../../openspec/changes/health-center-beta-core/specs/patient-identity-and-access/spec.md) | Alta asistida, correo de acceso, correcciones de identidad y rechazo de DNI duplicado. Permite la operación; no demuestra que exista un editor reutilizable. |
| [Guía de trabajo](../GUIA_TRABAJO_BETA.md) | Contrato como slice independiente, mapa reutilizar/adaptar/crear/retirar, dependencias, aprobación y evidencia. |
| [Convención de URLs](../../navigation/URL_CONVENTIONS.md) | Rutas por rol en español, identificador opaco, sin DNI/teléfono/correo en URLs y coordinación separada de navbar. |
| [#472: implementación](../../navigation/ISSUE_472_IMPLEMENTATION.md) | Resultado histórico: ocultó teléfono, indicador verificado y disparador de reemplazo sólo en tarjetas; conserva nombre, documento, correo, estados no verificados y operaciones públicas. No es evidencia nueva de este contrato. |
| Código y pruebas enumerados en la sección 6 | Estado encontrado y pruebas leídas; no son pruebas ejecutadas para #527. |

## 2. Decisiones de producto y fronteras

### 2.1 Recorrido y URLs

Se adopta una **página de detalle dedicada**, en lugar de fijar modal o panel lateral. La implementación deberá acordar la presentación visual sin rediseñar el producto. Como destinos compatibles con la convención, sujetos a verificación de router y coordinación con la navbar, se proponen:

- Profesional: `/profesional/pacientes` y `/profesional/pacientes/:id`.
- Secretaría: conservar `/secretaria/pacientes` para búsqueda, registro y reserva asistida; el detalle dedicado puede usar `/secretaria/pacientes/:id` si se conecta ese recorrido.

`:id` es un identificador opaco de recurso. Nunca se colocan DNI, teléfono, correo ni datos personales en la URL. Este contrato no habilita todavía enlaces de navbar: la entrada de Profesional debe coordinarse con el slice de navbar y sólo habilitarse cuando exista un destino funcional; Secretaría conserva su entrada actual. No deben quedar enlaces muertos ni duplicarse el trabajo de navegación.

### 2.2 Qué es un paciente autorizado

- La unidad consultable es el **perfil de paciente** vinculado a una Persona identificada por DNI. Una Persona sin perfil no es un paciente consultable por este recorrido.
- Profesional: el listado contiene sólo perfiles completados con relación persistida con el Profesional autenticado. La relación existente representa la población operativa autorizada; no se presume acceso por tener el mismo centro o por ser un rol válido.
- La búsqueda exacta por DNI en el selector actual puede localizar un perfil completado no relacionado, con proyección mínima para continuar una reserva. Esa coincidencia **no** concede detalle administrativo, no crea relación y no convierte la búsqueda de reserva en un listado global.
- Secretaría: una Secretaría activa puede listar y consultar todos los perfiles de paciente completos de esta instalación, incluso los que no tienen turnos ni relaciones persistidas, y usar sobre ellos únicamente las operaciones de correo ya existentes. El alcance compartido de la instalación se verifica en servidor; no se agrega un modelo separado de centros, membresías o pertenencias. La función actual `Patients.search_persona_by_document/3` prueba el flujo exacto de búsqueda y registro, no sustituye este listado ni la autorización revalidada.
- No se enumeran Personas ajenas, perfiles incompletos, identidades sin perfil, pacientes de otro alcance ni datos clínicos o historia de turnos.

### 2.3 Datos visibles y edición

**Listado de ambos roles:** sólo nombre, apellido y DNI. El ID interno nunca se muestra como dato de negocio.

**Detalle autorizado:** nombre, apellido y DNI. La fecha de nacimiento queda fuera de la proyección inicial: no se verificó una proyección existente autorizada y reutilizable para el detalle. Teléfono, correo de acceso actual y estado de acceso (`Sin acceso`, `Pendiente de verificación` o verificado cuando corresponda) se presentan sólo dentro del detalle autorizado. La tarjeta simplificada de Agenda y el resumen de reserva no recuperan los elementos ocultados por #472.

La especificación permite corregir nombre, apellido, DNI, fecha de nacimiento y teléfono dentro de los permisos del personal, y exige rechazar un DNI duplicado. La exploración no encontró un handler de corrección de identidad de personal ni un flujo reutilizable equivalente: el registro asistido y `complete_profile` no son un editor autorizado. Por tanto, Backend e Interfaz deben verificar primero una operación ejecutable previa; no se crea un editor nuevo desde el alta ni se agregan escrituras de identidad por inferencia. Si no existe una operación previa verificable, la corrección de identidad queda como gap explícito y debe resolverse antes de afirmar que el campo es editable. La identidad y la historia deben permanecer sin cambios ante un rechazo.

### 2.4 Correo de acceso

El detalle reutiliza `Patients.link_patient_access_email/3` y `Patients.replace_patient_access_email/4` (con sus opciones existentes), no duplica su lógica ni la convierte en una nueva regla de identidad. El personal comprueba la identidad fuera del sistema antes de vincular o reemplazar; abrir el formulario no cambia datos. El operador confirma mediante el envío explícito del formulario existente, o cancela sin aplicar cambios. No se agrega otro mecanismo de confirmación.

- Vincular requiere personal activo autorizado, correo válido no usado por otro paciente y paciente sin correo de acceso. El perfil, la Persona, turnos e historia se conservan; se envía el enlace para prueba de posesión y el estado queda pendiente hasta verificarlo.
- Reemplazar requiere personal activo autorizado, correo válido, correo diferente al actual, correo no usado por otro paciente y motivo no vacío después de normalizar. Invalida enlaces pendientes anteriores, invalida sesiones según la operación existente, conserva identidad/perfil/turnos/historia, envía un nuevo enlace y registra actor y tiempo con auditoría sanitizada. No se promete entrega externa del correo, sólo la invocación de la operación existente.
- Cancelar un formulario no escribe. Correo inválido, duplicado, igual al actual, motivo vacío, paciente desconocido o actor no autorizado rechazan sin efecto parcial.
- El acceso propio del Paciente y sus datos clínicos/historial están fuera de esta gestión administrativa.

## 3. Autorización, no divulgación y efectos

El prefijo de rol organiza la navegación; no concede permisos. La lista, el detalle y cada mutación deben revalidar en servidor la sesión vigente, el rol, el estado activo y el alcance del paciente. Esto aplica a navegación directa, recarga, identificador manipulado, sesión revocada, rol cambiado o formulario forjado.

| Actor y caso | Resultado contractual |
| --- | --- |
| Profesional activo y paciente relacionado por relación persistida | Puede listar la proyección mínima y abrir el detalle autorizado de ese paciente. |
| Profesional activo y paciente sólo encontrado por DNI exacto, no relacionado | Puede conservar la proyección mínima necesaria para el flujo de reserva; no obtiene detalle administrativo ni relación por esa coincidencia. |
| Secretaría activa y perfil completado de esta instalación | Puede listar/abrir el detalle de cualquier perfil completado de la instalación, incluso sin turnos ni relaciones, y usar sólo las operaciones de correo existentes; conserva búsqueda, alta y reserva asistida. |
| Profesional/Secretaría con paciente ajeno al alcance, desconocido, perfil incompleto o Persona sin perfil | Rechazo no divulgante; no debe distinguir existencia, relación o datos fuera del alcance. |
| Cuenta inactiva/revocada, rol equivocado, sesión inválida o anónima | Rechazo default-deny sin datos ni mutaciones. |
| Administrador o Paciente intentando gestión administrativa | Rechazo; el rol no recibe autoridad implícita. |

Una selección válida en la interfaz nunca sustituye la autorización server-side. Toda denegación conserva perfiles, Personas, correos, sesiones, links, turnos, relaciones, contadores y auditoría de negocio sin efectos parciales; los registros técnicos sanitizados que ya correspondan no se convierten en una mutación aceptada.

## 4. Escenarios verificables

Son obligaciones para Backend/Interfaz/Integración, no evidencia de que la funcionalidad ya exista. Cada rechazo debe verificar el resultado público, ausencia de divulgación y ausencia de cambios.

| ID | Dado / Cuando | Resultado esperado |
| --- | --- | --- |
| G1 | Profesional activo abre su listado | Sólo aparecen sus perfiles completados relacionados; cada fila muestra nombre, apellido y DNI, sin teléfono, correo, actividad ni ID interno. |
| G2 | Profesional intenta abrir por URL directa un paciente de otro Profesional, no relacionado, perfil incompleto o Persona sin perfil | Rechazo no divulgante, incluso tras recarga; no se crea relación ni cambia ningún contador. |
| G3 | Profesional busca por DNI exacto un perfil no relacionado desde `/profesional/agenda/crear` | Conserva sólo la proyección mínima del selector; no muestra detalle administrativo, no crea relación y no cambia datos al buscar, seleccionar o cancelar. |
| G4 | Secretaría activa abre el listado operativo o consulta un paciente existente en `/secretaria/pacientes` | El resultado contiene todos y sólo los perfiles completados de esta instalación, incluidos los que no tienen turnos ni relaciones; búsqueda, selección, alta y reserva asistida siguen funcionando y no se enumeran Personas sin perfil, perfiles incompletos ni datos de otra instalación. |
| G5 | Cuenta inactiva/revocada, rol incorrecto, Administrador, Paciente o sesión inválida invoca lista/detalle | Denegación en interfaz y servidor, sin exposición de existencia o datos y sin escrituras. |
| G6 | Actor autorizado abre un detalle existente | Muestra nombre, apellido, DNI, teléfono, correo actual y estado de acceso; no expone fecha de nacimiento en la proyección inicial. |
| G7 | Tras la reubicación se renderiza la tarjeta de Agenda o el resumen de reserva | Se mantienen identificación necesaria, datos y acciones del turno. El correo de acceso, sus estados y las acciones de mantenimiento trasladadas quedan en el detalle; no reaparecen en tarjetas el teléfono, el indicador `Acceso verificado` ni el botón de reemplazo ocultados en #472. |
| G8 | Actor autorizado vincula un correo nuevo desde el detalle | Se conserva el mismo paciente, Persona, perfil, turnos e historia; el correo se normaliza, se envía enlace de prueba y el acceso queda pendiente hasta verificarse. |
| G9 | Se intenta vincular correo inválido, ocupado, sobre perfil con acceso, con paciente desconocido o por actor no autorizado | Rechazo exacto según operación existente, sin correo, link, sesión, auditoría de éxito ni cambios de estado. |
| G10 | Actor autorizado reemplaza el correo con motivo no vacío y correo nuevo | Se conserva identidad e historia; se invalida el acceso pendiente anterior, se actualiza el correo, se invalida la sesión según la operación, se genera el nuevo enlace y se audita actor/tiempo sin datos sensibles. |
| G11 | Se intenta reemplazar con correo inválido, ocupado, igual al actual, motivo vacío, paciente fuera de alcance o actor no autorizado | Rechazo sin cambiar correo, links, sesiones, perfil, turnos, historia o contadores. Cancelar el formulario tiene el mismo requisito de no escritura. |
| G12 | Se verifica una operación previa de corrección de identidad autorizada y se corrige un campo permitido | Sólo cambia el campo autorizado; un DNI usado por otro paciente se rechaza y ambas identidades quedan intactas. Si no hay operación previa verificable, el campo no se ofrece como editable y el gap se registra antes de implementar. |
| G13 | Profesional y Secretaría recorren búsqueda, selección, alta asistida y reserva existentes | Los recorridos conservan sus entradas y reglas, sin trasladar al selector la gestión administrativa ni perder la identificación necesaria para la reserva. |
| G14 | Se consulta un destino no habilitado o se usa un enlace de navbar antes de que exista la pantalla | No se habilita prematuramente; navbar y router no quedan con enlaces muertos. La conexión funcional se coordina con el slice correspondiente. |
| G15 | Se usan DNI/teléfono/correo en una URL o se intenta enumerar datos por identificadores | No se acepta ese diseño; las rutas usan identificador opaco y la autorización no depende de ocultar valores en el navegador. |

## 5. Mapa de reutilización y trabajo futuro

| Tratamiento | Evidencia encontrada | Decisión contractual |
| --- | --- | --- |
| Reutilizar | `Origen.Booking.ProfessionalPatientSelection.list_related/1` filtra relación persistida y perfil `completed`; `find_by_exact_dni/2` devuelve sólo ID interno, nombre, apellido y DNI. | Reutilizar la separación entre población relacionada y búsqueda exacta. No usar la búsqueda por DNI como lista ni como autorización de detalle. |
| Adaptar | `lib/origen_web/live/secretary_patient_live.ex` conserva búsqueda por DNI, alta, selección y reserva asistida; `Patients.search_persona_by_document/3` está limitado al flujo de Secretaría. | Reutilizar recorridos y componentes; el listado/detalle administrativo usa `PatientManagement` y revalida en servidor cada lectura o mutación. Manejar resultado inexistente y rechazos sin filtrar. |
| Reutilizar | `Patients.link_patient_access_email/3`, `replace_patient_access_email/4` y `Origen.PatientAccess.access_status/1`. | Llevar formularios y estados al detalle sin duplicar validaciones, normalización, invalidación, prueba de posesión ni auditoría. |
| Adaptar | `professional_agenda_live.ex` y los eventos de mantenimiento existentes. | Retirar del recorrido de tarjeta los bloques administrativos trasladados, conservar identificación/turno/operaciones de reserva y no transplantar el target de evento ni su autorización sin revalidación independiente. |
| Coordinar | `RoleNavigation`, `router.ex`, `/secretaria/pacientes` y `/profesional/agenda/crear`. | La navbar de Profesional y las rutas nuevas sólo se conectan cuando el destino funcional y sus guards existan; Secretaría conserva su ruta actual. Seguir `URL_CONVENTIONS.md`. |
| Crear | No existe un listado/detalle administrativo general para ambos roles ni una proyección de detalle autorizada común. | Crear sólo el recorrido necesario para la página de detalle y sus lecturas server-side. No crear un editor de identidad mientras no se verifique la operación previa. |
| Retirar del recorrido | Teléfono, indicador de acceso verificado y botón de reemplazo en tarjetas/resúmenes, conforme a #472. | No restaurarlos en tarjetas. Las capacidades de aplicación se conservan en el detalle autorizado; no borrar datos ni lógica existente. |

La relación entre rol y paciente se debe tratar como autorización distinta de la pertenencia al rol. No se autoriza copiar el target de `professional_agenda_live.ex` ni los wrappers por rol como prueba suficiente de alcance por paciente.

## 6. Código, pruebas y evidencia

### Código encontrado y documentación leída

Se leyeron: `lib/origen/booking/professional_patient_selection.ex`, `lib/origen/patients.ex`, `lib/origen_web/live/secretary_patient_live.ex`, `lib/origen_web/live/professional_agenda_live.ex`, `lib/origen_web/live/professional_patient_selection_live.ex`, `lib/origen_web/components/role_navigation.ex`, `lib/origen_web/router.ex`, la propuesta, el diseño y la especificación de identidad/acceso, además de [ISSUE_472_IMPLEMENTATION.md](../../navigation/ISSUE_472_IMPLEMENTATION.md). Los hallazgos son estado de código, no certificación de comportamiento completo.

### Pruebas leídas

- [`patient_access_maintenance_test.exs`](../../../test/origen/patients/patient_access_maintenance_test.exs): vinculación/reemplazo, normalización y duplicados, razón obligatoria, invalidación, auditoría, roles autorizados y ausencia de efectos.
- [`professional_patient_selection_test.exs`](../../../test/origen/booking/professional_patient_selection_test.exs): relación por Profesional, búsqueda exacta mínima, identidades inexistentes y sesiones manipuladas/revocadas/inactivas.
- [`secretary_patient_access_maintenance_test.exs`](../../../test/origen_web/live/secretary_patient_access_maintenance_test.exs): formularios públicos de correo, estados, validaciones y preservación de capacidades después del ocultamiento visual.
- [`professional_booking_integration_test.exs`](../../../test/origen_web/live/professional_booking_integration_test.exs), [`secretary_booking_integration_test.exs`](../../../test/origen_web/live/secretary_booking_integration_test.exs), [`professional_agenda_live_test.exs`](../../../test/origen_web/live/professional_agenda_live_test.exs) y [`secretary_patient_live_test.exs`](../../../test/origen_web/live/secretary_patient_live_test.exs): regresiones de selección, búsqueda, alta asistida, reserva, guards y presentación. Deben ampliarse para el detalle y su alcance cuando se implementen.

### Evidencia ejecutada y límites

La revisión local de #527 incluyó enlaces y estructura documental, no pruebas de aplicación, build ni navegador. El PR registra por separado el resultado del CI; G1–G15 son escenarios futuros, no resultados observados.

Los resultados históricos de #472 se mantienen como baseline documental separado: la ampliación registró suite final de `1115 aprobadas, 32 omitidas y 8 excluidas`, además de verificaciones focalizadas de tarjetas, build/formato y `git diff --check`; la comprobación independiente y la revisión visual en navegador quedaron pendientes. Esos resultados no son evidencia nueva de #527 ni prueban el listado/detalle que aquí se contrata.

## 7. Dependencias, gaps y aprobación

### Dependencias

- La estabilidad de Agenda y la coordinación con el slice de navbar son necesarias para mover bloques y habilitar entradas sin duplicación ni enlaces muertos. Este contrato no rehace #472 ni el diseño de navbar.
- #528 Backend y #529 Interfaz requieren la aprobación explícita de #527. #530 Integración y verificación queda para después de que las hermanas estén terminadas y aprobadas y se cumplan los blockers de #471, según la guía.
- El cambio `health-center-beta-core` se asocia aquí para trazabilidad; su asociación no aprueba la implementación ni modifica los blockers remotos.

### Gaps abiertos

1. **Presentación:** queda por validar la composición concreta de la página de detalle y su convivencia visual con las tarjetas existentes; la decisión de página dedicada sí está tomada, pero no impone un diseño.
2. **Interfaz/integración:** #528 implementa y prueba la proyección de detalle, la lista compartida de Secretaría para perfiles completados y la revalidación por sesión, rol y estado. Quedan por validar su composición visual, guards de interfaz y aceptación entre slices; la capacidad del rol no sustituye la autorización server-side.
3. **Corrección de identidad:** no se verificó un handler ejecutable reutilizable en la base; resolver esa discrepancia es requisito previo para ofrecer escrituras de nombre, apellido, DNI, nacimiento o teléfono.
4. **Propiedad de navegación:** la entrada de Profesional, guards y ruta nueva deben ser acordados con el slice de navbar; no se habilitan desde este contrato.

### Registro de aprobación

- Decisiones de preparación: página de detalle dedicada y asociación documental a `health-center-beta-core`.
- **Aclaración aprobada por el usuario para #528:** una Secretaría activa puede listar y consultar todos los perfiles de paciente completos de esta instalación, incluso sin turnos ni relaciones persistidas, y usar sobre ellos sólo las operaciones de correo que ya existen. Se mantiene el alcance compartido de la instalación: no se agrega un modelo de centros, membresías o pertenencias.
- **Entrega del contrato:** el usuario instruyó expresamente publicar el contrato terminado, verificarlo por CI, mergearlo en `develop` y cerrar #527 después del merge. Esta autorización no es evidencia de una revisión línea por línea ni de aprobación de las implementaciones posteriores.
- Backend, Interfaz, Integración y cierre de #471 quedan fuera de esta autorización.

## 8. Fuera de alcance

- Acceso global entre instalaciones, enumeración de Personas no pacientes, perfiles incompletos, pacientes de otra instalación o datos clínicos/historia de turnos. No se crea un modelo separado de centros, membresías o pertenencias.
- Autoedición del Paciente, familiares/dependientes, cambios de autenticación, magic links nuevos o garantía de entrega de correo.
- Editor de identidad inventado desde registro; correcciones sólo tras verificar una operación autorizada existente o acordar otro slice.
- Rediseño integral, cambio de navbar en paralelo, filtros nuevos en URL, DNI/teléfono/correo en rutas, y soluciones de #528/#529/#530 dentro de este contrato.
- Payloads de ataque, credenciales, datos personales reales y certificación de integración.
