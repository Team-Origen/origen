defmodule OrigenWeb.SecretaryAgendaLive do
  @moduledoc """
  Centro de agendas operativas para la Secretaría.

  La pantalla consulta el historial operativo con el principal interno
  revalidado por `InternalAuthLive`; no resuelve solicitudes pendientes y
  delega todas las transiciones al contexto `Origen.Booking`.
  """

  use OrigenWeb, :live_view

  on_mount {OrigenWeb.InternalAuthLive, :ensure_authenticated}

  alias Origen.Appointments.Calendar, as: AppointmentCalendar
  alias Origen.Booking
  alias OrigenWeb.AppointmentFilters
  alias OrigenWeb.Components.AgendaAttendance
  alias OrigenWeb.Components.AppointmentFiltersForm
  alias OrigenWeb.Components.AppointmentState

  @lifecycle_statuses ~w(requested confirmed)

  # Agenda keeps its daily navigation as the date filter and lists the day
  # chronologically by default (#619).
  @initial_sort "asc"

  defp secretary_identity(principal) do
    case Origen.Accounts.get_own_navigation_identity(principal) do
      {:ok, identity} -> identity
      {:error, _} -> nil
    end
  end

  @impl true
  def mount(_params, _session, socket) do
    if socket.assigns.current_role == :secretary do
      {:ok,
       socket
       |> assign(:secretary_identity, secretary_identity(socket.assigns.current_internal_session))
       |> assign(
         selected_appointment: nil,
         page_title: "Agenda del centro",
         date: organization_today(),
         appointments: [],
         day_appointments: [],
         history: [],
         filters: AppointmentFilters.defaults(@initial_sort),
         filter_options: AppointmentFilters.options([]),
         history_error: nil,
         cancellation_appointment_id: nil,
         cancellation_reason: "",
         feedback: nil,
         organization_timezone: Application.fetch_env!(:origen, :organization_timezone),
         professional_names: %{}
       )
       |> load_history()}
    else
      {:ok, redirect(socket, to: "/")}
    end
  end

  @impl true
  def handle_event("open_turn_detail", %{"appointment_id" => id}, socket) do
    appointment =
      Enum.find(socket.assigns.appointments ++ socket.assigns.history, fn appointment ->
        to_string(appointment.id) == id
      end)

    {:noreply, assign(socket, selected_appointment: appointment)}
  end

  def handle_event("close_turn_detail", _params, socket) do
    {:noreply, assign(socket, selected_appointment: nil)}
  end

  @impl true
  def handle_event("change_date", %{"date" => date}, socket) do
    case Date.from_iso8601(date) do
      {:ok, parsed_date} ->
        {:noreply, assign(socket, date: parsed_date) |> load_history()}

      {:error, _} ->
        {:noreply, put_flash(socket, :error, "La fecha de la agenda no es válida.")}
    end
  end

  def handle_event("prev_day", _params, socket), do: move_date(socket, -1)
  def handle_event("next_day", _params, socket), do: move_date(socket, 1)

  def handle_event("today", _params, socket) do
    {:noreply, assign(socket, date: organization_today()) |> load_history()}
  end

  def handle_event("retry", _params, socket), do: {:noreply, load_history(socket)}

  def handle_event("filter", %{"filters" => params}, socket) do
    filters = AppointmentFilters.normalize(params, @initial_sort)
    {:noreply, socket |> assign(filters: filters) |> assign_visible_appointments()}
  end

  def handle_event("clear_filters", _params, socket) do
    filters = AppointmentFilters.defaults(socket.assigns.filters["sort"])
    {:noreply, socket |> assign(filters: filters) |> assign_visible_appointments()}
  end

  def handle_event("open_cancellation", %{"appointment_id" => id}, socket) do
    case parse_id(id) do
      {:ok, appointment_id} ->
        socket = load_history(socket)

        eligible? =
          Enum.any?(socket.assigns.appointments, fn appointment ->
            appointment.id == appointment_id and cancellable?(appointment, socket.assigns.now)
          end)

        {:noreply,
         assign(socket,
           cancellation_appointment_id: if(eligible?, do: appointment_id),
           cancellation_reason: ""
         )}

      :error ->
        {:noreply, put_flash(socket, :error, "El identificador del turno no es válido.")}
    end
  end

  def handle_event("cancel_cancellation", _params, socket) do
    {:noreply, assign(socket, cancellation_appointment_id: nil, cancellation_reason: "")}
  end

  def handle_event(
        "submit_cancellation",
        %{"appointment_id" => id, "cancellation" => %{"reason" => reason}},
        socket
      ) do
    with {:ok, appointment_id} <- parse_id(id),
         {:ok, _appointment} <-
           Booking.cancel_appointment(
             socket.assigns.current_internal_session,
             appointment_id,
             %{reason: reason}
           ) do
      {:noreply,
       socket
       |> assign(cancellation_appointment_id: nil, cancellation_reason: "")
       |> put_flash(:info, "Turno cancelado y conservado en el historial.")
       |> load_history()}
    else
      :error ->
        {:noreply, put_flash(socket, :error, "El identificador del turno no es válido.")}

      {:error, error} ->
        {:noreply,
         socket
         |> assign(cancellation_reason: reason)
         |> load_history()
         |> put_flash(:error, lifecycle_error_message(error))}
    end
  end

  def handle_event(
        "record_attendance",
        %{"appointment_id" => id, "outcome" => outcome},
        socket
      ) do
    with {:ok, appointment_id} <- parse_id(id),
         {:ok, _appointment} <-
           Booking.record_attendance(
             socket.assigns.current_internal_session,
             appointment_id,
             outcome
           ) do
      label = if outcome == "attended", do: "asistencia", else: "ausencia"

      {:noreply,
       socket
       |> put_flash(:info, "Se registró la #{label} del turno.")
       |> load_history()}
    else
      :error ->
        {:noreply, put_flash(socket, :error, "El identificador del turno no es válido.")}

      {:error, reason} ->
        {:noreply,
         socket
         |> load_history()
         |> put_flash(:error, attendance_error_message(reason, outcome))}
    end
  end

  def handle_event(_event, _params, socket), do: {:noreply, socket}

  @impl true
  def handle_info({:agenda_attendance_refresh, generation}, socket) do
    if generation == socket.assigns.attendance_timer_generation do
      {:noreply,
       AgendaAttendance.refresh_timing(
         socket,
         socket.assigns.appointments,
         connected?(socket)
       )}
    else
      {:noreply, socket}
    end
  end

  defp move_date(socket, days) do
    {:noreply, assign(socket, date: Date.add(socket.assigns.date, days)) |> load_history()}
  end

  defp load_history(socket) do
    socket = assign(socket, now: DateTime.utc_now())

    case Booking.list_appointment_history(socket.assigns.current_internal_session) do
      {:ok, history} ->
        day_appointments =
          Enum.filter(history, &same_date?(&1.start_time, socket.assigns.date))

        options = AppointmentFilters.options(history)

        socket
        |> assign(
          history: history,
          day_appointments: day_appointments,
          filter_options: options,
          filters: AppointmentFilters.prune(socket.assigns.filters, options),
          history_error: nil,
          professional_names: professional_names()
        )
        |> assign_visible_appointments()

      {:error, _reason} ->
        socket
        |> assign(
          history: [],
          day_appointments: [],
          appointments: [],
          history_error: :unavailable
        )
        |> AgendaAttendance.refresh_timing([], connected?(socket))
    end
  end

  # Filters only narrow the authorized day list already loaded; they never
  # query or change appointments.
  defp assign_visible_appointments(socket) do
    appointments =
      AppointmentFilters.apply(
        socket.assigns.day_appointments,
        socket.assigns.filters,
        socket.assigns.organization_timezone
      )

    socket
    |> assign(appointments: appointments)
    |> AgendaAttendance.refresh_timing(appointments, connected?(socket))
  end

  defp professional_names do
    case AppointmentCalendar.list_professionals() do
      {:ok, professionals} ->
        Map.new(professionals, fn professional ->
          {to_string(professional.id), professional.name}
        end)

      {:error, _reason} ->
        %{}
    end
  end

  defp same_date?(%DateTime{} = datetime, %Date{} = date) do
    DateTime.shift_zone!(datetime, organization_timezone()) |> DateTime.to_date() == date
  end

  defp same_date?(_datetime, _date), do: false

  defp organization_today do
    organization_timezone() |> DateTime.now!() |> DateTime.to_date()
  end

  defp organization_timezone, do: Application.fetch_env!(:origen, :organization_timezone)

  defp professional_name(%{professional_name: name}, _names), do: name

  defp professional_name(appointment, names),
    do:
      Map.get(
        names,
        to_string(appointment.professional_account_id),
        "Profesional no identificado"
      )

  defp patient_identifier(%{patient_name: name}), do: name

  defp patient_identifier(_appointment), do: "Paciente no identificado"

  defp parse_id(value) when is_binary(value) do
    case Integer.parse(value) do
      {id, ""} when id > 0 -> {:ok, id}
      _ -> :error
    end
  end

  defp parse_id(_value), do: :error

  defp cancellable?(appointment, now) do
    to_string(appointment.status) in @lifecycle_statuses and
      DateTime.compare(now, appointment.start_time) == :lt
  end

  defp attendance_error_message(:attendance_not_allowed, "attended"),
    do: "Solo podés marcar asistencia desde el inicio del turno confirmado."

  defp attendance_error_message(:attendance_not_allowed, "no_show"),
    do: "Solo podés marcar ausencia desde el fin del turno confirmado."

  defp attendance_error_message(reason, _outcome), do: lifecycle_error_message(reason)

  defp lifecycle_error_message(:cancellation_not_allowed),
    do: "Solo podés cancelar un turno solicitado o confirmado antes de su inicio."

  defp lifecycle_error_message(:cancellation_reason_required),
    do: "Indicá un motivo para cancelar el turno."

  defp lifecycle_error_message(:unauthorized), do: "No tenés permiso para operar este turno."

  defp lifecycle_error_message(:invalid_status_transition),
    do: "El estado actual no permite esta operación."

  defp lifecycle_error_message(:appointment_not_found),
    do: "El turno solicitado no fue encontrado."

  defp lifecycle_error_message(:invalid_attendance_outcome),
    do: "El resultado de asistencia no es válido."

  defp lifecycle_error_message(:attendance_not_allowed),
    do:
      "Todavía no podés registrar este resultado: la asistencia se habilita al inicio y la ausencia al finalizar el turno."

  defp lifecycle_error_message(_reason), do: "No se pudo actualizar el ciclo del turno."

  @impl true
  def render(assigns) do
    ~H"""
    <div class="min-h-screen bg-[#F6F6F4] font-inter">
      <OrigenWeb.RoleNavigation.navbar
        role={:secretary}
        active="agenda"
        secretary_identity={@secretary_identity}
      />

      <main class="mx-auto max-w-5xl space-y-6 px-4 py-8 sm:px-6 lg:px-8">
        <header class="rounded-xl border border-stone-200 bg-white p-6 shadow-sm">
          <p class="text-xs font-semibold uppercase tracking-wider text-[#35545A]">Secretaría</p>
          <h1 class="mt-1 text-2xl font-bold text-[#0A3847]">Agenda del centro</h1>
          <p class="mt-2 text-sm text-stone-600">
            Operá turnos de todas las agendas del centro. Las solicitudes pendientes no se aceptan ni se rechazan desde acá.
          </p>
        </header>

        <div
          :if={Phoenix.Flash.get(@flash, :error)}
          id="secretary-agenda-error"
          role="alert"
          class="rounded-lg border border-red-200 bg-red-50 p-4 text-sm text-red-800"
        >
          {Phoenix.Flash.get(@flash, :error)}
        </div>
        <div
          :if={Phoenix.Flash.get(@flash, :info)}
          id="secretary-agenda-info"
          role="status"
          class="rounded-lg border border-emerald-200 bg-emerald-50 p-4 text-sm text-emerald-900"
        >
          {Phoenix.Flash.get(@flash, :info)}
        </div>

        <section
          class="rounded-xl border border-stone-200 bg-white p-5 shadow-sm"
          aria-labelledby="secretary-agenda-date-heading"
        >
          <div class="flex flex-col gap-4 sm:flex-row sm:items-center sm:justify-between">
            <div>
              <h2 id="secretary-agenda-date-heading" class="text-lg font-semibold text-[#0A3847]">
                Agenda del día
              </h2>
              <p class="text-sm text-stone-600">{format_date(@date)}</p>
            </div>
            <div class="flex flex-wrap items-center gap-2">
              <button
                type="button"
                phx-click="prev_day"
                aria-label="Día anterior"
                class="rounded-lg border border-stone-300 px-3 py-2 text-sm text-stone-700 hover:bg-stone-50"
              >Anterior</button>
              <button
                type="button"
                phx-click="today"
                class="rounded-lg border border-stone-300 px-3 py-2 text-sm text-stone-700 hover:bg-stone-50"
              >Hoy</button>
              <form id="secretary-agenda-date-form" phx-change="change_date">
                <label class="sr-only" for="secretary-agenda-date">Seleccionar fecha</label>
                <input
                  id="secretary-agenda-date"
                  type="date"
                  name="date"
                  value={Date.to_iso8601(@date)}
                  class="rounded-lg border-stone-300 bg-white px-3 py-2 text-sm text-stone-900 [color-scheme:light]"
                />
              </form>
              <button
                type="button"
                phx-click="next_day"
                aria-label="Día siguiente"
                class="rounded-lg border border-stone-300 px-3 py-2 text-sm text-stone-700 hover:bg-stone-50"
              >Siguiente</button>
            </div>
          </div>
        </section>

        <AppointmentFiltersForm.filters
          :if={is_nil(@history_error)}
          id="secretary-agenda-filters"
          filters={@filters}
          options={@filter_options}
          active={AppointmentFilters.active?(@filters)}
        />

        <section
          :if={@history_error}
          id="secretary-agenda-history-error"
          role="alert"
          class="rounded-xl border border-red-200 bg-white p-6 text-sm text-red-800"
        >
          No se pudo cargar el historial operativo. Volvé a intentar más tarde.
          <button
            type="button"
            phx-click="retry"
            class="ml-2 font-semibold underline hover:text-red-950 hover:no-underline"
          >Reintentar</button>
        </section>

        <section :if={is_nil(@history_error)} aria-labelledby="secretary-day-heading">
          <div class="mb-3 flex items-center justify-between">
            <div>
              <h2 id="secretary-day-heading" class="text-lg font-semibold text-[#0A3847]">
                Turnos del centro
              </h2>
              <p class="text-sm text-stone-600">Todas las agendas, ordenadas por fecha y hora.</p>
            </div>
            <span class="text-xs text-stone-500">{length(@appointments)} registros</span>
          </div>

          <div
            :if={@day_appointments == []}
            id="secretary-agenda-empty"
            role="status"
            class="rounded-xl border border-dashed border-stone-300 bg-white p-8 text-center text-sm text-stone-600"
          >
            No hay turnos para esta fecha.
          </div>

          <div
            :if={@appointments == [] and @day_appointments != []}
            id="secretary-agenda-no-matches"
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

          <div :if={@appointments != []} id="secretary-agenda-list" class="space-y-3">
            <article
              :for={appointment <- @appointments}
              id={"secretary-appointment-#{appointment.id}"}
              class="rounded-xl border border-stone-200 bg-white p-4 shadow-sm"
            >
              <div class="flex flex-col gap-3 sm:flex-row sm:items-start sm:justify-between">
                <div>
                  <h3 class="font-semibold text-stone-900">{appointment.consultation_type_name}</h3>
                  <p
                    id={"secretary-patient-#{appointment.id}"}
                    class="mt-1 text-sm font-medium text-stone-700"
                  >
                    {patient_identifier(appointment)}
                  </p>
                  <p class="mt-1 text-sm text-stone-600">
                    {local_time(appointment.start_time, @organization_timezone, "%d/%m/%Y · %H:%M")} a {local_time(
                      appointment.end_time,
                      @organization_timezone,
                      "%H:%M"
                    )} hs
                  </p>
                  <p class="mt-1 text-xs text-stone-500">
                    Profesional: {professional_name(appointment, @professional_names)}
                  </p>
                </div>
                <AppointmentState.badge status={appointment.status} />
              </div>

              <div class="mt-4 flex flex-wrap gap-2 border-t border-stone-100 pt-4">
                <button
                  :if={cancellable?(appointment, @now)}
                  type="button"
                  id={"cancel-appointment-#{appointment.id}"}
                  phx-click="open_cancellation"
                  phx-value-appointment_id={appointment.id}
                  class="rounded-md border border-rose-300 px-3 py-2 text-xs font-semibold text-rose-700 hover:bg-rose-50"
                >Cancelar con motivo</button>
                <AgendaAttendance.actions
                  appointment={appointment}
                  timezone={@organization_timezone}
                  now={@current_time}
                  variant={:secretary}
                />
                <OrigenWeb.AppointmentPaymentComponent.detail_button
                  id={"view-turn-#{appointment.id}"}
                  appointment_id={appointment.id}
                />
              </div>

              <.form
                :if={
                  @cancellation_appointment_id == appointment.id and cancellable?(appointment, @now)
                }
                for={%{}}
                as={:cancellation}
                id={"appointment-cancellation-form-#{appointment.id}"}
                phx-submit="submit_cancellation"
                class="mt-3 space-y-2 rounded-lg border border-rose-100 bg-rose-50 p-3"
              >
                <input type="hidden" name="appointment_id" value={appointment.id} />
                <p
                  id={"cancellation-patient-#{appointment.id}"}
                  class="text-sm font-semibold text-rose-900"
                >
                  {patient_identifier(appointment)}
                </p>
                <label
                  for={"cancellation-reason-#{appointment.id}"}
                  class="block text-xs font-semibold text-rose-900"
                >Motivo de la cancelación (obligatorio)</label>
                <textarea
                  id={"cancellation-reason-#{appointment.id}"}
                  name="cancellation[reason]"
                  rows="2"
                  required
                  placeholder="Escribí el motivo de la cancelación"
                  class="w-full rounded-md border-rose-200 bg-white text-stone-900 placeholder:text-stone-500 text-sm"
                >{@cancellation_reason}</textarea>
                <p class="text-xs text-rose-800">
                  El motivo queda visible en el historial autorizado del paciente.
                </p>
                <div class="flex gap-2">
                  <.button type="submit" color="danger" size="sm">Confirmar cancelación</.button>
                  <.button
                    type="button"
                    color="secondary"
                    variant="outline"
                    size="sm"
                    phx-click="cancel_cancellation"
                  >Volver</.button>
                </div>
              </.form>
            </article>
          </div>
        </section>

        <.live_component
          :if={@selected_appointment}
          module={OrigenWeb.AppointmentPaymentComponent}
          id={"payment-#{@selected_appointment.id}"}
          appointment={@selected_appointment}
          principal={@current_internal_session}
          timezone={@organization_timezone}
          professional_name={professional_name(@selected_appointment, @professional_names)}
        />
      </main>
    </div>
    """
  end

  defp format_date(%Date{} = date), do: Calendar.strftime(date, "%d/%m/%Y")

  defp local_time(datetime, timezone, format),
    do: datetime |> DateTime.shift_zone!(timezone) |> Calendar.strftime(format)
end
