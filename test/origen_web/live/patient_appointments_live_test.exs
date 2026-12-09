defmodule OrigenWeb.PatientAppointmentsLiveTest do
  use OrigenWeb.LiveViewCase, async: false

  alias Origen.Booking
  alias Origen.Repo
  alias Origen.TestSupport.AppointmentLifecycleFixtures, as: Fixtures

  setup do
    fixture = Fixtures.create!()
    authenticated_at = DateTime.utc_now()

    email =
      Repo.query!("SELECT email FROM patient_profiles WHERE id = $1", [fixture.patient_id]).rows
      |> hd()
      |> hd()

    conn =
      build_conn()
      |> Phoenix.ConnTest.init_test_session(%{})
      |> Plug.Conn.put_session(:patient_email, email)
      |> Plug.Conn.put_session(:patient_authenticated_at, DateTime.to_iso8601(authenticated_at))

    %{
      fixture: fixture,
      conn: conn,
      principal: %{patient_email: email, patient_authenticated_at: authenticated_at}
    }
  end

  test "shows only the real final price and payment state, including after correction", context do
    fixture = context.fixture
    staff = Fixtures.professional_principal(fixture)

    appointment =
      Fixtures.appointment!(fixture,
        start_time: DateTime.add(DateTime.utc_now(), 3600, :second),
        status: "confirmed"
      )

    id = appointment.id
    assert {:ok, _} = Booking.update_final_price(staff, id, "80.00")
    assert {:ok, _} = Booking.record_payment(staff, id, "transfer")
    {:ok, view, html} = live(context.conn, ~p"/paciente/turnos")
    assert has_element?(view, "#patient-final-price-#{id}", "$80.00")
    assert has_element?(view, "#patient-payment-state-#{id}", "Pagado")

    for private <- [
          "internal_account:",
          "Transferencia",
          "Historial de pago",
          "Corregir marca",
          "Registrar pago"
        ] do
      refute html =~ private
    end

    refute has_element?(view, "[phx-target]")
    {:ok, before} = Booking.get_payment(staff, id)
    {:ok, actions} = Booking.list_payment_actions(staff, id)

    render_click(view, "register_payment", %{
      "appointment_id" => to_string(id),
      "method" => "cash"
    })

    assert {:ok, ^before} = Booking.get_payment(staff, id)
    assert {:ok, ^actions} = Booking.list_payment_actions(staff, id)
    assert {:error, :unauthorized} = Booking.record_payment(context.principal, id, "cash")
    assert {:ok, _} = Booking.revert_payment(staff, id, true)
    assert {:ok, _} = Booking.update_final_price(staff, id, "75.00")
    {:ok, reloaded, _} = live(context.conn, ~p"/paciente/turnos")
    assert has_element?(reloaded, "#patient-final-price-#{id}", "$75.00")
    assert has_element?(reloaded, "#patient-payment-state-#{id}", "Pendiente")
  end

  test "applies the approved white surface and semantic brand text classes", %{conn: conn} do
    {:ok, view, html} = live(conn, ~p"/paciente/turnos")

    assert has_element?(view, "div.min-h-screen.bg-white")
    assert has_element?(view, "p.text-secondary-700", "Paciente")
    assert has_element?(view, "h1.text-primary-700", "Mis turnos")
    refute html =~ "#F6F6F4"
    refute html =~ "#0A3847"
    refute html =~ "#35545A"
  end

  test "renders each appointment group only on its own route with the agreed boundaries", %{
    fixture: fixture,
    conn: conn
  } do
    now = DateTime.utc_now()

    pending_requested =
      Fixtures.appointment!(fixture, start_time: DateTime.add(now, 3600, :second))

    pending_confirmed =
      Fixtures.appointment!(fixture,
        start_time: DateTime.add(now, 7200, :second),
        status: "confirmed"
      )

    past_confirmed =
      Fixtures.appointment!(fixture,
        start_time: DateTime.add(now, -3600, :second),
        status: "confirmed"
      )

    exact_start_confirmed =
      Fixtures.appointment!(fixture, start_time: now, status: "confirmed")

    future_cancelled =
      Fixtures.appointment!(fixture,
        start_time: DateTime.add(now, 10_800, :second),
        status: "cancelled"
      )

    {:ok, pending_view, _html} = live(conn, ~p"/paciente/turnos")

    assert has_element?(pending_view, "h1", "Mis turnos")
    assert has_element?(pending_view, "#pending-appointments-heading", "Consultas pendientes")
    refute has_element?(pending_view, "#history-appointments-heading")
    assert has_element?(pending_view, "#pending-appointments-count", "2 consultas")
    refute has_element?(pending_view, "#history-appointments-list")

    for appointment <- [pending_requested, pending_confirmed] do
      assert has_element?(
               pending_view,
               "#pending-appointments-list #patient-appointment-#{appointment.id}"
             )
    end

    for appointment <- [past_confirmed, exact_start_confirmed, future_cancelled] do
      refute has_element?(pending_view, "#patient-appointment-#{appointment.id}")
    end

    {:ok, history_view, _html} = live(conn, ~p"/paciente/turnos/historial")

    assert has_element?(history_view, "h1", "Historial de turnos")
    assert has_element?(history_view, "#history-appointments-heading", "Historial de consultas")
    refute has_element?(history_view, "#pending-appointments-heading")
    assert has_element?(history_view, "#history-appointments-count", "3 consultas")
    refute has_element?(history_view, "#pending-appointments-list")

    for appointment <- [past_confirmed, exact_start_confirmed, future_cancelled] do
      assert has_element?(
               history_view,
               "#history-appointments-list #patient-appointment-#{appointment.id}"
             )
    end

    for appointment <- [pending_requested, pending_confirmed] do
      refute has_element?(history_view, "#patient-appointment-#{appointment.id}")
    end

    history_html = history_view |> element("#history-appointments-list") |> render()

    assert Regex.scan(~r/id="patient-appointment-(\d+)"/, history_html, capture: :all_but_first)
           |> List.flatten() == [
             to_string(future_cancelled.id),
             to_string(exact_start_confirmed.id),
             to_string(past_confirmed.id)
           ]

    for appointment <- [
          pending_requested,
          pending_confirmed,
          past_confirmed,
          exact_start_confirmed,
          future_cancelled
        ] do
      view =
        if appointment in [past_confirmed, exact_start_confirmed, future_cancelled],
          do: history_view,
          else: pending_view

      card = view |> element("#patient-appointment-#{appointment.id}") |> render()
      assert card =~ "Profesional:"
      refute card =~ "Turno ##{appointment.id}"
      refute card =~ "Podés cancelar hasta antes del inicio, sin multa."
    end
  end

  test "shows route links and meaningful empty states even when the group is empty", %{conn: conn} do
    {:ok, pending_view, _html} = live(conn, ~p"/paciente/turnos")

    assert has_element?(
             pending_view,
             "#patient-appointments-history-link[href='/paciente/turnos/historial']",
             "Ver historial"
           )

    assert has_element?(pending_view, "#patient-appointments-empty", "No tenés turnos pendientes")
    refute has_element?(pending_view, "#history-appointments-heading")

    {:ok, history_view, _html} = live(conn, ~p"/paciente/turnos/historial")

    assert has_element?(
             history_view,
             "#patient-appointments-pending-link[href='/paciente/turnos']",
             "Volver a Mis turnos"
           )

    assert has_element?(
             history_view,
             "#patient-appointments-empty",
             "No hay turnos en tu historial"
           )

    refute has_element?(history_view, "#pending-appointments-heading")
  end

  test "renders a singular and plural count for a pending section", %{
    fixture: fixture,
    conn: conn
  } do
    Fixtures.appointment!(fixture, start_time: DateTime.add(DateTime.utc_now(), 3600, :second))

    {:ok, view, _html} = live(conn, ~p"/paciente/turnos")

    assert has_element?(view, "#pending-appointments-count", "1 consulta")
    refute has_element?(view, "#pending-appointments-count", "1 consultas")

    Fixtures.appointment!(fixture, start_time: DateTime.add(DateTime.utc_now(), 7200, :second))

    {:ok, plural_view, _html} = live(conn, ~p"/paciente/turnos")
    assert has_element?(plural_view, "#pending-appointments-count", "2 consultas")
  end

  test "loads the patient's persisted history on re-entry and hides foreign appointments", %{
    fixture: fixture,
    conn: conn,
    principal: principal
  } do
    now = DateTime.utc_now()

    own_expired =
      Fixtures.appointment!(fixture,
        start_time: DateTime.add(now, -7200, :second),
        status: "expired"
      )

    own_cancelled = Fixtures.appointment!(fixture, start_time: DateTime.add(now, -3600, :second))

    foreign =
      Fixtures.appointment!(fixture,
        start_time: DateTime.add(now, 3600, :second),
        patient_profile_id: fixture.other_patient_id
      )

    foreign_history =
      Fixtures.appointment!(fixture,
        start_time: DateTime.add(now, -10_800, :second),
        status: "confirmed",
        patient_profile_id: fixture.other_patient_id
      )

    assert {:ok, _cancelled} =
             Booking.cancel_appointment(
               Fixtures.professional_principal(fixture),
               own_cancelled.id,
               reason: "Guardia reprogramada",
               now: DateTime.add(own_cancelled.start_time, -1, :second)
             )

    {:ok, view, html} = live(conn, ~p"/paciente/turnos")

    assert html =~ "Mis turnos"

    assert has_element?(
             view,
             "#nav-turns[href='/paciente/turnos'][aria-current='page']",
             "Mis turnos"
           )

    refute has_element?(view, "#nav-book")

    assert has_element?(
             view,
             "#create-patient-appointment[href='/paciente/turnos/crear']",
             "Crear turno"
           )

    assert has_element?(view, "#navigation-patient-email", principal.patient_email)

    assert has_element?(
             view,
             "#navigation-account-menu form[action='/paciente/cerrar-sesion'][method='post']"
           )

    refute has_element?(view, "#navigation-account-menu form[action='/logout']")
    refute has_element?(view, "#history-appointments-heading")
    refute has_element?(view, "#patient-appointment-#{foreign.id}")
    refute has_element?(view, "#patient-appointment-#{own_expired.id}")

    {:ok, history_view, history_html} = live(conn, ~p"/paciente/turnos/historial")

    assert history_html =~ "Historial de turnos"
    assert has_element?(history_view, "#history-appointments-heading", "Historial de consultas")
    assert has_element?(history_view, "#patient-appointment-#{own_expired.id}")
    assert has_element?(history_view, "#patient-appointment-#{own_cancelled.id}")
    refute has_element?(history_view, "#patient-appointment-#{foreign.id}")
    refute has_element?(history_view, "#patient-appointment-#{foreign_history.id}")
    assert history_html =~ "Vencido"
    assert history_html =~ "Cancelado"
    assert history_html =~ "Profesional"
    assert history_html =~ "Guardia reprogramada"

    # Presentation is newest-first without changing the shared history contract.
    assert Regex.scan(~r/id="patient-appointment-(\d+)"/, history_html, capture: :all_but_first)
           |> List.flatten() == [to_string(own_cancelled.id), to_string(own_expired.id)]

    assert {:ok, history} = Booking.list_appointment_history(principal)
    assert Enum.map(history, & &1.id) == [own_expired.id, own_cancelled.id]
  end

  test "cancels a requested appointment through the real backend and refreshes public history", %{
    fixture: fixture,
    conn: conn,
    principal: principal
  } do
    appointment =
      Fixtures.appointment!(fixture, start_time: DateTime.add(DateTime.utc_now(), 3600, :second))

    {:ok, view, html} = live(conn, ~p"/paciente/turnos")
    assert html =~ "Pendiente de aprobación"

    assert has_element?(
             view,
             "button[phx-click='cancel_appointment'][phx-value-appointment_id='#{appointment.id}']"
           )

    html =
      render_click(view, "cancel_appointment", %{"appointment_id" => to_string(appointment.id)})

    assert has_element?(view, "#patient-appointments-feedback[role='status']", "Turno cancelado.")
    assert html =~ "Turno cancelado"

    refute has_element?(view, "#pending-appointments-list #patient-appointment-#{appointment.id}")
    refute has_element?(view, "#history-appointments-list")

    {:ok, history_view, _history_html} = live(conn, ~p"/paciente/turnos/historial")

    assert has_element?(
             history_view,
             "#history-appointments-list #patient-appointment-#{appointment.id}",
             "Cancelado"
           )

    assert {:ok,
            [
              %{
                id: id,
                status: "cancelled",
                cancellation_origin: "patient",
                cancellation_reason: nil
              }
            ]} =
             Booking.list_appointment_history(principal)

    assert id == appointment.id
  end

  test "cancels a confirmed appointment before start without requiring a reason", %{
    fixture: fixture,
    conn: conn,
    principal: principal
  } do
    appointment =
      Fixtures.appointment!(fixture,
        start_time: DateTime.add(DateTime.utc_now(), 7200, :second),
        status: "confirmed"
      )

    {:ok, view, _html} = live(conn, ~p"/paciente/turnos")
    assert has_element?(view, "button[phx-value-appointment_id='#{appointment.id}']")

    render_click(view, "cancel_appointment", %{"appointment_id" => to_string(appointment.id)})

    assert {:ok,
            [
              %{
                id: id,
                status: "cancelled",
                cancellation_origin: "patient",
                cancellation_reason: nil
              }
            ]} =
             Booking.list_appointment_history(principal)

    assert id == appointment.id
  end

  test "rejects foreign cancellation and unknown attendance events without changing public history",
       %{
         fixture: fixture,
         conn: conn,
         principal: principal
       } do
    own =
      Fixtures.appointment!(fixture, start_time: DateTime.add(DateTime.utc_now(), 3600, :second))

    foreign =
      Fixtures.appointment!(fixture,
        start_time: DateTime.add(DateTime.utc_now(), 7200, :second),
        patient_profile_id: fixture.other_patient_id,
        status: "confirmed"
      )

    {:ok, view, _html} = live(conn, ~p"/paciente/turnos")
    {:ok, before} = Booking.list_appointment_history(principal)

    html = render_click(view, "cancel_appointment", %{"appointment_id" => to_string(foreign.id)})

    assert has_element?(
             view,
             "#patient-appointments-feedback[role='alert']",
             "No se pudo cancelar"
           )

    assert html =~ "No se pudo cancelar"
    assert {:ok, after_foreign_attempt} = Booking.list_appointment_history(principal)
    assert after_foreign_attempt == before

    render_click(view, "record_attendance", %{
      "appointment_id" => to_string(own.id),
      "outcome" => "attended"
    })

    assert {:ok, after_unknown_event} = Booking.list_appointment_history(principal)
    assert after_unknown_event == before
  end

  test "stale cancellation reloads only authorized history and keeps rejection feedback", %{
    fixture: fixture,
    conn: conn,
    principal: principal
  } do
    appointment =
      Fixtures.appointment!(fixture,
        start_time: DateTime.add(DateTime.utc_now(), 3600, :second),
        status: "confirmed"
      )

    foreign =
      Fixtures.appointment!(fixture,
        start_time: DateTime.add(DateTime.utc_now(), 7200, :second),
        patient_profile_id: fixture.other_patient_id
      )

    {:ok, view, _} = live(conn, ~p"/paciente/turnos")

    assert {:ok, _} =
             Booking.cancel_appointment(Fixtures.secretary_principal(fixture), appointment.id,
               reason: "Cierre del centro"
             )

    assert {:ok, before} = Booking.list_appointment_history(principal)

    view
    |> element("#patient-appointment-#{appointment.id} button[phx-click='cancel_appointment']")
    |> render_click()

    assert has_element?(view, "[role='alert']", "Este turno ya no se puede cancelar.")
    refute has_element?(view, "#patient-appointment-#{appointment.id}")
    refute has_element?(view, "#patient-appointment-#{foreign.id}")

    {:ok, history_view, _history_html} = live(conn, ~p"/paciente/turnos/historial")
    assert has_element?(history_view, "#patient-appointment-#{appointment.id}", "Cancelado")

    assert has_element?(
             history_view,
             "#patient-appointment-#{appointment.id}",
             "Cierre del centro"
           )

    assert has_element?(history_view, "#patient-appointment-#{appointment.id}", "Secretaría")

    refute has_element?(
             history_view,
             "#patient-appointment-#{appointment.id} button[phx-click='cancel_appointment']"
           )

    refute has_element?(history_view, "#patient-appointment-#{foreign.id}")
    assert {:ok, ^before} = Booking.list_appointment_history(principal)
  end

  test "does not offer or bypass patient cancellation after start", %{
    fixture: fixture,
    conn: conn,
    principal: principal
  } do
    appointment =
      Fixtures.appointment!(fixture,
        start_time: DateTime.add(DateTime.utc_now(), -60, :second),
        status: "confirmed"
      )

    {:ok, view, _html} = live(conn, ~p"/paciente/turnos")
    refute has_element?(view, "button[phx-value-appointment_id='#{appointment.id}']")

    {:ok, before} = Booking.list_appointment_history(principal)

    html =
      render_click(view, "cancel_appointment", %{"appointment_id" => to_string(appointment.id)})

    assert has_element?(
             view,
             "#patient-appointments-feedback[role='alert']",
             "No se puede cancelar"
           )

    assert html =~ "No se puede cancelar"
    assert {:ok, after_attempt} = Booking.list_appointment_history(principal)
    assert after_attempt == before
  end
end
