# #396: Connected visual identity verification

**Baseline:** `7b79609` (`develop`, including PR #596). The real appointment journey passed. Two shared metadata checks failed on the baseline and passed after the authorized correction on this branch. This is evidence for #396, not final approval of #396 or #291.

## Scope and prerequisites

- [#274 decision](https://github.com/Team-Origen/origen/issues/274#issuecomment-6691979001): **Origen - Gestión de turnos**, supplied primary/dark-background logos, `#0A3847`, `#35545A`, `#DDE6DB`, pure white, and the current system font. The decision excludes retrofitting existing screens. The explicitly authorized presentation update was limited to **Mis turnos** and **Solicitudes**.
- [#395 interface approval](https://github.com/Team-Origen/origen/issues/395#issuecomment-7412742419) was recorded before starting verification. [#289](https://github.com/Team-Origen/origen/issues/289#issuecomment-7399660629) and #274 were also verified closed.

## Reproduce the journey

Use a local Phoenix instance backed by a clean, migrated PostgreSQL database. Use synthetic accounts only: an active professional with generated password/TOTP credentials, at least one active consultation and future availability, and a patient with a locally intercepted magic link. Configure mail capture locally; never put the link token, credentials or session cookies in evidence. The synthetic accounts and schedule prepare the scenario; the browser must use actual endpoints and real persistence rather than mock bookings or injected session cookies.

1. Request patient access at `/paciente/acceso`. Open the captured verification link via `/paciente/acceso/verificar`; the application should land at `/paciente/turnos/reservar`. Reserve a time and observe a requested appointment.
2. Sign in as Professional via `/login` using password and TOTP. Open `/profesional/ajustes/perfil`, save the profile without a photo, and verify the photo is labelled optional. Open `/profesional/solicitudes`, reach **Aceptar** by keyboard, and accept the synthetic request.
3. In a separate patient browser context, load `/paciente/turnos` and verify the appointment is **Confirmado**. Confirm the request no longer appears pending for the professional. Verify LiveView connects and test at widths of 320 and 1280 CSS pixels.
4. Without a session, open `/paciente/turnos` and confirm redirection to `/paciente/acceso`. As Professional, open `/secretaria/agenda` and confirm the denial (`403`).
5. On the two scoped pages, inspect the visible content container, title text, navbar/loaded logo and document metadata. On the profile page, inspect the optional-photo control and reflow without expecting the legacy profile background to change.

## Observed results

| Criterion | Observed on the merged baseline |
| --- | --- |
| Real flow (S2) | Patient access used the real magic-link request and verification endpoints with local mail capture. Professional authentication used the real password/TOTP flow. WebSockets connected, and the persisted appointment moved from `requested` to `confirmed`; a fresh patient browser context displayed **Confirmado**. |
| Identity (S3, partial) | Both scoped content wrappers computed to `#FFFFFF`, and their headings to `#0A3847`. The patient role label computed to `#35545A`. The dark logo loaded at `1263 × 1246` and rendered at roughly `48 × 47` over the `#0A3847` navbar. The short name and alternative text were **Origen**, and both pages used the system sans stack. `#DDE6DB` matched the source token; it was not used by either verified content wrapper. The document title still included the `Phoenix Framework` suffix. |
| Navigation and permissions (S4) | Patient access without a session redirected to `/paciente/acceso`; signing in as Professional did not grant Secretary access (`403`). No application routes or business rules were changed in this pass. |
| Accessibility and optional photo (S5, partial) | No horizontal overflow at 320 or 1280 px; **Aceptar** showed visible focus. The profile saved with no photo and exposed no file input; the professional could accept the request. The shared document incorrectly declared `lang="en"` on both Spanish screens. |
| Regressions (S6) | **109 passed** in a separate clean PostgreSQL database (seed `649864`), including interface, role navigation, URL migration, internal browser access, appointment lifecycle and the professional profile. No failures. The existing `postgres_security` tag was excluded. |

The browser verifier reported those two metadata findings and exited `2`; no journey, measured palette, authorization, or persistence assertion failed in the final run. The initial color probe incorrectly expected the unused accent token to be emitted in the compiled CSS; it was checked separately against source before the final run. The shared metadata comes from `lib/origen_web/components/layouts/root.html.heex`. Changes to that layout would affect screens outside the two authorized for #395. The verification used real local implementations and synthetic data; the external email provider, production environment and unrelated capabilities were not verified.

## Shared metadata correction and connected recheck

The baseline reported `lang="en"` and ` · Phoenix Framework`. The maintainer authorized changing just those two metadata fields in the shared layout, not changing the visible application, routes, or rules. The candidate keeps the native Phoenix LiveView title component (`lang="es"`, exact approved suffix and a neutral fallback label).

A fresh connected Chromium run at 320 and 1280 CSS pixels ended with exit `0` and no findings. It repeated the real access, booking, profile without photo, acceptance, independent patient reload, and authorization denials above. It also observed `lang="es"`, `Mis turnos · Origen - Gestión de turnos`, `Solicitudes · Origen - Gestión de turnos`, and the fallback `Aplicación · Origen - Gestión de turnos`. These were measured on the local candidate, not in production.

The independent reviewer confirmed that the application diff touches only the shared document language/title and retains the native component and existing regression assertions. Its executable probe did not run: the isolated verifier lacked Hex after setup, so no independent test execution is claimed. The project-run checks and connected Chromium recheck are separate evidence.

### Final regression command

On a separate clean local test database, the expanded run passed **113 tests** (seed `649864`). The first run also passed the tests but flagged formatting in two test files; after formatting them, the same suite, `mix format --check-formatted` on the changed files, and `git diff --check` all passed. The existing `postgres_security` tag was excluded.

```sh
MIX_TEST_PARTITION=_396_final mix test --seed 649864 \
  test/origen_web/live/{patient_appointments_live,professional_requests_live,role_navigation_live,professional_agenda_live,appointment_lifecycle_integration}_test.exs \
  test/origen_web/{professional_profile_integration,professional_profile_live}_test.exs \
  test/origen_web/controllers/{internal_browser_access,url_migration,page_controller,site_metadata}_test.exs
```
