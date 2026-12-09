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
    assert get(conn, "/profesional/agenda/historial").status == 302
    assert get(internal_conn(secretary), "/profesional/agenda/historial").status == 403
    assert get(internal_conn(administrator), "/profesional/agenda/historial").status == 403

    assert {:error, {:redirect, %{to: "/login"}}} =
             live(conn, "/secretaria/agenda/historial")

    assert get(internal_conn(professional), "/secretaria/agenda/historial").status == 403

    assert get(internal_conn(administrator), "/secretaria/agenda/historial").status == 403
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

  describe "secretary history filters" do
    setup %{fixture: fixture} do
      base = ~U[2026-11-02 13:00:00Z]

      first =
        Fixtures.appointment!(fixture,
          status: "attended",
          consultation_type_name: "Control",
          start_time: base
        )

      second =
        Fixtures.appointment!(fixture,
          professional_account_id: fixture.other_professional_id,
          patient_profile_id: fixture.other_patient_id,
          status: "cancelled",
          start_time: DateTime.add(base, 1, :day)
        )

      third =
        Fixtures.appointment!(fixture,
          professional_account_id: fixture.other_professional_id,
          status: "attended",
          consultation_type_name: "Control",
          start_time: DateTime.add(base, 2, :day)
        )

      %{first: first, second: second, third: third}
    end

    test "starts with the most recent appointment first and every row listed", %{
      secretary: secretary,
      first: first,
      second: second,
      third: third
    } do
      {:ok, view, _} = live(internal_conn(secretary), "/secretaria/agenda/historial")

      assert has_element?(view, "#secretary-history-filters-sort option[selected][value='desc']")
      assert history_ids(view) == [third.id, second.id, first.id]
      assert has_element?(view, "#secretary-appointment-history", "3 registros")
    end

    test "combines filters, keeps the rest when one changes and clears them all", %{
      fixture: fixture,
      secretary: secretary,
      first: first,
      second: second,
      third: third
    } do
      {:ok, view, _} = live(internal_conn(secretary), "/secretaria/agenda/historial")

      filter(view, %{professional: fixture.other_professional_id})
      assert history_ids(view) == [third.id, second.id]

      filter(view, %{professional: fixture.other_professional_id, status: "attended"})
      assert history_ids(view) == [third.id]

      filter(view, %{
        professional: fixture.other_professional_id,
        status: "attended",
        patient: fixture.patient_id,
        consultation_type: "Control"
      })

      assert history_ids(view) == [third.id]

      # The form posts every field, so clearing one keeps the others active.
      filter(view, %{status: ""})
      assert history_ids(view) == [third.id]

      assert has_element?(
               view,
               "#secretary-history-filters-consultation-type option[selected][value='Control']"
             )

      filter(view, %{patient: "", consultation_type: ""})
      assert history_ids(view) == [third.id, second.id]

      filter(view, %{sort: "asc"})
      assert history_ids(view) == [second.id, third.id]

      assert has_element?(
               view,
               "#secretary-history-filters-professional option[selected][value='#{fixture.other_professional_id}']"
             )

      # Clearing removes every filter but keeps the chosen order.
      view |> element("#secretary-history-filters-clear") |> render_click()
      assert history_ids(view) == [first.id, second.id, third.id]
      assert has_element?(view, "#secretary-history-filters-sort option[selected][value='asc']")
      refute has_element?(view, "#secretary-history-filters-clear")
    end

    test "filters by an inclusive date range", %{
      secretary: secretary,
      second: second,
      third: third
    } do
      {:ok, view, _} = live(internal_conn(secretary), "/secretaria/agenda/historial")

      filter(view, %{from: "2026-11-03", to: "2026-11-04"})
      assert history_ids(view) == [third.id, second.id]

      filter(view, %{from: "2026-11-03", to: "2026-11-03"})
      assert history_ids(view) == [second.id]
    end

    test "tells a no-match result apart from an empty history and keeps detail access", %{
      fixture: fixture,
      secretary: secretary,
      third: third
    } do
      {:ok, view, _} = live(internal_conn(secretary), "/secretaria/agenda/historial")

      filter(view, %{patient: fixture.other_patient_id, status: "attended"})

      assert has_element?(
               view,
               "#secretary-history-no-matches[role='status']",
               "Ningún turno coincide con los filtros"
             )

      refute has_element?(view, "#secretary-history-empty")
      refute has_element?(view, "#secretary-history-error")

      view |> element("#secretary-history-no-matches button", "Limpiar filtros") |> render_click()
      view |> element("#history-view-turn-#{third.id}") |> render_click()
      assert has_element?(view, "#turn-detail", "Detalle del turno")
    end

    test "professional history keeps its own scope, order and no filter controls", %{
      professional: professional,
      first: first
    } do
      {:ok, view, _} = live(internal_conn(professional), "/profesional/agenda/historial")

      refute has_element?(view, "#secretary-history-filters")
      refute has_element?(view, "form[phx-change='filter']")
      assert has_element?(view, "#professional-history-appointment-#{first.id}")
    end
  end

  defp filter(view, values) do
    view
    |> form("#secretary-history-filters")
    |> render_change(%{filters: Map.new(values, fn {key, value} -> {key, to_string(value)} end)})
  end

  defp history_ids(view) do
    ~r/id="secretary-history-appointment-(\d+)-wrapper"/
    |> Regex.scan(render(view), capture: :all_but_first)
    |> Enum.map(fn [id] -> String.to_integer(id) end)
  end

  defp upcoming_start, do: DateTime.utc_now() |> DateTime.truncate(:second) |> DateTime.add(3600)

  defp internal_conn(principal) do
    build_conn()
    |> Phoenix.ConnTest.init_test_session(%{})
    |> Plug.Conn.put_session(:internal_session_token, principal.token)
  end
end
