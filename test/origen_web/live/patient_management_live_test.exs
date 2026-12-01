defmodule OrigenWeb.PatientManagementLiveTest do
  use OrigenWeb.LiveViewCase, async: false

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
