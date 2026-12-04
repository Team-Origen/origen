defmodule Origen.PatientGmailAdapterTest do
  use ExUnit.Case, async: false

  import ExUnit.CaptureLog
  import Plug.Conn
  alias Origen.PatientAccess.GmailAdapter

  setup {Req.Test, :verify_on_exit!}

  setup do
    previous = Application.fetch_env!(:swoosh, :api_client)
    Application.put_env(:swoosh, :api_client, Swoosh.ApiClient.Req)
    on_exit(fn -> Application.put_env(:swoosh, :api_client, previous) end)

    config = [
      client_id: "fixture-client",
      client_secret: "fixture-secret",
      refresh_token: "fixture-refresh",
      oauth_client_options: [plug: {Req.Test, __MODULE__}]
    ]

    email =
      Swoosh.Email.new()
      |> Swoosh.Email.from({"Origen", "sender@origen.org"})
      |> Swoosh.Email.to("patient@origen.org")
      |> Swoosh.Email.subject("Tu enlace de acceso")
      |> Swoosh.Email.text_body("https://origen.org/paciente/acceso/verificar?token=private-link")
      |> Swoosh.Email.html_body("<p>Enlace de acceso</p>")
      |> Swoosh.Email.put_private(:client_options, plug: {Req.Test, __MODULE__})

    %{config: config, email: email}
  end

  defp refresh_response(conn) do
    assert conn.method == "POST"
    assert conn.host == "oauth2.googleapis.com"
    assert conn.request_path == "/token"
    {:ok, body, conn} = read_body(conn)

    assert URI.decode_query(body) == %{
             "client_id" => "fixture-client",
             "client_secret" => "fixture-secret",
             "refresh_token" => "fixture-refresh",
             "grant_type" => "refresh_token"
           }

    assert get_req_header(conn, "authorization") == []
    Req.Test.json(conn, %{access_token: "fixture-access", token_type: "Bearer", expires_in: 3600})
  end

  test "refreshes once then sends MIME with only the access token", ctx do
    Req.Test.expect(__MODULE__, &refresh_response/1)

    Req.Test.expect(__MODULE__, fn conn ->
      assert conn.method == "POST"
      assert conn.host == "www.googleapis.com"
      assert conn.request_path == "/upload/gmail/v1/users/me/messages/send"
      assert get_req_header(conn, "authorization") == ["Bearer fixture-access"]
      assert get_req_header(conn, "content-type") == ["message/rfc822"]
      {:ok, body, conn} = read_body(conn)
      assert body =~ "sender@origen.org"
      assert body =~ "patient@origen.org"
      assert body =~ "multipart/alternative"
      refute body =~ "fixture-secret"
      refute body =~ "fixture-refresh"
      Req.Test.json(conn, %{id: "message-id", threadId: "thread-id", labelIds: ["SENT"]})
    end)

    assert {:ok, %{id: "message-id"}} = GmailAdapter.deliver(ctx.email, ctx.config)
  end

  test "failed or malformed refresh is opaque and never sends", ctx do
    for {status, body} <- [
          {400, %{error: "invalid_grant", error_description: "fixture-secret"}},
          {500, %{error: "fixture-refresh"}},
          {200, %{access_token: ""}},
          {200, %{access_token: "fixture-access", token_type: "unexpected"}},
          {200, "not-json"}
        ] do
      Req.Test.expect(__MODULE__, fn conn ->
        conn |> put_status(status) |> Req.Test.json(body)
      end)

      log =
        capture_log(fn ->
          assert {:error, :oauth_refresh_failed} = GmailAdapter.deliver(ctx.email, ctx.config)
        end)

      refute log =~ "fixture-secret"
      refute log =~ "fixture-refresh"
      Req.Test.verify!(__MODULE__)
    end
  end

  test "does not follow token or send redirects or retry failed sends", ctx do
    Req.Test.expect(__MODULE__, fn conn ->
      conn |> put_resp_header("location", "https://other.example/token") |> send_resp(307, "")
    end)

    assert {:error, :oauth_refresh_failed} = GmailAdapter.deliver(ctx.email, ctx.config)
    Req.Test.verify!(__MODULE__)

    for status <- [307, 429, 500] do
      Req.Test.expect(__MODULE__, &refresh_response/1)

      Req.Test.expect(__MODULE__, fn conn ->
        conn
        |> put_resp_header("location", "https://other.example/send")
        |> send_resp(status, "private-provider-payload")
      end)

      assert {:error, :gmail_delivery_failed} = GmailAdapter.deliver(ctx.email, ctx.config)
      Req.Test.verify!(__MODULE__)
    end
  end

  test "transport failures in either phase do not retry or expose payloads", ctx do
    Req.Test.expect(__MODULE__, &Req.Test.transport_error(&1, :timeout))
    assert {:error, :oauth_refresh_failed} = GmailAdapter.deliver(ctx.email, ctx.config)
    Req.Test.verify!(__MODULE__)

    Req.Test.expect(__MODULE__, &refresh_response/1)
    Req.Test.expect(__MODULE__, &Req.Test.transport_error(&1, :timeout))
    assert {:error, :gmail_delivery_failed} = GmailAdapter.deliver(ctx.email, ctx.config)
  end

  test "Swoosh validation rejects absent or whitespace credentials without echoing config", ctx do
    for field <- [:client_id, :client_secret, :refresh_token], invalid <- [nil, "", " "] do
      config = Keyword.put(ctx.config, field, invalid)

      assert_raise ArgumentError, "patient Gmail OAuth credentials are required", fn ->
        GmailAdapter.validate_config(config)
      end
    end

    assert :ok = GmailAdapter.validate_config(ctx.config)
    assert :ok = GmailAdapter.validate_dependency()
  end
end
