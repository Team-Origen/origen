defmodule OrigenWeb.ProfessionalAgendaLifecycleLiveTest do
  use OrigenWeb.LiveViewCase, async: false

  alias Origen.Booking
  alias Origen.Booking.Appointment
  alias Origen.Repo
  alias Origen.TestSupport.AppointmentLifecycleFixtures, as: Fixtures

  setup do
    fixture = Fixtures.create!()
    professional = Fixtures.professional_principal(fixture)

    conn =
      build_conn()
      |> Phoenix.ConnTest.init_test_session(%{})
      |> Plug.Conn.put_session(:internal_session_token, professional.token)

    %{fixture: fixture, conn: conn, principal: professional}
  end

  test "cancellation controls and forms are limited to future requested and confirmed turns" do
    now = DateTime.utc_now()

    for {status, offset, eligible?} <- [
          {"requested", 3600, true},
          {"confirmed", 7200, true},
          {"requested", -3600, false},
          {"confirmed", -7200, false},
          {"requested", 0, false},
          {"confirmed", 0, false},
          {"cancelled", 10800, false},
          {"expired", 14400, false},
          {"attended", 18000, false},
          {"no_show", 21600, false}
        ] do
      fixture = Fixtures.create!()
      principal = Fixtures.professional_principal(fixture)

      conn =
        build_conn()
        |> Phoenix.ConnTest.init_test_session(%{})
        |> Plug.Conn.put_session(:internal_session_token, principal.token)

      appointment =
        Fixtures.appointment!(fixture,
          start_time: DateTime.add(now, offset, :second),
          status: status
        )

      date = DateTime.to_date(appointment.start_time)
      {:ok, view, _} = live(conn, ~p"/profesional/agenda?date=#{Date.to_iso8601(date)}")
      assert has_element?(view, "#appointment-#{appointment.id}")
      assert has_element?(view, "#cancel-appointment-#{appointment.id}") == eligible?
      assert {:ok, before} = Booking.list_appointment_history(principal)

      if eligible? do
        view |> element("#cancel-appointment-#{appointment.id}") |> render_click()
      else
        render_click(view, "open_cancellation", %{"appointment_id" => "#{appointment.id}"})
      end

      assert has_element?(view, "#appointment-cancellation-form-#{appointment.id}") == eligible?

      if eligible? do
        form = "#appointment-cancellation-form-#{appointment.id}"
        assert has_element?(view, "#{form} button[type=submit].pc-button--danger")
        assert has_element?(view, "#{form} button[type=button].pc-button--secondary-outline")
      end

      assert {:ok, ^before} = Booking.list_appointment_history(principal)
    end
  end

  test "attendance controls follow persisted instants and only confirmed turns" do
    now = DateTime.utc_now()

    for {status, offset, duration, attendance?, absence?} <- [
          {"confirmed", 3600, 30, false, false},
          {"confirmed", 0, 30, true, false},
          {"confirmed", -3600, 120, true, false},
          {"confirmed", -1800, 30, true, true},
          {"confirmed", -86400 * 365, 30, true, true},
          {"requested", -3600, 30, false, false},
          {"expired", -3600, 30, false, false},
          {"cancelled", -3600, 30, false, false},
          {"attended", -3600, 30, false, false},
          {"no_show", -3600, 30, false, false}
        ] do
      fixture = Fixtures.create!()
      principal = Fixtures.professional_principal(fixture)

      conn =
        build_conn()
        |> Phoenix.ConnTest.init_test_session(%{})
        |> Plug.Conn.put_session(:internal_session_token, principal.token)

      appointment =
        Fixtures.appointment!(fixture,
          start_time: DateTime.add(now, offset, :second),
          duration_minutes: duration,
          status: status
        )

      date = Date.to_iso8601(DateTime.to_date(appointment.start_time))
      {:ok, view, _} = live(conn, ~p"/profesional/agenda?date=#{date}")
      assert has_element?(view, "#appointment-#{appointment.id}")

      for {outcome, enabled?} <- [{"attended", attendance?}, {"no_show", absence?}] do
        selector = attendance_button(appointment, outcome)
        assert has_element?(view, selector) == (status == "confirmed")
        assert has_element?(view, selector <> ":not([disabled])") == enabled?

        assert has_element?(view, selector <> "[disabled][aria-describedby]") ==
                 (status == "confirmed" and not enabled?)
      end
    end
  end

  test "retrospective outcomes persist and retire controls, including stale competing submissions",
       %{
         fixture: fixture,
         conn: conn,
         principal: principal
       } do
    for {outcome, label, day} <- [{"attended", "Asistió", 15}, {"no_show", "No asistió", 16}] do
      date = Date.new!(2020, 1, day)

      appointment =
        Fixtures.appointment!(fixture,
          start_time: DateTime.new!(date, ~T[23:45:00], "Etc/UTC"),
          duration_minutes: 60,
          status: "confirmed"
        )

      path = ~p"/profesional/agenda?date=#{Date.to_iso8601(date)}"
      {:ok, view, _} = live(conn, path)
      {:ok, stale_view, _} = live(conn, path)

      view |> element(attendance_button(appointment, outcome)) |> render_click()
      assert has_element?(view, "#appointment-#{appointment.id}", label)
      refute has_element?(view, attendance_button(appointment, "attended"))
      refute has_element?(view, attendance_button(appointment, "no_show"))
      assert {:ok, history} = Booking.list_appointment_history(principal)
      assert Enum.find(history, &(&1.id == appointment.id)).status == outcome

      opposite = if outcome == "attended", do: "no_show", else: "attended"
      html = stale_view |> element(attendance_button(appointment, opposite)) |> render_click()
      assert html =~ "El estado actual no permite esta operación."
      assert has_element?(stale_view, "#appointment-#{appointment.id}", label)
      refute has_element?(stale_view, attendance_button(appointment, "attended"))
      refute has_element?(stale_view, attendance_button(appointment, "no_show"))
      assert has_element?(stale_view, "#agenda-date-form input[value='#{date}']")
      assert {:ok, ^history} = Booking.list_appointment_history(principal)

      {:ok, reloaded, _} = live(conn, path)
      assert has_element?(reloaded, "#appointment-#{appointment.id}", label)
    end
  end

  test "in-progress absence and foreign outcomes are rejected without changing authorized history",
       %{
         fixture: fixture,
         conn: conn,
         principal: principal
       } do
    start = DateTime.add(DateTime.utc_now(), -3600, :second)

    own =
      Fixtures.appointment!(fixture,
        start_time: start,
        duration_minutes: 120,
        status: "confirmed"
      )

    foreign =
      Fixtures.appointment!(fixture,
        professional_account_id: fixture.other_professional_id,
        patient_profile_id: fixture.other_patient_id,
        start_time: start,
        status: "confirmed"
      )

    date = Date.to_iso8601(DateTime.to_date(start))
    {:ok, view, _} = live(conn, ~p"/profesional/agenda?date=#{date}")
    assert has_element?(view, attendance_button(own, "attended"))
    assert has_element?(view, attendance_button(own, "no_show") <> "[disabled]")
    assert {:ok, before} = Booking.list_appointment_history(principal)
    secretary = Fixtures.secretary_principal(fixture)
    assert {:ok, centre_before} = Booking.list_appointment_history(secretary)

    html =
      render_click(view, "record_attendance", %{
        "appointment_id" => to_string(own.id),
        "outcome" => "no_show",
        "end_time" => "2000-01-01T00:00:00Z"
      })

    assert html =~ "Solo podés marcar ausencia desde el fin del turno confirmado."

    for outcome <- ["attended", "no_show"] do
      html =
        render_click(view, "record_attendance", %{
          "appointment_id" => to_string(foreign.id),
          "outcome" => outcome
        })

      assert html =~ "No tenés permiso para operar este turno."
      refute has_element?(view, "#appointment-#{foreign.id}")
      assert has_element?(view, "#agenda-date-form input[value='#{date}']")
    end

    assert {:ok, ^before} = Booking.list_appointment_history(principal)
    assert {:ok, ^centre_before} = Booking.list_appointment_history(secretary)

    view |> element(attendance_button(own, "attended")) |> render_click()
    assert has_element?(view, "#appointment-#{own.id}", "Asistió")
    refute has_element?(view, attendance_button(own, "attended"))
    assert {:ok, [%{status: "attended"}]} = Booking.list_appointment_history(principal)
  end

  defp attendance_button(appointment, outcome) do
    "#appointment-#{appointment.id} button[phx-click='record_attendance'][phx-value-outcome='#{outcome}']"
  end

  test "stale cancellation submits reload the selected day after a concurrent cancellation", %{
    fixture: fixture,
    conn: conn,
    principal: principal
  } do
    appointment =
      Fixtures.appointment!(fixture,
        start_time: ~U[2099-01-15 09:00:00Z],
        status: "confirmed"
      )

    {:ok, view, _} = live(conn, ~p"/profesional/agenda?date=2099-01-15")
    view |> element("#cancel-appointment-#{appointment.id}") |> render_click()

    assert {:ok, _} =
             Booking.cancel_appointment(principal, appointment.id, reason: "Otra sesión")

    assert {:ok, before} = Booking.list_appointment_history(principal)

    html =
      view
      |> form("#appointment-cancellation-form-#{appointment.id}",
        cancellation: %{reason: "Solicitud desactualizada"}
      )
      |> render_submit()

    assert html =~ "El estado actual no permite esta operación."
    assert has_element?(view, "#appointment-#{appointment.id}", "Cancelado")
    refute has_element?(view, "#cancel-appointment-#{appointment.id}")
    refute has_element?(view, "#appointment-cancellation-form-#{appointment.id}")
    assert has_element?(view, "#agenda-date-form input[value='2099-01-15']")
    assert {:ok, ^before} = Booking.list_appointment_history(principal)
  end

  test "forged cancellation submits reject persisted past starts with targeted feedback", %{
    fixture: fixture,
    conn: conn,
    principal: principal
  } do
    now = DateTime.utc_now()

    appointment =
      Fixtures.appointment!(fixture,
        start_time: DateTime.add(now, -60, :second),
        status: "requested"
      )

    date = DateTime.to_date(appointment.start_time)
    {:ok, view, _} = live(conn, ~p"/profesional/agenda?date=#{Date.to_iso8601(date)}")
    assert {:ok, before} = Booking.list_appointment_history(principal)

    html =
      render_click(view, "submit_cancellation", %{
        "appointment_id" => to_string(appointment.id),
        "cancellation" => %{"reason" => "Llegué tarde"}
      })

    assert html =~ "Solo podés cancelar un turno solicitado o confirmado antes de su inicio."
    assert has_element?(view, "#appointment-#{appointment.id}", "Pendiente de aprobación")
    refute has_element?(view, "#cancel-appointment-#{appointment.id}")
    refute has_element?(view, "#appointment-cancellation-form-#{appointment.id}")
    assert {:ok, ^before} = Booking.list_appointment_history(principal)
  end

  @tag :timezone_integrity
  test "daily agenda and history show the same organization-local appointment time", %{
    fixture: fixture,
    conn: conn,
    principal: principal
  } do
    previous_timezone = Application.fetch_env!(:origen, :organization_timezone)
    on_exit(fn -> Application.put_env(:origen, :organization_timezone, previous_timezone) end)

    agenda_date = ~D[2026-11-10]
    stored_start = ~U[2026-11-10 15:30:00Z]

    appointment =
      Fixtures.appointment!(fixture,
        start_time: stored_start,
        status: "requested"
      )

    assert {:ok, before_history} = Booking.list_appointment_history(principal)
    assert [%{id: appointment_id, start_time: persisted_start}] = before_history
    assert appointment_id == appointment.id
    assert DateTime.compare(persisted_start, stored_start) == :eq

    for {timezone, expected_start, expected_end} <- [
          {"Etc/UTC", "15:30", "16:00"},
          {"America/Argentina/Buenos_Aires", "12:30", "13:00"}
        ] do
      Application.put_env(:origen, :organization_timezone, timezone)

      {:ok, agenda_view, _html} =
        live(conn, ~p"/profesional/agenda?date=#{Date.to_iso8601(agenda_date)}")

      {:ok, history_view, _history_html} = live(conn, ~p"/profesional/agenda/historial")

      daily_card = agenda_view |> element("#appointment-#{appointment.id}") |> render()

      history_card =
        history_view |> element("#professional-history-appointment-#{appointment.id}") |> render()

      assert daily_card =~ "#{expected_start} - #{expected_end}"
      assert history_card =~ expected_start
      assert history_card =~ expected_end

      if timezone == "America/Argentina/Buenos_Aires" do
        refute daily_card =~ "15:30 - 16:00"
        refute history_card =~ "15:30"
      end
    end

    assert {:ok, after_history} = Booking.list_appointment_history(principal)
    assert after_history == before_history
  end

  @tag :cancellation_details_contrast
  test "renders own lifecycle history with expiry, origin and reason", %{
    fixture: fixture,
    conn: conn,
    principal: principal
  } do
    now = DateTime.utc_now()

    expired =
      Fixtures.appointment!(fixture,
        patient_profile_id: fixture.other_patient_id,
        start_time: DateTime.add(now, -7200, :second),
        status: "expired"
      )

    cancelled =
      Fixtures.appointment!(fixture,
        start_time: DateTime.add(now, -3600, :second),
        status: "requested"
      )

    assert {:ok, _} =
             Booking.cancel_appointment(principal, cancelled.id,
               reason: "Guardia reprogramada",
               now: DateTime.add(cancelled.start_time, -1, :second)
             )

    {:ok, view, html} = live(conn, ~p"/profesional/agenda/historial")

    for text <- ["Origen:", "Profesional", "Motivo:", "Guardia reprogramada"] do
      assert has_element?(
               view,
               "#professional-history-appointment-#{cancelled.id} > div.text-stone-900",
               text
             )
    end

    assert html =~ "Historial operativo"
    assert html =~ "Vencido"
    assert html =~ "Cancelado"
    assert html =~ "Origen:"
    assert html =~ "Profesional"
    assert html =~ "Motivo:"
    assert html =~ "Guardia reprogramada"
    assert has_element?(view, "#professional-history-appointment-#{expired.id}", "Vencido")
    assert has_element?(view, "#professional-history-appointment-#{cancelled.id}", "Cancelado")

    refute element(view, "#professional-history-appointment-#{expired.id}") |> render() =~
             "Turno #{expired.id}"

    refute element(view, "#professional-history-appointment-#{cancelled.id}") |> render() =~
             "Turno #{cancelled.id}"

    assert {:ok, history} = Booking.list_appointment_history(principal)
    assert Enum.map(history, & &1.id) == [expired.id, cancelled.id]
  end

  test "requires a reason and preserves history when staff cancellation is rejected", %{
    fixture: fixture,
    conn: conn,
    principal: principal
  } do
    agenda_date = ~D[2099-01-15]
    appointment_start = DateTime.new!(agenda_date, ~T[09:00:00], "Etc/UTC")

    appointment =
      Fixtures.appointment!(fixture,
        start_time: appointment_start,
        status: "requested"
      )

    {:ok, view, _html} =
      live(conn, ~p"/profesional/agenda?date=#{Date.to_iso8601(agenda_date)}")

    {:ok, before} = Booking.list_appointment_history(principal)

    view |> element("#cancel-appointment-#{appointment.id}") |> render_click()

    html =
      view
      |> form("#appointment-cancellation-form-#{appointment.id}",
        cancellation: %{reason: "   "}
      )
      |> render_submit()

    assert html =~ "Indicá un motivo para cancelar el turno."
    assert Repo.get!(Appointment, appointment.id).status == "requested"
    assert {:ok, after_rejection} = Booking.list_appointment_history(principal)
    assert after_rejection == before
    assert has_element?(view, "#appointment-cancellation-form-#{appointment.id}")

    view
    |> form("#appointment-cancellation-form-#{appointment.id}",
      cancellation: %{reason: "Motivo corregido"}
    )
    |> render_submit()

    assert {:ok, [%{status: "cancelled", cancellation_reason: "Motivo corregido"}]} =
             Booking.list_appointment_history(principal)
  end

  test "cancels requested and confirmed appointments with a visible reason", %{
    fixture: fixture,
    conn: conn,
    principal: principal
  } do
    agenda_date = ~D[2099-01-15]
    requested_start = DateTime.new!(agenda_date, ~T[09:00:00], "Etc/UTC")
    confirmed_start = DateTime.new!(agenda_date, ~T[10:00:00], "Etc/UTC")

    requested =
      Fixtures.appointment!(fixture,
        start_time: requested_start,
        status: "requested"
      )

    confirmed =
      Fixtures.appointment!(fixture,
        patient_profile_id: fixture.other_patient_id,
        start_time: confirmed_start,
        status: "confirmed"
      )

    {:ok, view, _html} =
      live(conn, ~p"/profesional/agenda?date=#{Date.to_iso8601(agenda_date)}")

    for {appointment, reason} <- [{requested, "Paciente reubicado"}, {confirmed, "Corte de luz"}] do
      view |> element("#cancel-appointment-#{appointment.id}") |> render_click()

      view
      |> form("#appointment-cancellation-form-#{appointment.id}",
        cancellation: %{reason: reason}
      )
      |> render_submit()
    end

    assert Repo.get!(Appointment, requested.id).status == "cancelled"
    assert Repo.get!(Appointment, confirmed.id).status == "cancelled"

    assert {:ok, history} = Booking.list_appointment_history(principal)

    assert Enum.map(history, &{&1.id, &1.cancellation_origin, &1.cancellation_reason}) == [
             {requested.id, "professional", "Paciente reubicado"},
             {confirmed.id, "professional", "Corte de luz"}
           ]
  end

  test "renders cancellation reasons with explicit light control colors for professional and secretary",
       %{
         fixture: fixture,
         conn: conn
       } do
    professional_date = Date.add(Date.utc_today(), 1)

    professional_appointment =
      Fixtures.appointment!(fixture,
        start_time: DateTime.new!(professional_date, ~T[09:00:00], "Etc/UTC"),
        status: "requested"
      )

    {:ok, professional_view, _html} =
      live(conn, ~p"/profesional/agenda?date=#{Date.to_iso8601(professional_date)}")

    professional_view
    |> element("#cancel-appointment-#{professional_appointment.id}")
    |> render_click()

    professional_html = render(professional_view)

    assert professional_html =~
             ~r/id="cancellation-reason-#{professional_appointment.id}"[^>]*class="[^\"]*bg-white[^\"]*text-stone-900[^\"]*placeholder:text-stone-500/s

    secretary_date =
      DateTime.now!(Application.fetch_env!(:origen, :organization_timezone))
      |> DateTime.to_date()
      |> Date.add(1)

    secretary_appointment =
      Fixtures.appointment!(fixture,
        start_time:
          DateTime.new!(
            secretary_date,
            ~T[11:00:00],
            Application.fetch_env!(:origen, :organization_timezone)
          ),
        status: "requested"
      )

    secretary = Fixtures.secretary_principal(fixture)

    secretary_conn =
      build_conn()
      |> Phoenix.ConnTest.init_test_session(%{})
      |> Plug.Conn.put_session(:internal_session_token, secretary.token)

    {:ok, secretary_view, _html} = live(secretary_conn, "/secretaria/agenda")

    secretary_view
    |> form("#secretary-agenda-date-form", date: Date.to_iso8601(secretary_date))
    |> render_change()

    secretary_view
    |> element("#cancel-appointment-#{secretary_appointment.id}")
    |> render_click()

    secretary_html = render(secretary_view)

    assert secretary_html =~
             ~r/id="cancellation-reason-#{secretary_appointment.id}"[^>]*class="[^\"]*bg-white[^\"]*text-stone-900[^\"]*placeholder:text-stone-500/s
  end

  test "rejects early attended and no-show for future confirmed appointments", %{
    fixture: fixture,
    conn: conn,
    principal: principal
  } do
    attended =
      Fixtures.appointment!(fixture,
        start_time: DateTime.add(DateTime.utc_now(), 3600, :second),
        status: "confirmed"
      )

    no_show =
      Fixtures.appointment!(fixture,
        patient_profile_id: fixture.other_patient_id,
        start_time: DateTime.add(DateTime.utc_now(), 7200, :second),
        status: "confirmed"
      )

    {:ok, view, _html} = live(conn, ~p"/profesional/agenda")

    html =
      render_click(view, "record_attendance", %{
        "appointment_id" => to_string(attended.id),
        "outcome" => "attended",
        "now" => "2099-01-01T00:00:00Z"
      })

    assert html =~ "Solo podés marcar asistencia desde el inicio del turno confirmado."

    html =
      render_click(view, "record_attendance", %{
        "appointment_id" => to_string(no_show.id),
        "outcome" => "no_show"
      })

    assert html =~ "Solo podés marcar ausencia desde el fin del turno confirmado."
    assert Repo.get!(Appointment, attended.id).status == "confirmed"
    assert Repo.get!(Appointment, no_show.id).status == "confirmed"
    assert Fixtures.audit_events_for(attended.id) == []
    assert Fixtures.audit_events_for(no_show.id) == []

    assert {:ok, history} = Booking.list_appointment_history(principal)
    assert Enum.map(history, & &1.status) == ["confirmed", "confirmed"]
  end

  test "rejects attendance for requested and expired appointments without mutation", %{
    fixture: fixture,
    conn: conn,
    principal: principal
  } do
    requested =
      Fixtures.appointment!(fixture,
        patient_profile_id: fixture.other_patient_id,
        start_time: DateTime.add(DateTime.utc_now(), 3600, :second),
        status: "requested"
      )

    expired =
      Fixtures.appointment!(fixture,
        start_time: DateTime.add(DateTime.utc_now(), -3600, :second),
        status: "expired"
      )

    {:ok, view, _html} = live(conn, ~p"/profesional/agenda")
    {:ok, before} = Booking.list_appointment_history(principal)

    render_click(view, "record_attendance", %{
      "appointment_id" => to_string(requested.id),
      "outcome" => "attended"
    })

    render_click(view, "record_attendance", %{
      "appointment_id" => to_string(expired.id),
      "outcome" => "no_show"
    })

    assert Repo.get!(Appointment, requested.id).status == "requested"
    assert Repo.get!(Appointment, expired.id).status == "expired"
    assert {:ok, after_attempts} = Booking.list_appointment_history(principal)
    assert after_attempts == before
  end

  test "forged foreign appointment id cannot mutate or leak another agenda history", %{
    fixture: fixture,
    conn: conn,
    principal: principal
  } do
    own =
      Fixtures.appointment!(fixture,
        start_time: DateTime.add(DateTime.utc_now(), 3600, :second),
        status: "confirmed"
      )

    foreign =
      Fixtures.appointment!(fixture,
        professional_account_id: fixture.other_professional_id,
        start_time: DateTime.add(DateTime.utc_now(), 7200, :second),
        status: "confirmed"
      )

    {:ok, view, _html} = live(conn, ~p"/profesional/agenda")
    refute has_element?(view, "#appointment-#{foreign.id}")
    refute has_element?(view, "#professional-history-appointment-#{foreign.id}")
    {:ok, before} = Booking.list_appointment_history(principal)

    html =
      render_click(view, "submit_cancellation", %{
        "appointment_id" => to_string(foreign.id),
        "cancellation" => %{"reason" => "Motivo forjado"}
      })

    assert html =~ "No tenés permiso para operar este turno."
    assert Repo.get!(Appointment, foreign.id).status == "confirmed"
    assert Repo.get!(Appointment, own.id).status == "confirmed"
    assert {:ok, after_attempt} = Booking.list_appointment_history(principal)
    assert after_attempt == before
    refute render(view) =~ "Motivo forjado"
  end
end
