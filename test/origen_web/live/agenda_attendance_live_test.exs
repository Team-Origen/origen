defmodule OrigenWeb.AgendaAttendanceLiveTest do
  use OrigenWeb.LiveViewCase, async: false

  alias Ecto.Adapters.SQL
  alias Origen.Booking.Appointment
  alias Origen.Repo
  alias Origen.TestSupport.AppointmentLifecycleFixtures, as: Fixtures

  setup do
    fixture = Fixtures.create!()
    professional = Fixtures.professional_principal(fixture)
    secretary = Fixtures.secretary_principal(fixture)

    conn = fn token ->
      build_conn()
      |> Phoenix.ConnTest.init_test_session(%{})
      |> Plug.Conn.put_session(:internal_session_token, token)
    end

    %{
      fixture: fixture,
      professional: professional,
      secretary: secretary,
      conn: conn
    }
  end

  test "both staff agendas disable confirmed actions before their persisted boundaries and omit them for requests",
       %{
         fixture: fixture,
         professional: professional,
         secretary: secretary,
         conn: conn
       } do
    now = DateTime.utc_now() |> DateTime.truncate(:microsecond)
    start_time = DateTime.add(now, 3600, :second)
    end_time = DateTime.add(now, 5400, :second)

    confirmed =
      Fixtures.appointment!(fixture,
        start_time: start_time,
        end_time: end_time,
        status: "confirmed"
      )

    requested =
      Fixtures.appointment!(fixture,
        start_time: DateTime.add(now, 7200, :second),
        status: "requested"
      )

    date =
      DateTime.shift_zone!(start_time, Application.fetch_env!(:origen, :organization_timezone))
      |> DateTime.to_date()

    {:ok, professional_view, _} =
      live(conn.(professional.token), "/profesional/agenda?date=#{Date.to_iso8601(date)}")

    {:ok, secretary_view, _} = live(conn.(secretary.token), "/secretaria/agenda")
    render_change(secretary_view, "change_date", %{"date" => Date.to_iso8601(date)})

    for {view, prefix} <- [
          {professional_view, "#appointment-"},
          {secretary_view, "#secretary-appointment-"}
        ] do
      assert has_element?(
               view,
               "#{prefix}#{confirmed.id} button[phx-value-outcome='attended'][disabled]"
             )

      assert has_element?(
               view,
               "#{prefix}#{confirmed.id} button[phx-value-outcome='no_show'][disabled]"
             )

      assert has_element?(
               view,
               "#{prefix}#{confirmed.id} #attendance-availability-#{confirmed.id}",
               "Podés marcar"
             )

      refute has_element?(view, "#{prefix}#{requested.id} button[phx-value-outcome='attended']")
      refute has_element?(view, "#{prefix}#{requested.id} button[phx-value-outcome='no_show']")
    end
  end

  test "an open professional agenda refreshes at the next persisted threshold without polling", %{
    fixture: fixture,
    professional: professional,
    conn: conn
  } do
    now = DateTime.utc_now() |> DateTime.truncate(:microsecond)

    appointment =
      Fixtures.appointment!(fixture,
        start_time: DateTime.add(now, 120, :millisecond),
        end_time: DateTime.add(now, 1000, :millisecond),
        status: "confirmed"
      )

    date =
      DateTime.shift_zone!(
        appointment.start_time,
        Application.fetch_env!(:origen, :organization_timezone)
      )
      |> DateTime.to_date()

    {:ok, view, _} =
      live(conn.(professional.token), "/profesional/agenda?date=#{Date.to_iso8601(date)}")

    assert wait_until(fn ->
             has_element?(view, "#record-attendance-#{appointment.id}:not([disabled])")
           end)

    assert has_element?(view, "#record-no-show-#{appointment.id}[disabled]")
  end

  test "a premature direct event preserves confirmed state and audit without mutation",
       %{
         fixture: fixture,
         professional: professional,
         conn: conn
       } do
    now = DateTime.utc_now() |> DateTime.truncate(:microsecond)

    appointment =
      Fixtures.appointment!(fixture,
        start_time: DateTime.add(now, 3600, :second),
        end_time: DateTime.add(now, 5400, :second),
        status: "confirmed"
      )

    date =
      DateTime.shift_zone!(
        appointment.start_time,
        Application.fetch_env!(:origen, :organization_timezone)
      )
      |> DateTime.to_date()

    {:ok, view, _} =
      live(conn.(professional.token), "/profesional/agenda?date=#{Date.to_iso8601(date)}")

    before = Repo.get!(Appointment, appointment.id)
    before_audit = audit_count(appointment.id, "appointment_attended")

    html =
      render_click(view, "record_attendance", %{
        "appointment_id" => to_string(appointment.id),
        "outcome" => "attended"
      })

    assert html =~ "Solo podés marcar asistencia desde el inicio del turno confirmado."
    assert Repo.get!(Appointment, appointment.id) == before
    assert audit_count(appointment.id, "appointment_attended") == before_audit
  end

  test "a direct event preserves Booking's original status rejection without mutation or audit",
       %{
         fixture: fixture,
         professional: professional,
         conn: conn
       } do
    now = DateTime.utc_now() |> DateTime.truncate(:microsecond)

    appointment =
      Fixtures.appointment!(fixture,
        start_time: DateTime.add(now, 3600, :second),
        end_time: DateTime.add(now, 5400, :second),
        status: "requested"
      )

    date =
      DateTime.shift_zone!(
        appointment.start_time,
        Application.fetch_env!(:origen, :organization_timezone)
      )
      |> DateTime.to_date()

    {:ok, view, _} =
      live(conn.(professional.token), "/profesional/agenda?date=#{Date.to_iso8601(date)}")

    before = Repo.get!(Appointment, appointment.id)
    before_audit = audit_count(appointment.id, "appointment_attended")

    html =
      render_click(view, "record_attendance", %{
        "appointment_id" => to_string(appointment.id),
        "outcome" => "attended"
      })

    assert html =~ "El estado actual no permite esta operación."
    assert Repo.get!(Appointment, appointment.id) == before
    assert audit_count(appointment.id, "appointment_attended") == before_audit
  end

  defp wait_until(fun, remaining \\ 1_000)
  defp wait_until(fun, remaining) when remaining <= 0, do: fun.()

  defp wait_until(fun, remaining) do
    if fun.() do
      true
    else
      Process.sleep(10)
      wait_until(fun, remaining - 10)
    end
  end

  defp audit_count(appointment_id, event) do
    %{rows: [[count]]} =
      SQL.query!(Repo, "SELECT COUNT(*) FROM audit_events WHERE entity_ref = $1 AND event = $2", [
        "appointment:#{appointment_id}",
        event
      ])

    count
  end
end
