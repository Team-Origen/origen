# Mapa de apartados y fuentes del informe académico final

Inventario de trabajo para la issue #566. Relaciona cada apartado exigido del informe final de Informática Aplicada I y II con su fuente vigente, su estado y la acción pendiente. La consolidación del paquete completo se sigue en #565.

## Alcance y límites

- Este documento **no es el informe**. El informe final se elabora, versiona y entrega fuera del repositorio (Word, PDF u otra herramienta acordada). No se suben al repositorio archivos Word, PowerPoint ni enlaces privados.
- No modifica [`Origen_Documentacion.md`](../../Origen_Documentacion.md). Ese documento se conserva como material histórico de Informática Aplicada I y no es autoridad superior al mapa Wayfinder #266.
- La referencia de alcance del producto son las decisiones vigentes del Wayfinder #266 y la evidencia del producto final. Un PR fusionado en `develop` indica código integrado; no certifica por sí solo pruebas ejecutadas ni su presencia en la versión desplegada. Una issue cerrada no es prueba de ejecución.
- No incluye datos personales reales, credenciales, tokens ni enlaces de acceso utilizables.
- Corte del relevamiento: 2 de diciembre de 2026, sobre `develop`.

## Registro de versión del informe

Completar al cerrar la revisión final. No registrar aquí enlaces privados ni datos de acceso.

| Campo | Valor |
| --- | --- |
| Versión del informe | Pendiente |
| Formato final | Pendiente (Word/PDF u otro acordado en #565) |
| Ubicación autorizada | Pendiente de acuerdo en #565; describir sin exponer enlaces privados |
| Versión del producto que describe | Pendiente: confirmar la versión desplegada que se presenta |
| Revisión final (fecha y responsables) | Pendiente |
| Faltantes explícitos al cierre | Ver [Faltantes y decisiones pendientes](#faltantes-y-decisiones-pendientes) |

## Inventario del material previo

| Material | Origen | Estado | Uso en el informe final |
| --- | --- | --- | --- |
| [`Origen_Documentacion.md`](../../Origen_Documentacion.md): especificación IEEE 830, historias de usuario y backlog de Sprints 0 y 1 | Informática Aplicada I; última modificación 7/10/2026 | Histórico. Describe funciones que no forman parte del alcance final (por ejemplo, ingreso con Google y comprobantes) y otras que se acotaron (el reporte financiero se entregó como resumen económico) | Base de estructura IEEE 830 y antecedente histórico; no copiar requisitos sin contrastarlos con #266 |
| [Documentación Sprint 4](../sprint-4/historias-y-casos-de-uso/README.md): casos de uso, historias de usuario, modelo de datos y diagramas SVG | Entrega Sprint 4 (#466); última modificación 11/11/2026 | Vigente con diferencias (ver [Diferencias detectadas](#diferencias-detectadas)) | Fuente principal de casos de uso, historias y DER, previa actualización |
| [Plan tentativo de sprints](../PLAN_TENTATIVO_11_SPRINTS.md) y [Reprogramación y fundamentación](../REPROGRAMACION_Y_FUNDAMENTACION.md) | Planificación del proyecto | Vigente como registro histórico | Metodología y su justificación |
| [Historial de Sprint 0](../SPRINT_00.md), [Guía de trabajo de la beta](../GUIA_TRABAJO_BETA.md) y [Guía del historial de sprints](../README.md) | Proceso del equipo | Vigente | Documentación de la metodología |
| Contratos, evidencias e integraciones en [`docs/sprints/`](../README.md) (`contracts/`, `backend/`, `frontend/`, `integration/`, `evidence/`) | Sprints 2 a 5 | Vigente por funcionalidad | Respaldo de requisitos, anexos y trazabilidad |
| [Glosario de dominio](../../CONTEXT.md) | Dominio | Vigente | Definiciones, acrónimos y abreviaturas |
| [Matriz de autorización](../../security/AUTHORIZATION_MATRIX.md) y [TOTP interno](../../security/INTERNAL_TOTP.md) | Seguridad | Vigente | Requisitos de seguridad y atributos del sistema |
| [Ciclo de vida del turno](../../booking/APPOINTMENT_LIFECYCLE.md), [pagos simples](../../booking/SIMPLE_PAYMENTS.md) y [resumen económico](../../booking/ECONOMIC_SUMMARY.md) | Dominio de turnos | Vigente | Requisitos funcionales de turnos, pagos y resumen |
| [Aceptación de hosting académico](../../deployment/ACEPTACION_HOSTING_ACADEMICO.md) y [despliegue en Render](../../deployment/RENDER.md) | Despliegue | Vigente | Ámbito de aplicación, restricciones e interfaces externas |
| Evidencias de QA en [`docs/qa/`](../../qa/ACEPTACION_ENTREGA_BETA.md) | Beta | Vigente como evidencia histórica | Anexos; la sección de testing final la produce #568 |

## Mapa de apartados

Estados: **Reutilizable** (vigente, solo revisar redacción), **Actualizar** (existe con diferencias), **Faltante** (no hay material previo en el repositorio), **Externo** (lo produce otra tarea).

| Apartado | Fuente vigente | Estado | Acción |
| --- | --- | --- | --- |
| Presentación de los autores | Sin fuente en el repositorio | Faltante | Redactar en el informe; no publicar datos personales más allá de los exigidos por la cátedra |
| Introducción | `Origen_Documentacion.md` §1.1; README de Sprint 4 | Actualizar | Reescribir según el destino académico acordado en #267 |
| Delimitación del tema | Wayfinder #266 (#267 a #270) | Faltante | Redactar: un único centro de salud, beta académica, cuatro roles |
| Objetivo general | Wayfinder #266 (destino) | Faltante | Redactar a partir del destino del mapa |
| Objetivos específicos | Wayfinder #266; historias de Sprint 4 | Faltante | Derivar de los módulos entregados, sin incluir mejoras futuras |
| Ámbito de aplicación del sistema | `Origen_Documentacion.md` §1.2; hosting académico | Actualizar | Ajustar al centro único, despliegue en la nube y acceso por rol |
| Requisitos IEEE 830-1 | `Origen_Documentacion.md` §1 a §4; contratos de `docs/sprints/contracts/`; documentos de `docs/booking/` y `docs/security/` | Actualizar | Conservar la estructura IEEE 830; reemplazar funciones y restricciones por las vigentes (ver diferencias) |
| Marco teórico | Parcial en [Reprogramación y fundamentación](../REPROGRAMACION_Y_FUNDAMENTACION.md) (metodología) | Faltante | Redactar: gestión de turnos, aplicación web, autenticación sin contraseña y doble factor, Scrum |
| Diagrama de casos de uso | [`diagrama-casos-de-uso.svg`](../sprint-4/historias-y-casos-de-uso/diagrama-casos-de-uso.svg) | Actualizar | Incorporar pagos, resumen económico e historial operativo |
| Historias de usuario | [`historias-de-usuario.md`](../sprint-4/historias-y-casos-de-uso/historias-de-usuario.md) | Actualizar | Agregar las funciones entregadas después del 11/11/2026 |
| DER | [`diagrama-entidad-relacion.svg`](../sprint-4/historias-y-casos-de-uso/diagrama-entidad-relacion.svg) y [`modelo-de-datos.md`](../sprint-4/historias-y-casos-de-uso/modelo-de-datos.md) | Actualizar | Agregar las tablas faltantes (ver diferencias) |
| Metodología y su documentación | Plan de sprints, reprogramación, Sprint 0, guía de la beta, backlog de `Origen_Documentacion.md` | Reutilizable | Resumir Scrum y la reprogramación; adjuntar backlogs y planes en anexos |
| Testing y banco de pruebas | #568 | Externo | Referenciar el entregable de #568 con su versión |
| Manual del usuario | #567 | Externo | Referenciar el entregable de #567 con su versión |
| Conclusiones | Sin fuente | Faltante | Redactar al final, con limitaciones y mejoras futuras identificadas como tales |
| Bibliografía | `Origen_Documentacion.md` §1.4 (IEEE 830) | Actualizar | Completar con fuentes de metodología, marco teórico y tecnologías citadas |
| Anexos | Contratos, evidencias de QA, plan de sprints, material histórico de Informática Aplicada I | Actualizar | Seleccionar e indicar qué es histórico y qué describe el estado final |

## Diferencias detectadas

### Requisitos

`Origen_Documentacion.md` es anterior a las decisiones del Wayfinder #266 y no debe usarse como fuente de requisitos sin contrastarlo. Diferencias observadas:

- Incluye funciones que no forman parte del alcance final entregado: ingreso con Google (HU 8.1), gestión de representación de paciente (HU 8.3) y carga de comprobantes (HU 5.2).
- El reporte financiero (HU 5.3) se acotó al resumen económico por fecha de turno (#388): conservar la historia como antecedente y describir el alcance entregado, sin presentarlo como un requisito nuevo.
- No refleja el alta asistida separada del acceso por correo (#268), el ciclo de cuentas internas con invitación y TOTP (#372), el ciclo de vida del turno con vencimiento (#285), los pagos simples (#384), el resumen económico por fecha de turno (#388) ni la gestión de pacientes con alcance por rol (#527).

### Casos de uso e historias (Sprint 4)

La documentación de Sprint 4 se cerró el 11/11/2026. No cubre:

- Registro de pagos simples y su corrección (#384, PR #474 y #495).
- Resumen económico por fecha de turno (#388 a #391, PR #500 y #510).
- Historial operativo separado de Secretaría (PR #553).
- Gestión de pacientes para Profesional y Secretaría: directorio, detalle y mantenimiento del correo de acceso con alcance por rol (#527 a #530, PR #556, #558, #559, #564 y #570).
- Envío automático del enlace de acceso al paciente cuando Secretaría lo registra con un correo de acceso (#562, PR #576 y #579).

El requisito de TOTP para usuarios internos descrito en la HU 7 sigue vigente: el modo académico de solo contraseña (PR #512) se retiró en PR #582 (#563).

### DER

Tablas presentes en las migraciones que no figuran en el DER ni en `modelo-de-datos.md`:

- `appointment_payments` y `payment_actions` (pagos simples y su historial).
- `phone_verification_challenges` (desafíos de verificación telefónica; confirmar con #561 si se presenta como parte del alcance final).

## Entregado después de la documentación de Sprint 4

PRs fusionados en `develop` desde el 11/11/2026 con impacto en el informe. Confirmar cuáles están en la versión desplegada que se presenta.

| Funcionalidad | Issues | PRs |
| --- | --- | --- |
| Pagos simples y su corrección | #384, #387 | #474, #495 |
| Resumen económico real por fecha de turno | #389, #391 | #500, #509, #510 |
| Despliegue en Render con versionado semántico y alta del primer Administrador | — | #501, #503, #504, #506, #507, #516 |
| Vinculación de correo del paciente con enlace de comprobación desde Secretaría | #521 | #523, #525, #526 |
| Historial operativo de Secretaría | — | #553 |
| Gestión de pacientes con alcance por rol | #527 a #530 | #556, #558, #559, #564, #570 |
| Contrato de políticas de asistencia y cancelación | #532 | #578 |
| Envío automático del enlace de acceso al registrar paciente | #562 | #576, #579 |
| Restablecimiento del TOTP obligatorio para usuarios internos | #563 | #582 |

## En curso o fuera del alcance entregado

No presentar como funciones disponibles mientras sigan abiertas. Revisar su estado antes de la revisión final.

- Implementación de políticas de asistencia y cancelación (#531, #533, #534; PR #581 abierto). Solo el contrato (#532) está fusionado.
- Bloqueos puntuales de agenda (#286, #383).
- Ajustes de perfil propio de Paciente (#540) y de Secretaría (#545).
- Adaptación visual de la reserva de Paciente (#551) y Secretaría (#552).
- Filtros por estado del turno en el resumen económico (#539).
- Obligatoriedad del teléfono (#561).
- Mejoras futuras en evaluación: autorregistro de pacientes (#550), fotos de perfil (#560), historial por paciente (#537), pedido de turno con profesional preseleccionado (#538).

## Coherencia con otros entregables

| Entregable | Issue | Relación con el informe |
| --- | --- | --- |
| Consolidación de la documentación | #565 | Define organización, nombres, índice, formatos y ubicación autorizada |
| Manual del usuario | #567 | Se referencia desde el informe; usar la misma versión del producto |
| Testing y banco de pruebas | #568 | Se referencia desde el informe; usar la misma versión del producto |
| Presentación oral | #569 | Debe ser coherente con el alcance que declara el informe |

## Faltantes y decisiones pendientes

1. Acordar en #565 la ubicación autorizada, el formato y la estructura final (un archivo o varios).
2. Confirmar la versión del producto que se presenta y qué PRs de la tabla anterior incluye.
3. Redactar los apartados faltantes: autores, delimitación, objetivos, marco teórico y conclusiones.
4. Actualizar el diagrama de casos de uso, las historias de usuario y el DER con las diferencias detectadas.
5. Definir qué material histórico de Informática Aplicada I y II se exige en anexos y rotularlo como histórico.
6. Incorporar las referencias finales de #567 y #568 cuando estén disponibles.
7. Completar el [registro de versión](#registro-de-versión-del-informe) al cerrar la revisión final.
