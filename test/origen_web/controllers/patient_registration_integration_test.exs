defmodule OrigenWeb.PatientRegistrationIntegrationTest do
  use OrigenWeb.ConnCase, async: false

  import Ecto.Query
  import Phoenix.LiveViewTest

  alias Origen.{Patients, Repo}
  alias Origen.Booking.Authorization
  alias Origen.PatientRegistration.RegistrationRequest
  alias Origen.Patients.{PatientProfile, Persona}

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

  test "the public form sends a one-use link to the mailbox and reaches booking after verification",
       %{conn: conn} do
    form = get(conn, ~p"/paciente/registro")
    assert html_response(form, 200) =~ "Registro de pacientes"
    assert html_response(form, 200) =~ "_csrf_token"
    document = form |> html_response(200) |> LazyHTML.from_document()
    options = LazyHTML.query(document, ~s(select[name="registration[gender]"][required] option))

    assert LazyHTML.attribute(options, "value") ==
             ["", "femenino", "masculino", "otro", "prefiero_no_decir"]

    portal = get(build_conn(), ~p"/paciente/acceso")
    document = portal |> html_response(200) |> LazyHTML.from_document()

    register_link =
      LazyHTML.query(document, ~s(a#patient-registration-link[href="/paciente/registro"]))

    staff_link = LazyHTML.query(document, ~s(a#staff-access-link[href="/login"]))

    assert String.trim(LazyHTML.text(register_link)) == "Registrarme como paciente"
    assert LazyHTML.attribute(register_link, "class") == LazyHTML.attribute(staff_link, "class")

    submitted = submit(conn, @attrs)
    assert html_response(submitted, 200) =~ "Revisá tu correo"
    assert get_session(submitted, :patient_email) == nil
    assert Repo.aggregate(PatientProfile, :count) == 0

    assert_receive {:email, message}
    assert message.to == [{"", @email}]
    token = token_from(message)
    assert message.html_body =~ "Verificar mi correo"
    assert message.html_body =~ "hacer clic aquí"

    assert [["href=" <> _, url], ["href=" <> _, url]] =
             Regex.scan(~r/href="([^"]+)"/, message.html_body)

    assert URI.decode_query(URI.parse(url).query) == %{"token" => token}

    assert %RegistrationRequest{token_digest: digest, consumed_at: nil} =
             Repo.one!(RegistrationRequest)

    assert digest == :crypto.hash(:sha256, token)
    refute html_response(submitted, 200) =~ token

    authenticated = get(recycle(submitted), verify_path(token))
    assert redirected_to(authenticated) == ~p"/paciente/turnos/crear"
    assert get_session(authenticated, :patient_email) == @email
    assert is_binary(get_session(authenticated, :patient_authenticated_at))
    assert authenticated.private[:plug_session_info] == :renew
    assert {:ok, _view, _html} = live(authenticated, ~p"/paciente/turnos/crear")

    assert %PatientProfile{email_verified_at: %DateTime{}, phone_verified: false} =
             profile = Repo.one!(PatientProfile)

    %{rows: [[professional_id]]} =
      Repo.query!("""
      INSERT INTO internal_accounts (role, state, password_hash, totp_secret, activated_at)
      VALUES ('professional', 'active', 'test-hash', decode('0102030405', 'hex'), NOW())
      RETURNING id
      """)

    reservation = %{
      actor: %{role: :patient, id: profile.id},
      patient_id: profile.id,
      professional_id: professional_id
    }

    assert {:error, :telefono_no_verificado} = Authorization.authorize_reservation(reservation)
    assert {:ok, _} = Patients.request_phone_verification(profile, profile.phone, code: "123456")
    assert {:ok, _} = Patients.verify_phone_code(profile, "123456")
    assert {:ok, _} = Authorization.authorize_reservation(reservation)

    assert Repo.aggregate(Persona, :count) == 1
    assert Repo.aggregate(PatientProfile, :count) == 1

    assert [%{actor_ref: nil, entity_ref: ref}] =
             Repo.all(
               from a in "audit_events",
                 where: a.event == "patient_registration_verified",
                 select: %{actor_ref: a.actor_ref, entity_ref: a.entity_ref}
             )

    assert {:ok, _uuid} = Ecto.UUID.cast(ref)
    assert_invalid_without_session(token)
  end

  defp submit(conn, attrs), do: post(conn, ~p"/paciente/registro", %{"registration" => attrs})
  defp verify_path(token), do: ~p"/paciente/registro/verificar?token=#{token}"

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
