# #396 — Visual identity integration and verification
Baseline: `7b79609` (`develop`), #291 / OpenSpec `health-center-beta-core` integration slice.
The prerequisites and final approval are separate from the verification result.

## Specs

- S1: “Comprobar y registrar que todas las hermanas están terminadas y aprobadas; cerrar una issue no sustituye evidencia de aprobación.”
- S2: “Verificar con implementaciones reales, no solo fixtures, todos los criterios de la padre que se detallan a continuación:”
- S3: “Aplicar solo nombre, identificador/logo, paleta y tipografía efectivamente resueltos en #274; si falta una decisión necesaria, registrarla sin inventar valores ni asumir la marca actual.”
- S4: “Integrar la identidad aprobada en recorridos ya coherentes sin alterar reglas, permisos ni navegación funcional fuera de este alcance.”
- S5: “Conservar accesibilidad y foto profesional opcional; verificar visualmente contra la decisión aprobada.”
- S6: “Corregir los defectos que incumplan estos criterios, conservar/actualizar las pruebas afectadas y ejecutar regresiones aplicables.”
- S7: “Registrar resultados, limitaciones y aprobación final explícita; solo entonces registrar el cierre de la padre. No aprobar si falta una decisión, dependencia o prueba necesaria.”

## Tasks

- T1 [done] S1 — Parent: verify dependencies and explicitly record sister approval; [GitHub evidence](https://github.com/Team-Origen/origen/issues/395#issuecomment-7412742419).
- T2 [done] S2–S6 — Verified connected real journeys and applicable regressions. Two failed metadata checks are tracked separately in T4.
- T3 [done] S3–S7 — Recorded observed acceptance and limitations in `docs/qa/396/browser-pass.md`; evidence commit on this branch.
- T4 [blocked] S3, S5–S6 — Await maintainer authorization to change the language and product title in the shared root layout, outside the existing two-screen allowance.
- T5 [pending] S7 — Obtain explicit final approval after acceptance evidence; no automatic issue closure.

## Log

- L1: “Bueno, ahora procede con la integración y verificación (#396).”
- L2: #395 merged through #596 and formally closed. The user explicitly selected “Sí, apruebo #395 y autorizo registrarlo”; authorization and approval were [recorded in #395](https://github.com/Team-Origen/origen/issues/395#issuecomment-7412742419) before integration. [#274 identity decision](https://github.com/Team-Origen/origen/issues/274#issuecomment-6691979001) resolves the approved values; [#289 closure](https://github.com/Team-Origen/origen/issues/289#issuecomment-7399660629) links its explicit integration approval. All three native blockers confirmed closed.
- L3: 109 regressions passed. The connected Chromium pass used real patient link and professional password/TOTP endpoints, observed a persisted `requested → confirmed` transition and independent patient reload, and verified the approved palette on the scoped screens. The final browser probe reported exactly two verification failures in the shared layout: `lang="en"` and titles ending in ` · Phoenix Framework`. T4 awaits an authorized scope decision; no integration approval has been recorded.
