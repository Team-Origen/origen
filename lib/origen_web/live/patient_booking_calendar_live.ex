defmodule OrigenWeb.PatientBookingCalendarLive do
  use OrigenWeb, :live_view

  alias Origen.{Appointments.Calendar, ConsultationTypes, Patients}
  alias OrigenWeb.ProfessionalBookingDemoSteps

  @generic_booking_error "No se pudo completar la reserva. Volvé a intentar más tarde."
  @stale_slot_error "Ese horario ya no está disponible. Actualizamos la disponibilidad; elegí otro horario."
  @refresh_interval_ms 5_000

  @impl true
  def mount(_params, session, socket) do
    email = session["patient_email"]
    profile = if(email, do: resolve_profile(email))
    ready? = profile != nil and Patients.ready_for_booking?(profile)
    {profs, professionals_error} = list_professionals()
    default_prof = List.first(profs)

    {types, agenda_interval_minutes, catalog_error} =
      if default_prof, do: fetch_catalog(default_prof.id), else: {[], 30, nil}

    default_type = List.first(types)

    {:ok,
     assign(socket,
       email: email,
       step: 1,
       profile: profile,
       ready?: ready?,
       professionals: profs,
       professionals_error: professionals_error,
       prof_id: default_prof && default_prof.id,
       consultation_types: types,
       catalog_error: catalog_error,
       selected_type_id: default_type && default_type.id,
       selected_type: default_type,
       agenda_interval_minutes: agenda_interval_minutes,
       date: next_weekday(Date.utc_today()),
       selected_slot: nil,
       booking_result: nil,
       booking_in_progress?: false
     )
     |> load_schedule()
     |> schedule_refresh()}
  end

  @impl true
  def handle_info(:refresh, socket) do
    socket =
      socket
      |> load_schedule()
      |> reconcile_selected_slot()
      |> schedule_refresh()

    {:noreply, socket}
  end

  @impl true
  def handle_event(event, _params, %{assigns: %{booking_result: result}} = socket)
      when not is_nil(result) and event != "clear_slot",
      do: {:noreply, socket}

  def handle_event("next_booking_step", _params, socket) do
    step = socket.assigns.step

    allowed? =
      case step do
        1 -> not is_nil(socket.assigns.prof_id)
        2 -> not is_nil(socket.assigns.selected_type) and is_nil(socket.assigns.catalog_error)
        3 -> not is_nil(socket.assigns.selected_slot) and is_nil(socket.assigns.error)
        _ -> false
      end

    {:noreply, if(allowed?, do: assign(socket, step: step + 1), else: socket)}
  end

  def handle_event("go_booking_step", %{"step" => value}, socket) when is_binary(value) do
    case Integer.parse(value) do
      {step, ""} when step >= 1 and step < socket.assigns.step ->
        {:noreply, assign(socket, step: step) |> clear_flash(:error)}

      _ ->
        {:noreply, socket}
    end
  end

  def handle_event("select_consultation", %{"id" => id}, socket),
    do: handle_event("change_type", %{"type_id" => id}, socket)

  def handle_event("change_booking_date", params, socket),
    do: handle_event("change_date", params, socket)

  def handle_event("select_booking_slot", %{"id" => id}, socket),
    do: handle_event("select_slot", %{"slot_id" => id}, socket)

  def handle_event("select_professional", %{"id" => id}, socket),
    do: handle_event("change_prof", %{"prof_id" => id}, socket)

  def handle_event("change_prof", %{"prof_id" => id}, socket) do
    case Enum.find(socket.assigns.professionals, &same_id?(&1.id, id)) do
      nil ->
        {:noreply, socket}

      professional ->
        {types, agenda_interval_minutes, catalog_error} = fetch_catalog(professional.id)
        type = List.first(types)

        {:noreply,
         assign(socket,
           step: 1,
           prof_id: professional.id,
           consultation_types: types,
           catalog_error: catalog_error,
           selected_type_id: type && type.id,
           selected_type: type,
           agenda_interval_minutes: agenda_interval_minutes,
           selected_slot: nil,
           booking_result: nil,
           booking_in_progress?: false
         )
         |> load_schedule()
         |> clear_flash(:error)}
    end
  end

  def handle_event("change_type", %{"type_id" => id}, socket) do
    case Enum.find(socket.assigns.consultation_types, &same_id?(&1.id, id)) do
      nil ->
        {:noreply, socket}

      type ->
        {:noreply,
         assign(socket,
           step: 2,
           selected_type_id: type.id,
           selected_type: type,
           selected_slot: nil,
           booking_result: nil,
           booking_in_progress?: false
         )
         |> load_schedule()
         |> clear_flash(:error)}
    end
  end

  def handle_event("change_date", %{"date" => value}, socket) do
    case parse_date(value) do
      {:ok, date} ->
        {:noreply,
         assign(socket,
           step: min(socket.assigns.step, 3),
           date: date,
           selected_slot: nil,
           booking_result: nil,
           booking_in_progress?: false
         )
         |> load_schedule()
         |> clear_flash(:error)}

      _ ->
        {:noreply, socket}
    end
  end

  def handle_event("nav_date", %{"step" => step}, socket) do
    case navigation_step(step) do
      {:ok, step} ->
        {:noreply,
         assign(socket,
           step: min(socket.assigns.step, 3),
           date: Date.add(socket.assigns.date, step),
           selected_slot: nil,
           booking_result: nil,
           booking_in_progress?: false
         )
         |> load_schedule()
         |> clear_flash(:error)}

      :error ->
        {:noreply, socket}
    end
  end

  def handle_event("select_slot", _params, %{assigns: %{step: step}} = socket) when step != 3,
    do: {:noreply, socket}

  def handle_event("select_slot", %{"slot_id" => id}, socket) do
    case Enum.find(
           (socket.assigns.schedule && socket.assigns.schedule.slots) || [],
           &same_id?(&1.id, id)
         ) do
      nil ->
        {:noreply, socket}

      slot ->
        {:noreply,
         assign(socket,
           selected_slot: slot,
           booking_result: nil,
           booking_in_progress?: false
         )
         |> clear_flash(:error)}
    end
  end

  def handle_event("clear_slot", _params, socket) do
    refresh_schedule? = not is_nil(socket.assigns.booking_result)

    socket =
      socket
      |> assign(
        step: if(refresh_schedule?, do: 1, else: 3),
        selected_slot: nil,
        booking_result: nil,
        booking_in_progress?: false
      )
      |> clear_flash(:error)

    socket = if refresh_schedule?, do: load_schedule(socket), else: socket

    {:noreply, socket}
  end

  def handle_event("confirm_booking", _params, %{assigns: %{booking_result: result}} = socket)
      when not is_nil(result),
      do: {:noreply, socket}

  def handle_event(
        "confirm_booking",
        _params,
        %{assigns: %{booking_in_progress?: true}} = socket
      ),
      do: {:noreply, socket}

  def handle_event("confirm_booking", _params, socket) do
    case booking_selection(socket) do
      {:error, :profile_not_ready} ->
        {:noreply, put_flash(socket, :error, "Completá tu perfil para reservar.")}

      {:error, :invalid_selection} ->
        {:noreply, put_flash(socket, :error, "Seleccioná un horario disponible para reservar.")}

      {:ok, params} ->
        socket = assign(socket, booking_in_progress?: true)

        case Origen.Appointments.BookingService.reserve(socket.assigns.profile, params) do
          {:ok, result} ->
            {:noreply,
             assign(socket,
               booking_in_progress?: false,
               booking_result: result_snapshot(socket, result, params)
             )}

          {:error, :overlap_detected} ->
            socket = assign(socket, step: 3, selected_slot: nil, booking_in_progress?: false)

            {:noreply,
             socket
             |> load_schedule()
             |> put_flash(:error, @stale_slot_error)}

          {:error, :patient_not_ready_for_booking} ->
            {:noreply,
             socket
             |> assign(booking_in_progress?: false)
             |> put_flash(:error, "Completá tu perfil para reservar.")}

          {:error, _reason} ->
            {:noreply,
             socket
             |> assign(booking_in_progress?: false)
             |> put_flash(:error, @generic_booking_error)}
        end
    end
  end

  def handle_event(_event, _params, socket), do: {:noreply, socket}

  defp load_schedule(%{assigns: %{professionals_error: error}} = socket) when not is_nil(error),
    do: assign(socket, schedule: nil, error: error)

  defp load_schedule(%{assigns: %{prof_id: nil}} = socket),
    do: assign(socket, schedule: nil, error: nil)

  defp load_schedule(%{assigns: %{selected_type: nil}} = socket),
    do: assign(socket, schedule: nil, error: nil)

  defp load_schedule(socket) do
    duration =
      socket.assigns.selected_type.interval_count * socket.assigns.agenda_interval_minutes

    case Calendar.get_daily_schedule(socket.assigns.prof_id, socket.assigns.date,
           duration_minutes: duration
         ) do
      {:ok, schedule} ->
        professional =
          Enum.find(socket.assigns.professionals, &same_id?(&1.id, socket.assigns.prof_id))

        schedule =
          Map.merge(schedule, %{
            professional_name: professional && professional.name,
            specialty: professional && professional.specialty
          })

        assign(socket, schedule: schedule, error: nil)

      {:error, _reason} ->
        assign(socket, schedule: nil, error: :unavailable)
    end
  end

  defp schedule_refresh(socket) do
    if connected?(socket), do: Process.send_after(self(), :refresh, @refresh_interval_ms)
    socket
  end

  defp reconcile_selected_slot(%{assigns: %{booking_result: result}} = socket)
       when not is_nil(result), do: socket

  defp reconcile_selected_slot(%{assigns: %{selected_slot: nil}} = socket), do: socket

  defp reconcile_selected_slot(socket) do
    selected_slot =
      Enum.find(
        (socket.assigns.schedule && socket.assigns.schedule.slots) || [],
        &same_id?(&1.id, socket.assigns.selected_slot.id)
      )

    socket = assign(socket, selected_slot: selected_slot)

    if is_nil(selected_slot) and socket.assigns.step == 4,
      do: assign(socket, step: 3),
      else: socket
  end

  defp booking_selection(%{assigns: %{step: step}}) when step != 4,
    do: {:error, :invalid_selection}

  defp booking_selection(%{assigns: assigns}) do
    with true <- assigns.ready?,
         %{} = professional <- Enum.find(assigns.professionals, &same_id?(&1.id, assigns.prof_id)),
         %{} = type <-
           Enum.find(assigns.consultation_types, &same_id?(&1.id, assigns.selected_type_id)),
         %Date{} = date <- assigns.date,
         %{} = slot <-
           Enum.find(
             (assigns.schedule && assigns.schedule.slots) || [],
             &same_id?(&1.id, assigns.selected_slot && assigns.selected_slot.id)
           ) do
      {:ok,
       %{
         professional_id: professional.id,
         consultation_type_id: type.id,
         date: date,
         slot: slot
       }}
    else
      false -> {:error, :profile_not_ready}
      _ -> {:error, :invalid_selection}
    end
  end

  defp result_snapshot(socket, result, params) do
    professional =
      Enum.find(socket.assigns.professionals, &same_id?(&1.id, params.professional_id))

    Map.merge(result, %{
      date: params.date,
      start_formatted: params.slot.start_formatted,
      end_formatted: params.slot.end_formatted,
      professional_name: professional && professional.name
    })
  end

  defp list_professionals do
    case Calendar.list_professionals() do
      {:ok, professionals} -> {professionals, nil}
      {:error, _reason} -> {[], :unavailable}
    end
  end

  defp fetch_catalog(prof_id) do
    case ConsultationTypes.Catalog.execute({:list, %{professional_reference: prof_id}}) do
      {:ok, %{consultation_types: list, agenda_interval_minutes: interval}} ->
        active = Enum.filter(list, &(&1.status == :active))
        {active, interval, nil}

      _ ->
        {[], 30, :unavailable}
    end
  end

  defp resolve_profile(email),
    do:
      (case Patients.get_or_create_profile(email) do
         {:ok, p} -> p
         _ -> nil
       end)

  defp same_id?(left, right)
       when (is_integer(left) or is_binary(left)) and (is_integer(right) or is_binary(right)),
       do: to_string(left) == to_string(right)

  defp same_id?(_left, _right), do: false

  defp parse_date(value) when is_binary(value), do: Date.from_iso8601(value)
  defp parse_date(_value), do: :error

  defp navigation_step("-1"), do: {:ok, -1}
  defp navigation_step("1"), do: {:ok, 1}
  defp navigation_step(_step), do: :error

  defp next_weekday(d),
    do:
      (case Date.day_of_week(d) do
         6 -> Date.add(d, 2)
         7 -> Date.add(d, 1)
         _ -> d
       end)

  defp selected_professional(assigns),
    do: Enum.find(assigns.professionals, &same_id?(&1.id, assigns.prof_id))

  defp consultation_projection(%{booking_result: result} = assigns) when not is_nil(result) do
    [
      %{
        id: assigns.selected_type_id,
        name: result.consultation_type_name,
        color: Map.get(assigns.selected_type, :color, "#0A3847"),
        duration_minutes: result.duration_minutes,
        exact_price_ars: result.exact_price_ars
      }
    ]
  end

  defp consultation_projection(assigns) do
    Enum.map(assigns.consultation_types, fn type ->
      Map.merge(type, %{
        color: Map.get(type, :color, "#0A3847"),
        duration_minutes: type.interval_count * assigns.agenda_interval_minutes
      })
    end)
  end

  defp slot_projection(slot) do
    Map.put(slot, :label, "#{slot.start_formatted} a #{slot.end_formatted}")
  end

  @impl true
  def render(assigns) do
    assigns =
      assigns
      |> assign(:professional, selected_professional(assigns))
      |> assign(:consultations, consultation_projection(assigns))

    ~H"""
    <OrigenWeb.RoleNavigation.navbar
      role={:patient}
      active="turns"
      patient_profile={@current_patient_profile}
    />
    <main class="min-h-screen bg-[#F6F6F4] px-4 py-8 sm:px-6">
      <div class="mx-auto max-w-3xl space-y-6">
        <header class="flex flex-wrap items-center justify-between gap-4">
          <div>
            <p class="text-sm font-medium text-stone-500">Mis turnos</p>
            <h1 class="text-2xl font-bold text-black">Crear turno</h1>
          </div>
          <.link
            id="cancel-patient-booking"
            navigate={~p"/paciente/turnos"}
            class="rounded-lg border border-stone-300 bg-white px-4 py-2 text-sm font-medium text-stone-700"
          >
            Cancelar y volver a mis turnos
          </.link>
        </header>

        <ProfessionalBookingDemoSteps.progress
          step={@step}
          result={@booking_result}
          demo={false}
          first_step="Profesional"
          result_label={
            if @booking_result, do: status_heading(@booking_result.status), else: "Turno confirmado"
          }
        />

        <p
          :if={Phoenix.Flash.get(@flash, :error)}
          role="alert"
          class="rounded-lg border border-red-200 bg-red-50 p-4 text-sm text-red-800"
        >
          {Phoenix.Flash.get(@flash, :error)}
        </p>
        <p
          :if={@profile && not @ready?}
          role="alert"
          class="rounded-lg border border-amber-200 bg-amber-50 p-4 text-sm text-amber-900"
        >
          Completá tu perfil para reservar de manera autónoma.
        </p>

        <section
          :if={@step == 1}
          aria-labelledby="professional-step-title"
          class="rounded-xl border border-stone-200 bg-white p-5 shadow-sm sm:p-8"
        >
          <span class="inline-flex rounded-full bg-[#0A3847] px-3 py-1 text-xs font-semibold text-white">Profesional</span>
          <h2 id="professional-step-title" class="mt-4 text-xl font-bold text-black">
            Seleccioná al profesional
          </h2>
          <p class="mt-2 text-sm text-stone-600">
            Elegí el profesional con quien querés pedir un turno.
          </p>
          <p class="mt-2 text-sm text-stone-500">
            El turno se crea únicamente al confirmar al final del recorrido.
          </p>
          <p
            :if={@professionals_error}
            id="patient-professionals-error"
            role="alert"
            class="mt-4 text-sm text-red-800"
          >
            No se pudo cargar la lista de profesionales. Volvé a intentar más tarde.
          </p>
          <p
            :if={is_nil(@professionals_error) and @professionals == []}
            role="status"
            class="mt-4 text-sm text-stone-600"
          >
            No hay profesionales disponibles para reservar en este momento.
          </p>
          <div :if={@professionals != []} class="mt-6">
            <ProfessionalBookingDemoSteps.selection_list
              :let={professional}
              items={@professionals}
              label="Profesionales disponibles"
              id_prefix="professional"
              select_event="select_professional"
              selected_id={@prof_id}
            >
              <p class="font-semibold text-black">{professional.name}</p>
              <p class="text-sm text-stone-600">{professional.specialty}</p>
            </ProfessionalBookingDemoSteps.selection_list>
          </div>
          <footer class="mt-6 flex justify-end border-t border-stone-200 pt-4">
            <button
              id="professional-next"
              type="button"
              phx-click="next_booking_step"
              disabled={is_nil(@prof_id)}
              class="rounded-lg bg-[#0A3847] px-4 py-2 text-sm font-semibold text-white disabled:cursor-not-allowed disabled:bg-stone-200 disabled:text-stone-500"
            >Continuar</button>
          </footer>
        </section>

        <div :if={@step == 2}>
          <p
            :if={@catalog_error}
            id="patient-catalog-error"
            role="alert"
            class="mb-4 rounded-lg border border-red-200 bg-red-50 p-4 text-sm text-red-800"
          >
            No se pudieron cargar los tipos de consulta. Volvé a intentar más tarde.
          </p>
          <p
            :if={is_nil(@catalog_error) and @consultations == []}
            id="patient-catalog-empty"
            role="status"
            class="mb-4 text-sm text-stone-600"
          >
            No hay tipos de consulta disponibles para este profesional.
          </p>
          <ProfessionalBookingDemoSteps.consultation
            professional={@professional}
            consultations={@consultations}
            selected={Enum.find(@consultations, &same_id?(&1.id, @selected_type_id))}
            demo={false}
          />
        </div>

        <p :if={@step in [2, 3] and @professional} class="text-sm text-stone-600">
          Profesional: {@professional.name} · {@professional.specialty}
        </p>

        <div :if={@step == 3 and @selected_type}>
          <p
            :if={@error}
            id="patient-schedule-error"
            role="alert"
            class="mb-4 rounded-lg border border-red-200 bg-red-50 p-4 text-sm text-red-800"
          >
            No pudimos cargar la disponibilidad en este momento.
          </p>
          <ProfessionalBookingDemoSteps.schedule
            consultation={Enum.find(@consultations, &same_id?(&1.id, @selected_type_id))}
            date={Date.to_iso8601(@date)}
            slots={Enum.map((@schedule && @schedule.slots) || [], &slot_projection/1)}
            selected={@selected_slot && slot_projection(@selected_slot)}
            demo={false}
          />
        </div>

        <div :if={@step == 4 and @selected_slot}>
          <ProfessionalBookingDemoSteps.confirmation
            professional={@professional}
            consultation={Enum.find(@consultations, &same_id?(&1.id, @selected_type_id))}
            date={Date.to_iso8601(@date)}
            slot={slot_projection(@selected_slot)}
            result={@booking_result}
            disabled={not @ready? or @booking_in_progress?}
            demo={false}
          />
          <button
            :if={@booking_result}
            id="book-another"
            phx-click="clear_slot"
            class="mt-4 text-sm font-semibold text-[#0A3847] underline"
          >Reservar otro turno</button>
        </div>
      </div>
    </main>
    """
  end

  defp status_heading("requested"), do: "Solicitud enviada"
  defp status_heading(_status), do: "Turno confirmado"
end
