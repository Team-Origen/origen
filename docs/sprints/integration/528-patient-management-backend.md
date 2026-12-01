# #528 — Patient management backend

This is a partial backend delivery for Professional. It does not modify web routes, Agenda, authorization for Secretary booking, or the exact-DNI booking selector. The approved [contract #527](../contracts/527-gestion-de-pacientes.md) defines the full scope.

## Domain handoff

| Operation in `Origen.Patients.PatientManagement` | Result for an authorized Professional |
| --- | --- |
| `list/1` | Completed related profiles only; returns the resource key, first name, last name and DNI. Reuses `ProfessionalPatientSelection.list_related/1`. |
| `detail/2` | Same scope; also returns phone, current access email and access status. Does not return date of birth, the underlying entities or appointment history. |
| `link_access_email/3,4` | Links an email through the existing `Patients.link_patient_access_email/4`. |
| `replace_access_email/4,5` | Replaces an email with a reason through the existing `Patients.replace_patient_access_email/5`. |

Pass a server-created `%{session_id: ..., account_id: ...}` or `%InternalSession{}` as the first argument. Session and role are revalidated inside the transaction that reads or writes. Use `id` only as the detail target resource key, not as a business field. Unknown, malformed, incomplete and out-of-scope targets return the same `{:error, :unauthorized}` result. Exact-DNI search remains separate and does not confer administrative access.

Writes lock the profile and relationship before calling the existing operations. Keep their existing validations, link/session invalidation, delivery and audit behavior. The scoped wrapper does not change the existing external-delivery behavior: if an audit write fails afterward, database rollback cannot retract an email already dispatched by the legacy operation. The future UI must still confirm the action explicitly and must call the scoped operation at submission, not infer permission from a prior detail response.

## Evidence and limits

- RED: the first implementation run reported missing management functions (exit 2); a test-fixture table name was also corrected before GREEN. The implementation run then passed 13 focused tests and 26 existing selector and email tests.
- Independent source inspection found an out-of-range PostgreSQL error, a read authorization timing gap and duplication of the Professional selector. The verifier's isolated Mix setup failed before tests started because ASDF could not resolve `mix` under its temporary home. Independent test execution is not claimed.
- Correction RED: `mix test test/origen/patients/patient_management_test.exs` exited 2 with 3 of 16 tests failing when out-of-range IDs reached Postgrex. The corrected code bounds IDs, retains the session check within the operation's transaction and reuses the selector.
- Correction GREEN: 141 focused and regression tests passed, including management, contact maintenance, Professional selection, both role booking integrations, Professional Agenda, Secretary patient flow and Secretary access maintenance. Focused formatting and `git diff --check` passed. Tests ran against isolated PostgreSQL.
- Standard application suite: 1,281 passed, 35 skipped and 8 separately tagged `postgres_security` tests excluded. The read-only PR slice was tested separately and passed 15 local focused tests after restoring its required appointment fixture.

No authoritative Secretary center binding was found for accounts and completed profiles, including patients without appointments. New management operations fail closed for Secretary; existing search, assisted registration and reservation remain unchanged. G4 and the successful Secretary management cases remain pending. No existing authorized identity editor was verified, so this delivery does not add identity writes (G12). The frontend, browser evidence and real cross-slice acceptance belong to #529/#530. Human approval and closure of #528 are not claimed.
