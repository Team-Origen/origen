defmodule OrigenWeb.Components.AgendaAttendance do
  @moduledoc """
  Shared presentation and timing rules for staff attendance actions.

  The component only controls what the agenda presents. The LiveViews also use
  the pure availability functions before dispatching an operation; the Booking
  context remains the final authority for authorization and lifecycle state.
  """

  use OrigenWeb, :html

  @type availability :: %{
          attended: boolean(),
          no_show: boolean(),
          start_time: DateTime.t(),
          end_time: DateTime.t()
        }

  attr :appointment, :map, required: true
  attr :timezone, :string, required: true
  attr :now, :any, required: true
  attr :variant, :atom, default: :professional, values: [:professional, :secretary]

  @doc "Renders the attendance actions for a confirmed appointment only."
  def actions(assigns) do
    assigns = assign(assigns, :availability, availability(assigns.appointment, assigns.now))

    ~H"""
    <%= if @availability do %>
      <%= if not @availability.attended or not @availability.no_show do %>
        <p
          id={availability_id(@appointment)}
          class="basis-full text-xs text-stone-600"
        >
          {availability_message(@availability, @timezone)}
        </p>
      <% end %>

      <button
        type="button"
        id={"record-attendance-#{@appointment.id}"}
        phx-click="record_attendance"
        phx-value-appointment_id={@appointment.id}
        phx-value-outcome="attended"
        disabled={not @availability.attended}
        aria-describedby={if @availability.attended, do: nil, else: availability_id(@appointment)}
        class={action_class(:attended, @availability.attended, @variant)}
      >
        Marcar asistencia
      </button>
      <button
        type="button"
        id={"record-no-show-#{@appointment.id}"}
        phx-click="record_attendance"
        phx-value-appointment_id={@appointment.id}
        phx-value-outcome="no_show"
        disabled={not @availability.no_show}
        aria-describedby={if @availability.no_show, do: nil, else: availability_id(@appointment)}
        class={action_class(:no_show, @availability.no_show, @variant)}
      >
        Marcar ausencia
      </button>
    <% end %>
    """
  end

  @doc "Returns the server-time availability of each staff attendance action."
  @spec availability(map(), DateTime.t()) :: availability() | nil
  def availability(
        %{status: status, start_time: start_time, end_time: end_time},
        %DateTime{} = now
      )
      when status in ["confirmed", :confirmed] and is_struct(start_time, DateTime) and
             is_struct(end_time, DateTime) do
    %{
      attended: DateTime.compare(now, start_time) in [:eq, :gt],
      no_show: DateTime.compare(now, end_time) in [:eq, :gt],
      start_time: start_time,
      end_time: end_time
    }
  end

  def availability(_appointment, _now), do: nil

  @doc "Returns the next persisted threshold relevant to a visible confirmed appointment."
  @spec next_threshold([map()], DateTime.t()) :: DateTime.t() | nil
  def next_threshold(appointments, %DateTime{} = now) do
    appointments
    |> Enum.flat_map(fn appointment ->
      case availability(appointment, now) do
        nil -> []
        %{attended: false, start_time: start_time} -> [start_time]
        %{no_show: false, end_time: end_time} -> [end_time]
        _available -> []
      end
    end)
    |> Enum.min_by(&DateTime.to_unix(&1, :microsecond), fn -> nil end)
  end

  @doc "Refreshes server-time presentation and replaces the view's single boundary timer."
  def refresh_timing(socket, appointments, connected?) do
    cancel_timer(socket.assigns[:attendance_timer_ref])

    generation = (socket.assigns[:attendance_timer_generation] || 0) + 1
    now = server_now()

    timer_ref =
      if connected? do
        case next_threshold(appointments, now) do
          nil ->
            nil

          threshold ->
            Process.send_after(
              self(),
              {:agenda_attendance_refresh, generation},
              delay_ms(threshold, now)
            )
        end
      else
        nil
      end

    Phoenix.Component.assign(socket,
      current_time: now,
      attendance_timer_generation: generation,
      attendance_timer_ref: timer_ref
    )
  end

  @doc "The authoritative wall clock used by the lifecycle's default server time."
  def server_now, do: DateTime.utc_now()

  defp availability_message(
         %{attended: false, no_show: false, start_time: start, end_time: finish},
         timezone
       ) do
    "Podés marcar asistencia desde #{local_time(start, timezone)} y ausencia desde #{local_time(finish, timezone)}"
  end

  defp availability_message(%{no_show: false, end_time: finish}, timezone) do
    "Podés marcar ausencia desde #{local_time(finish, timezone)}"
  end

  defp availability_message(_availability, _timezone), do: nil

  defp local_time(datetime, timezone),
    do: datetime |> DateTime.shift_zone!(timezone) |> Calendar.strftime("%H:%M")

  defp availability_id(appointment), do: "attendance-availability-#{appointment.id}"

  defp action_class(:attended, true, :professional),
    do:
      "rounded-md border border-emerald-300 px-2.5 py-1 text-xs font-semibold text-emerald-800 hover:bg-emerald-50 focus-visible:outline-2 focus-visible:outline-offset-2"

  defp action_class(:no_show, true, :professional),
    do:
      "rounded-md border border-amber-300 px-2.5 py-1 text-xs font-semibold text-amber-800 hover:bg-amber-50 focus-visible:outline-2 focus-visible:outline-offset-2"

  defp action_class(:attended, true, :secretary),
    do:
      "rounded-md border border-emerald-300 px-3 py-2 text-xs font-semibold text-emerald-800 hover:bg-emerald-50 focus-visible:outline-2 focus-visible:outline-offset-2"

  defp action_class(:no_show, true, :secretary),
    do:
      "rounded-md border border-amber-300 px-3 py-2 text-xs font-semibold text-amber-800 hover:bg-amber-50 focus-visible:outline-2 focus-visible:outline-offset-2"

  defp action_class(_outcome, false, :professional),
    do:
      "cursor-not-allowed rounded-md border border-stone-300 bg-stone-100 px-2.5 py-1 text-xs font-semibold text-stone-500"

  defp action_class(_outcome, false, :secretary),
    do:
      "cursor-not-allowed rounded-md border border-stone-300 bg-stone-100 px-3 py-2 text-xs font-semibold text-stone-500"

  defp delay_ms(threshold, now) do
    microseconds = max(DateTime.diff(threshold, now, :microsecond), 0)
    max(div(microseconds + 999, 1000), 1)
  end

  defp cancel_timer(nil), do: :ok
  defp cancel_timer(ref), do: Process.cancel_timer(ref)
end
