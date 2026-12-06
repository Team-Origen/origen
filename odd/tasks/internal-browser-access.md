# Internal browser access responses
Follow-up to #393 on `feat/393-core-interface`; preserve #392 role permissions and existing `/login`.
Base: `2f96ef309e1bbe728cc59dbce10aedeb3c915e55`.

## Specs

- S1: “implementa esa redirección cuando no existe una sesión activa o válida” — referring to “/profesional/agenda” and “/login” for signed-out direct browser entry.
- S2: “también implementa la denegación de acceso” — referring to “Con sesión válida, pero con otro rol: corresponde denegar el acceso, no pedirte que inicies sesión de nuevo.”

## Tasks

- T1 · S1–S2 · Distinguish missing/invalid internal browser session from wrong role across protected internal journeys, preserving patient and Bearer contracts · worker · verified · `979a621` · Risk: item 2.
- T2 · S1–S2 · Independently verify and record allow/deny/navigation regressions · verifier/parent · verified on `979a621`.

## Log

L1: implementa esa redirección cuando no existe una sesión activa o válida, también implementa la denegación de acceso

L2: Scope: browser GET/HEAD for existing internal protected pages. `/login` has no uploaded or user-controlled return URL. Role denials are HTTP 403. Patient authentication, TLS requirements, and exact Bearer errors remain unchanged. No role grants were added.

L3: Initial contract RED: four expected failures; focused GREEN: 271 tests passed. The first full run revealed obsolete 401/403 expectations; a later full run reported one 422 from an existing time-sensitive TOTP login test rather than a route denial. Chromium also caught a missing charset on the new Spanish 403; the matching header assertion failed before the fix. The corrected local Chromium candidate and an independent verifier both passed 4/4 access checks plus 5/5 focus/navigation regressions using synthetic sessions. The independent Phoenix access/plug run passed 20 tests.

L4: The landing tests generate TOTP against wall-clock time; two full runs reached different existing POST `/login` successes just as the request instead returned 422. Test inputs now leave time for password verification before the current TOTP period ends; no server validation was changed. The final focused run passed 53 tests and the full run passed 1,337, with 35 skipped and eight `postgres_security` tests excluded. Both commands returned 0. The suite logged deferred expiry sweeps without SQL Sandbox ownership.

L5: Delivery boundary: the original presentation and accessibility slice ends at `2f96ef3`; the separately reviewable security follow-up is `979a621` plus this evidence. No push, PR, issue closure, or human interface approval.
