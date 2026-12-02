# Patient access email with Gmail API

Patient magic links use `Origen.PatientAccess.Mailer` with Gmail HTTPS/OAuth2,
Swoosh and Mail MIME. No SMTP, queue, token cache or automatic resend is added.
The shared staff mailer and manual staff invitation procedures stay independent.

## Configure before deploying

In Render, open the Origen web service **Environment** settings. Supply secrets
through that restricted channel, never Git, chat, screenshots or logs:

| Variable | Value |
| --- | --- |
| `ORIGEN_PATIENT_GMAIL_CLIENT_ID` | Approved OAuth client ID; required in production. |
| `ORIGEN_PATIENT_GMAIL_CLIENT_SECRET` | Secret for that same client; required. |
| `ORIGEN_PATIENT_GMAIL_REFRESH_TOKEN` | Valid offline refresh token for that client and sending account; not an access token. Required. |
| `ORIGEN_PATIENT_EMAIL_FROM` | Authorized Gmail account or accepted send-as alias, plain address without display name or angle brackets. Required. |
| `PHX_HOST` | Approved public hostname only: no scheme, path, port or trailing slash. Overrides Render's hostname. |
| `RENDER_EXTERNAL_HOSTNAME` | Render-provided alternative when `PHX_HOST` is unset. |

A blank/invalid explicit `PHX_HOST` does not fall back to Render: correct or remove
it. Placeholder/local hosts and senders or missing/blank credentials fail startup.
Release commands, migrations and operator commands also load this validation:
provision variables before deployment, not after a migration fails. Validation is
syntactic; boot does not contact Google or establish sender authorization.

Enable Gmail API in the approved Google project. Obtain offline consent outside
the application for `https://www.googleapis.com/auth/gmail.send` using the same
client and sending account. Origen exposes no OAuth callback and patients do not
need Google consent. The app obtains an access token automatically per delivery.
A Gmail account's domain DNS is managed by Google; a custom sender domain/alias
needs its applicable authorization and DNS checks. Do not use an arbitrary From.
Do not remove `RESEND_API_KEY` or other shared-flow secrets by assumption.

The Blueprint provides empty secret fields, not credentials. It targets `main`
with Render auto-deploy off; the release workflow triggers deployment after main
integration. A PR to `develop` does not deploy this implementation. Configure the
service, deploy only the approved commit, then record the deployed revision.
This guide does not authorize a deployment, DNS change or real send by itself.

### Google Testing lifetime

For external consent in **Testing**, `gmail.send` refresh tokens expire after
seven days. Access-token renewal does not extend that period. Expired/revoked
credentials require authorized consent and secret replacement/restart, not retries.
Resolve Google's publication/verification requirements before sustained operation;
In production does not guarantee permanent tokens. Reminder #584 covers renewal
before the presentation, not evidence of deployed acceptance.

## Behavior and failure boundaries

Development keeps Swoosh Local and tests keep Swoosh Test/Req.Test. Patient screens
select the dedicated mailer; failing-provider injection is test-build-only.
The configured endpoint supplies the HTTPS origin, never the request Host.
Explicit academic origins retain their existing guarded behavior.

Email construction happens within issuance so malformed configuration rolls back
rather than invalidating a previous usable link. Scoped management prepares the
token and audit atomically with the patient mutation, then sends the in-memory
message after commit. Audit failure rolls back the change; provider failure after
commit does not undo it. Preserve `:accepted`, `:failed`, `:not_issued` and automatic
registration outcomes. Unknown caller-owned transactions cannot dispatch mail.
No durable outbox is added: a process crash between commit and send can lose mail.

Tokens retain hashes, 15-minute default expiry, single use and replacement
invalidation. A new request invalidates previous links. Public `{:ok, :delivered}`
is deliberately non-enumerating, not proof of provider acceptance or receipt;
no claim of equal response timing is made. Keep academic patient-link display off
for real patient data (`ORIGEN_ACADEMIC_PATIENT_ACCESS_ENABLED=false`); see
[academic access](ACADEMIC_PATIENT_ACCESS.md). Staff TOTP remains mandatory:
#563 removed the former password-only mode; do not reintroduce it for email.

The adapter pins `https://oauth2.googleapis.com/token` and Swoosh's Gmail send
endpoint. One refresh precedes one MIME send; redirects/retries are disabled.
Connection and receive timeouts are five seconds per phase, not a five-second
total budget. A send timeout can follow provider acceptance: never resend blindly.

| Diagnostic | Meaning |
| --- | --- |
| `:oauth_refresh_failed` | Invalid/failed refresh; send was not attempted. |
| `:gmail_delivery_failed` | Rejection, unexpected response or ambiguous send failure; not proof that no message left. |
| `patient_magic_link_delivery_failed` | Sanitized warning; investigate consent, runtime secrets, sender, quota and provider health privately. |

A nonempty provider message ID establishes API acceptance only. Never log raw
provider responses, credentials, recipients, token-bearing links or MIME bodies.
Not every issuance failure produces a dedicated log event. Maintain existing
log/APM filters and handle compromised credentials through authorized revocation.

## Verification and deployed acceptance

HTTP tests decode real Swoosh/Mail MIME, check link integrity in both bodies and
absence of OAuth secrets, and pin errors, endpoint/timeouts, no redirects/retries,
fresh refresh per delivery and shared-mailer isolation. They send no real mail.
The owner confirmed real local Gmail receipt, patient login (including incognito)
and single-use links on the earlier working tree. That is local evidence only,
not proof of this rebased stack or a deployed public HTTPS journey.

After the approved revision is actually deployed, use fictitious patient data
and the authorized controlled mailbox. Record a sanitized result in the PR/task
record; no new issue is required:

- [ ] Record deployed commit, environment, date and operator; no secrets or personal data.
- [ ] Confirm `gmail.send`, sender authorization and refresh-token validity/Testing plan.
- [ ] Request from the public app; distinguish request, API acceptance and inbox/spam receipt.
- [ ] Verify the link uses the approved public HTTPS domain, never localhost.
- [ ] Authenticate the correct fictitious patient in an independent browser session.
- [ ] Confirm same-link reuse rejection, new-request invalidation and 15-minute expiry; mark unobserved checks explicitly.
- [ ] Confirm patient academic display is off where required and `/dev/mailbox` is not public.
- [ ] Review sanitized failures/logging; do not attach a usable link or provider payload.

Use a guarded isolated database for automated tests; never reset/drop an existing
database to run these checks. See [Render](RENDER.md) for deployment operations.

## Primary references

- [Gmail send/scopes](https://developers.google.com/workspace/gmail/api/reference/rest/v1/users.messages/send).
- [Offline OAuth](https://developers.google.com/identity/protocols/oauth2/web-server#offline).
- [Token expiration](https://developers.google.com/identity/protocols/oauth2#expiration).
- [Authorized send-as aliases](https://developers.google.com/workspace/gmail/api/reference/rest/v1/users.settings.sendAs).
