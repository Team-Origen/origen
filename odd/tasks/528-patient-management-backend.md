# #528 — Patient management backend
Parent: #471. Approved contract: `docs/sprints/contracts/527-gestion-de-pacientes.md` (#527).
OpenSpec: `openspec/changes/health-center-beta-core/`, Sprint 5 / implementation slice 2 of 4.

## Specs

- S1 — #528: “Implementar únicamente las operaciones faltantes o adaptaciones necesarias contra el contrato aprobado; no reconstruir lógica existente ni crear una API separada por usar LiveView.”
- S2 — #528: “Limitar consulta y modificación al alcance autorizado de cada rol; verificar autorización en las operaciones reales, no solo visibilidad de controles.”
- S3 — #528: “Conservar validaciones y efectos de vincular/reemplazar correo, identidad e historial, reutilizando operaciones existentes.”
- S4 — #528: “Probar éxitos y rechazos por interfaz pública del dominio, datos guardados y ausencia de mutaciones en operaciones rechazadas.”
- S5 — #528: “Preservar búsqueda por DNI, selección, alta y reserva asistida con las regresiones aplicables.”
- S6 — #528: “Registrar resultados y aprobación de esta parte sin presentar tests aislados como integración completa.”
- S7 — Contract #527: “Por tanto, Backend e Interfaz deben verificar primero una operación ejecutable previa; no se crea un editor nuevo desde el alta ni se agregan escrituras de identidad por inferencia.”

## Tasks

- T1 [done locally] — S1–S5, S7 — Professional scoped operations, public tests and handoff; Secretary defaults to denial in the new surface — reads `580c775`, email writes `d245107`.
- T2 [done for Professional] — S2, S4–S6 — independent source inspection, local checks and verified partial PR delivery; tracked in `0f58f6c` and the CI runs below. Human approval is not claimed.
- T3 [blocked] — S1–S6 — Secretary scoped operations, public tests and delivery; requires an approved authoritative server-side center scope, including profiles without appointments — commit pending.

## Log

L1 — Ok, entonces empieza desarrollando el backend. Es la subissue #528. "https://github.com/Team-Origen/origen/issues/528". Lee la documentación, lee la subissue e implementa el backend conforme a lo necesario según la documentación y el contrato de la father issue de "Gestión de pacientes para Profesional y Secretaria". Te autorizo a usar la sesióna actual de GH, autorizo crear una cadena de PRs hacia develop (si llegara a ser necesario crear PRs). Comienza con la implementación del backend. No voy a estar por un tiempo en mi escritorio, por lo que tienes que trabajar sin que yo te esté respondiendo tus cosas, si necesitas alguna aclaración pregúntamela.

L2 — Independent exploration found no per-patient center key, session-to-center mapping, or documented isolation invariant. The OpenSpec single shared operational scope describes the beta product boundary; the approved contract still explicitly requires a verified server-side boundary for Secretary. Do not infer access from legacy role-wide booking queries. Preserve those existing workflows and leave positive Secretary management scenarios pending; continue the Professional unit.

L3 — Implementation run: 13 Professional management tests passed; unchanged selector and contact-maintenance runs passed 7 and 19 tests respectively. Formatter passed after correction. Independent verification started; remote approval and integration are not claimed.

L4 — Independent source verification found out-of-range identifiers and a read authorization timing gap plus duplicated selector code. The verifier's separate Mix setup stopped before tests because ASDF could not resolve Mix in its isolated home. Correction RED: three failures in 16 tests due to Postgrex integer encoding. Correction GREEN: 141 focused tests passed, including unchanged Professional and Secretary booking and Agenda regressions. The corrected full candidate passed the standard application suite (1,281 passed, 35 skipped, 8 tagged checks excluded). Delivery is planned as two review slices anchored in `develop`: scoped reads first, then delegated email maintenance. No issue closure or integration approval is claimed.

L5 — Read-only slice `580c775` contains 376 added lines and passed 15 local tests after correcting a missing fixture helper in the slice-only test file. It was published as PR #558 toward `develop`. Email slice `d245107` adds 237 lines and removes 6 in the code, tests and handoff; it is based on the reads branch. Local full-candidate checks were parent-executed. GitHub CI and human acceptance are separate.

L6 — Professional PR #558 ([CI](https://github.com/Team-Origen/origen/actions/runs/46664858755)) and stacked PR #559 ([CI](https://github.com/Team-Origen/origen/actions/runs/46665049099)) both passed branch/issue validation, secret scanning, and Build and Tests. Neither PR was merged and #528 was not closed. Secretary remains blocked on the authoritative center policy; UI and integrated acceptance remain outside this slice.
