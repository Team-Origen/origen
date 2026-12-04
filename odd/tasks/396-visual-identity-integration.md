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
- S8: “Autorizar corrección y reverificación”. “Limita el cambio al idioma del documento y los títulos de pestaña del layout compartido; no cambia la interfaz visible, la navegación ni las reglas.”

## Tasks

- T1 [done] S1 — Parent: verify dependencies and explicitly record sister approval; [GitHub evidence](https://github.com/Team-Origen/origen/issues/395#issuecomment-7412742419).
- T2 [done] S2–S6 — Verified connected real journeys and applicable regressions. Two failed metadata checks are tracked separately in T4.
- T3 [done] S3–S7 — Recorded observed acceptance and limitations in `docs/qa/396/browser-pass.md`; evidence commit `acd7eda`.
- T4 [done] S3, S5–S6, S8 — Corrected only shared document language/title and repeated the connected journey and 113 regressions; fix commit `03d9c62`. Risk: item 3 (shared rendered document metadata).
- T5 [blocked] S7 — Await authorization to publish the candidate for `develop`; final approval follows integration and is not inferred from publication.

## Log

- L1: “Bueno, ahora procede con la integración y verificación (#396).”
- L2: #395 merged through #596 and formally closed. The user explicitly selected “Sí, apruebo #395 y autorizo registrarlo”; authorization and approval were [recorded in #395](https://github.com/Team-Origen/origen/issues/395#issuecomment-7412742419) before integration. [#274 identity decision](https://github.com/Team-Origen/origen/issues/274#issuecomment-6691979001) resolves the approved values; [#289 closure](https://github.com/Team-Origen/origen/issues/289#issuecomment-7399660629) links its explicit integration approval. All three native blockers confirmed closed.
- L3: 109 regressions passed. The connected Chromium pass used real patient link and professional password/TOTP endpoints, observed a persisted `requested → confirmed` transition and independent patient reload, and verified the approved palette on the scoped screens. The final browser probe reported exactly two verification failures in the shared layout: `lang="en"` and titles ending in ` · Phoenix Framework`. No integration approval has been recorded.
- L4: “Autorizar corrección y reverificación”. “Limita el cambio al idioma del documento y los títulos de pestaña del layout compartido; no cambia la interfaz visible, la navegación ni las reglas.” The authorization is for `es` and `Origen - Gestión de turnos` in the shared document only.
- L5: Focused tests observed RED and GREEN. The corrected candidate passed the full local connected journey with no findings; exact titles and language matched at 320 and 1280 px, and the fallback did not duplicate the brand. Independent static inspection passed. Independent test execution could not collect tests because its isolated environment lacked Hex; the parent ran the expanded regression separately with 113 passes. The formatter initially rejected two test files, then passed after formatting and repeating the regression. No publication, approval, or issue closure follows automatically.
