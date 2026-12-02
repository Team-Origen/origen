defmodule Origen.PatientGmailIntegrationTest do
  use Origen.DataCase, async: false

  import Plug.Conn
  import ExUnit.CaptureLog
  alias Origen.{PatientAccess, Patients, Repo}
  alias Origen.PatientAccess.{GmailAdapter, Mailer}

  setup {Req.Test, :verify_on_exit!}

  test "screen-selected Gmail transport preserves opaque failures and usable single-use links" do
    keys = [
      {:origen, Mailer},
      {:swoosh, :api_client},
      {:req, :default_options},
      {:origen, :secretary_access_mailer}
    ]

    previous = Enum.map(keys, fn {app, key} -> {app, key, Application.fetch_env(app, key)} end)

    on_exit(fn ->
      Enum.each(previous, fn
        {app, key, {:ok, value}} -> Application.put_env(app, key, value)
        {app, key, :error} -> Application.delete_env(app, key)
      end)
    end)

    Application.delete_env(:origen, :secretary_access_mailer)

    Application.put_env(:origen, Mailer,
      adapter: GmailAdapter,
      client_id: "probe-client",
      client_secret: "probe-secret",
      refresh_token: "probe-refresh"
    )

    Application.put_env(:swoosh, :api_client, Swoosh.ApiClient.Req)
    Req.default_options(plug: {Req.Test, __MODULE__})
    {:ok, _} = Patients.get_or_create_profile("integration@origen.org")
    assert OrigenWeb.AccessMailer.mailer() == Mailer

    for {status, expected} <- [{200, :accepted}, {500, :failed}] do
      Req.Test.expect(__MODULE__, fn conn ->
        refute Repo.in_transaction?()
        assert conn.host == "oauth2.googleapis.com"
        Req.Test.json(conn, %{access_token: "probe-access", token_type: "Bearer", expires_in: 60})
      end)

      Req.Test.expect(__MODULE__, fn conn ->
        refute Repo.in_transaction?()
        assert conn.host == "www.googleapis.com"
        {:ok, mime, conn} = read_body(conn)
        parsed = Mail.parse(mime)
        text = Mail.get_text(parsed).body
        html = Mail.get_html(parsed).body
        [_, token] = Regex.run(~r/token=([^\s]+)/, text)
        expected_url = OrigenWeb.Endpoint.url() <> "/paciente/acceso/verificar?token=" <> token
        assert text =~ expected_url
        assert html =~ expected_url
        send(self(), {:issued_token, token})

        if status == 200 do
          Req.Test.json(conn, %{id: "probe-id", threadId: "probe-thread", labelIds: ["SENT"]})
        else
          conn
          |> put_status(500)
          |> Req.Test.json(%{
            error: %{code: 500, message: "probe-secret probe-refresh", errors: []}
          })
        end
      end)

      log =
        capture_log(fn ->
          assert {:ok, %{delivery: ^expected, transient_url: nil}} =
                   PatientAccess.request_magic_link_details("integration@origen.org",
                     mailer: OrigenWeb.AccessMailer.mailer()
                   )
        end)

      assert_receive {:issued_token, token}

      for private <- [
            token,
            "probe-secret",
            "probe-refresh",
            "probe-access",
            "integration@origen.org"
          ] do
        refute log =~ private
      end

      if status == 500, do: assert(log =~ "patient_magic_link_delivery_failed")
      Req.Test.verify!(__MODULE__)

      # Rejected requests must not dispatch or invalidate this previously usable link.
      for invalid <- [nil, "", "not-an-email", "unknown@origen.org"] do
        assert {:ok, %{delivery: :not_issued, transient_url: nil}} =
                 PatientAccess.request_magic_link_details(invalid,
                   mailer: OrigenWeb.AccessMailer.mailer()
                 )
      end

      assert {:ok, %{email: "integration@origen.org"}} = PatientAccess.consume_magic_link(token)
      assert {:error, :invalid_or_expired} = PatientAccess.consume_magic_link(token)
      assert PatientAccess.access_status("integration@origen.org") == :verified
      Req.Test.verify!(__MODULE__)
    end
  end
end
