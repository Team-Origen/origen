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
