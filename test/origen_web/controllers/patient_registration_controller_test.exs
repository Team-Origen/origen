defmodule OrigenWeb.PatientRegistrationControllerTest do
  use OrigenWeb.ConnCase, async: false

  import Ecto.Query

  alias Origen.{PatientRegistration, Repo}
  alias Origen.PatientAccess.Mailer
  alias Origen.PatientRegistration.RegistrationRequest
  alias Origen.Patients.PatientProfile

  @email "patient-registration@example.test"
  @attrs %{
    "email" => @email,
    "first_name" => "Paciente",
    "last_name" => "Prueba",
    "document_type" => "dni",
    "document_number" => "90000001",
    "birthdate" => "1990-01-01",
    "gender" => "prefiero_no_decir",
    "phone" => "+5491100000000"
  }

  defmodule FailingAdapter do
    use Swoosh.Adapter
    def deliver(_email, _config), do: {:error, :unavailable}
  end

  test "POST enforces CSRF protection", %{conn: conn} do
    conn = conn |> init_test_session(%{}) |> put_private(:plug_skip_csrf_protection, false)

    assert_raise Plug.CSRFProtection.InvalidCSRFTokenError, fn -> submit(conn, @attrs) end
    assert Repo.aggregate(RegistrationRequest, :count) == 0
  end

  test "responses match for new accounts, existing email or document, failed mail and throttling" do
    base = submit(build_conn(), @attrs)
    assert_receive {:email, initial}
    assert {:ok, {:created, _}} = PatientRegistration.verify(token_from(initial))

    same_email = submit(build_conn(), %{@attrs | "document_number" => "90000002"})
    assert_receive {:email, same_email_message}
    assert_invalid_without_session(token_from(same_email_message))

    same_doc = submit(build_conn(), %{@attrs | "email" => "other@example.test"})
    assert_receive {:email, same_doc_message}
    assert_invalid_without_session(token_from(same_doc_message))

    config = Application.fetch_env!(:origen, Mailer)
    Application.put_env(:origen, Mailer, Keyword.put(config, :adapter, FailingAdapter))
    on_exit(fn -> Application.put_env(:origen, Mailer, config) end)

    failed = submit(build_conn(), %{@attrs | "document_number" => "90000003"})
    limited = submit(build_conn(), @attrs)

    for submitted <- [same_email, same_doc, failed, limited] do
      assert response_without_csrf(submitted) == response_without_csrf(base)
      assert submitted.assigns.flash == base.assigns.flash
      refute html_response(submitted, 200) =~ @email
      refute html_response(submitted, 200) =~ @attrs["document_number"]
    end

    assert Repo.aggregate(RegistrationRequest, :count) == 4

    assert Repo.aggregate(from(r in RegistrationRequest, where: is_nil(r.consumed_at)), :count) ==
             1

    assert Repo.aggregate(PatientProfile, :count) == 1
  end

  test "invalid, expired and superseded links never establish a patient session" do
    opts = [rate_limit_satisfied: true, now: DateTime.add(DateTime.utc_now(), -901, :second)]
    {:ok, %{token: expired}} = PatientRegistration.request(@attrs, opts)
    assert_invalid_without_session(expired)
    assert_invalid_without_session(String.duplicate("x", 43))

    opts = [rate_limit_satisfied: true]
    {:ok, %{token: previous}} = PatientRegistration.request(@attrs, opts)
    {:ok, _pending} = PatientRegistration.request(@attrs, opts)
    assert_invalid_without_session(previous)
  end

  defp submit(conn, attrs), do: post(conn, ~p"/paciente/registro", %{"registration" => attrs})
  defp verify_path(token), do: ~p"/paciente/registro/verificar?token=#{token}"

  defp response_without_csrf(conn) do
    html_response(conn, 200)
    |> String.replace(
      ~r/name="csrf-token" content="[^"]+"/,
      ~s(name="csrf-token" content="masked")
    )
  end

  defp token_from(message) do
    [_, token] =
      Regex.run(~r{/paciente/registro/verificar\?token=([A-Za-z0-9_-]+)}, message.text_body)

    token
  end

  defp assert_invalid_without_session(token) do
    conn = get(build_conn(), verify_path(token))
    assert html_response(conn, 200) =~ "Enlace no disponible"
    refute html_response(conn, 200) =~ token
    assert get_session(conn, :patient_email) == nil
    assert get_session(conn, :patient_authenticated_at) == nil
  end
end
