# #528 — Patient management backend

This first partial backend delivery covers Professional reads. It does not modify web routes, Agenda, authorization for Secretary booking, or the exact-DNI booking selector. The approved [contract #527](../contracts/527-gestion-de-pacientes.md) defines the full scope.

## Domain handoff

| Operation in `Origen.Patients.PatientManagement` | Result for an authorized Professional |
| --- | --- |
| `list/1` | Completed related profiles only; returns the resource key, first name, last name and DNI. Reuses `ProfessionalPatientSelection.list_related/1`. |
| `detail/2` | Same scope; also returns phone, current access email and access status. Does not return date of birth, the underlying entities or appointment history. |

Pass a server-created `%{session_id: ..., account_id: ...}` or `%InternalSession{}` as the first argument. Session and role are revalidated inside the transaction that reads the projection. Use `id` only as the detail target resource key, not as a business field. Unknown, malformed, incomplete and out-of-scope targets return the same `{:error, :unauthorized}` result. Exact-DNI search remains separate and does not confer administrative access.

Local verification: the read-only management and unchanged Professional selector tests passed together (15 passed). Focused formatting passed.

Email maintenance follows in a separate backend review slice. No authoritative Secretary center binding was found for accounts and completed profiles, including patients without appointments. The new management reads fail closed for Secretary; existing search, assisted registration and reservation remain unchanged. G4 and the successful Secretary management cases remain pending. No existing authorized identity editor was verified, so this delivery does not add identity writes (G12). The frontend, browser evidence and real cross-slice acceptance belong to #529/#530. Human approval and closure of #528 are not claimed.
