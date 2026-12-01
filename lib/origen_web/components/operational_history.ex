defmodule OrigenWeb.Components.OperationalHistory do
  use OrigenWeb, :html

  alias OrigenWeb.Components.AppointmentLifecycle

  attr :history, :list, required: true
  attr :history_error, :atom, default: nil
  attr :organization_timezone, :string, required: true

  def history(assigns) do
    ~H"""
    <section id="secretary-appointment-history" aria-labelledby="secretary-history-heading">
      <div class="mb-3 flex items-center justify-between">
        <div>
          <h1 id="secretary-history-heading" class="text-2xl font-bold text-[#0A3847]">
            Historial operativo del centro
          </h1>
          <p class="mt-1 text-sm text-stone-600">
            Estados, origen y motivo de todas las agendas autorizadas.
          </p>
        </div>
        <span :if={is_nil(@history_error)} class="text-xs text-stone-500">
          {length(@history)} registros
        </span>
      </div>

      <div
        :if={@history_error}
        id="secretary-history-error"
        role="alert"
        class="rounded-xl border border-red-200 bg-white p-6 text-sm text-red-800"
      >
        No se pudo cargar el historial operativo. Volvé a intentar más tarde.
        <button type="button" phx-click="retry" class="ml-2 font-semibold underline">
          Reintentar
        </button>
      </div>

      <div
        :if={is_nil(@history_error) and @history == []}
        id="secretary-history-empty"
        class="rounded-xl border border-dashed border-stone-300 bg-white p-8 text-center text-sm text-stone-600"
      >
        Todavía no hay registros en el historial del centro.
      </div>

      <div
        :if={is_nil(@history_error) and @history != []}
        id="secretary-history-list"
        class="space-y-3"
      >
        <div
          :for={appointment <- @history}
          id={"secretary-history-appointment-#{appointment.id}-wrapper"}
        >
          <p class="mb-2 text-sm font-semibold text-stone-700">{appointment.patient_name}</p>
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
      </div>
    </section>
    """
  end
end
