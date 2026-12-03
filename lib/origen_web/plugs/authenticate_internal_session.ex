defmodule OrigenWeb.Plugs.AuthenticateInternalSession do
  @moduledoc """
  Authenticates an internal account from a server-managed session token.

  A bearer token takes precedence over the browser session. Invalid, expired,
  revoked, or otherwise unauthorized sessions fail closed.
  """

  import Plug.Conn

  @browser_methods ["GET", "HEAD"]

  alias Origen.Sessions

  @behaviour Plug
  @session_key :internal_session_token

  @impl Plug
  def init(opts), do: opts

  @impl Plug
  def call(conn, opts) do
    case session_token(conn) do
      {transport, {:ok, token}} ->
        case Sessions.touch_session(token) do
          {:ok, session} ->
            conn
            |> assign(:current_internal_session, session)
            |> assign(:current_account_id, session.account_id)
            |> assign(:current_role, session.role)

          _unauthenticated ->
            reject(conn, transport, opts)
        end

      {transport, _unauthenticated} ->
        reject(conn, transport, opts)
    end
  end

  defp session_token(conn) do
    case get_req_header(conn, "authorization") do
      [] -> {:browser, valid_token(get_session(conn, @session_key))}
      [authorization] -> {:bearer, bearer_token(authorization)}
      _multiple_headers -> {:bearer, {:error, :unauthenticated}}
    end
  end

  defp bearer_token(authorization) do
    case String.split(authorization, ~r/\s+/, parts: 2, trim: true) do
      [scheme, token] ->
        if String.downcase(scheme) == "bearer" do
          valid_token(token)
        else
          {:error, :unauthenticated}
        end

      _invalid ->
        {:error, :unauthenticated}
    end
  end

  defp valid_token(token) when is_binary(token) and byte_size(token) > 0, do: {:ok, token}
  defp valid_token(_token), do: {:error, :unauthenticated}

  defp reject(conn, :browser, opts) do
    conn = delete_session(conn, @session_key)

    if Keyword.get(opts, :browser, false) and conn.method in @browser_methods do
      conn
      |> put_resp_header("location", "/login")
      |> send_resp(:found, "")
      |> halt()
    else
      unauthorized(conn)
    end
  end

  defp reject(conn, :bearer, _opts), do: conn |> delete_session(@session_key) |> unauthorized()

  defp unauthorized(conn), do: conn |> send_resp(:unauthorized, "Unauthorized") |> halt()
end
