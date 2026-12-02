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

## Gmail transport

`Origen.PatientAccess.GmailAdapter` wraps the installed Swoosh Gmail adapter and
Mail MIME builder. Each delivery makes one OAuth refresh request followed by one
Gmail HTTPS send, using only `gmail.send`. Token and send endpoints are pinned;
redirects and retries are disabled, with bounded connection/receive timeouts.
There is no token cache, queue or implicit resend. Only a valid provider message
ID counts as acceptance, not inbox receipt.

Refresh and send failures return opaque atoms. Never log configuration, provider
responses, MIME bodies or access tokens. Tests simulate HTTP and need no live
Google account. This slice provides the transport without selecting it in runtime.

## Offline public-boundary checks

The public patient mailer tests decode actual Swoosh/Mail MIME, check the usable
link in both bodies and the absence of OAuth credentials, and simulate refresh
and send failures. They also pin HTTP redirect/retry/timeouts and a fresh refresh
per independent delivery. This verifies the public adapter boundary without
Google network traffic; it is not evidence of inbox receipt or deployed HTTPS.

Production transport configuration and public HTTPS acceptance follow in the
remaining #490 stack. Do not treat this intermediate slice as a deployed Gmail
configuration or as evidence of external delivery.
