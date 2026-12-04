defmodule OrigenWeb.InternalSessionTotpRequiredTest do
  # Mutates OS environment variables and global application config, so these tests
  # must not run concurrently with other sign-in tests.
  use OrigenWeb.ConnCase, async: false

  alias Origen.Accounts
  alias Origen.BootstrapAdmin.Credentials
  alias Origen.Repo
  alias Origen.Sessions

  @time 1_700_000_010
  @session_key :internal_session_token
  @legacy_env_var "ORIGEN_ACADEMIC_DEMO_PASSWORD_ONLY"
  @legacy_config_key :academic_demo_password_only
  @keyring %{
    active: %{tag: "test.v1", key: String.duplicate("k", 32)},
    retired: []
  }

  setup %{conn: conn} do
    previous_env = System.get_env(@legacy_env_var)
    previous_config = Application.get_env(:origen, @legacy_config_key)

    # A leftover setting from the removed academic demo mode must have no effect.
    System.put_env(@legacy_env_var, "true")
    Application.put_env(:origen, @legacy_config_key, true)

    on_exit(fn ->
      if previous_env,
        do: System.put_env(@legacy_env_var, previous_env),
        else: System.delete_env(@legacy_env_var)

      if is_nil(previous_config),
        do: Application.delete_env(:origen, @legacy_config_key),
        else: Application.put_env(:origen, @legacy_config_key, previous_config)
    end)

    {:ok, conn: put_private(conn, :internal_auth_test_time, @time)}
  end

  test "config/runtime.exs no longer reads the academic demo variable" do
    config = Config.Reader.read!("config/runtime.exs", env: :test)

    refute Keyword.has_key?(Keyword.get(config, :origen, []), @legacy_config_key)
  end

  test "GET /login always asks for the authenticator code", %{conn: conn} do
    body = conn |> get(https("/login")) |> html_response(200)
    document = LazyHTML.from_document(body)

    assert LazyHTML.query(document, ~s(form#internal-login-form input[name="totp_code"]))
           |> Enum.count() == 1

    assert body =~ "Código del autenticador"
  end

  for role <- [:administrator, :professional, :secretary] do
    test "POST /login rejects a #{role} with a password but no TOTP code", %{conn: conn} do
      account = create_activated_account(unquote(role))

      conn =
        post(conn, https("/login"), %{
          "identifier" => account.email,
          "password" => account.password
        })

      assert html_response(conn, 422) =~ "Sign-in details are invalid"
      assert get_session(conn, @session_key) == nil
      assert session_count(account.id) == 0
      assert last_login_audit(account.id) == ["internal_login", "failed"]
    end

    test "POST /login rejects a #{role} with an empty or wrong TOTP code", %{conn: conn} do
      account = create_activated_account(unquote(role))
      wrong_code = wrong_code(account.seed)

      for code <- ["", wrong_code] do
        conn =
          post(conn, https("/login"), %{
            "identifier" => account.email,
            "password" => account.password,
            "totp_code" => code
          })

        assert html_response(conn, 422) =~ "Sign-in details are invalid"
      end

      assert session_count(account.id) == 0
    end
  end

  for {role, destination} <- [
        administrator: "/administrador/cuentas",
        professional: "/profesional/agenda",
        secretary: "/secretaria/pacientes"
      ] do
    test "POST /login signs a #{role} in with password and a valid TOTP code", %{conn: conn} do
      account = create_activated_account(unquote(role))

      conn =
        post(conn, https("/login"), %{
          "identifier" => account.email,
          "password" => account.password,
          "totp_code" => NimbleTOTP.verification_code(account.seed, time: @time)
        })

      assert redirected_to(conn) == unquote(destination)

      assert {:ok, %{account_id: id, role: unquote(role)}} =
               Sessions.fetch_session(get_session(conn, @session_key))

      assert id == account.id
    end
  end

  test "a password-only attempt leaves no session for internal routes", %{conn: conn} do
    account = create_activated_account(:administrator)

    # A password-only attempt must not leave anything usable behind.
    conn =
      conn
      |> post(https("/login"), %{"identifier" => account.email, "password" => account.password})
      |> recycle()
      |> get(https("/administrador/cuentas"))

    assert redirected_to(conn) == "/"
    assert session_count(account.id) == 0
  end

  test "POST /login rejects a deactivated account even with a valid TOTP code", %{conn: conn} do
    account = create_activated_account(:secretary)

    Repo.query!("UPDATE internal_accounts SET state = 'deactivated' WHERE id = $1", [account.id])

    conn =
      post(conn, https("/login"), %{
        "identifier" => account.email,
        "password" => account.password,
        "totp_code" => NimbleTOTP.verification_code(account.seed, time: @time)
      })

    assert html_response(conn, 422) =~ "Sign-in details are invalid"
    assert session_count(account.id) == 0
  end

  test "Accounts.authenticate_internal_account/4 ignores a :password_only option" do
    account = create_activated_account(:professional)

    assert {:error, :unauthenticated} =
             Accounts.authenticate_internal_account(account.email, account.password, "",
               password_only: true,
               keyring: @keyring
             )

    assert session_count(account.id) == 0
  end

  defp create_activated_account(role) do
    email = "staff-#{System.unique_integer([:positive])}@clinicaorigen.com"
    password = "a-secure-password"
    seed = NimbleTOTP.secret()
    {:ok, encrypted_seed} = Credentials.encrypt_seed(seed, @keyring)

    %{rows: [[id]]} =
      Repo.query!(
        """
        INSERT INTO internal_accounts (email, role, state, password_hash, totp_secret, activated_at)
        VALUES ($1, $2, 'active', $3, $4, clock_timestamp())
        RETURNING id
        """,
        [email, Atom.to_string(role), Credentials.hash_password(password), encrypted_seed]
      )

    %{id: id, email: email, password: password, seed: seed}
  end

  # A six-digit code that is valid in none of the previous, current or next periods,
  # so the test never depends on chance or on the validator's drift window.
  defp wrong_code(seed) do
    now = @time

    nearby =
      for offset <- [-30, 0, 30], do: NimbleTOTP.verification_code(seed, time: now + offset)

    0..999_999
    |> Stream.map(&(&1 |> Integer.to_string() |> String.pad_leading(6, "0")))
    |> Enum.find(&(&1 not in nearby))
  end

  defp session_count(account_id) do
    %{rows: [[count]]} =
      Repo.query!(
        "SELECT count(*) FROM internal_account_sessions WHERE account_id = $1",
        [account_id]
      )

    count
  end

  defp last_login_audit(account_id) do
    %{rows: rows} =
      Repo.query!(
        "SELECT event, result FROM audit_events WHERE event = 'internal_login' AND entity_ref = $1 ORDER BY id DESC LIMIT 1",
        [to_string(account_id)]
      )

    List.first(rows)
  end

  defp https(path), do: "https://www.example.com" <> path
end
