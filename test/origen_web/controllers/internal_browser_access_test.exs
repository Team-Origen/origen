defmodule OrigenWeb.Controllers.InternalBrowserAccessTest do
  use OrigenWeb.ConnCase, async: false

  alias Origen.Repo
  alias Origen.Sessions

  @protected_paths [
    "/profesional/agenda",
    "/secretaria/agenda",
    "/administrador/cuentas"
  ]

  test "unauthenticated browser GETs redirect internal pages to login without a return target", %{
    conn: conn
  } do
    for path <- @protected_paths do
      response = get(recycle(conn), path)

      assert response.status == 302
      assert redirected_to(response) == "/login"

      refute response.resp_headers
             |> Enum.any?(fn {name, value} -> name == "location" and value =~ "return_to" end)
    end
  end

  test "the login redirect lands on the existing sign-in page over HTTPS", %{conn: conn} do
    response = get(conn, "https://www.example.com/profesional/agenda?date=2026-06-15")
    assert redirected_to(response) == "/login"

    assert html_response(get(recycle(response), "https://www.example.com/login"), 200) =~
             ~s(action="/login")
  end

  test "HEAD requests follow the same browser login redirect", %{conn: conn} do
    response = head(conn, "/profesional/agenda")

    assert response.status == 302
    assert redirected_to(response) == "/login"
  end

  test "an invalid browser session redirects to login and clears only the internal session", %{
    conn: conn
  } do
    response =
      conn
      |> init_test_session(%{internal_session_token: "expired-session-token"})
      |> get("/profesional/agenda")

    assert response.status == 302
    assert redirected_to(response) == "/login"
    assert get_session(response, :internal_session_token) == nil
  end

  test "an invalid Bearer token remains an API-style 401 and never falls back to a cookie", %{
    conn: conn
  } do
    response =
      conn
      |> log_in_internal_account(insert_account!(:professional))
      |> put_req_header("authorization", "Bearer invalid-token")
      |> get("/profesional/agenda")

    assert response.status == 401
    assert response.resp_body == "Unauthorized"
    assert get_resp_header(response, "location") == []
    assert get_session(response, :internal_session_token) == nil
  end

  test "a patient-only session cannot access internal pages and remains intact", %{conn: conn} do
    response =
      conn
      |> init_test_session(%{
        patient_email: "patient@example.test",
        patient_authenticated_at: DateTime.to_iso8601(DateTime.utc_now())
      })
      |> get("/profesional/agenda")

    assert response.status == 302
    assert redirected_to(response) == "/login"
    assert get_session(response, :patient_email) == "patient@example.test"
  end

  test "valid internal sessions can enter each protected browser journey", %{conn: conn} do
    for {path, role} <- [
          {"/profesional/agenda", :professional},
          {"/secretaria/agenda", :secretary},
          {"/administrador/cuentas", :administrator}
        ] do
      response = conn |> recycle() |> log_in_internal_account(insert_account!(role)) |> get(path)
      assert response.status == 200
    end
  end

  test "wrong browser role is denied in Spanish without being sent to login", %{conn: conn} do
    for {path, wrong_role} <- [
          {"/profesional/agenda", :secretary},
          {"/secretaria/agenda", :administrator},
          {"/administrador/cuentas", :professional}
        ] do
      response =
        conn |> recycle() |> log_in_internal_account(insert_account!(wrong_role)) |> get(path)

      assert response(response, 403) == "No tenés permiso para acceder a esta página."
      assert get_resp_header(response, "content-type") == ["text/plain; charset=utf-8"]
      assert get_resp_header(response, "location") == []
      assert is_binary(get_session(response, :internal_session_token))
    end
  end

  test "wrong Bearer role keeps the exact forbidden contract", %{conn: conn} do
    secretary = insert_account!(:secretary)
    {:ok, %{token: token}} = Sessions.create_session(secretary)

    response =
      conn
      |> put_req_header("authorization", "Bearer #{token}")
      |> get("/profesional/agenda")

    assert response.status == 403
    assert response.resp_body == "Forbidden"
  end

  defp insert_account!(role) do
    %{rows: [[id]]} =
      Repo.query!(
        """
        INSERT INTO internal_accounts
          (role, state, password_hash, totp_secret, activated_at)
        VALUES ($1, 'active', 'argon2_hash_dummy', decode('0102030405', 'hex'), NOW())
        RETURNING id
        """,
        [to_string(role)]
      )

    %{id: id}
  end
end
