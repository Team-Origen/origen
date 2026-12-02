# #393 · Core navigation and messages — frontend
OpenSpec: `health-center-beta-core` · `openspec/changes/health-center-beta-core/` · Sprint 4 / parent #289 / slice 14 of 17 / frontend.
Contract: `docs/sprints/contracts/392-coherencia-navegacion-mensajes.md` · base `0849ea6` (`develop`).

## Specs

- S1: “Distinguir en mensajes y estados visuales solicitud, confirmación, vencimiento, cancelación, asistencia, ausencia y pago, usando los estados y permisos aprobados.”
- S2: “Mantener navegación, accesibilidad y coherencia entre los recorridos existentes de identidad, agenda, turnos y pagos para los cuatro roles, sin conceder acceso operativo al Administrador.”
- S3: “La ausencia de foto profesional no bloquea acceso ni recorridos.”
- S4: “Reutilizar el trabajo existente y delimitar responsabilidades frente a #368–#371 para no duplicar la convención de URLs ni la navbar; no cambiar sus dependencias ni exigirlas como nuevo bloqueo.”
- S5: “Ejecutar pruebas de interfaz y regresiones aplicables al recorrido afectado; identificar expresamente el uso de fixtures/dobles, que no prueba integración real.”
- S6: “Registrar evidencia y aprobación de esta parte sin declarar terminada la padre antes de la integración.”

## Tasks

- T1 · S1, S5 · Align lifecycle labels and financial context across existing role views · worker · commit pending.
- T2 · S2, S5 · Verify and close accessible feedback and agenda detail interaction gaps · worker · commit pending.
- T3 · S2–S6 · Verify navigation, permission boundaries, optional photo and integrated frontend regressions; record evidence · parent/verifier · commit pending.

## Log

L1: Tengo que seguir con la father issue #289 "Coherencia de navegación y mensajes del núcleo". Ya está hecho el contrato (#392). Ahora hay que proseguir con la implementación en el frontend (interfaz). Para realizar la implementación de esta subissue lee la documentación, lee el contrato hecho en #392, lee la subissue #393 (https://github.com/Team-Origen/origen/issues/393). Implementa el código para lograr la coherencia de navegación y mensajes en base a lo que pida la subissue #393 y la documentación. Cumple con los criterios de aceptación de la subissue. Para la implementación, si llegara a ser necesario, divide la carga total de trabajo en unidades lógicas (PRs) hacia develop. Autorizo a que utilices la sesión actual de GH.

L2: GitHub native dependencies: #393 depends on closed #392; current #289 blockers #280–#285, #287 and #288 are closed. No new dependencies. #392 is merged into `develop` via #589. No code, approval, or integration outcome recorded yet for #393.
