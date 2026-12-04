# Deterministic internal login tests

Internal login verifies passwords before validating a 30-second TOTP. Generating a code from the wall clock before an HTTP request can therefore cross a period boundary during password verification.

## Test-only clock

Test builds of `OrigenWeb.InternalSessionController` accept an integer Unix timestamp from the trusted connection-private key `:internal_auth_test_time`. Generate the code for exactly that timestamp:

```elixir
conn = Plug.Conn.put_private(conn, :internal_auth_test_time, fixed_time)
code = NimbleTOTP.verification_code(seed, time: fixed_time)
```

Use the existing HTTPS login endpoint with the account credentials and code. Choose a timestamp aligned to a 30-second boundary when exercising expiry and replay. Recycled connections need their private clock set again before another login request.

## Security boundary

The clock seam is compiled only when `Application.compile_env(:origen, :env) == :test`, following the existing test-only adapter pattern. Other builds always pass empty authentication options and use the normal server clock, even if a private key or runtime setting is present.

Request parameters, query strings and headers never select authentication options. The seam does not change password checks, TOTP periods, replay prevention, account state, role authorization, session handling or TLS requirements. A missing private clock keeps normal behavior in test builds as well.

The controller regressions check expired-code rejection, valid-code login, replay rejection, and rejection of HTTP clock-spoofing attempts. No sleeps, request retries or expanded TOTP drift window are needed.
