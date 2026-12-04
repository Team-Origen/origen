defmodule OrigenWeb.InternalSessionControllerTest do
  use OrigenWeb.ConnCase, async: true

  alias Origen.BootstrapAdmin.Credentials
  alias Origen.Repo
  alias Origen.Sessions

  @time 1_700_000_010
  @session_key :internal_session_token
  @keyring %{
    active: %{tag: "test.v1", key: String.duplicate("k", 32)},
    retired: []
  }

  setup %{conn: conn} do
    {:ok, conn: put_private(conn, :internal_auth_test_time, @time)}
  end

  test "GET /login renders a TLS-only, CSRF-protected sign-in form", %{conn: conn} do
    conn = get(conn, https("/login"))
    body = html_response(conn, 200)
    document = LazyHTML.from_document(body)

    patient_link = LazyHTML.query(document, ~s(a#patient-access-link[href="/paciente/acceso"]))
    assert LazyHTML.text(patient_link) =~ "Acceder como paciente"
    assert LazyHTML.attribute(patient_link, "data-phx-link") == []
    assert Enum.empty?(LazyHTML.query(document, "#internal-login-form #patient-access-link"))

    assert body =~ "Origen - Gestión de turnos"
    assert body =~ "Iniciar sesión"
    assert body =~ ~s(src="/images/origen-logo-primary.png")
    assert body =~ ~s(action="/login")
    assert body =~ ~s(method="post")
    assert body =~ ~s(name="_csrf_token")
    assert body =~ "El email con el que te invitaron (por ejemplo, dra.garcia@clinicaorigen.com)."
    assert body =~ "La contraseña que definiste al activar tu cuenta."

    assert body =~
             "Los 6 dígitos actuales que te muestra tu app de autenticación (la que configuraste con el QR)."

    assert LazyHTML.query(document, "h1")
           |> LazyHTML.text()
           |> String.trim() == "Iniciar sesión"

    assert LazyHTML.query(
             document,
             ~s(form[action="/login"][method="post"] label[for="identifier"])
           )
           |> Enum.count() == 1

    assert LazyHTML.query(
             document,
             ~s(form[action="/login"][method="post"] input#identifier[name="identifier"][type="text"][required][autocomplete="username"][aria-describedby="identifier-help"])
           )
           |> Enum.count() == 1

    assert LazyHTML.query(
             document,
             ~s(form[action="/login"][method="post"] label[for="password"])
           )
           |> Enum.count() == 1

    assert LazyHTML.query(
             document,
             ~s(form[action="/login"][method="post"] input#password[name="password"][type="password"][required][autocomplete="current-password"][aria-describedby="password-help"])
           )
           |> Enum.count() == 1

    assert LazyHTML.query(
             document,
             ~s(form[action="/login"][method="post"] label[for="totp_code"])
           )
           |> Enum.count() == 1

    assert LazyHTML.query(
             document,
             ~s(form[action="/login"][method="post"] input#totp_code[name="totp_code"][type="text"][required][inputmode="numeric"][pattern="[0-9]{6}"][autocomplete="one-time-code"][aria-describedby="totp_code-help"])
           )
           |> Enum.count() == 1

    assert LazyHTML.query(
             document,
             ~s(form[action="/login"][method="post"] button[type="submit"])
           )
           |> LazyHTML.text()
           |> String.trim() == "Ingresar"

    refute body =~ "btn-primary"
    assert get_resp_header(conn, "cache-control") == ["no-store"]
    assert get_resp_header(conn, "referrer-policy") == ["no-referrer"]

    insecure_conn = build_conn() |> get("/login")
    assert response(insecure_conn, 404) == "Authentication unavailable"
    assert get_resp_header(insecure_conn, "cache-control") == ["no-store"]
    assert get_resp_header(insecure_conn, "referrer-policy") == ["no-referrer"]
  end

  test "POST /login authenticates an activated account and renews the browser session", %{
    conn: conn
  } do
    account = create_activated_account(:professional)
    code = NimbleTOTP.verification_code(account.seed, time: @time)

    conn =
      conn
      |> init_test_session(%{session_fixation_marker: "discard-me"})
      |> post(https("/login"), %{
        "identifier" => account.email,
        "password" => account.password,
        "totp_code" => code
      })

    assert redirected_to(conn) == "/profesional/agenda"
    assert get_resp_header(conn, "cache-control") == ["no-store"]
    assert get_resp_header(conn, "referrer-policy") == ["no-referrer"]
    assert html_response(get(recycle(conn), redirected_to(conn)), 200)
    token = get_session(conn, @session_key)
    assert is_binary(token)
    assert get_session(conn, :session_fixation_marker) == nil
    assert {:ok, %{account_id: account_id}} = Sessions.fetch_session(token)
    assert account_id == account.id

    protected_conn = conn |> recycle() |> get("/profesional/ajustes")
    assert html_response(protected_conn, 200)
  end

  for {role, destination} <- [
        secretary: "/secretaria/pacientes",
        administrator: "/administrador/cuentas"
      ] do
    test "POST /login sends #{role} directly to its implemented landing screen", %{conn: conn} do
      account = create_activated_account(unquote(role))

      conn =
        conn
        |> init_test_session(%{session_fixation_marker: "discard-me"})
        |> post(https("/login"), %{
          "identifier" => account.email,
          "password" => account.password,
          "totp_code" => NimbleTOTP.verification_code(account.seed, time: @time),
          "role" => "professional",
          "return_to" => "/profesional/agenda"
        })

      assert redirected_to(conn) == unquote(destination)
      assert get_session(conn, :session_fixation_marker) == nil

      assert {:ok, %{account_id: id, role: role}} =
               Sessions.fetch_session(get_session(conn, @session_key))

      assert id == account.id
      assert role == unquote(role)
      assert get_resp_header(conn, "cache-control") == ["no-store"]
      assert html_response(get(recycle(conn), unquote(destination)), 200)
    end
  end

  test "POST /login fails opaquely without creating or storing a session", %{conn: conn} do
    account = create_activated_account(:professional)
    code = NimbleTOTP.verification_code(account.seed, time: @time)

    conn =
      conn
      |> init_test_session(%{unrelated: "discard-on-failure"})
      |> post(https("/login"), %{
        "identifier" => account.email,
        "password" => "incorrect-password",
        "totp_code" => code
      })

    body = html_response(conn, 422)
    document = LazyHTML.from_document(body)

    assert body =~ "Sign-in details are invalid"

    assert LazyHTML.query(document, ~s([role="alert"]))
           |> LazyHTML.text() =~ "Sign-in details are invalid"

    refute body =~ account.email
    refute body =~ "incorrect-password"
    refute body =~ code
    assert get_session(conn, @session_key) == nil

    assert Repo.query!(
             "SELECT count(*) FROM internal_account_sessions WHERE account_id = $1",
             [account.id]
           ).rows == [[0]]
  end

  test "POST /login rejects non-TLS credentials without creating a session", %{conn: conn} do
    account = create_activated_account(:professional)

    conn =
      post(conn, "/login", %{
        "identifier" => account.email,
        "password" => account.password,
        "totp_code" => NimbleTOTP.verification_code(account.seed, time: @time)
      })

    assert response(conn, 404) == "Authentication unavailable"
    assert get_session(conn, @session_key) == nil

    assert Repo.query!(
             "SELECT count(*) FROM internal_account_sessions WHERE account_id = $1",
             [account.id]
           ).rows == [[0]]
  end

  test "the fixed test clock rejects an expired code and prevents successful-code replay", %{
    conn: conn
  } do
    account = create_activated_account(:secretary, :binary.copy(<<1>>, 20))
    previous_code = NimbleTOTP.verification_code(account.seed, time: @time - 1)
    current_code = NimbleTOTP.verification_code(account.seed, time: @time)
    refute previous_code == current_code

    params = %{"identifier" => account.email, "password" => account.password}
    expired = post(conn, https("/login"), Map.put(params, "totp_code", previous_code))
    assert html_response(expired, 422) =~ "Sign-in details are invalid"
    assert get_session(expired, @session_key) == nil

    accepted = post(conn, https("/login"), Map.put(params, "totp_code", current_code))
    assert redirected_to(accepted) == "/secretaria/pacientes"
    token = get_session(accepted, @session_key)
    assert {:ok, %{account_id: id}} = Sessions.fetch_session(token)
    assert id == account.id

    replayed = post(conn, https("/login"), Map.put(params, "totp_code", current_code))
    assert html_response(replayed, 422) =~ "Sign-in details are invalid"
    assert get_session(replayed, @session_key) == nil
    assert {:ok, %{account_id: ^id}} = Sessions.fetch_session(token)
  end

  test "HTTP parameters and headers cannot select the authentication clock", %{conn: conn} do
    account = create_activated_account(:secretary, :binary.copy(<<1>>, 20))
    expired_code = NimbleTOTP.verification_code(account.seed, time: @time - 1)

    rejected =
      conn
      |> put_req_header("x-internal-auth-test-time", Integer.to_string(@time - 1))
      |> post(https("/login?time=#{@time - 1}"), %{
        "identifier" => account.email,
        "password" => account.password,
        "totp_code" => expired_code,
        "time" => @time - 1,
        "internal_auth_test_time" => @time - 1,
        "private" => %{"internal_auth_test_time" => @time - 1}
      })

    assert html_response(rejected, 422) =~ "Sign-in details are invalid"
    assert get_session(rejected, @session_key) == nil

    accepted =
      post(conn, https("/login"), %{
        "identifier" => account.email,
        "password" => account.password,
        "totp_code" => NimbleTOTP.verification_code(account.seed, time: @time)
      })

    assert redirected_to(accepted) == "/secretaria/pacientes"
    assert {:ok, %{account_id: id}} = Sessions.fetch_session(get_session(accepted, @session_key))
    assert id == account.id
  end

  test "POST /logout terminates the server session and clears the browser session", %{conn: conn} do
    account = create_activated_account(:professional)
    {:ok, %{token: token}} = Sessions.create_session(account.id)

    conn =
      conn
      |> init_test_session(%{@session_key => token, unrelated: "clear-me"})
      |> post(https("/logout"))

    assert redirected_to(conn) == "/login"
    assert get_session(conn, @session_key) == nil
    assert get_session(conn, :unrelated) == nil
    assert {:error, :unauthenticated} = Sessions.fetch_session(token)
  end

  test "POST /logout is idempotent when no internal session exists", %{conn: conn} do
    conn = conn |> init_test_session(%{unrelated: "clear-me"}) |> post(https("/logout"))

    assert redirected_to(conn) == "/login"
    assert get_session(conn, @session_key) == nil
    assert get_session(conn, :unrelated) == nil
  end

  defp create_activated_account(role, seed \\ NimbleTOTP.secret()) do
    email = "staff-#{System.unique_integer([:positive])}@clinicaorigen.com"
    password = "a-secure-password"
    password_hash = Credentials.hash_password(password)
    {:ok, encrypted_seed} = Credentials.encrypt_seed(seed, @keyring)

    %{rows: [[id]]} =
      Repo.query!(
        """
        INSERT INTO internal_accounts (email, role, state, password_hash, totp_secret, activated_at)
        VALUES ($1, $2, 'active', $3, $4, clock_timestamp())
        RETURNING id
        """,
        [email, Atom.to_string(role), password_hash, encrypted_seed]
      )

    %{id: id, email: email, password: password, seed: seed}
  end

  defp https(path), do: "https://www.example.com" <> path
end
