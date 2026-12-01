defmodule OrigenWeb.Components.PatientManagementComponents do
  @moduledoc """
  Shared patient-detail presentation and access maintenance controls.
  """

  use OrigenWeb, :html

  attr :patient, :map, required: true

  def access_maintenance(assigns) do
    ~H"""
    <section
      id="patient-access-maintenance"
      aria-labelledby="patient-access-heading"
      class="space-y-4"
    >
      <div>
        <h2 id="patient-access-heading" class="text-xl font-semibold text-text dark:text-gray-100">
          Acceso del paciente
        </h2>
      </div>

      <dl class="grid gap-x-4 gap-y-3 text-sm sm:grid-cols-[13rem_1fr] sm:items-baseline">
        <dt class="font-medium text-text-muted dark:text-gray-300">Correo de acceso</dt>
        <dd id="patient-detail-email" class="text-text dark:text-gray-100">
          <%= if @patient.email do %>
            {@patient.email}
          <% else %>
            <span class="italic text-text-muted dark:text-gray-400">Sin acceso web vinculado</span>
          <% end %>
        </dd>

        <dt class="font-medium text-text-muted dark:text-gray-300">Estado de acceso</dt>
        <dd id="patient-detail-access-status">
          <.badge
            color={access_status_color(@patient.access_status)}
            variant="soft"
            size="sm"
            dot
            label={access_status_label(@patient.access_status)}
            role="status"
          />
        </dd>
      </dl>
    </section>
    """
  end

  defp access_status_label(:unlinked), do: "Sin acceso"
  defp access_status_label(:pending_verification), do: "Pendiente de verificación"
  defp access_status_label(:verified), do: "Acceso verificado"
  defp access_status_label(_), do: "Estado de acceso desconocido"

  defp access_status_color(:unlinked), do: "gray"
  defp access_status_color(:pending_verification), do: "warning"
  defp access_status_color(:verified), do: "success"
  defp access_status_color(_), do: "gray"
end
