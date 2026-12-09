# #617 — Patient appointments and navigation
Branch: `feat/617-patient-appointments` from `c1c6188`. Delivery: one focused candidate if reviewable; Mix + browser QA.

## Specs

- S1 — «Las tarjetas del paciente ya no muestran el mensaje de cancelación; el botón, sus condiciones y las reglas existentes se conservan.» «No aparecen números de turno en los textos de las tarjetas de ambas secciones; las referencias internas y las operaciones siguen funcionando.» «Las tarjetas de ambas secciones muestran «Profesional:» seguido del nombre, por ejemplo «Profesional: Juan Pérez».»
- S2 — «Sí, separar el historial». «Mover el historial a /paciente/turnos/historial y enlazarlo desde Mis turnos, sin cambiar la navbar.» Preserve the existing status/date classification: «Pendientes: solicitados o confirmados que todavía no empezaron. Historial: los demás, incluidos los confirmados sin asistencia desde el inicio y los cancelados aunque su fecha sea futura.» «sin ocultar ni duplicar registros propios y preservando estados y acciones.»
- S3 — «El resultado de una solicitud con aprobación manual y estado «Pendiente de aprobación» tiene borde amarillo en lugar de verde, sin cambiar texto, fondo, otros estilos ni comportamiento; otros estados conservan su presentación.»
- S4 — «El acceso exitoso del paciente lleva por defecto a `/paciente/turnos`; Crear turno sigue disponible desde esa pantalla.» «No renombrar rutas ni alterar permisos o el mecanismo de autenticación.»
- S5 — «Se ejecutan las pruebas aplicables y se comprueba en navegador la presentación y los recorridos modificados, incluyendo regresiones de componentes compartidos y conservación de cancelación y aprobación.» «Capturas antes/después con datos ficticios»; «No publicar datos personales reales, credenciales, cookies ni enlaces de acceso utilizables.»
- S6 — «Coordinar con #492 para no implementar dos veces los puntos visuales compartidos»; «Cambiar la interfaz de profesional o secretaría sin aclaración explícita del alcance» is out of scope, as are «El modal de cancelación, resumen económico y cierre de sesión incluidos en #492.»

## Tasks

- T1 — S1–S2, S5–S6; standalone history implemented in `eec97ac`, with isolation and cross-role regressions in `e31642a` and `e340528`. Local verification passed; independent runtime proof incomplete. Risk: item 2 (new protected patient URL reuses the existing guard and ownership rules).
- T2 — S3, S6; booking result and shared regressions; implemented in `1631fde` and `6834782`; local functional checks passed, independent functional probe incomplete. RED 1 expected failure, GREEN 3 passed; shared regression suite 56 passed. Risk: item 3 (shared confirmation component).
- T3 — S4; access redirect and existing links/compatibility; done in `ff30a0f`. RED 2 expected failures, GREEN 7 passed; expanded access/manual/compatibility tests 32 passed. Risk: none.
- T4 — S5; parent; browser, suite, differential and evidence done; lifecycle regression in `75449bd`. Local slice boundary after `82a0c54` (329 authored lines); remaining work units and QA evidence are separate commits.

## Log

L1 — Tengo asignada la issue #617 ("https://github.com/Team-Origen/origen/issues/617"). Procede con la implementación de lo solicitado en la issue. Para desarrollar, lee la documentación, lee la issue junto con sus criterios de aceptación y luego soluciona lo que se requiere. Te autorizo a utilizar la sesión activa de GH, también a dividir la carga de trabajo (si es necesario) en PRs hacia develop. Crea una rama nueva a partir de develop e implementa lo que pide la issue #617.

L2 — también verifica los cambios que se hayan subido a develop

L3 — Selected «Historial desde la hora de inicio (recomendado)» before implementation. #492 remains open, with no matching open PR into develop found by issue-reference search; avoid changing its independent items. `origin/develop` advanced ten commits from the local `develop`; #614 standardized wizard buttons and #623 added Secretary filters. Retain both changes.

L4 — Local QA: Chromium + Playwright verified magic-link landing, both groups and card contents, booking from Mis turnos, manual result with only the border color changed, and cancellation moving a card to history. Four screenshots with fictional records are under `docs/qa/617/`. Exact differential against `c1c6188`: five component scenarios matched after normalizing only the manual border. Full suite initially found one outdated lifecycle expectation; fixed in `75449bd`. Re-run: 1492 passed, 35 skipped, 8 excluded, exit 0 (2m47s). Format and Git whitespace checks passed. Independent source inspection confirmed shared caller isolation; independent functional probes ran zero tests (first Postgrex username error, then `mix` not resolved in verifier scratch, exit 126). No further verifier setup attempt under the current limit.

L5 — The number is suppressed in Mis turnos cards. The manual result text, including its existing reference, is unchanged as required by S3. #492 was consulted for overlap; its independent modal, economic and logout work remains untouched. No push, PR or issue update was made.

L6 — «creo que es más cómo que el historial esté en una url distinta y separado de los turnos pendientes». User selected «Sí, separar el historial» with «Mover el historial a /paciente/turnos/historial y enlazarlo desde Mis turnos, sin cambiar la navbar.» This supersedes only the original same-screen clause in S2; login destination, card copy, classification and lifecycle stay unchanged. Keep the prior QA record as the initial implementation evidence; add new evidence for split navigation.

L7 — Split local verification: RED 10 of 25 expected failures; GREEN 25/25, including direct unauthenticated history redirects and exclusion of past records owned by another patient. The first full suite exposed two tests still loading historical cards from Mis turnos; corrected their routes without relaxing assertions. Full re-run: 1493 passed, 35 skipped, 8 excluded, exit 0 (2m09s). Chromium covered login landing, direct unauthenticated history, both navigation links, reload, unchanged navbar and cancellation moving a record to history. Screenshots: `docs/qa/617/after-turnos-pendientes.png` and `docs/qa/617/after-historial-separado.png`. Independent static inspection confirmed the unchanged guard and owner scope. Independent functional probes ran zero tests: Hex was missing in the clean runner; the corrected environment had Hex but its preparer failed to resolve the baseline revision. No further retry under current limits. Previous S3 verifier outcome unchanged. No remote writes.
