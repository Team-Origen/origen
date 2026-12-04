defmodule Origen.PatientGmailPublicBoundaryTest do
  use ExUnit.Case, async: false
  import Plug.Conn
  import ExUnit.CaptureLog
  alias Origen.PatientAccess.{Email, Mailer, GmailAdapter}

  setup {Req.Test, :verify_on_exit!}

  setup do
    old_client = Application.fetch_env!(:swoosh, :api_client)
    old_req = Application.fetch_env(:req, :default_options)
    Application.put_env(:swoosh, :api_client, Swoosh.ApiClient.Req)
    # Fail closed: even a dropped per-request plug can never reach the network.
    Req.default_options(plug: {Req.Test, __MODULE__})

    on_exit(fn ->
      Application.put_env(:swoosh, :api_client, old_client)

      case old_req do
        {:ok, value} -> Application.put_env(:req, :default_options, value)
        :error -> Application.delete_env(:req, :default_options)
      end
    end)

    raw = Base.url_encode64(:binary.copy(<<17, 90, 230>>, 16), padding: false)
    email = Email.magic_link("gmail-public@origen.org", raw, origin: "https://origen.org")
    email = Swoosh.Email.put_private(email, :client_options, plug: {Req.Test, __MODULE__})

    config = [
      adapter: GmailAdapter,
      client_id: "own-client",
      client_secret: "own-secret",
      refresh_token: "own-refresh",
      oauth_client_options: [plug: {Req.Test, __MODULE__}]
    ]

    %{email: email, config: config, raw: raw}
  end

  defp token(conn) do
    assert conn.scheme == :https
    assert conn.method == "POST"
    assert conn.host == "oauth2.googleapis.com"
    assert conn.request_path == "/token"
    assert get_req_header(conn, "authorization") == []
    {:ok, body, conn} = read_body(conn)

    assert URI.decode_query(body) == %{
             "client_id" => "own-client",
             "client_secret" => "own-secret",
             "refresh_token" => "own-refresh",
             "grant_type" => "refresh_token"
           }

    Req.Test.json(conn, %{access_token: "own-access", token_type: "Bearer", expires_in: 60})
  end

  defp accepted(conn) do
    Req.Test.json(conn, %{
      id: "accepted",
      threadId: "thread",
      labelIds: ["SENT"],
      ignored: "own-refresh"
    })
  end

  # S4/S11/S12: exercise the real public mailer and MIME decoder, not the adapter alone.
  test "public mailer preserves usable token in both MIME alternatives and forces bounded HTTPS",
       ctx do
    snapshot = Application.get_all_env(:origen) |> Map.new()

    inspect_request = fn req ->
      Req.Request.append_request_steps(req,
        own_policy: fn request ->
          send(self(), {:policy, request.url, request.options})
          request
        end
      )
    end

    unsafe = [
      retry: true,
      redirect: true,
      receive_timeout: 99_000,
      connect_options: [timeout: 99_000],
      plugins: [inspect_request],
      plug: {Req.Test, __MODULE__}
    ]

    config =
      Keyword.put(
        ctx.config,
        :oauth_client_options,
        Keyword.put(unsafe, :url, "http://wrong.invalid/token")
      )
      |> Keyword.put(:base_url, "http://wrong.invalid")

    email = Swoosh.Email.put_private(ctx.email, :client_options, unsafe)
    Req.Test.expect(__MODULE__, &token/1)

    Req.Test.expect(__MODULE__, fn conn ->
      assert conn.scheme == :https
      assert conn.method == "POST"
      assert conn.host == "www.googleapis.com"
      assert conn.request_path == "/upload/gmail/v1/users/me/messages/send"
      assert get_req_header(conn, "authorization") == ["Bearer own-access"]
      assert get_req_header(conn, "content-type") == ["message/rfc822"]
      {:ok, mime, conn} = read_body(conn)
      parsed = Mail.parse(mime)
      text = Mail.get_text(parsed).body
      html = Mail.get_html(parsed).body
      expected = "https://origen.org/paciente/acceso/verificar?token=#{ctx.raw}"
      assert text =~ expected
      assert html =~ ~s(href="#{expected}")

      [_, actual] =
        Regex.run(~r{https://origen.org/paciente/acceso/verificar\?token=([^\s]+)}, text)

      assert URI.decode_www_form(actual) == ctx.raw
      assert mime =~ "gmail-public@origen.org"

      for secret <- ["own-client", "own-secret", "own-refresh", "own-access"] do
        refute mime =~ secret
      end

      accepted(conn)
    end)

    assert {:ok, %{id: "accepted"}} == Mailer.deliver(email, config)

    for host <- ["oauth2.googleapis.com", "www.googleapis.com"] do
      assert_receive {:policy, %URI{scheme: "https", host: ^host}, opts}
      assert opts[:retry] == false
      assert opts[:redirect] == false
      assert opts[:receive_timeout] == 5_000
      assert opts[:connect_options] == [timeout: 5_000]
    end

    assert Map.new(Application.get_all_env(:origen)) == snapshot
    assert Application.fetch_env!(:origen, Mailer)[:adapter] == Swoosh.Adapters.Test
    assert Application.fetch_env!(:origen, Origen.Mailer)[:adapter] == Swoosh.Adapters.Test
    assert {:ok, %{}} == Mailer.deliver(ctx.email)
    assert_receive {:email, original}
    assert original == ctx.email
    assert {:ok, %{}} == Origen.Mailer.deliver(ctx.email)
    assert_receive {:email, shared}
    assert shared == ctx.email
  end

  # S11/S12: expiry/malformed/invalid_grant errors must stop before the send phase.
  test "invalid grant, expired or malformed refresh never sends or leaks", ctx do
    valid = %{access_token: "own-access", token_type: "Bearer", expires_in: 60}

    responses =
      [{400, %{error: "invalid_grant", error_description: "own-secret own-refresh"}}] ++
        Enum.map([0, -1, "60", nil, 0.5], &{200, Map.put(valid, :expires_in, &1)}) ++
        Enum.map(["", "bad\r\nheader", "á"], &{200, Map.put(valid, :access_token, &1)}) ++
        [{200, Map.delete(valid, :expires_in)}, {200, Map.put(valid, :token_type, "Basic")}]

    log =
      capture_log(fn ->
        for {status, body} <- responses do
          Req.Test.expect(__MODULE__, fn conn ->
            assert conn.host == "oauth2.googleapis.com"
            conn |> put_status(status) |> Req.Test.json(body)
          end)

          assert Mailer.deliver(ctx.email, ctx.config) == {:error, :oauth_refresh_failed}
          Req.Test.verify!(__MODULE__)
        end

        Req.Test.expect(__MODULE__, &Req.Test.transport_error(&1, :timeout))
        assert Mailer.deliver(ctx.email, ctx.config) == {:error, :oauth_refresh_failed}
        Req.Test.verify!(__MODULE__)
      end)

    for private <- ["own-secret", "own-refresh", "own-access", ctx.raw, "gmail-public@origen.org"] do
      refute log =~ private
    end
  end

  # S11/S12: public failures must not return decoded Google bodies or transport detail.
  test "malformed send acceptance, provider rejection and transport failure are opaque", ctx do
    log =
      capture_log(fn ->
        for response <- [:malformed, :rejected, :timeout] do
          Req.Test.expect(__MODULE__, &token/1)

          Req.Test.expect(__MODULE__, fn conn ->
            case response do
              :malformed ->
                Req.Test.json(conn, %{id: "", threadId: "thread", labelIds: []})

              :rejected ->
                conn
                |> put_status(403)
                |> Req.Test.json(%{
                  error: %{code: 403, message: "own-refresh", errors: [%{message: ctx.raw}]}
                })

              :timeout ->
                Req.Test.transport_error(conn, :timeout)
            end
          end)

          assert Mailer.deliver(ctx.email, ctx.config) == {:error, :gmail_delivery_failed}
          Req.Test.verify!(__MODULE__)
        end
      end)

    for private <- ["own-secret", "own-refresh", "own-access", ctx.raw] do
      refute log =~ private
    end
  end

  # S11: no cache or implicit resend, including consecutive deliveries through Swoosh.
  test "each separate delivery refreshes once and only returns accepted id", ctx do
    for _ <- 1..2 do
      Req.Test.expect(__MODULE__, &token/1)
      Req.Test.expect(__MODULE__, &accepted/1)
      assert Mailer.deliver(ctx.email, ctx.config) == {:ok, %{id: "accepted"}}
      Req.Test.verify!(__MODULE__)
    end
  end

  # S11/S12: runtime validation without boot, live credentials or application-config mutation.
  test "public validation and production config errors are sanitized; dev and test remain offline",
       ctx do
    for field <- [:client_id, :client_secret, :refresh_token] do
      assert_raise ArgumentError, "patient Gmail OAuth credentials are required", fn ->
        Mailer.deliver(ctx.email, Keyword.put(ctx.config, field, " "))
      end
    end

    vars =
      ~w(DATABASE_URL SECRET_KEY_BASE PHX_HOST RENDER_EXTERNAL_HOSTNAME ORIGEN_PATIENT_GMAIL_CLIENT_ID ORIGEN_PATIENT_GMAIL_CLIENT_SECRET ORIGEN_PATIENT_GMAIL_REFRESH_TOKEN ORIGEN_PATIENT_EMAIL_FROM ORIGEN_ACADEMIC_PATIENT_ACCESS_ENABLED)

    previous = Map.new(vars, &{&1, System.get_env(&1)})

    on_exit(fn ->
      Enum.each(previous, fn {key, value} ->
        if value, do: System.put_env(key, value), else: System.delete_env(key)
      end)
    end)

    System.put_env(%{
      "DATABASE_URL" => "ecto://fake:fake@localhost/unused",
      "SECRET_KEY_BASE" => String.duplicate("k", 64),
      "PHX_HOST" => "origen.org",
      "ORIGEN_PATIENT_EMAIL_FROM" => "sender@origen.org",
      "ORIGEN_PATIENT_GMAIL_CLIENT_ID" => "own-client",
      "ORIGEN_PATIENT_GMAIL_CLIENT_SECRET" => "own-secret",
      "ORIGEN_PATIENT_GMAIL_REFRESH_TOKEN" => "own-refresh"
    })

    for academic <- ["false", "true"] do
      System.put_env("ORIGEN_ACADEMIC_PATIENT_ACCESS_ENABLED", academic)
      cfg = Config.Reader.read!("config/runtime.exs", env: :prod)[:origen]
      assert cfg[Mailer][:adapter] == GmailAdapter
      assert cfg[Mailer][:refresh_token] == "own-refresh"
      refute Keyword.has_key?(cfg, Origen.Mailer)
    end

    for key <-
          ~w(ORIGEN_PATIENT_GMAIL_CLIENT_ID ORIGEN_PATIENT_GMAIL_CLIENT_SECRET ORIGEN_PATIENT_GMAIL_REFRESH_TOKEN) do
      value = System.fetch_env!(key)
      System.put_env(key, " ")

      assert_raise RuntimeError, "#{key} is required for patient email delivery", fn ->
        Config.Reader.read!("config/runtime.exs", env: :prod)
      end

      System.put_env(key, value)
    end

    for env <- [:dev, :test] do
      cfg = Config.Reader.read!("config/runtime.exs", env: env)[:origen]
      refute Keyword.has_key?(cfg, Mailer)
      refute Keyword.has_key?(cfg, Origen.Mailer)
    end
  end
end
