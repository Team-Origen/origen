defmodule OrigenWeb.Components.PatientManagementComponents do
  @moduledoc """
  Shared patient-detail presentation and access maintenance controls.
  """

  use OrigenWeb, :html

  attr :patient, :map, required: true
  attr :role, :atom, required: true, values: [:professional, :secretary]
  attr :access_action, :atom, default: nil
  attr :access_form, :map, default: nil
  attr :access_error, :string, default: nil
  attr :academic_access_url, :string, default: nil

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
        <p class="text-sm text-text-muted dark:text-gray-300">
          Las acciones de acceso comprueban la identidad antes de enviar un enlace de un solo uso.
        </p>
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

      <div
        :if={@role == :secretary and @academic_access_url}
        id="secretary-academic-access"
        phx-hook=".PatientManagementAcademicAccessCopy"
        class="flex flex-col gap-3 rounded-lg border border-border bg-surface-muted p-4 dark:border-gray-700 dark:bg-gray-800"
        role="status"
      >
        <label
          for="secretary-academic-access-url"
          class="text-sm font-medium text-text dark:text-gray-100"
        >
          Enlace de comprobación de posesión
        </label>
        <input
          id="secretary-academic-access-url"
          type="text"
          value={@academic_access_url}
          readonly
          autocomplete="off"
          spellcheck="false"
          aria-describedby="secretary-academic-access-help"
          class="w-full min-w-0 rounded-md border border-border p-2 text-sm text-text dark:text-gray-100 focus:ring-2 focus:ring-primary"
        />
        <p id="secretary-academic-access-help" class="text-xs text-text-muted dark:text-gray-300">
          Solo para pacientes ficticios en la modalidad académica. Conserva su vencimiento y uso único; no se vuelve a mostrar al recargar. No lo compartas ni lo incluyas en capturas.
        </p>
        <div class="flex flex-wrap items-center gap-3">
          <.button type="button" id="copy-secretary-academic-access" size="sm">
            Copiar enlace
          </.button>
          <.link
            id="secretary-academic-link"
            href={@academic_access_url}
            target="_blank"
            rel="noopener noreferrer"
            class="text-sm text-primary underline underline-offset-4"
          >
            Abrir acceso
          </.link>
        </div>
        <p
          id="secretary-academic-copy-status"
          role="status"
          aria-live="polite"
          class="text-sm text-text-muted dark:text-gray-300"
        >
        </p>
      </div>
      <script
        :if={@role == :secretary and @academic_access_url}
        :type={Phoenix.LiveView.ColocatedHook}
        name=".PatientManagementAcademicAccessCopy"
      >
        export default {
          mounted() {
            this.copy = async () => {
              const input = this.el.querySelector("#secretary-academic-access-url");
              const status = this.el.querySelector("#secretary-academic-copy-status");
              const value = input.value;
              try {
                await navigator.clipboard.writeText(value);
                if (input.isConnected && input.value === value) status.textContent = "Enlace copiado.";
              } catch (_) {
                if (input.isConnected && input.value === value) {
                  input.focus();
                  input.select();
                  status.textContent = "No se pudo copiar automáticamente. Copiá el enlace seleccionado.";
                }
              }
            };
            this.el.querySelector("#copy-secretary-academic-access").addEventListener("click", this.copy);
          },
          updated() {
            this.el.querySelector("#secretary-academic-copy-status").textContent = "";
          },
          destroyed() {
            this.el.querySelector("#copy-secretary-academic-access")?.removeEventListener("click", this.copy);
          }
        }
      </script>

      <div class="flex flex-wrap gap-2">
        <.button
          :if={is_nil(@patient.email) and is_nil(@access_action)}
          id="btn-open-link-access"
          color="secondary"
          variant="outline"
          size="sm"
          phx-click="open_link_access"
        >
          Vincular correo de acceso
        </.button>
        <.button
          :if={not is_nil(@patient.email) and is_nil(@access_action)}
          id="btn-open-replace-access"
          color="secondary"
          variant="outline"
          size="sm"
          phx-click="open_replace_access"
        >
          Reemplazar correo de acceso
        </.button>
      </div>

      <section
        :if={@access_action == :link}
        id="link-access-section"
        aria-labelledby="link-access-heading"
        class="flex flex-col gap-3 rounded-lg border border-border bg-surface-muted p-4 dark:border-gray-700 dark:bg-gray-800"
      >
        <h3 id="link-access-heading" class="text-sm font-semibold text-text dark:text-gray-100">
          Vincular correo de acceso personal (Magic Link)
        </h3>
        <p class="text-xs text-text-muted dark:text-gray-300">
          Comprobá la identidad del paciente antes de vincular. Se enviará un enlace de un solo uso para verificar posesión.
        </p>
        <.alert :if={@access_error} id="link-access-error" color="danger" variant="callout" with_icon>
          {@access_error}
        </.alert>
        <.form
          for={@access_form}
          id="link-access-form"
          phx-change="validate_link_access"
          phx-submit="submit_link_access"
          class="flex flex-col gap-3"
        >
          <.field
            field={@access_form[:email]}
            type="email"
            label="Correo electrónico personal"
            placeholder="paciente@ejemplo.com"
            autocomplete="email"
            required
            no_margin
          />
          <div class="flex flex-wrap justify-end gap-2">
            <.button
              type="button"
              id="cancel-link-access"
              color="secondary"
              variant="outline"
              size="sm"
              phx-click="cancel_access_action"
            >
              Cancelar
            </.button>
            <.button
              type="submit"
              id="submit-link-access"
              color="primary"
              size="sm"
              class="max-w-full whitespace-normal text-center"
            >
              Vincular y enviar Magic Link
            </.button>
          </div>
        </.form>
      </section>

      <section
        :if={@access_action == :replace}
        id="replace-access-section"
        aria-labelledby="replace-access-heading"
        class="flex flex-col gap-3 rounded-lg border border-border bg-surface-muted p-4 dark:border-gray-700 dark:bg-gray-800"
      >
        <h3 id="replace-access-heading" class="text-sm font-semibold text-text dark:text-gray-100">
          Reemplazar correo de acceso personal
        </h3>
        <p class="text-xs text-text-muted dark:text-gray-300">
          El reemplazo invalidará inmediatamente los enlaces y sesiones web anteriores del paciente. Se requiere motivo justificado.
        </p>
        <.alert
          :if={@access_error}
          id="replace-access-error"
          color="danger"
          variant="callout"
          with_icon
        >
          {@access_error}
        </.alert>
        <.form
          for={@access_form}
          id="replace-access-form"
          phx-change="validate_replace_access"
          phx-submit="submit_replace_access"
          class="flex flex-col gap-3"
        >
          <.field
            field={@access_form[:new_email]}
            type="email"
            label="Nuevo correo electrónico personal"
            placeholder="nuevo.paciente@ejemplo.com"
            autocomplete="email"
            required
            no_margin
          />
          <.field
            field={@access_form[:reason]}
            type="text"
            label="Motivo del reemplazo (obligatorio)"
            placeholder="Ej: Solicitud presencial por cambio de casilla"
            required
            no_margin
          />
          <div class="flex flex-wrap justify-end gap-2">
            <.button
              type="button"
              id="cancel-replace-access"
              color="secondary"
              variant="outline"
              size="sm"
              phx-click="cancel_access_action"
            >
              Cancelar
            </.button>
            <.button
              type="submit"
              id="submit-replace-access"
              color="primary"
              size="sm"
              class="max-w-full whitespace-normal text-center"
            >
              Confirmar reemplazo y enviar Magic Link
            </.button>
          </div>
        </.form>
      </section>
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
