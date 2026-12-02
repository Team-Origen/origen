defmodule OrigenWeb.OperationalHistoryLiveTest do
  use OrigenWeb.LiveViewCase, async: false

  alias Origen.TestSupport.AppointmentLifecycleFixtures, as: Fixtures

  setup do
    fixture = Fixtures.create!()
    professional = Fixtures.professional_principal(fixture)
    secretary = Fixtures.secretary_principal(fixture)
    administrator = Fixtures.admin_principal(fixture)

    %{
      fixture: fixture,
      professional: professional,
      secretary: secretary,
      administrator: administrator
    }
  end

  test "professional history is a separate private route with detail-only actions", %{
    fixture: fixture,
    professional: professional
  } do
    own = Fixtures.appointment!(fixture, status: "confirmed", start_time: upcoming_start())

    foreign =
      Fixtures.appointment!(fixture,
        professional_account_id: fixture.other_professional_id,
        patient_profile_id: fixture.other_patient_id,
        status: "confirmed",
        start_time: DateTime.add(own.start_time, 3600, :second)
      )

    {:ok, view, html} = live(internal_conn(professional), "/profesional/agenda/historial")

    assert html =~ "Historial operativo"
    assert has_element?(view, "#professional-history-appointment-#{own.id}")
    refute has_element?(view, "#professional-history-appointment-#{foreign.id}")
    assert has_element?(view, "#history-view-turn-#{own.id}", "Ver turno")

    refute has_element?(
             view,
             "#professional-history-appointment-#{own.id} [phx-click='open_cancellation']"
           )

    refute has_element?(
             view,
             "#professional-history-appointment-#{own.id} [phx-click='record_attendance']"
           )

    view |> element("#history-view-turn-#{own.id}") |> render_click()
    assert has_element?(view, "#turn-detail[role='dialog']", "Detalle del turno")
  end

  test "secretary history keeps centre scope and name fallback", %{
    fixture: fixture,
    secretary: secretary
  } do
    own = Fixtures.appointment!(fixture, status: "confirmed", start_time: upcoming_start())

    other =
      Fixtures.appointment!(fixture,
        professional_account_id: fixture.other_professional_id,
        patient_profile_id: fixture.other_patient_id,
        status: "attended",
        start_time: DateTime.add(own.start_time, 3600, :second)
      )

    {:ok, view, html} = live(internal_conn(secretary), "/secretaria/agenda/historial")

    assert html =~ "Historial operativo del centro"
    assert has_element?(view, "#secretary-history-appointment-#{own.id}-wrapper")
    assert has_element?(view, "#secretary-history-appointment-#{other.id}-wrapper")
    assert has_element?(view, "#history-view-turn-#{other.id}", "Ver turno")
    assert html =~ "Paciente no identificado"

    view |> element("#history-view-turn-#{other.id}") |> render_click()
    assert has_element?(view, "#turn-detail", "Detalle del turno")
  end

  test "history routes reject unauthenticated and wrong-role deep links", %{
    conn: conn,
    professional: professional,
    secretary: secretary,
    administrator: administrator
  } do
    assert get(conn, "/profesional/agenda/historial").status == 401
    assert get(internal_conn(secretary), "/profesional/agenda/historial").status == 403
    assert get(internal_conn(administrator), "/profesional/agenda/historial").status == 403

    assert {:error, {:redirect, %{to: "/"}}} =
             live(conn, "/secretaria/agenda/historial")

    assert {:error, {:redirect, %{to: "/"}}} =
             live(internal_conn(professional), "/secretaria/agenda/historial")

    assert {:error, {:redirect, %{to: "/"}}} =
             live(internal_conn(administrator), "/secretaria/agenda/historial")
  end

  test "agenda screens no longer render the moved history blocks", %{
    fixture: fixture,
    professional: professional,
    secretary: secretary
  } do
    Fixtures.appointment!(fixture, status: "confirmed", start_time: upcoming_start())

    {:ok, professional_agenda, professional_html} =
      live(internal_conn(professional), "/profesional/agenda")

    refute has_element?(professional_agenda, "#professional-appointment-history")

    refute professional_html =~
             "Consultá los estados y resultados de los turnos de tu propia agenda."

    {:ok, secretary_agenda, secretary_html} = live(internal_conn(secretary), "/secretaria/agenda")

    refute has_element?(secretary_agenda, "#secretary-appointment-history")
    refute secretary_html =~ "Estados, origen y motivo de todas las agendas autorizadas."
  end

  test "role navigation exposes only the authorized history destination", %{
    professional: professional,
    secretary: secretary,
    administrator: administrator
  } do
    {:ok, professional_view, _} =
      live(internal_conn(professional), "/profesional/agenda/historial")

    assert has_element?(
             professional_view,
             "#nav-history[href='/profesional/agenda/historial'][aria-current='page']",
             "Historial"
           )

    refute has_element?(professional_view, "#nav-history[href='/secretaria/agenda/historial']")

    {:ok, secretary_view, _} = live(internal_conn(secretary), "/secretaria/agenda/historial")

    assert has_element?(
             secretary_view,
             "#nav-history[href='/secretaria/agenda/historial'][aria-current='page']",
             "Historial"
           )

    refute has_element?(secretary_view, "#nav-history[href='/profesional/agenda/historial']")

    {:ok, administrator_view, _} = live(internal_conn(administrator), "/administrador/cuentas")
    refute has_element?(administrator_view, "#nav-history")
  end

  defp upcoming_start, do: DateTime.utc_now() |> DateTime.truncate(:second) |> DateTime.add(3600)

  defp internal_conn(principal) do
    build_conn()
    |> Phoenix.ConnTest.init_test_session(%{})
    |> Plug.Conn.put_session(:internal_session_token, principal.token)
  end
end
