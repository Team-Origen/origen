# Internal second factor (TOTP)

Administrator, Professional and Secretary accounts sign in with a password **and** a TOTP code from an authenticator app (`AUTH-01`, `S1-01` in [AUTHORIZATION_MATRIX.md](AUTHORIZATION_MATRIX.md)), unless the academic demo mode is on (see below). Patients are not affected: they keep using the magic link.

## Diagnosis (issue #563)

The second factor was disabled by the academic demo mode added for #292 (commits `af002af`, `e2744cb`):

- `render.yaml` set `ORIGEN_ACADEMIC_DEMO_PASSWORD_ONLY=true`, and `config/runtime.exs` turned it into `:academic_demo_password_only`.
- With it on, `Accounts.authenticate_internal_account/4` skipped the TOTP check, and both activations (`/activar`, `/administrador/activar`) hid the QR code and skipped the code check. A TOTP secret was still generated and stored.
- Only the Render instance set the variable. Local development and tests never set it, so TOTP was required there.

#563 removed the mode. It was restored afterwards at the team's request, because password-only sign-in makes testing the demo much easier: `Origen.AcademicDemo` is back and `render.yaml` sets the variable again. TOTP stays required wherever the variable is not exactly `true`, including local development and tests.

## How the requirement is enforced

This applies while the academic demo mode is off. With it on, sign-in and both activations ask only for the password (see [RENDER.md](../deployment/RENDER.md#academic-demo-mode-password-only)).

- **Sign-in** (`POST /login`) is a single step: identifier, password and TOTP code in one form. A session is created only when all three are valid, so there is no half-authenticated session that a direct URL could reuse. A code already used in the current 30-second window is rejected (`totp_last_period`). Every attempt is audited as `internal_login`.
- **Activation** (invitation for staff, bootstrap for the first Administrator) shows the QR code and requires a valid code before the account becomes active.
- Internal routes require a valid internal session (`RequireInternalRole`); without one they redirect away.

Tests: `test/origen_web/controllers/internal_session_totp_required_test.exs` and the activation controller tests.

## Configuration

| Variable | Purpose |
| --- | --- |
| `ORIGEN_TOTP_KEY` | Encrypts TOTP seeds at rest. Exactly 32 bytes. Never rotate it by hand: existing seeds become unreadable. |
| `ORIGEN_ACADEMIC_DEMO_PASSWORD_ONLY` | `true` turns the second factor off for sign-in and both activations (academic demo, fictitious data only). Any other value or unset keeps TOTP required. |

Accounts that enrolled TOTP while it was required keep their secret; with the mode on they simply sign in without the code, and they can use it again once the mode is turned off.

## Accounts that never enrolled

Accounts activated while the demo mode was on stored a TOTP secret but never showed it, so their holders cannot produce a code and cannot sign in once the mode is turned off.

- **Pending accounts** are not affected: their activation shows the QR code once the mode is off. An Administrator can reissue their invitation (**Reemitir**).
- **Active accounts** cannot be fixed in the app: invitations can only be reissued for pending accounts, and TOTP recovery (`RF-01 quinquies` in `docs/Origen_Documentacion.md`) is not implemented yet.
- Do not edit `totp_secret` by hand or reset secrets in bulk. On an instance that holds only fictitious data, the safe path is to recreate its database and create the first Administrator again ([RENDER.md](../deployment/RENDER.md#create-the-first-administrator)); that is a destructive operation that needs explicit authorization.

## Turning the mode off

1. Remove `ORIGEN_ACADEMIC_DEMO_PASSWORD_ONLY` (or set it to `false`) and redeploy.
2. With fictitious accounts of the three roles, check: activation shows the QR code and rejects a wrong code; `/login` rejects a missing, wrong or reused code; `/login` accepts a valid code and lands on the role's page.
3. Check the patient magic link still works.
4. Handle never-enrolled accounts as described above.
