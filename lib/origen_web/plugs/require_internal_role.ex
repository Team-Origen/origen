defmodule OrigenWeb.Plugs.RequireInternalRole do
  @moduledoc """
  Authorizes an authenticated internal account against an explicit role list.

  Unknown configured roles and missing or untrusted assignments fail closed.
  """

  import Plug.Conn

  @behaviour Plug
  @internal_roles [:administrator, :professional, :secretary]
  @browser_methods ["GET", "HEAD"]

  @impl Plug
  def init(opts) do
    roles =
      opts
      |> Keyword.get(:roles, [])
      |> List.wrap()
      |> Enum.filter(&(&1 in @internal_roles))
      |> Enum.uniq()

    Keyword.put(opts, :roles, roles)
  end

  @impl Plug
  def call(conn, opts) do
    if conn.assigns[:current_role] in Keyword.fetch!(opts, :roles) do
      conn
    else
      conn |> forbid(opts) |> halt()
    end
  end

  defp forbid(conn, opts) do
    if Keyword.get(opts, :browser, false) and conn.method in @browser_methods and
         get_req_header(conn, "authorization") == [] do
      conn
      |> put_resp_content_type("text/plain")
      |> send_resp(:forbidden, "No tenés permiso para acceder a esta página.")
    else
      send_resp(conn, :forbidden, "Forbidden")
    end
  end
end
