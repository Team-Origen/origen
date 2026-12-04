defmodule OrigenWeb.InternalSessionController do
  use OrigenWeb, :controller

  alias Origen.Accounts
  alias Origen.Sessions

  @session_key :internal_session_token

  def new(conn, _params) do
    with :ok <- require_tls(conn) do
      render_login(conn, nil)
    else
      _denied -> unavailable(conn)
    end
  end

  def create(conn, params) do
    with :ok <- require_tls(conn),
         {:ok, %{token: token, session: %{role: role}}} <-
           Accounts.authenticate_internal_account(
             Map.get(params, "identifier"),
             Map.get(params, "password"),
             # A missing code is treated as an empty one so the failure is audited
             # against the account instead of falling into the opaque catch-all.
             Map.get(params, "totp_code", ""),
             authentication_options(conn)
           ) do
      conn
      |> configure_session(renew: true)
      |> clear_session()
      |> put_session(@session_key, token)
      |> secure_headers()
      |> redirect(to: landing_path(role))
    else
      {:error, :tls_required} -> unavailable(conn)
      _unauthenticated -> invalid_credentials(conn)
    end
  end

  def delete(conn, _params) do
    with :ok <- require_tls(conn) do
      conn
      |> get_session(@session_key)
      |> Sessions.terminate_session()

      conn
      |> clear_session()
      |> configure_session(drop: true)
      |> secure_headers()
      |> redirect(to: ~p"/login")
    else
      _denied -> unavailable(conn)
    end
  end

  # Only test builds accept a trusted connection-private clock. HTTP parameters
  # and headers never supply options, and other builds always use the real clock.
  if Application.compile_env(:origen, :env) == :test do
    defp authentication_options(conn) do
      case conn.private[:internal_auth_test_time] do
        time when is_integer(time) -> [time: time]
        _ -> []
      end
    end
  else
    defp authentication_options(_conn), do: []
  end

  defp landing_path(:professional), do: ~p"/profesional/agenda"
  defp landing_path(:secretary), do: ~p"/secretaria/pacientes"
  defp landing_path(:administrator), do: ~p"/administrador/cuentas"

  defp render_login(conn, error) do
    conn
    |> secure_headers()
    |> render(:new, error: error, csrf_token: get_csrf_token())
  end

  defp invalid_credentials(conn) do
    conn
    |> delete_session(@session_key)
    |> put_status(:unprocessable_entity)
    |> render_login("Sign-in details are invalid")
  end

  defp require_tls(%Plug.Conn{scheme: :https}), do: :ok

  defp require_tls(_conn) do
    if Application.get_env(:origen, :allow_insecure_http_activation, false) do
      :ok
    else
      {:error, :tls_required}
    end
  end

  defp unavailable(conn) do
    conn
    |> delete_session(@session_key)
    |> secure_headers()
    |> send_resp(:not_found, "Authentication unavailable")
  end

  defp secure_headers(conn) do
    conn
    |> put_resp_header("cache-control", "no-store")
    |> put_resp_header("referrer-policy", "no-referrer")
  end
end
