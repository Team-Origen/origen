# Patient access email

Patient magic links use `Origen.PatientAccess.Mailer`, independently of the
shared staff mailer. Development keeps Swoosh Local and tests keep Swoosh Test;
patient screens select this boundary while retaining test-only provider injection.

The sender comes from `:patient_access_email`; links use the configured endpoint
origin unless an explicitly trusted academic origin applies. No request Host is
used to construct the link. The token remains single-use with a 15-minute default.

Email construction happens inside issuance so invalid configuration cannot
invalidate a previous usable link. Delivery happens after issuance commits.
Scoped patient-management mutations prepare issuance and audit inside their
transaction, then defer sending until their outer write commits, preserving `:accepted`, `:failed` and `:not_issued` delivery outcomes and
automatic registration behavior. An unknown caller-owned transaction suppresses
issuance/delivery rather than emailing a credential that might be rolled back.
There is no queue, outbox or automatic retry.

Public access requests remain non-enumerating. Sanitized delivery warnings do
not contain tokens, recipients, bodies, provider payloads or credentials. Provider
acceptance and inbox receipt are different observations. A send timeout must not
be treated as permission to resend blindly.

Production transport configuration and public HTTPS acceptance follow in the
remaining #490 stack. Do not treat this intermediate slice as a deployed Gmail
configuration or as evidence of external delivery.
