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

- T1 · S1, S5 · Align lifecycle labels and financial context across existing role views · worker · verified · `f03c88b`.
- T2 · S2, S5 · Verify and close accessible feedback and agenda detail interaction gaps · worker · verified in LiveView · `7c52254`.
- T3 · S2–S5 · Verify navigation, permission boundaries, optional photo and frontend regressions · parent · automated checks passed · `17e37fd`; independent Chromium focus/navigation checks passed on `2f96ef3` (L8–L9).
- T4 · S6 · Record explicit interface approval · awaiting human review · no approval or integration claim.

## Log

L1: Tengo que seguir con la father issue #289 "Coherencia de navegación y mensajes del núcleo". Ya está hecho el contrato (#392). Ahora hay que proseguir con la implementación en el frontend (interfaz). Para realizar la implementación de esta subissue lee la documentación, lee el contrato hecho en #392, lee la subissue #393 (https://github.com/Team-Origen/origen/issues/393). Implementa el código para lograr la coherencia de navegación y mensajes en base a lo que pida la subissue #393 y la documentación. Cumple con los criterios de aceptación de la subissue. Para la implementación, si llegara a ser necesario, divide la carga total de trabajo en unidades lógicas (PRs) hacia develop. Autorizo a que utilices la sesión actual de GH.

L2: GitHub native dependencies: #393 depends on closed #392; current #289 blockers #280–#285, #287 and #288 are closed. No new dependencies. #392 is merged into `develop` via #589. No approval or integration outcome recorded yet for #393.

L3: T1 focused LiveView regressions passed (75 tests) after switching from the unavailable default PostgreSQL port to an isolated local cluster. The initial RED attempt hit connection refusal before running assertions. Replaying the changed LiveView expectations against unchanged `develop` gave five expected failures (37/42 passed).

L4: T2 LiveView RED: 10 expected failures (52/62 passed); GREEN: 62 passed. The tests cover status/alert announcements and rendered dialog semantics and focus/Escape wiring, not actual browser focus or announcements.

L5: The 59 focused navigation, profile, payment preview, summary, and state tests passed. The no-photo journey uses test records and real application persistence on local PostgreSQL; the preview uses a test double. Neither is a deployed browser run. Phoenix compilation with warnings treated as errors and Tailwind/esbuild asset builds passed.

L6: The first full suite found two manual-approval tests with stale “Solicitado” expectations (1,326/1,328 passed, 35 skipped, eight excluded). Updated only the expected UI labels, not the asserted workflow. The independent verifier did not execute tests because its isolated snapshot rejected the setup inputs. Human approval for #393 is not recorded; browser validation and integration #394 remain separate.

L7: Corrected manual-approval journey: seven tests passed. Final `mix test` on isolated local PostgreSQL: 1,328 passed, 35 skipped, eight excluded (`postgres_security`), exit 0. The suite logged deferred expiry sweeps without SQL Sandbox ownership; no reported test failed. The browser-specific behavior was outside this ExUnit run.

L8: Follow-up request: «resuelve lo del verificador para poder probar el foco y la navegación». Ran the existing candidate locally in Phoenix against isolated PostgreSQL with pre-seeded synthetic sessions for all four roles. A temporary Playwright harness drove real Chromium; no new project dependencies, authorization bypasses in product code, or product changes were needed.

L9: The independent verifier repeated the Chromium checks on `2f96ef3`: exit 0, 5/5 scenarios passed. The Professional and Secretary dialogs accepted keyboard opening, contained Tab/Shift+Tab, and restored opener focus on Escape and keyboard close. Professional Agenda retained `date` on Back/Forward and reload, and updated the active section when navigating to Requests. Patient navigation between appointments and booking updated the active link after Back/Forward and reload. Administrator accounts remained accessible while direct agenda and summary access was denied. Evidence is limited to the local fixture-backed browser journeys; it is not screen-reader evidence, production integration, approval of #393, or completion of #394.
