defmodule OrigenWeb.SecretaryPatientRegistrationAccessTest.ErrorMailer do
  def deliver(_email), do: {:error, :smtp_unavailable}
end

defmodule OrigenWeb.SecretaryPatientRegistrationAccessTest do
  @moduledoc """
  Issue #562: Secretary registration with an optional personal access email
  sends the patient's magic link once, after the registration is saved.
  """
  use OrigenWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import Swoosh.TestAssertions

  alias Origen.PatientAccess.MagicLink
  alias Origen.Patients.{PatientProfile, Persona}
  alias Origen.Repo

  @path "/secretaria/pacientes"
  @document %{"document_type" => "dni", "document_number" => "37000333"}
  @registration %{
    "first_name" => "Lucía",
    "last_name" => "Gómez",
    "birthdate" => "1991-04-20",
    "phone" => "+5491144445555",
    "email" => "familia.gomez@example.test"
  }

  setup do
    Repo.delete_all(MagicLink)
    Repo.delete_all(PatientProfile)
    Repo.delete_all(Persona)
    :ok
  end

  defp open_registration(conn \\ secretary_conn()) do
    {:ok, view, _html} = live(conn, @path)

    view
    |> form("#persona-search-form", search: @document)
    |> render_submit()

    view
  end

  defp submit_registration(view, attrs) do
    view
    |> form("#assisted-registration-form", registration: attrs)
    |> render_submit()
  end

  defp registered_profile do
    persona = Repo.get_by!(Persona, document_type: "dni", document_number: "37000333")
    Repo.get_by!(PatientProfile, persona_id: persona.id)
  end

  test "the registration form offers a separate optional access email field" do
    view = open_registration()

    assert has_element?(view, ~s(input[name="registration[access_email]"][type="email"]))
    refute has_element?(view, ~s(input[name="registration[access_email]"][required]))
  end

  test "registering with an access email links it and sends the magic link once" do
    view = open_registration()

    html =
      submit_registration(
        view,
        Map.put(@registration, "access_email", "lucia.gomez@example.test")
      )

    assert html =~ "Persona registrada correctamente."
    assert has_element?(view, "#registration-access-outcome", "lucia.gomez@example.test")

    profile = registered_profile()
    assert profile.email == "lucia.gomez@example.test"
    assert profile.contact_email == "familia.gomez@example.test"

    assert_email_sent(fn email ->
      assert email.to == [{"", "lucia.gomez@example.test"}]
    end)

    # Replaying the confirmation never registers or sends again.
    render_submit(view, "register", %{
      "registration" =>
        @registration
        |> Map.merge(@document)
        |> Map.put("access_email", "lucia.gomez@example.test")
    })

    render(view)
    assert Repo.aggregate(Persona, :count) == 1
    assert Repo.aggregate(MagicLink, :count) == 1
    refute_email_sent()
  end

  test "registering without an access email sends nothing" do
    view = open_registration()

    html = submit_registration(view, @registration)

    assert html =~ "Persona registrada correctamente."
    refute has_element?(view, "#registration-access-outcome")
    assert registered_profile().email == nil
    assert Repo.aggregate(MagicLink, :count) == 0
    refute_email_sent()
  end

  test "an invalid access email keeps the form and creates nothing" do
    view = open_registration()

    submit_registration(view, Map.put(@registration, "access_email", "lucia@"))

    assert has_element?(view, "#assisted-registration-form")
    assert render(view) =~ "Debe ser un correo electrónico válido"
    assert Repo.aggregate(Persona, :count) == 0
    refute_email_sent()
  end

  test "an access email owned by another patient keeps the registration and explains it" do
    other = insert_patient_with_access_email!("lucia.gomez@example.test")
    view = open_registration()

    html =
      submit_registration(
        view,
        Map.put(@registration, "access_email", "lucia.gomez@example.test")
      )

    assert html =~ "Persona registrada correctamente."

    assert has_element?(
             view,
             "#registration-access-outcome",
             "ya pertenece a otro paciente"
           )

    assert registered_profile().email == nil
    assert Repo.get!(PatientProfile, other.id).email == "lucia.gomez@example.test"
    refute_email_sent()
  end

  describe "access outcome alerts" do
    @access_email "lucia.gomez@example.test"

    test "a provider failure keeps the registration and explains the link can be requested again" do
      previous = Application.fetch_env(:origen, :secretary_registration_mailer)

      Application.put_env(
        :origen,
        :secretary_registration_mailer,
        OrigenWeb.SecretaryPatientRegistrationAccessTest.ErrorMailer
      )

      on_exit(fn -> restore_env(:secretary_registration_mailer, previous) end)

      view = open_registration()
      html = submit_registration(view, Map.put(@registration, "access_email", @access_email))

      assert html =~ "Persona registrada correctamente."

      assert has_element?(
               view,
               "#registration-access-outcome",
               "El correo de acceso #{@access_email} quedó vinculado, pero no se pudo enviar el enlace."
             )

      assert registered_profile().email == @access_email
    end

    test "a link that could not be issued says nothing was sent" do
      reject_audit_event!("magic_link_issued")

      view = open_registration()
      html = submit_registration(view, Map.put(@registration, "access_email", @access_email))

      assert html =~ "Persona registrada correctamente."

      assert has_element?(
               view,
               "#registration-access-outcome",
               "El correo de acceso #{@access_email} quedó vinculado, pero no se pudo generar el enlace, así que no se envió nada."
             )

      assert Repo.aggregate(MagicLink, :count) == 0
      refute_email_sent()
    end

    test "an email that could not be linked keeps the registration and offers a retry" do
      reject_audit_event!("patient_access_email_linked")

      view = open_registration()
      html = submit_registration(view, Map.put(@registration, "access_email", @access_email))

      assert html =~ "Persona registrada correctamente."

      assert has_element?(
               view,
               "#registration-access-outcome",
               "No se pudo vincular el correo de acceso ni enviar el enlace."
             )

      assert registered_profile().email == nil
      refute_email_sent()
    end
  end

  test "a late duplicate register event after a successful registration leaves the view as it is" do
    view = open_registration()

    submit_registration(view, Map.put(@registration, "access_email", "lucia.gomez@example.test"))

    assert has_element?(view, "#patient-summary")
    assert has_element?(view, "#registration-access-outcome")
    before = render(view)

    html =
      render_submit(view, "register", %{
        "registration" =>
          @registration
          |> Map.merge(@document)
          |> Map.put("access_email", "lucia.gomez@example.test")
      })

    refute html =~ "Buscá el documento antes de registrar la persona."
    assert has_element?(view, "#patient-summary")
    assert has_element?(view, "#registration-access-outcome", "lucia.gomez@example.test")
    assert render(view) == before
    assert Repo.aggregate(Persona, :count) == 1
  end

  test "a late duplicate register event after starting assisted booking keeps the view" do
    view = open_registration()
    submit_registration(view, @registration)

    view |> element("#start-assisted-booking") |> render_click()
    before = render(view)

    html =
      render_submit(view, "register", %{
        "registration" => Map.merge(@registration, @document)
      })

    refute html =~ "Buscá el documento antes de registrar la persona."
    assert has_element?(view, "#patient-summary")
    assert render(view) == before
    assert Repo.aggregate(Persona, :count) == 1
  end

  test "a late validate_registration event after a successful registration keeps the view" do
    view = open_registration()
    submit_registration(view, Map.put(@registration, "access_email", "lucia.gomez@example.test"))
    before = render(view)

    render_change(view, "validate_registration", %{
      "registration" => Map.merge(@registration, @document)
    })

    assert has_element?(view, "#patient-summary")
    assert has_element?(view, "#registration-access-outcome", "lucia.gomez@example.test")
    assert render(view) == before
  end

  defp restore_env(key, {:ok, value}), do: Application.put_env(:origen, key, value)
  defp restore_env(key, :error), do: Application.delete_env(:origen, key)

  defp reject_audit_event!(event) do
    Repo.query!("""
    CREATE OR REPLACE FUNCTION pg_temp.reject_secretary_access_audit() RETURNS trigger
    LANGUAGE plpgsql AS $$
    BEGIN
      IF NEW.event = '#{event}' THEN
        RAISE EXCEPTION 'audit unavailable' USING ERRCODE = '55000';
      END IF;
      RETURN NEW;
    END $$
    """)

    Repo.query!("""
    CREATE TRIGGER reject_secretary_access_audit BEFORE INSERT ON audit_events
    FOR EACH ROW EXECUTE FUNCTION pg_temp.reject_secretary_access_audit()
    """)
  end

  defp insert_patient_with_access_email!(email) do
    persona =
      Repo.insert!(%Persona{
        first_name: "Otra",
        last_name: "Persona",
        document_type: "dni",
        document_number: "30999888",
        birthdate: ~D[1980-01-01]
      })

    Repo.insert!(%PatientProfile{
      persona_id: persona.id,
      email: email,
      phone: "+5491100000000",
      state: "completed"
    })
  end

  defp secretary_conn do
    build_conn()
    |> log_in_internal_account(insert_active_internal_account!(:secretary))
  end

  defp insert_active_internal_account!(role) do
    %{rows: [[account_id]]} =
      Repo.query!(
        """
        INSERT INTO internal_accounts
          (role, state, password_hash, totp_secret, activated_at)
        VALUES
          ($1, 'active', 'argon2_hash_dummy', decode('0102030405', 'hex'), NOW())
        RETURNING id
        """,
        [Atom.to_string(role)]
      )

    %{id: account_id, role: role, state: :active}
  end
end
