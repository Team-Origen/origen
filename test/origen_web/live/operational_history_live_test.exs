defmodule OrigenWeb.OperationalHistoryLiveTest do
  use OrigenWeb.LiveViewCase, async: false

  alias Origen.TestSupport.AppointmentLifecycleFixtures, as: Fixtures

  setup do
    fixture = Fixtures.create!()
    secretary = Fixtures.secretary_principal(fixture)
    %{fixture: fixture, secretary: secretary}
  end

  test "secretary history keeps centre scope and opens turn detail", %{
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

    assert has_element?(
             view,
             "#nav-history[href='/secretaria/agenda/historial'][aria-current='page']",
             "Historial"
           )

    assert has_element?(view, "#secretary-history-appointment-#{own.id}-wrapper")
    assert has_element?(view, "#secretary-history-appointment-#{other.id}-wrapper")
    assert has_element?(view, "#history-view-turn-#{other.id}", "Ver turno")

    view |> element("#history-view-turn-#{other.id}") |> render_click()
    assert has_element?(view, "#turn-detail", "Detalle del turno")
  end

  test "secretary history is not projected through the agenda date", %{
    fixture: fixture,
    secretary: secretary
  } do
    timezone = Application.fetch_env!(:origen, :organization_timezone)
    today = DateTime.now!(timezone) |> DateTime.to_date()
    today_start = DateTime.new!(today, ~T[09:00:00], timezone) |> DateTime.shift_zone!("Etc/UTC")
    prior_start = DateTime.add(today_start, -86400, :second)

    today_appointment = Fixtures.appointment!(fixture, start_time: today_start)
    prior_appointment = Fixtures.appointment!(fixture, start_time: prior_start)

    {:ok, agenda, _} = live(internal_conn(secretary), "/secretaria/agenda")
    assert has_element?(agenda, "#secretary-appointment-#{today_appointment.id}")
    refute has_element?(agenda, "#secretary-appointment-#{prior_appointment.id}")

    {:ok, history, _} = live(internal_conn(secretary), "/secretaria/agenda/historial")
    assert has_element?(history, "#secretary-history-appointment-#{today_appointment.id}-wrapper")
    assert has_element?(history, "#secretary-history-appointment-#{prior_appointment.id}-wrapper")
  end

  defp upcoming_start, do: DateTime.utc_now() |> DateTime.truncate(:second) |> DateTime.add(3600)

  defp internal_conn(principal) do
    build_conn()
    |> Phoenix.ConnTest.init_test_session(%{})
    |> Plug.Conn.put_session(:internal_session_token, principal.token)
  end
end
