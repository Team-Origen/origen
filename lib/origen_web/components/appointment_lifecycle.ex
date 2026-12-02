defmodule OrigenWeb.Components.AppointmentLifecycle do
  use OrigenWeb, :html

  alias OrigenWeb.Components.AppointmentState

  attr :appointment, :map, required: true
  attr :timezone, :string, required: true
  attr :id_prefix, :string, default: "professional-history-appointment"
  attr :professional_name, :string, default: nil
  attr :professional_history, :boolean, default: false
  attr :hide_appointment_number, :boolean, default: false
  attr :professional_label, :string, default: "Agenda"
  slot :actions

  def history(assigns) do
    ~H"""
    <article
      id={"#{@id_prefix}-#{@appointment.id}"}
      class="rounded-xl border border-stone-200 bg-white p-4 shadow-sm"
    >
      <div class={
        if @professional_history,
          do: "flex flex-row items-start justify-between gap-3",
          else: "flex flex-col gap-3 sm:flex-row sm:items-start sm:justify-between"
      }>
        <div>
          <h3 class="font-semibold text-stone-900">
            {@appointment.consultation_type_name}
            <%= if @professional_history do %>
              — {@appointment.patient_name}
            <% end %>
          </h3>
          <p class="mt-1 text-sm text-stone-600">
            {local_time(@appointment.start_time, @timezone, "%d/%m/%Y · %H:%M")} a {local_time(
              @appointment.end_time,
              @timezone,
              "%H:%M"
            )} hs
          </p>
          <div :if={@actions != []} class="mt-2 flex justify-start">
            {render_slot(@actions)}
          </div>
          <p
            :if={not @professional_history and not @hide_appointment_number}
            class="mt-1 text-xs text-stone-500"
          >
            Turno #{@appointment.id}
          </p>
          <p :if={@professional_name} class="mt-1 text-xs text-stone-500">
            {@professional_label}: {@professional_name}
          </p>
        </div>

        <AppointmentState.badge status={@appointment.status} />
      </div>

      <div
        :if={@appointment.cancellation_origin || @appointment.cancellation_reason}
        class="mt-3 border-t border-stone-100 pt-3 text-sm text-stone-900"
      >
        <p :if={@appointment.cancellation_origin}>
          <span class="font-semibold text-stone-600">Origen:</span>
          {cancellation_origin_label(@appointment.cancellation_origin)}
        </p>
        <p :if={@appointment.cancellation_reason}>
          <span class="font-semibold text-stone-600">Motivo:</span>
          {@appointment.cancellation_reason}
        </p>
      </div>
    </article>
    """
  end

  defp local_time(datetime, timezone, format),
    do: datetime |> DateTime.shift_zone!(timezone) |> Calendar.strftime(format)

  defp cancellation_origin_label("professional"), do: "Profesional"
  defp cancellation_origin_label("secretary"), do: "Secretaría"
  defp cancellation_origin_label("patient"), do: "Paciente"
  defp cancellation_origin_label(origin) when is_binary(origin), do: origin
  defp cancellation_origin_label(_origin), do: "Sin origen informado"
end
