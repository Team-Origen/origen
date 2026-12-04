# Agenda attendance action availability
Professional and Secretary LiveViews; contract #392 §3.2. Follow-up on `feat/393-core-interface`, base `50a82eb`.
The server-side operation remains authoritative; do not change roles, statuses, or the approved time rules.

## Specs

- S1: “Confirmado, antes del inicio” → “Ambos botones deshabilitados, con un texto: «Podés marcar asistencia desde las 15:00 y ausencia desde las 15:30».”
- S2: “Confirmado, desde el inicio y antes del fin” → “**Marcar asistencia** habilitado. **Marcar ausencia** deshabilitado, con su horario visible.”
- S3: “Confirmado, desde el fin” → “Ambos botones habilitados. Al registrar uno de los resultados, se muestra el estado correspondiente y desaparecen las acciones.”
- S4: “No confirmado” → “No se muestran estas acciones.”
- S5: “Usaría los horarios guardados del turno y el **reloj del servidor**, no el reloj del navegador. Si alguien deja la agenda abierta, la interfaz debería actualizarse al llegar al próximo inicio o fin relevante, sin que tenga que recargar. Y aunque un botón quede desactualizado o llegue una solicitud directa, el servidor seguiría rechazando cualquier acción anticipada o no autorizada.”
- S6: “Para verificarlo, probaría **ambas agendas** justo antes y exactamente al inicio y al fin, además de dejar una agenda abierta durante el cambio. También comprobaría que un intento anticipado no cambia el estado ni agrega un evento al historial.”

## Tasks

- T1 · S1–S6 · Implement shared agenda attendance availability and boundary refresh for both staff roles · worker · implemented, automated checks passed · `5f5978e` · Risk: item 4 (LiveView timer ordering).
- T2 · S5–S6 · Enforce the already-approved start/end boundaries in Booking and keep lifecycle integration coverage · worker · implemented, automated checks passed · `80cd903` · Risk: item 2 (enforcement).
- T3 · S1–S6 · Independently verify time boundaries, stale timers, rejection invariants, and regressions · verifier/parent · independently verified on `5d8b6be` (L5, L7).

## Log

L1: Ok, tu propuesta me parece correcta. Procede con la implementación de esta modificación respecto a los botones de marcar ausencia y marcar asistencia.

L2: Code check: `Booking.Lifecycle.do_record_attendance/4` locks and authorizes the appointment and requires `confirmed`, but does not validate start/end. S5–S6 explicitly require a server-side rejection. Correct that existing contract gap without changing permissions or introducing business rules. Restore all existing success/history assertions on valid elapsed fixtures.

L3: Replayed the new public tests against unchanged base `50a82eb`: 7/11 passed, four expected failures, including a confirmed appointment incorrectly accepting premature attendance. Final focused run: 38 passed. Final suite: 1,346 passed, 35 skipped, eight `postgres_security` tests excluded, exit 0. The temporary fixture setup preserved DB triggers and used the existing booking clock option or valid historical fixtures instead of weakening checks.

L4: Formatting, `git diff --check`, Phoenix compile with warnings as errors, and Tailwind/esbuild passed. Both staff LiveViews exercise actual server timer updates without reloading; production permissions and routes did not change. No live production or real-browser check was run for this change.

L5: Independent static review confirmed boundary comparisons within the locked transaction and stale-timer generation handling. Independent execution was unavailable: initial snapshot setup rejected an input path, then the isolated ExUnit run timed out after 120s without an ExUnit result. The parent's passing focused and full runs are separate evidence, not an independent runtime pass.

L6: Review boundaries: original #393 presentation through `2f96ef3`, internal access through `50a82eb`, attendance enforcement `80cd903`, and timer/presentation `5f5978e`. No publishing or issue closure.

L7: Follow-up request: «Intenta completar la verificación independiente nuevamente». Precompiled exact commit `5d8b6be` in a temporary snapshot and migrated isolated local PostgreSQL before handing it to the independent verifier. The verifier's focused `mix test --no-compile` passed 31 tests in 9.7 seconds (exit 0, `postgres_security` excluded). A temporary test additionally observed both connected staff agendas enabling assistance at the start and absence at the end without reload. The verifier confirmed rejected early actions preserve status and audit. This is real LiveView/server execution with fixtures, not a Chromium or production integration run.
