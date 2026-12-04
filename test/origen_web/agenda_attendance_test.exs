defmodule OrigenWeb.AgendaAttendanceTest do
  use ExUnit.Case, async: true

  alias OrigenWeb.Components.AgendaAttendance

  @timezone "America/Argentina/Buenos_Aires"

  defp appointment(start_time, end_time, status \\ "confirmed") do
    %{id: 42, status: status, start_time: start_time, end_time: end_time}
  end

  test "availability boundaries are inclusive and use persisted instants" do
    start_time = ~U[2026-01-15 18:00:00Z]
    end_time = ~U[2026-01-15 18:30:00Z]
    appointment = appointment(start_time, end_time)

    assert %{attended: false, no_show: false} =
             AgendaAttendance.availability(appointment, ~U[2026-01-15 17:59:59.999999Z])

    assert %{attended: true, no_show: false} =
             AgendaAttendance.availability(appointment, start_time)

    assert %{attended: true, no_show: true} =
             AgendaAttendance.availability(appointment, end_time)
  end

  test "non-confirmed appointments have no attendance presentation or threshold" do
    appointment = appointment(~U[2026-01-15 18:00:00Z], ~U[2026-01-15 18:30:00Z], "requested")
    now = ~U[2026-01-15 19:00:00Z]

    assert AgendaAttendance.availability(appointment, now) == nil
    assert AgendaAttendance.next_threshold([appointment], now) == nil
  end

  test "next threshold considers only the nearest visible confirmed boundary" do
    now = ~U[2026-01-15 17:00:00Z]

    first = appointment(~U[2026-01-15 18:00:00Z], ~U[2026-01-15 18:30:00Z])
    second = appointment(~U[2026-01-15 17:15:00Z], ~U[2026-01-15 17:45:00Z])

    assert AgendaAttendance.next_threshold([first, second], now) == second.start_time

    assert AgendaAttendance.next_threshold([first, second], ~U[2026-01-15 17:30:00Z]) ==
             second.end_time
  end

  test "server-time decisions do not depend on the displayed timezone" do
    start_time = ~U[2026-01-15 18:00:00Z]
    finish = ~U[2026-01-15 18:30:00Z]
    appointment = appointment(start_time, finish)

    assert AgendaAttendance.availability(appointment, start_time).attended
    refute AgendaAttendance.availability(appointment, start_time).no_show
    assert AgendaAttendance.availability(appointment, finish).no_show
    assert AgendaAttendance.next_threshold([appointment], ~U[2026-01-15 17:00:00Z]) == start_time

    # The same persisted instants are displayed in the agenda's local zone.
    assert DateTime.shift_zone!(start_time, @timezone) |> Calendar.strftime("%H:%M") == "15:00"
    assert DateTime.shift_zone!(finish, @timezone) |> Calendar.strftime("%H:%M") == "15:30"
  end
end
