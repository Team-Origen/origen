defmodule OrigenWeb.PatientManagementLiveTest do
  use OrigenWeb.LiveViewCase, async: false

  import Swoosh.TestAssertions

  alias Origen.Patients
  alias Origen.Patients.PatientProfile
  alias Origen.Repo
  alias Origen.TestSupport.AppointmentLifecycleIntegrationHelpers, as: Fixtures

  test "professional patient list is guarded and has a destination", %{conn: _conn} do
    fixture = Fixtures.context!()
    insert_professional_relationship!(fixture.professional.id, fixture.patient.profile.id)

    {:ok, view, html} = live(internal_conn(fixture.professional.token), "/profesional/pacientes")

    assert html =~ "Pacientes"
    assert has_element?(view, "#role-navigation[data-role='professional']")
    assert has_element?(view, "#nav-patients[href='/profesional/pacientes']", "Pacientes")
    assert has_element?(view, "#patient-management-list")
    assert has_element?(view, "#patient-management-table", fixture.patient.persona.first_name)
    assert has_element?(view, "#patient-management-table", fixture.patient.persona.last_name)

    assert has_element?(
             view,
             "#patient-management-table",
             fixture.patient.persona.document_number
           )
  end

  test "professional detail renders only the persisted related patient", %{conn: _conn} do
    fixture = Fixtures.context!()
    insert_professional_relationship!(fixture.professional.id, fixture.patient.profile.id)

    {:ok, view, html} =
      live(
        internal_conn(fixture.professional.token),
        "/profesional/pacientes/#{fixture.patient.profile.id}"
      )

    assert html =~ "Detalle del paciente"
    assert has_element?(view, "#patient-detail-name", fixture.patient.persona.first_name)
    assert has_element?(view, "#patient-detail-document", fixture.patient.persona.document_number)
    assert has_element?(view, "#patient-detail-phone", fixture.patient.profile.phone)
    refute html =~ "birthdate"
  end

  test "secretary detail renders the common authorized projection", %{conn: _conn} do
    fixture = Fixtures.context!()

    {:ok, view, html} =
      live(
        internal_conn(fixture.secretary.token),
        "/secretaria/pacientes/#{fixture.patient.profile.id}"
      )

    assert html =~ "Detalle del paciente"
    assert has_element?(view, "#patient-detail-name", fixture.patient.persona.first_name)
    assert has_element?(view, "#patient-detail-document", fixture.patient.persona.document_number)
    assert has_element?(view, "#patient-detail-phone", fixture.patient.profile.phone)
    assert has_element?(view, "#patient-detail-access-status")

    assert html =~ "Acceso verificado" or html =~ "Pendiente de verificación" or
             html =~ "Sin acceso"

    refute html =~ "birthdate"
  end

  test "secretary detail reuses access maintenance form and never trusts event target", %{
    conn: _conn
  } do
    fixture = Fixtures.context!()

    {:ok, %{persona: persona, profile: profile}} =
      Patients.register_absent_patient(
        %{
          first_name: "Lucía",
          last_name: "Vázquez",
          document_type: "dni",
          document_number: "39111222",
          birthdate: ~D[1994-08-12],
          phone: "+5491166667777",
          email: nil
        },
        fixture.secretary.id
      )

    {:ok, view, _html} =
      live(internal_conn(fixture.secretary.token), "/secretaria/pacientes/#{profile.id}")

    assert has_element?(view, "#btn-open-link-access", "Vincular correo de acceso")

    view |> element("#btn-open-link-access") |> render_click()
    assert has_element?(view, "#link-access-form")

    view
    |> form("#link-access-form", access: %{"email" => "lucia@example.test"})
    |> render_submit()

    assert has_element?(view, "#patient-detail-email", "lucia@example.test")
    assert has_element?(view, "#patient-detail-access-status", "Pendiente de verificación")
    refute has_element?(view, "#link-access-form")
    assert persona.document_number == "39111222"
    assert_email_sent(fn email -> email.to == [{"", "lucia@example.test"}] end)
  end

  test "detail link keeps validation and duplicate rejection behavior", %{conn: _conn} do
    fixture = Fixtures.context!()

    {:ok, %{profile: profile}} =
      Patients.register_absent_patient(absent_attrs(), fixture.secretary.id)

    {:ok, %{profile: occupied_profile}} =
      Patients.register_absent_patient(
        Map.merge(absent_attrs(), %{document_number: "40222333", first_name: "Ocupado"}),
        fixture.secretary.id
      )

    {:ok, _} =
      Patients.link_patient_access_email(
        occupied_profile,
        "occupied-detail@example.test",
        fixture.secretary.id
      )

    assert_email_sent(fn email -> email.to == [{"", "occupied-detail@example.test"}] end)

    {:ok, view, _html} =
      live(internal_conn(fixture.secretary.token), "/secretaria/pacientes/#{profile.id}")

    view |> element("#btn-open-link-access") |> render_click()

    html =
      view
      |> form("#link-access-form", access: %{"email" => "invalid"})
      |> render_change()

    assert html =~ "Debe ser un correo electrónico válido"

    view
    |> form("#link-access-form", access: %{"email" => "occupied-detail@example.test"})
    |> render_submit()

    assert has_element?(view, "#link-access-error", "ya está registrado")
    assert Repo.get!(PatientProfile, profile.id).email == nil
  end

  test "forged submit on the Professional list does not dereference or mutate a target", %{
    conn: _conn
  } do
    fixture = Fixtures.context!()
    insert_professional_relationship!(fixture.professional.id, fixture.patient.profile.id)

    {:ok, view, _html} = live(internal_conn(fixture.professional.token), "/profesional/pacientes")

    render_click(view, "submit_link_access", %{"access" => %{"email" => "forged@example.test"}})

    assert Repo.get!(PatientProfile, fixture.patient.profile.id).email ==
             fixture.patient.profile.email

    refute_email_sent()
  end

  test "canceled link drawer ignores a later forged submit", %{conn: _conn} do
    fixture = Fixtures.context!()

    {:ok, %{profile: profile}} =
      Patients.register_absent_patient(absent_attrs(), fixture.secretary.id)

    {:ok, view, _html} =
      live(internal_conn(fixture.secretary.token), "/secretaria/pacientes/#{profile.id}")

    view |> element("#btn-open-link-access") |> render_click()
    view |> element("#cancel-link-access") |> render_click()

    render_click(view, "submit_link_access", %{"access" => %{"email" => "forged@example.test"}})

    assert Repo.get!(PatientProfile, profile.id).email == nil
    refute_email_sent()
  end

  test "professional detail nondiscloses foreign and unknown patients", %{conn: _conn} do
    fixture = Fixtures.context!()
    insert_professional_relationship!(fixture.professional.id, fixture.patient.profile.id)

    for patient_id <- [fixture.other_patient.profile.id, 9_999_999_999] do
      assert {:error, {:redirect, %{to: "/"}}} =
               live(
                 internal_conn(fixture.professional.token),
                 "/profesional/pacientes/#{patient_id}"
               )
    end
  end

  test "revoked session cannot open access maintenance from an already open detail", %{
    conn: _conn
  } do
    fixture = Fixtures.context!()

    {:ok, %{profile: profile}} =
      Patients.register_absent_patient(absent_attrs(), fixture.secretary.id)

    {:ok, view, _html} =
      live(internal_conn(fixture.secretary.token), "/secretaria/pacientes/#{profile.id}")

    Repo.query!(
      "UPDATE internal_account_sessions SET revoked_at = clock_timestamp() WHERE id = $1",
      [
        fixture.secretary.session.session_id
      ]
    )

    view |> element("#btn-open-link-access") |> render_click()
    assert_redirect(view, "/")
    assert Repo.get!(PatientProfile, profile.id).email == nil
  end

  test "Professional can replace access email through the authorized detail", %{conn: _conn} do
    fixture = Fixtures.context!()
    insert_professional_relationship!(fixture.professional.id, fixture.patient.profile.id)

    {:ok, view, _html} =
      live(
        internal_conn(fixture.professional.token),
        "/profesional/pacientes/#{fixture.patient.profile.id}"
      )

    view |> element("#btn-open-replace-access") |> render_click()

    view
    |> form("#replace-access-form",
      access: %{
        "new_email" => "new-professional@example.test",
        "reason" => "Solicitud presencial de cambio de casilla"
      }
    )
    |> render_submit()

    assert has_element?(view, "#access-feedback", "Correo de acceso reemplazado exitosamente")
    assert has_element?(view, "#patient-detail-email", "new-professional@example.test")
    assert Repo.get!(PatientProfile, fixture.patient.profile.id).sessions_invalidated_at
    assert_email_sent(fn email -> email.to == [{"", "new-professional@example.test"}] end)
  end

  test "detail replacement preserves validation and duplicate rejection behavior", %{conn: _conn} do
    fixture = Fixtures.context!()
    insert_professional_relationship!(fixture.professional.id, fixture.patient.profile.id)

    current_email = fixture.patient.profile.email

    {:ok, %{profile: duplicate_profile}} =
      Patients.register_absent_patient(
        Map.merge(absent_attrs(), %{document_number: "40222333", first_name: "Duplicado"}),
        fixture.secretary.id
      )

    {:ok, _} =
      Patients.link_patient_access_email(
        duplicate_profile,
        "duplicate-detail@example.test",
        fixture.secretary.id
      )

    assert_email_sent(fn email -> email.to == [{"", "duplicate-detail@example.test"}] end)

    {:ok, view, _html} =
      live(
        internal_conn(fixture.professional.token),
        "/profesional/pacientes/#{fixture.patient.profile.id}"
      )

    view |> element("#btn-open-replace-access") |> render_click()

    view
    |> form("#replace-access-form",
      access: %{"new_email" => current_email, "reason" => "Motivo"}
    )
    |> render_submit()

    assert has_element?(view, "#replace-access-error", "no puede ser igual")

    view
    |> form("#replace-access-form",
      access: %{"new_email" => "duplicate-detail@example.test", "reason" => "Motivo"}
    )
    |> render_submit()

    assert has_element?(view, "#replace-access-error", "ya está registrado")

    view
    |> form("#replace-access-form",
      access: %{"new_email" => "valid-detail@example.test", "reason" => "   "}
    )
    |> render_submit()

    assert has_element?(view, "#replace-access-form", "Este campo es obligatorio")
  end

  test "Secretary detail preserves the academic transient copy/open fallback without exposing it to Professional",
       %{conn: _conn} do
    previous = Application.get_env(:origen, :academic_patient_access)

    on_exit(fn -> Application.put_env(:origen, :academic_patient_access, previous) end)

    Application.put_env(:origen, :academic_patient_access,
      enabled: true,
      isolated_fictional_data_confirmed: true,
      public_origin: "https://evaluation.example.test"
    )

    fixture = Fixtures.context!()

    {:ok, %{profile: profile}} =
      Patients.register_absent_patient(absent_attrs(), fixture.secretary.id)

    {:ok, secretary_view, _html} =
      live(internal_conn(fixture.secretary.token), "/secretaria/pacientes/#{profile.id}")

    secretary_view |> element("#btn-open-link-access") |> render_click()

    secretary_view
    |> form("#link-access-form", access: %{"email" => "academic-detail@example.test"})
    |> render_submit()

    assert has_element?(secretary_view, "#secretary-academic-access-url[readonly]")
    assert has_element?(secretary_view, "#copy-secretary-academic-access", "Copiar enlace")
    assert has_element?(secretary_view, "#secretary-academic-link", "Abrir acceso")

    insert_professional_relationship!(fixture.professional.id, profile.id)

    {:ok, professional_view, _html} =
      live(internal_conn(fixture.professional.token), "/profesional/pacientes/#{profile.id}")

    refute has_element?(professional_view, "#secretary-academic-access")
  end

  test "detail routes reject anonymous and wrong-role deep links without disclosure", %{
    conn: _conn
  } do
    fixture = Fixtures.context!()

    assert {:error, {:redirect, %{to: "/"}}} =
             live(build_conn(), "/secretaria/pacientes/#{fixture.patient.profile.id}")

    assert {:error, {:redirect, %{to: "/"}}} =
             live(
               internal_conn(fixture.administrator.token),
               "/secretaria/pacientes/#{fixture.patient.profile.id}"
             )

    assert get(
             internal_conn(fixture.secretary.token),
             "/profesional/pacientes/#{fixture.patient.profile.id}"
           ).status == 403
  end

  defp absent_attrs do
    %{
      first_name: "Lucía",
      last_name: "Vázquez",
      document_type: "dni",
      document_number: "39111222",
      birthdate: ~D[1994-08-12],
      phone: "+5491166667777",
      email: nil
    }
  end

  defp insert_professional_relationship!(professional_id, patient_profile_id) do
    Repo.query!(
      """
      INSERT INTO professional_patient_relationships
        (professional_account_id, patient_profile_id)
      VALUES ($1, $2)
      """,
      [professional_id, patient_profile_id]
    )
  end

  defp internal_conn(token) do
    build_conn()
    |> Phoenix.ConnTest.init_test_session(%{})
    |> Plug.Conn.put_session(:internal_session_token, token)
  end
end
