defmodule OrigenWeb.SecretaryPatientLive do
  @moduledoc """
  LiveView for document-based person search and assisted registration (PLN-12, Issue #67).

  Allows an active authenticated Secretary to search Personas by
  controlled document type and normalized number, register new identities for
  the assisted booking flow, and review the resulting patient summary before
  starting an assisted reservation (#68).
  """

  use OrigenWeb, :live_view

  on_mount {OrigenWeb.InternalAuthLive, :ensure_authenticated}

  alias Ecto.Changeset
  alias Origen.Appointments.AssistedBooking
  alias Origen.Patients
  alias Origen.Patients.{PatientManagement, Persona}

  @doc_options [
    {"DNI", "dni"},
    {"Pasaporte", "passport"},
    {"Cédula / Tarjeta de Identidad", "identity_card"},
    {"Otro", "other"}
  ]

  @gender_options [
    {"Femenino", "femenino"},
    {"Masculino", "masculino"},
    {"Otro", "otro"},
    {"Prefiero no decirlo", "prefiero_no_decir"}
  ]

  @gender_values Enum.map(@gender_options, &elem(&1, 1))

  @search_types %{document_type: :string, document_number: :string}
  @search_defaults %{document_type: "dni", document_number: ""}

  @register_types %{
    first_name: :string,
    last_name: :string,
    document_type: :string,
    document_number: :string,
    birthdate: :date,
    phone: :string,
    email: :string,
    access_email: :string,
    gender: :string
  }

  defp secretary_identity(principal) do
    case Origen.Accounts.get_own_navigation_identity(principal) do
      {:ok, identity} -> identity
      {:error, _} -> nil
    end
  end

  @impl true
  def mount(_params, _session, socket) do
    if socket.assigns.current_role == :secretary do
      case PatientManagement.list(socket.assigns.current_internal_session) do
        {:ok, patient_list} ->
          {:ok,
           socket
           |> assign(
             :secretary_identity,
             secretary_identity(socket.assigns.current_internal_session)
           )
           |> assign(:page_title, "Pacientes")
           |> assign(:doc_options, @doc_options)
           |> assign(:gender_options, @gender_options)
           |> assign(:patient_list, patient_list)
           |> assign(:search_form, to_form(search_changeset(%{}), as: :search))
           |> assign(:search_result, nil)
           |> assign(:registration_form, nil)
           |> assign(:registration_document, nil)
           |> assign(:registration_identity, nil)
           |> assign(:registered_identity, nil)
           |> assign(:registration_outcome, nil)
           |> assign(:registration_access, nil)
           |> assign(:registration_error, false)
           |> assign(:assisted_booking_active, false)
           |> assign(:booking_professionals, [])
           |> assign(:selected_prof_id, nil)
           |> assign(:booking_consultation_types, [])
           |> assign(:selected_consultation_type_id, nil)
           |> assign(:booking_date, Date.utc_today())
           |> assign(:booking_slots, [])
           |> assign(:selected_prof_approval_mode, :automatic)
           |> assign(:selected_slot_time, nil)
           |> assign(:booking_success, nil)
           |> assign(:booking_error, nil)}

        {:error, :unauthorized} ->
          {:ok, redirect(socket, to: "/")}
      end
    else
      {:ok, redirect(socket, to: "/")}
    end
  end

  @impl true
  def handle_event("validate_search", %{"search" => params}, socket) do
    {:noreply,
     socket
     |> clear_registration()
     |> assign(:search_form, to_form(search_changeset(params), as: :search))}
  end

  def handle_event("validate_search", _params, socket), do: {:noreply, socket}

  @impl true
  def handle_event("search", %{"search" => params}, socket) do
    socket = clear_registration(socket)
    changeset = search_changeset(params)

    if changeset.valid? do
      case reload_patient_list(socket) do
        {:error, socket} ->
          {:noreply,
           socket
           |> put_flash(:error, "No tienes autorización para buscar pacientes.")
           |> redirect(to: "/")}

        {:ok, socket} ->
          doc_type = Changeset.get_field(changeset, :document_type)
          doc_num = Changeset.get_field(changeset, :document_number)

          case Patients.search_persona_by_document(
                 doc_type,
                 doc_num,
                 socket.assigns.current_internal_session.account_id
               ) do
            {:error, :unauthorized} ->
              {:noreply,
               socket
               |> put_flash(:error, "No tienes autorización para buscar pacientes.")
               |> redirect(to: "/")}

            {:ok, nil} ->
              registration_params = %{
                "document_type" => doc_type,
                "document_number" => doc_num
              }

              {:noreply,
               socket
               |> assign(:search_result, :not_found)
               |> assign(:registration_identity, {doc_type, doc_num})
               |> assign(:registered_identity, nil)
               |> assign(
                 :registration_form,
                 to_form(register_changeset(registration_params), as: :registration)
               )
               |> assign(:registration_document, "#{doc_label(doc_type)} #{doc_num}")
               |> assign(:registration_outcome, nil)
               |> assign(:registration_access, nil)
               |> assign(:registration_error, false)}

            {:ok, %{persona: persona, profile: profile}} ->
              {:noreply,
               socket
               |> assign(:search_result, %{persona: persona, profile: profile})
               |> assign(:registered_identity, nil)
               |> assign(:registration_form, nil)
               |> assign(:registration_document, nil)
               |> assign(:registration_outcome, nil)
               |> assign(:registration_access, nil)
               |> assign(:registration_error, false)}
          end
      end
    else
      {:noreply, assign(socket, :search_form, to_form(changeset, as: :search))}
    end
  end

  def handle_event("search", _params, socket), do: {:noreply, socket}

  @impl true
  def handle_event("validate_registration", %{"registration" => params}, socket) do
    cond do
      registration_matches_search?(socket, params) ->
        {:noreply,
         assign(
           socket,
           :registration_form,
           to_form(register_changeset(params), as: :registration)
         )}

      already_registered?(socket, params) ->
        # A late form change must not wipe the registration result.
        {:noreply, socket}

      true ->
        {:noreply, clear_registration(socket)}
    end
  end

  def handle_event("validate_registration", _params, socket), do: {:noreply, socket}

  @impl true
  def handle_event("register", %{"registration" => params}, socket) do
    cond do
      registration_matches_search?(socket, params) ->
        register_patient(socket, params)

      already_registered?(socket, params) ->
        # A late duplicate submit must not wipe the registration result.
        {:noreply, socket}

      true ->
        {:noreply,
         socket
         |> clear_registration()
         |> put_flash(:error, "Buscá el documento antes de registrar la persona.")}
    end
  end

  def handle_event("register", _params, socket), do: {:noreply, socket}

  @impl true
  def handle_event("new_search", _params, socket) do
    {:noreply,
     socket
     |> clear_registration()
     |> assign(:search_form, to_form(search_changeset(%{}), as: :search))}
  end

  @impl true
  def handle_event("start_assisted_booking", _params, socket) do
    if socket.assigns.current_role != :secretary do
      {:noreply,
       assign(
         socket,
         :booking_error,
         "No tenés autorización para realizar esta reserva asistida."
       )}
    else
      professionals = load_professionals()
      prof_id = (professionals != [] && to_string(hd(professionals).id)) || nil
      types = if prof_id, do: load_consultation_types(prof_id), else: []
      type_id = (types != [] && to_string(hd(types).id)) || nil
      date = next_weekday(Date.utc_today())
      duration = (types != [] && hd(types)[:duration_minutes]) || 30
      slots = if prof_id, do: load_slots(prof_id, date, duration), else: []

      approval_mode =
        if prof_id,
          do: AssistedBooking.get_secretary_effective_approval_mode(prof_id),
          else: :confirmed

      {:noreply,
       socket
       |> assign(:registration_outcome, nil)
       |> assign(:registration_access, nil)
       |> assign(:assisted_booking_active, true)
       |> assign(:booking_professionals, professionals)
       |> assign(:selected_prof_id, prof_id)
       |> assign(:selected_prof_approval_mode, approval_mode)
       |> assign(:booking_consultation_types, types)
       |> assign(:selected_consultation_type_id, type_id)
       |> assign(:booking_date, date)
       |> assign(:booking_slots, slots)
       |> assign(:selected_slot_time, nil)
       |> assign(:booking_success, nil)
       |> assign(:booking_error, nil)}
    end
  end

  @impl true
  def handle_event("update_booking_selection", params, socket) do
    prof_id = params["professional_id"] || socket.assigns.selected_prof_id

    if is_nil(prof_id) or prof_id == "" do
      {:noreply, socket}
    else
      update_booking_selection(prof_id, params, socket)
    end
  end

  @impl true
  def handle_event("select_slot", %{"time" => time_str}, socket) do
    {:noreply, assign(socket, :selected_slot_time, time_str)}
  end

  @impl true
  def handle_event("confirm_assisted_booking", _params, socket) do
    secretary_id = socket.assigns.current_internal_session.account_id

    profile_id =
      case socket.assigns.search_result do
        %{profile: %{id: id}} -> id
        _ -> nil
      end

    prof_id = socket.assigns.selected_prof_id
    type_id = socket.assigns.selected_consultation_type_id
    date = socket.assigns.booking_date
    slot_time = socket.assigns.selected_slot_time

    if is_nil(slot_time) or is_nil(profile_id) or is_nil(prof_id) or is_nil(type_id) do
      {:noreply,
       assign(
         socket,
         :booking_error,
         "Por favor seleccioná todos los campos y un horario disponible."
       )}
    else
      case Time.from_iso8601(slot_time <> ":00") do
        {:ok, _time} ->
          # The slot label is a local time in the organization timezone; the
          # context builds the UTC start from date + slot so that booking and
          # availability validation use the same clock as the offered grid.
          reserve_params = %{
            professional_id: prof_id,
            consultation_type_id: type_id,
            date: date,
            slot: %{start_time: slot_time}
          }

          case AssistedBooking.reserve(secretary_id, profile_id, reserve_params) do
            {:ok, result} ->
              duration =
                case Enum.find(
                       socket.assigns.booking_consultation_types,
                       &(to_string(&1.id) == to_string(type_id))
                     ) do
                  %{duration_minutes: d} when is_integer(d) and d > 0 -> d
                  _ -> 30
                end

              refreshed_slots = load_slots(prof_id, date, duration)

              {:noreply,
               socket
               |> assign(:booking_success, result)
               |> assign(:booking_slots, refreshed_slots)
               |> assign(:booking_error, nil)
               |> assign(:selected_slot_time, nil)}

            {:error, reason} ->
              duration =
                case Enum.find(
                       socket.assigns.booking_consultation_types,
                       &(to_string(&1.id) == to_string(type_id))
                     ) do
                  %{duration_minutes: d} when is_integer(d) and d > 0 -> d
                  _ -> 30
                end

              refreshed_slots = load_slots(prof_id, date, duration)

              {:noreply,
               socket
               |> assign(:booking_error, format_booking_error(reason))
               |> assign(:booking_slots, refreshed_slots)
               |> assign(:selected_slot_time, nil)
               |> assign(:booking_success, nil)}
          end

        _ ->
          {:noreply, assign(socket, :booking_error, "Formato de horario inválido.")}
      end
    end
  end

  @impl true
  def handle_event("cancel_assisted_booking", _params, socket) do
    {:noreply,
     socket
     |> assign(:assisted_booking_active, false)
     |> assign(:selected_slot_time, nil)
     |> assign(:booking_error, nil)}
  end

  # Ignore stale or forged events from the relocated access-maintenance flow.
  # In particular, an old client must not turn an unknown event into a write.
  def handle_event(_event, _params, socket), do: {:noreply, socket}

  defp registration_matches_search?(socket, params) do
    socket.assigns.search_result == :not_found and
      socket.assigns.registration_identity ==
        {params["document_type"], Persona.normalize_number(params["document_number"])}
  end

  # Set only by a successful register and reset by every search, so later
  # summary actions (booking) do not make a stale event wipe the view.
  defp already_registered?(socket, params) do
    socket.assigns.registered_identity != nil and
      socket.assigns.registered_identity ==
        {params["document_type"], Persona.normalize_number(params["document_number"])}
  end

  defp clear_registration(socket) do
    socket
    |> assign(:search_result, nil)
    |> assign(:registration_form, nil)
    |> assign(:registration_document, nil)
    |> assign(:registration_identity, nil)
    |> assign(:registered_identity, nil)
    |> assign(:registration_outcome, nil)
    |> assign(:registration_access, nil)
    |> assign(:registration_error, false)
    |> assign(:assisted_booking_active, false)
    |> assign(:booking_professionals, [])
    |> assign(:selected_prof_id, nil)
    |> assign(:booking_consultation_types, [])
    |> assign(:selected_consultation_type_id, nil)
    |> assign(:booking_date, Date.utc_today())
    |> assign(:booking_slots, [])
    |> assign(:selected_prof_approval_mode, :automatic)
    |> assign(:selected_slot_time, nil)
    |> assign(:booking_success, nil)
    |> assign(:booking_error, nil)
  end

  defp register_patient(socket, params) do
    changeset = register_changeset(params)

    if changeset.valid? do
      case Patients.register_absent_patient_with_access(
             params,
             socket.assigns.current_internal_session.account_id,
             mailer: OrigenWeb.AccessMailer.mailer()
           ) do
        {:ok, %{persona: persona, profile: profile, outcome: outcome, access: access}} ->
          {:noreply,
           socket
           |> refresh_patient_list()
           |> assign(:search_result, %{persona: persona, profile: profile})
           |> assign(:registered_identity, socket.assigns.registration_identity)
           |> assign(:registration_form, nil)
           |> assign(:registration_document, nil)
           |> assign(:registration_outcome, outcome)
           |> assign(:registration_access, registration_access(access, profile))
           |> assign(:registration_error, false)}

        {:error, :invalid_access_email} ->
          invalid =
            changeset
            |> Changeset.add_error(:access_email, "Debe ser un correo electrónico válido")
            |> Map.put(:action, :validate)

          {:noreply,
           socket
           |> assign(:registration_error, false)
           |> assign(:registration_form, to_form(invalid, as: :registration))}

        {:error, %Changeset{} = backend_changeset} ->
          doc_errors = Keyword.get_values(backend_changeset.errors, :document_number)

          registration_error_msg =
            case doc_errors do
              [{msg, _} | _] -> msg
              _ -> "Revisá los datos ingresados e intentá nuevamente."
            end

          {:noreply,
           socket
           |> assign(:registration_error, registration_error_msg)
           |> assign(
             :registration_form,
             to_form(backend_changeset, as: :registration, action: :validate)
           )}

        {:error, :unauthorized} ->
          {:noreply,
           socket
           |> put_flash(:error, "No tienes autorización para registrar pacientes.")
           |> redirect(to: "/")}
      end
    else
      {:noreply,
       socket
       |> assign(:registration_error, false)
       |> assign(:registration_form, to_form(changeset, as: :registration))}
    end
  end

  defp search_changeset(params) do
    {@search_defaults, @search_types}
    |> Changeset.cast(params, [:document_type, :document_number])
    |> Changeset.validate_required([:document_type, :document_number],
      message: "no puede estar en blanco"
    )
    |> Changeset.validate_inclusion(:document_type, Persona.document_types(),
      message: "debe ser un tipo de documento válido"
    )
    |> normalize_doc_number()
    |> validate_document_number_by_type()
    |> Map.put(:action, :validate)
  end

  defp register_changeset(params) do
    {%{}, @register_types}
    |> Changeset.cast(params, [
      :first_name,
      :last_name,
      :document_type,
      :document_number,
      :birthdate,
      :phone,
      :email,
      :access_email,
      :gender
    ])
    |> Changeset.validate_required(
      [:first_name, :last_name, :document_type, :document_number, :birthdate, :phone],
      message: "no puede estar en blanco"
    )
    |> Changeset.validate_inclusion(:document_type, Persona.document_types(),
      message: "debe ser un tipo de documento válido"
    )
    |> Changeset.validate_inclusion(:gender, @gender_values,
      message: "debe ser una opción válida"
    )
    |> normalize_doc_number()
    |> validate_document_number_by_type()
    |> validate_birthdate()
    |> validate_optional_email()
    |> validate_optional_access_email()
    |> Map.put(:action, :validate)
  end

  defp validate_optional_access_email(changeset) do
    case Changeset.get_change(changeset, :access_email) do
      email when is_binary(email) ->
        if String.trim(email) == "" do
          Changeset.put_change(changeset, :access_email, nil)
        else
          changeset
          |> Changeset.put_change(:access_email, String.trim(email))
          |> Changeset.validate_format(
            :access_email,
            ~r/^[a-zA-Z0-9_.+-]+@[a-zA-Z0-9-]+\.[a-zA-Z0-9-.]+$/,
            message: "Debe ser un correo electrónico válido"
          )
        end

      _ ->
        changeset
    end
  end

  defp validate_optional_email(changeset) do
    case Changeset.get_change(changeset, :email) do
      nil ->
        changeset

      "" ->
        Changeset.put_change(changeset, :email, nil)

      email when is_binary(email) ->
        trimmed = String.trim(email)

        if trimmed == "" do
          Changeset.put_change(changeset, :email, nil)
        else
          if Regex.match?(~r/^[^\s]+@[^\s]+$/, trimmed) do
            changeset
          else
            Changeset.add_error(changeset, :email, "debe ser un correo electrónico válido")
          end
        end
    end
  end

  defp normalize_doc_number(changeset) do
    case Changeset.get_change(changeset, :document_number) do
      nil ->
        changeset

      num when is_binary(num) ->
        Changeset.put_change(changeset, :document_number, Persona.normalize_number(num))
    end
  end

  defp validate_document_number_by_type(changeset) do
    doc_type = Changeset.get_field(changeset, :document_type)

    case Changeset.get_change(changeset, :document_number) do
      nil ->
        changeset

      num when is_binary(num) ->
        case doc_type do
          "dni" ->
            if Regex.match?(~r/^[0-9]{6,9}$/, num) do
              changeset
            else
              Changeset.add_error(
                changeset,
                :document_number,
                "el DNI debe contener solo números (entre 6 y 9 dígitos)"
              )
            end

          "passport" ->
            if Regex.match?(~r/^[A-Za-z0-9]{3,20}$/, num) do
              changeset
            else
              Changeset.add_error(
                changeset,
                :document_number,
                "el pasaporte debe ser alfanumérico (entre 3 y 20 caracteres)"
              )
            end

          _other ->
            if Regex.match?(~r/^[A-Za-z0-9]{1,32}$/, num) do
              changeset
            else
              Changeset.add_error(changeset, :document_number, "debe ser alfanumérico válido")
            end
        end
    end
  end

  defp validate_birthdate(changeset) do
    Changeset.validate_change(changeset, :birthdate, fn _, date ->
      if Date.compare(date, Date.utc_today()) == :lt do
        []
      else
        [birthdate: "debe ser una fecha en el pasado"]
      end
    end)
  end

  defp doc_label("dni"), do: "DNI"
  defp doc_label("passport"), do: "Pasaporte"
  defp doc_label("identity_card"), do: "Cédula / Tarjeta de Identidad"
  defp doc_label("other"), do: "Otro"
  defp doc_label(doc_type), do: doc_type

  defp profile_state_label(nil), do: "Sin perfil de paciente"

  defp profile_state_label("pending_completion"), do: "Pendiente de completar"
  defp profile_state_label("completed"), do: "Completado"
  defp profile_state_label("pending_secretary_review"), do: "Pendiente de revisión de Secretaría"
  defp profile_state_label(state), do: state

  defp outcome_feedback(:created), do: "Persona registrada correctamente."
  defp outcome_feedback(:reused), do: "La persona ya estaba registrada y fue reutilizada."

  # Registration and access delivery are reported separately (Issue #562):
  # provider acceptance is not proof of receipt, and a failed or skipped send
  # never undoes the registration.
  defp registration_access(:not_requested, _profile), do: nil

  defp registration_access(:sent, profile) do
    {:info,
     "El proveedor de correo aceptó el envío del enlace de acceso a #{profile.email}. " <>
       "Si no llega, el paciente puede pedir uno nuevo desde el ingreso de pacientes."}
  end

  defp registration_access(:delivery_failed, profile) do
    {:warning,
     "El correo de acceso #{profile.email} quedó vinculado, pero no se pudo enviar el enlace. " <>
       "El paciente puede pedir uno nuevo desde el ingreso de pacientes; no hace falta repetir el alta."}
  end

  defp registration_access(:link_not_issued, profile) do
    {:warning,
     "El correo de acceso #{profile.email} quedó vinculado, pero no se pudo generar el enlace, así que no se envió nada. " <>
       "El paciente puede pedir uno nuevo desde el ingreso de pacientes; no hace falta repetir el alta."}
  end

  defp registration_access({:not_linked, :email_already_in_use}, _profile) do
    {:warning,
     "El correo de acceso ya pertenece a otro paciente, así que no se vinculó ni se envió ningún enlace. " <>
       "Podés vincular otro correo desde la ficha del paciente."}
  end

  defp registration_access({:not_linked, _reason}, _profile) do
    {:warning,
     "No se pudo vincular el correo de acceso ni enviar el enlace. " <>
       "Podés intentarlo de nuevo desde la ficha del paciente; no hace falta repetir el alta."}
  end

  defp registration_access_color({:info, _message}), do: "info"
  defp registration_access_color({:warning, _message}), do: "warning"

  defp refresh_patient_list(socket) do
    case reload_patient_list(socket) do
      {:ok, socket} -> socket
      {:error, socket} -> socket
    end
  end

  defp reload_patient_list(socket) do
    case PatientManagement.list(socket.assigns.current_internal_session) do
      {:ok, patient_list} -> {:ok, assign(socket, :patient_list, patient_list)}
      {:error, :unauthorized} -> {:error, socket}
    end
  end

  defp authorized_patient?(patient_list, %{id: profile_id}) do
    Enum.any?(patient_list, &(&1.id == profile_id))
  end

  defp authorized_patient?(_patient_list, _profile), do: false

  defp patient_detail_path(profile_id), do: "/secretaria/pacientes/#{profile_id}"

  defp load_professionals do
    case AssistedBooking.list_professionals() do
      {:ok, list} -> list
      _ -> []
    end
  end

  defp update_booking_selection(prof_id, params, socket) do
    type_id = params["consultation_type_id"] || socket.assigns.selected_consultation_type_id

    date =
      case params["date"] do
        nil ->
          socket.assigns.booking_date

        "" ->
          socket.assigns.booking_date

        str ->
          case Date.from_iso8601(str) do
            {:ok, d} -> d
            _ -> socket.assigns.booking_date
          end
      end

    types =
      if prof_id != socket.assigns.selected_prof_id do
        load_consultation_types(prof_id)
      else
        socket.assigns.booking_consultation_types
      end

    type_id =
      if Enum.any?(types, &(to_string(&1.id) == to_string(type_id))),
        do: type_id,
        else: (types != [] && to_string(hd(types).id)) || nil

    duration =
      case Enum.find(types, &(to_string(&1.id) == to_string(type_id))) do
        %{duration_minutes: d} when is_integer(d) and d > 0 -> d
        _ -> 30
      end

    slots = load_slots(prof_id, date, duration)
    approval_mode = AssistedBooking.get_secretary_effective_approval_mode(prof_id)

    {:noreply,
     socket
     |> assign(:selected_prof_id, prof_id)
     |> assign(:selected_prof_approval_mode, approval_mode)
     |> assign(:booking_consultation_types, types)
     |> assign(:selected_consultation_type_id, type_id)
     |> assign(:booking_date, date)
     |> assign(:booking_slots, slots)
     |> assign(:selected_slot_time, nil)
     |> assign(:booking_error, nil)}
  end

  defp load_consultation_types(prof_id) do
    case AssistedBooking.list_consultation_types(prof_id) do
      {:ok, types} ->
        Enum.map(types, fn t ->
          Map.put_new(t, :duration_minutes, (t[:interval_count] || 1) * 30)
        end)

      _ ->
        []
    end
  end

  defp load_slots(prof_id, date, duration) do
    case AssistedBooking.get_daily_schedule(prof_id, date, duration_minutes: duration) do
      {:ok, %{slots: slots}} when is_list(slots) -> slots
      _ -> []
    end
  end

  defp next_weekday(date) do
    case Date.day_of_week(date) do
      6 -> Date.add(date, 2)
      7 -> Date.add(date, 1)
      _ -> date
    end
  end

  defp format_booking_error(:slot_already_booked),
    do: "El horario seleccionado ya no está disponible. Por favor seleccioná otro."

  defp format_booking_error(:slot_unavailable),
    do: "El horario seleccionado no se encuentra dentro de la disponibilidad del profesional."

  defp format_booking_error(:patient_schedule_conflict),
    do: "El paciente ya posee otro turno superpuesto con este horario."

  defp format_booking_error(:unauthorized),
    do: "No tenés autorización para realizar esta reserva asistida."

  defp format_booking_error(:patient_not_found),
    do: "El paciente no fue encontrado en el sistema."

  defp format_booking_error(:invalid_professional),
    do: "El profesional seleccionado no está activo o disponible."

  defp format_booking_error(:consultation_type_not_found),
    do: "El tipo de consulta seleccionado no está disponible."

  defp format_booking_error(_),
    do: "No se pudo completar la reserva. Verificá los datos e intentá nuevamente."

  @impl true
  def render(assigns) do
    ~H"""
    <OrigenWeb.RoleNavigation.navbar
      role={:secretary}
      active="patients"
      secretary_identity={@secretary_identity}
    />
    <main data-theme="light" class="min-h-screen bg-surface py-6 text-text sm:py-10">
      <.container max_width="xl">
        <div class="flex flex-col gap-6 sm:gap-8">
          <header class="space-y-2">
            <.h1
              id="patient-search-title"
              class="text-3xl sm:text-4xl lg:text-5xl"
              color_class="text-text"
              no_margin
            >
              Búsqueda de pacientes
            </.h1>

            <.text_muted class="text-text-muted dark:text-gray-300">
              Buscá una persona por documento para reutilizar su identidad o registrarla para una reserva asistida.
            </.text_muted>
          </header>

          <section id="patient-list" aria-labelledby="patient-list-heading">
            <.card variant="basic">
              <.card_header>
                <.h2 id="patient-list-heading" color_class="text-text dark:text-gray-100" no_margin>
                  Pacientes autorizados
                </.h2>
              </.card_header>

              <.card_content>
                <p :if={@patient_list == []} class="text-sm text-text-muted dark:text-gray-300">
                  No hay pacientes registrados.
                </p>

                <div :if={@patient_list != []} class="overflow-x-auto">
                  <table class="w-full text-left text-sm" aria-label="Pacientes autorizados">
                    <thead class="border-b border-border text-text-muted dark:text-gray-300">
                      <tr>
                        <th scope="col" class="px-3 py-2 font-medium">Nombre</th>
                        <th scope="col" class="px-3 py-2 font-medium">Apellido</th>
                        <th scope="col" class="px-3 py-2 font-medium">DNI</th>
                        <th scope="col" class="px-3 py-2 font-medium">
                          <span class="sr-only">Acciones</span>
                        </th>
                      </tr>
                    </thead>
                    <tbody>
                      <tr
                        :for={patient <- @patient_list}
                        id={"patient-list-row-#{patient.id}"}
                        class="border-b border-border last:border-0"
                      >
                        <td class="px-3 py-3">{patient.first_name}</td>
                        <td class="px-3 py-3">{patient.last_name}</td>
                        <td class="px-3 py-3">{patient.document_number}</td>
                        <td class="px-3 py-3 text-right">
                          <.link
                            href={patient_detail_path(patient.id)}
                            class="text-primary underline underline-offset-4"
                          >
                            Ver detalle
                          </.link>
                        </td>
                      </tr>
                    </tbody>
                  </table>
                </div>
              </.card_content>
            </.card>
          </section>

          <section aria-labelledby="persona-search-heading">
            <.card variant="basic">
              <.card_header>
                <.h2 id="persona-search-heading" color_class="text-text dark:text-gray-100" no_margin>
                  Buscar persona
                </.h2>

                <:action>
                  <.button
                    :if={not is_nil(@search_result)}
                    color="secondary"
                    variant="outline"
                    size="sm"
                    phx-click="new_search"
                  >
                    Nueva búsqueda
                  </.button>
                </:action>
              </.card_header>

              <.card_content>
                <.form
                  for={@search_form}
                  id="persona-search-form"
                  phx-change="validate_search"
                  phx-submit="search"
                  class="flex flex-col gap-4"
                >
                  <div class="grid gap-4 sm:grid-cols-2">
                    <.field
                      field={@search_form[:document_type]}
                      type="select"
                      label="Tipo de documento"
                      options={@doc_options}
                      required
                      no_margin
                    />
                    <.field
                      field={@search_form[:document_number]}
                      type="text"
                      inputmode={
                        if @search_form[:document_type].value in [nil, "", "dni"],
                          do: "numeric",
                          else: "text"
                      }
                      label="Número de documento"
                      placeholder="Ej. 38123456"
                      required
                      no_margin
                    />
                  </div>
                  <div>
                    <.button type="submit" color="primary">Buscar</.button>
                  </div>
                </.form>
              </.card_content>
            </.card>
          </section>

          <.alert
            :if={@booking_error}
            id="booking-error-message"
            color="danger"
            variant="callout"
            with_icon
          >
            {@booking_error}
          </.alert>

          <section
            :if={@search_result == :not_found}
            id="persona-registration-section"
            aria-labelledby="persona-registration-heading"
          >
            <.card variant="basic">
              <.card_header>
                <.h2
                  id="persona-registration-heading"
                  color_class="text-text dark:text-gray-100"
                  no_margin
                >
                  Registrar persona
                </.h2>

                <.text_muted>
                  No encontramos una persona con el documento indicado. Completá los datos mínimos para registrarla.
                </.text_muted>
              </.card_header>

              <.card_content class="flex flex-col gap-4">
                <.alert
                  :if={@registration_error}
                  id="registration-error"
                  color="danger"
                  variant="callout"
                  with_icon
                >
                  <strong>No se pudo registrar la persona.</strong>
                  {@registration_error}
                </.alert>

                <.form
                  for={@registration_form}
                  id="assisted-registration-form"
                  phx-change="validate_registration"
                  phx-submit="register"
                  class="flex flex-col gap-4"
                >
                  <input
                    type="hidden"
                    name={@registration_form[:document_type].name}
                    value={@registration_form[:document_type].value}
                  />
                  <input
                    type="hidden"
                    name={@registration_form[:document_number].name}
                    value={@registration_form[:document_number].value}
                  />

                  <p class="text-sm text-text-muted dark:text-gray-300">
                    Documento a registrar:
                    <strong class="text-text dark:text-gray-100">{@registration_document}</strong>
                  </p>

                  <div class="grid gap-4 sm:grid-cols-2">
                    <.field
                      field={@registration_form[:first_name]}
                      type="text"
                      label="Nombres"
                      placeholder="Ej. Juan Manuel"
                      required
                      no_margin
                    />
                    <.field
                      field={@registration_form[:last_name]}
                      type="text"
                      label="Apellidos"
                      placeholder="Ej. Pérez"
                      required
                      no_margin
                    />
                    <.field
                      field={@registration_form[:birthdate]}
                      type="date"
                      label="Fecha de nacimiento"
                      required
                      no_margin
                    />
                    <.field
                      field={@registration_form[:phone]}
                      type="tel"
                      label="Teléfono de contacto (obligatorio)"
                      aria-describedby="registration-phone-help"
                      placeholder="Ej. +5491122334455"
                      required
                      no_margin
                    />
                  </div>

                  <p id="registration-phone-help" class="text-xs text-stone-600">
                    Obligatorio para el alta asistida. Entre 6 y 20 dígitos, con + inicial opcional, espacios, guiones, puntos o paréntesis. No requiere verificación para reservar.
                  </p>

                  <div class="grid gap-4 sm:grid-cols-2">
                    <.field
                      field={@registration_form[:email]}
                      type="email"
                      label="Correo de contacto (opcional)"
                      placeholder="ejemplo@correo.com"
                      no_margin
                    />

                    <.field
                      field={@registration_form[:access_email]}
                      type="email"
                      label="Correo de acceso personal (opcional)"
                      placeholder="paciente@correo.com"
                      help_text="Solo del paciente, no compartido. Al registrar se le envía el enlace para ingresar."
                      no_margin
                    />

                    <.field
                      field={@registration_form[:gender]}
                      type="select"
                      label="Género"
                      options={@gender_options}
                      prompt="Seleccionar género"
                      no_margin
                    />
                  </div>

                  <div>
                    <.button type="submit" color="primary">Registrar persona</.button>
                  </div>
                </.form>
              </.card_content>
            </.card>
          </section>

          <section
            :if={is_map(@search_result)}
            id="patient-summary-section"
            aria-labelledby="patient-summary-heading"
          >
            <.card variant="basic">
              <.card_header>
                <.h2 id="patient-summary-heading" color_class="text-text dark:text-gray-100" no_margin>
                  Resumen del paciente
                </.h2>
              </.card_header>

              <.card_content class="flex flex-col gap-4">
                <.alert
                  :if={@registration_outcome}
                  id="registration-outcome"
                  color="success"
                  variant="callout"
                  with_icon
                >
                  {outcome_feedback(@registration_outcome)}
                </.alert>

                <.alert
                  :if={@registration_access}
                  id="registration-access-outcome"
                  color={registration_access_color(@registration_access)}
                  variant="callout"
                  with_icon
                >
                  {elem(@registration_access, 1)}
                </.alert>

                <dl
                  id="patient-summary"
                  class="grid gap-x-4 gap-y-3 text-sm sm:grid-cols-[12rem_1fr] sm:items-baseline"
                >
                  <dt class="font-medium text-text-muted dark:text-gray-300">Documento</dt>
                  <dd id="patient-summary-document" class="font-semibold text-text dark:text-gray-100">
                    {doc_label(@search_result.persona.document_type)} {@search_result.persona.document_number}
                  </dd>

                  <dt class="font-medium text-text-muted dark:text-gray-300">Nombre completo</dt>
                  <dd
                    id="patient-summary-full-name"
                    class="font-semibold text-text dark:text-gray-100"
                  >
                    {@search_result.persona.first_name} {@search_result.persona.last_name}
                  </dd>

                  <dt class="font-medium text-text-muted dark:text-gray-300">Estado del perfil</dt>
                  <dd id="patient-summary-profile-state" class="text-text dark:text-gray-200">
                    {profile_state_label(@search_result.profile && @search_result.profile.state)}
                  </dd>
                </dl>

                <.link
                  :if={authorized_patient?(@patient_list, @search_result.profile)}
                  id="patient-summary-detail-link"
                  href={patient_detail_path(@search_result.profile.id)}
                  class="text-primary underline underline-offset-4"
                >
                  Ver detalle autorizado
                </.link>

                <div :if={@current_role == :secretary} class="flex flex-wrap gap-2">
                  <.button
                    id="start-assisted-booking"
                    color="primary"
                    phx-click="start_assisted_booking"
                  >
                    Iniciar Reserva Asistida
                  </.button>
                </div>

                <section
                  :if={@assisted_booking_active}
                  id="assisted-booking-section"
                  aria-labelledby="assisted-booking-heading"
                  class="mt-6 border-t border-border dark:border-gray-700 pt-6 flex flex-col gap-4"
                >
                  <.h3
                    id="assisted-booking-heading"
                    color_class="text-text dark:text-gray-100"
                    no_margin
                  >
                    Reserva asistida de turno
                  </.h3>
                  <.text_muted>
                    Seleccioná profesional, tipo de consulta y horario disponible para agendar el turno.
                  </.text_muted>

                  <.alert
                    :if={@booking_success}
                    id="booking-success-message"
                    color="success"
                    variant="callout"
                    with_icon
                  >
                    <strong>¡Turno agendado con éxito!</strong>
                    <p class="text-sm mt-1">
                      Estado: <strong>{String.capitalize(to_string(@booking_success.status))}</strong>
                      |
                      Consulta: {@booking_success.consultation_type_name} |
                      Horario: {DateTime.to_iso8601(@booking_success.start_time)}
                    </p>
                  </.alert>

                  <form
                    phx-change="update_booking_selection"
                    id="assisted-booking-form"
                    class="grid gap-4 sm:grid-cols-3"
                  >
                    <div>
                      <label
                        class="block text-sm font-medium text-text dark:text-gray-200 mb-1"
                        for="booking-professional-select"
                      >
                        Profesional
                      </label>
                      <select
                        id="booking-professional-select"
                        name="professional_id"
                        class="block w-full rounded-md border-border dark:border-gray-700 bg-surface dark:bg-gray-800 text-text dark:text-gray-100 shadow-sm text-sm"
                      >
                        <option
                          :for={prof <- @booking_professionals}
                          value={prof.id}
                          selected={to_string(prof.id) == to_string(@selected_prof_id)}
                        >
                          {prof.name}
                        </option>
                      </select>
                      <span
                        :if={@selected_prof_approval_mode in [:manual, :requested]}
                        id="prof-approval-mode-badge"
                        class="inline-block text-xs font-medium text-amber-700 dark:text-amber-400 mt-1"
                      >
                        Aprobación manual requerida (nacerá como Solicitud)
                      </span>
                      <span
                        :if={@selected_prof_approval_mode in [:automatic, :confirmed]}
                        id="prof-approval-mode-badge"
                        class="inline-block text-xs font-medium text-green-700 dark:text-green-400 mt-1"
                      >
                        Aprobación automática (confirmación directa)
                      </span>
                    </div>

                    <div>
                      <label
                        class="block text-sm font-medium text-text dark:text-gray-200 mb-1"
                        for="booking-consultation-type-select"
                      >
                        Tipo de consulta
                      </label>
                      <select
                        id="booking-consultation-type-select"
                        name="consultation_type_id"
                        class="block w-full rounded-md border-border dark:border-gray-700 bg-surface dark:bg-gray-800 text-text dark:text-gray-100 shadow-sm text-sm"
                      >
                        <option
                          :for={type <- @booking_consultation_types}
                          value={type.id}
                          selected={to_string(type.id) == to_string(@selected_consultation_type_id)}
                        >
                          {type.name} ({type[:duration_minutes] || 30} min)
                        </option>
                      </select>
                    </div>

                    <div>
                      <label
                        class="block text-sm font-medium text-text dark:text-gray-200 mb-1"
                        for="booking-date-input"
                      >
                        Fecha de turno
                      </label>
                      <input
                        id="booking-date-input"
                        type="date"
                        name="date"
                        value={Date.to_iso8601(@booking_date)}
                        class="block w-full rounded-md border-border dark:border-gray-700 bg-surface dark:bg-gray-800 text-text dark:text-gray-100 shadow-sm text-sm"
                      />
                    </div>
                  </form>

                  <div class="mt-2">
                    <h4 class="text-sm font-semibold text-text dark:text-gray-100 mb-2">
                      Horarios disponibles
                    </h4>

                    <div
                      :if={@booking_slots == []}
                      id="no-slots-available"
                      class="text-sm text-text-muted dark:text-gray-400 italic"
                    >
                      No hay horarios disponibles para la fecha y profesional seleccionados.
                    </div>

                    <div
                      :if={@booking_slots != []}
                      id="booking-slots-grid"
                      class="flex flex-wrap gap-2"
                    >
                      <button
                        :for={slot <- @booking_slots}
                        type="button"
                        id={"slot-#{slot.start_formatted}"}
                        phx-click="select_slot"
                        phx-value-time={slot.start_formatted}
                        class={
                          if slot.start_formatted == @selected_slot_time,
                            do:
                              "px-3 py-1.5 rounded bg-primary-700 text-white font-semibold text-sm shadow",
                            else:
                              "px-3 py-1.5 rounded border border-border dark:border-gray-700 bg-surface dark:bg-gray-800 text-text dark:text-gray-200 hover:bg-surface-muted dark:hover:bg-gray-700 text-sm"
                        }
                      >
                        {slot.start_formatted}
                      </button>
                    </div>
                  </div>

                  <div class="flex flex-wrap items-center gap-3 pt-2">
                    <.button
                      id="confirm-assisted-booking"
                      color="primary"
                      phx-click="confirm_assisted_booking"
                      disabled={
                        is_nil(@selected_slot_time) or is_nil(@selected_consultation_type_id) or
                          is_nil(@selected_prof_id)
                      }
                    >
                      Confirmar reserva asistida
                    </.button>

                    <.button
                      id="cancel-assisted-booking"
                      color="secondary"
                      variant="outline"
                      phx-click="cancel_assisted_booking"
                    >
                      Cerrar
                    </.button>
                  </div>
                </section>
              </.card_content>
            </.card>
          </section>
        </div>
      </.container>
    </main>
    """
  end
end
