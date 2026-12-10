defmodule OrigenWeb.Components.OperationalHistory do
  use OrigenWeb, :html

  alias OrigenWeb.Components.AppointmentLifecycle

  attr :role, :atom, required: true, values: [:professional, :secretary]
  attr :history, :list, required: true
  attr :history_error, :atom, default: nil
  attr :organization_timezone, :string, required: true

  attr :total_count, :integer,
    default: nil,
    doc: "Rows before filtering; when it exceeds the shown rows, an empty list means no matches."

  slot :filters, doc: "Optional filter controls rendered between the header and the list."

  def history(assigns) do
    assigns = assign(assigns, :total, assigns.total_count || length(assigns.history))

    ~H"""
    <section
      id={history_id(@role)}
      aria-labelledby={history_heading_id(@role)}
    >
      <div class="mb-3 flex items-center justify-between">
        <div>
          <h1 id={history_heading_id(@role)} class="text-2xl font-bold text-[#0A3847]">
            {history_title(@role)}
          </h1>
          <p class="mt-1 text-sm text-stone-600">{history_description(@role)}</p>
        </div>
        <span :if={is_nil(@history_error)} class="text-xs text-stone-500">
          {length(@history)} registros
        </span>
      </div>

      <div :if={@filters != []} class="mb-4">{render_slot(@filters)}</div>

      <div
        :if={@history_error}
        id={history_error_id(@role)}
        role="alert"
        class="rounded-xl border border-red-200 bg-white p-6 text-sm text-red-800"
      >
        No se pudo cargar el historial operativo. Volvé a intentar más tarde.
        <button
          :if={@role == :secretary}
          type="button"
          phx-click="retry"
          class="ml-2 font-semibold underline hover:text-red-950 hover:no-underline"
        >
          Reintentar
        </button>
      </div>

      <div
        :if={is_nil(@history_error) and @history == [] and @total == 0}
        id={history_empty_id(@role)}
        class="rounded-xl border border-dashed border-stone-300 bg-white p-8 text-center text-sm text-stone-600"
      >
        {history_empty_message(@role)}
      </div>

      <div
        :if={is_nil(@history_error) and @history == [] and @total > 0}
        id={"#{history_id_prefix(@role)}-no-matches"}
        role="status"
        class="rounded-xl border border-dashed border-stone-300 bg-white p-8 text-center text-sm text-stone-600"
      >
        Ningún turno coincide con los filtros seleccionados. Ajustalos o
        <button
          type="button"
          phx-click="clear_filters"
          class="font-semibold underline hover:no-underline"
        >Limpiar filtros</button>
      </div>

      <div
        :if={is_nil(@history_error) and @history != []}
        id={history_list_id(@role)}
        class="space-y-3"
      >
        <%= if @role == :professional do %>
          <div :for={appointment <- @history}>
            <AppointmentLifecycle.history
              appointment={appointment}
              timezone={@organization_timezone}
              professional_history={true}
            >
              <:actions>
                <OrigenWeb.AppointmentPaymentComponent.detail_button
                  id={"history-view-turn-#{appointment.id}"}
                  appointment_id={appointment.id}
                />
              </:actions>
            </AppointmentLifecycle.history>
          </div>
        <% else %>
          <div
            :for={appointment <- @history}
            id={"secretary-history-appointment-#{appointment.id}-wrapper"}
          >
            <p class="mb-2 text-sm font-semibold text-stone-700">
              {appointment.patient_name}
            </p>
            <AppointmentLifecycle.history
              appointment={appointment}
              timezone={@organization_timezone}
              id_prefix="secretary-history-appointment"
              professional_name={appointment.professional_name}
              hide_appointment_number={true}
              professional_label="Profesional"
            />
            <OrigenWeb.AppointmentPaymentComponent.detail_button
              id={"history-view-turn-#{appointment.id}"}
              appointment_id={appointment.id}
            />
          </div>
        <% end %>
      </div>
    </section>
    """
  end

  defp history_id_prefix(:professional), do: "professional-history"
  defp history_id_prefix(:secretary), do: "secretary-history"

  defp history_id(:professional), do: "professional-appointment-history"
  defp history_id(:secretary), do: "secretary-appointment-history"

  defp history_heading_id(:professional), do: "professional-history-heading"
  defp history_heading_id(:secretary), do: "secretary-history-heading"

  defp history_title(:professional), do: "Historial operativo"
  defp history_title(:secretary), do: "Historial operativo del centro"

  defp history_description(:professional),
    do: "Consultá los estados y resultados de los turnos de tu propia agenda."

  defp history_description(:secretary),
    do: "Estados, origen y motivo de todas las agendas autorizadas."

  defp history_error_id(:professional), do: "professional-history-error"
  defp history_error_id(:secretary), do: "secretary-history-error"

  defp history_empty_id(:professional), do: "professional-history-empty"
  defp history_empty_id(:secretary), do: "secretary-history-empty"

  defp history_list_id(:professional), do: "professional-history-list"
  defp history_list_id(:secretary), do: "secretary-history-list"

  defp history_empty_message(:professional),
    do: "Todavía no hay registros en el historial de tu agenda."

  defp history_empty_message(:secretary),
    do: "Todavía no hay registros en el historial del centro."
end
