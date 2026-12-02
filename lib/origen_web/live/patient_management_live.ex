defmodule OrigenWeb.PatientManagementLive do
  @moduledoc """
  Shared, role-scoped patient list and detail screens.
  """

  use OrigenWeb, :live_view

  alias Ecto.Changeset
  alias Origen.Patients.PatientManagement
  alias OrigenWeb.Components.PatientManagementComponents

  on_mount {OrigenWeb.InternalAuthLive, :ensure_authenticated}

  @link_access_types %{email: :string}
  @replace_access_types %{new_email: :string, reason: :string}

  @impl true
  def mount(_params, _session, socket) do
    role = role_for_action(socket.assigns.live_action)

    if socket.assigns.current_role == role do
      {:ok,
       socket
       |> assign(:role, role)
       |> assign(
         :page_title,
         if(role == :professional, do: "Pacientes", else: "Detalle del paciente")
       )
       |> assign(:patients, [])
       |> assign(:patient, nil)
       |> assign(:current_professional_identity, socket.assigns[:current_professional_identity])
       |> assign(:secretary_identity, socket.assigns[:secretary_identity])
       |> assign(:access_action, nil)
       |> assign(:access_form, nil)
       |> assign(:access_error, nil)
       |> assign(:access_feedback, nil)
       |> assign(:academic_access_url, nil)
       |> assign_navigation_identity()}
    else
      {:ok, redirect(socket, to: "/")}
    end
  end

  @impl true
  def handle_params(_params, _uri, %{assigns: %{live_action: :professional_index}} = socket),
    do: {:noreply, load_list(socket)}

  def handle_params(params, _uri, socket) do
    case parse_id(Map.get(params, "id")) do
      {:ok, patient_id} -> {:noreply, load_detail(socket, patient_id, reset_access: true)}
      :error -> {:noreply, deny(socket)}
    end
  end

  @impl true
  def handle_event(
        "open_link_access",
        _params,
        %{assigns: %{patient: %{id: patient_id}}} = socket
      ) do
    case PatientManagement.detail(socket.assigns.current_internal_session, patient_id) do
      {:ok, %{email: nil}} -> {:noreply, open_link_form(socket)}
      {:ok, _patient} -> {:noreply, socket}
      {:error, :unauthorized} -> {:noreply, deny(socket)}
    end
  end

  def handle_event(
        "open_replace_access",
        _params,
        %{assigns: %{patient: %{id: patient_id}}} = socket
      ) do
    case PatientManagement.detail(socket.assigns.current_internal_session, patient_id) do
      {:ok, %{email: email}} when is_binary(email) -> {:noreply, open_replace_form(socket)}
      {:ok, _patient} -> {:noreply, socket}
      {:error, :unauthorized} -> {:noreply, deny(socket)}
    end
  end

  def handle_event("cancel_access_action", _params, socket) do
    {:noreply,
     socket
     |> assign(:access_action, nil)
     |> assign(:access_form, nil)
     |> assign(:access_error, nil)
     |> assign(:academic_access_url, nil)}
  end

  def handle_event(
        "validate_link_access",
        %{"access" => params},
        %{assigns: %{access_action: :link, patient: %{email: nil}}} = socket
      )
      when is_map(params) do
    changeset = link_access_changeset(params) |> Map.put(:action, :validate)
    {:noreply, assign(socket, :access_form, to_form(changeset, as: :access))}
  end

  def handle_event("validate_link_access", _params, socket), do: {:noreply, socket}

  def handle_event(
        "validate_replace_access",
        %{"access" => params},
        %{assigns: %{access_action: :replace, patient: %{email: email}}} = socket
      )
      when is_map(params) and is_binary(email) do
    changeset = replace_access_changeset(params) |> Map.put(:action, :validate)
    {:noreply, assign(socket, :access_form, to_form(changeset, as: :access))}
  end

  def handle_event("validate_replace_access", _params, socket), do: {:noreply, socket}

  def handle_event(
        "submit_link_access",
        %{"access" => params},
        %{assigns: %{access_action: :link, patient: %{id: patient_id, email: nil}}} = socket
      )
      when is_map(params) do
    changeset = link_access_changeset(params)

    if changeset.valid? do
      case PatientManagement.link_access_email(
             socket.assigns.current_internal_session,
             patient_id,
             Changeset.get_field(changeset, :email),
             mailer: OrigenWeb.AccessMailer.mailer()
           ) do
        {:ok, result} ->
          {:noreply,
           socket
           |> clear_access_form()
           |> assign(
             :access_feedback,
             access_delivery_feedback(
               "Correo de acceso vinculado exitosamente.",
               "Se ha enviado el enlace de comprobación de posesión.",
               result
             )
           )
           |> assign(:academic_access_url, academic_access_url(socket, result))
           |> refresh_detail()}

        {:error, reason} ->
          handle_access_error(socket, reason)
      end
    else
      {:noreply,
       assign(socket, :access_form, to_form(Map.put(changeset, :action, :validate), as: :access))}
    end
  end

  def handle_event("submit_link_access", _params, socket), do: {:noreply, socket}

  def handle_event(
        "submit_replace_access",
        %{"access" => params},
        %{assigns: %{access_action: :replace, patient: %{id: patient_id, email: email}}} = socket
      )
      when is_map(params) and is_binary(email) do
    changeset = replace_access_changeset(params)

    if changeset.valid? do
      case PatientManagement.replace_access_email(
             socket.assigns.current_internal_session,
             patient_id,
             Changeset.get_field(changeset, :new_email),
             Changeset.get_field(changeset, :reason),
             mailer: OrigenWeb.AccessMailer.mailer()
           ) do
        {:ok, result} ->
          {:noreply,
           socket
           |> clear_access_form()
           |> assign(
             :access_feedback,
             access_delivery_feedback(
               "Correo de acceso reemplazado exitosamente. Se invalidaron los accesos y enlaces anteriores.",
               "Se envió el enlace de comprobación al nuevo correo.",
               result
             )
           )
           |> assign(:academic_access_url, academic_access_url(socket, result))
           |> refresh_detail()}

        {:error, reason} ->
          handle_access_error(socket, reason)
      end
    else
      {:noreply,
       assign(socket, :access_form, to_form(Map.put(changeset, :action, :validate), as: :access))}
    end
  end

  def handle_event("submit_replace_access", _params, socket), do: {:noreply, socket}
  def handle_event(_event, _params, socket), do: {:noreply, socket}

  defp open_link_form(socket) do
    socket
    |> assign(:access_action, :link)
    |> assign(:access_form, to_form(link_access_changeset(%{}), as: :access))
    |> assign(:access_error, nil)
    |> assign(:academic_access_url, nil)
  end

  defp open_replace_form(socket) do
    socket
    |> assign(:access_action, :replace)
    |> assign(:access_form, to_form(replace_access_changeset(%{}), as: :access))
    |> assign(:access_error, nil)
    |> assign(:academic_access_url, nil)
  end

  defp load_list(socket) do
    case PatientManagement.list(socket.assigns.current_internal_session) do
      {:ok, patients} ->
        socket
        |> assign(patients: patients, patient: nil)
        |> reset_access_state()

      {:error, :unauthorized} ->
        deny(socket)
    end
  end

  defp load_detail(socket, patient_id, opts \\ []) do
    case PatientManagement.detail(socket.assigns.current_internal_session, patient_id) do
      {:ok, patient} ->
        socket = assign(socket, patient: patient, patients: [])
        if Keyword.get(opts, :reset_access, false), do: reset_access_state(socket), else: socket

      {:error, :unauthorized} ->
        deny(socket)
    end
  end

  defp refresh_detail(socket), do: load_detail(socket, socket.assigns.patient.id)

  defp handle_access_error(socket, :unauthorized), do: {:noreply, deny(socket)}

  defp handle_access_error(socket, reason),
    do: {:noreply, assign(socket, :access_error, access_error_message(reason))}

  defp clear_access_form(socket) do
    socket
    |> assign(:access_action, nil)
    |> assign(:access_form, nil)
    |> assign(:access_error, nil)
  end

  defp reset_access_state(socket) do
    socket
    |> clear_access_form()
    |> assign(:access_feedback, nil)
    |> assign(:academic_access_url, nil)
  end

  defp academic_access_url(%{assigns: %{role: :secretary}}, %{access_url: url})
       when is_binary(url),
       do: url

  defp academic_access_url(_socket, _result), do: nil

  # The email change is committed before the link is issued, so the feedback
  # only claims a sent link when the provider accepted it (Issue #562).
  defp access_delivery_feedback(changed, sent, %{delivery: :accepted}), do: changed <> " " <> sent

  defp access_delivery_feedback(changed, _sent, %{delivery: :failed}) do
    {:warning,
     changed <>
       " No se pudo enviar el enlace de comprobación; el paciente puede pedir uno nuevo desde el ingreso de pacientes."}
  end

  defp access_delivery_feedback(changed, _sent, %{delivery: :not_issued}) do
    {:warning,
     changed <>
       " Pero no se pudo generar el enlace, así que no se envió nada; el paciente puede pedir uno nuevo desde el ingreso de pacientes."}
  end

  defp access_feedback_color({:warning, _message}), do: "warning"
  defp access_feedback_color(_message), do: "success"

  defp access_feedback_text({:warning, message}), do: message
  defp access_feedback_text(message), do: message

  defp assign_navigation_identity(socket) do
    case socket.assigns.role do
      :professional ->
        assign(
          socket,
          :current_professional_identity,
          socket.assigns[:current_professional_identity]
        )

      :secretary ->
        socket
        |> assign(:current_professional_identity, nil)
        |> assign(
          :secretary_identity,
          secretary_identity(socket.assigns.current_internal_session)
        )
    end
  end

  defp secretary_identity(principal) do
    case Origen.Accounts.get_own_navigation_identity(principal) do
      {:ok, identity} -> identity
      {:error, _} -> nil
    end
  end

  defp role_for_action(action) when action in [:professional_index, :professional_detail],
    do: :professional

  defp role_for_action(:secretary_detail), do: :secretary
  defp role_for_action(_), do: nil

  defp parse_id(id) when is_binary(id) do
    case Integer.parse(id) do
      {value, ""} when value > 0 -> {:ok, value}
      _ -> :error
    end
  end

  defp parse_id(_), do: :error

  defp deny(socket), do: redirect(socket, to: "/")

  defp link_access_changeset(params) do
    {%{}, @link_access_types}
    |> Changeset.cast(params, [:email])
    |> Changeset.validate_required([:email], message: "El correo es obligatorio")
    |> Changeset.validate_format(
      :email,
      ~r/^[a-zA-Z0-9_.+-]+@[a-zA-Z0-9-]+\.[a-zA-Z0-9-.]+$/,
      message: "Debe ser un correo electrónico válido"
    )
  end

  defp replace_access_changeset(params) do
    {%{}, @replace_access_types}
    |> Changeset.cast(params, [:new_email, :reason])
    |> Changeset.validate_required([:new_email, :reason], message: "Este campo es obligatorio")
    |> Changeset.validate_format(
      :new_email,
      ~r/^[a-zA-Z0-9_.+-]+@[a-zA-Z0-9-]+\.[a-zA-Z0-9-.]+$/,
      message: "Debe ser un correo electrónico válido"
    )
  end

  defp access_error_message(:reason_required),
    do: "Debe ingresar un motivo para el reemplazo del correo."

  defp access_error_message(:same_email),
    do: "El nuevo correo no puede ser igual al correo actual."

  defp access_error_message(:email_already_in_use),
    do: "Este correo ya está registrado por otra cuenta de paciente."

  defp access_error_message(:invalid_email), do: "El formato del correo es inválido."

  defp access_error_message(:already_has_access_email),
    do: "El paciente ya posee un correo de acceso vinculado."

  defp access_error_message(_),
    do: "No se pudo actualizar el correo de acceso. Verifique los datos."

  @impl true
  def render(assigns) do
    ~H"""
    <OrigenWeb.RoleNavigation.navbar
      role={@role}
      active="patients"
      professional_identity={@current_professional_identity}
      secretary_identity={@secretary_identity}
    />
    <main data-theme="light" class="min-h-screen bg-surface py-6 text-text sm:py-10">
      <.container max_width="xl">
        <div class="flex flex-col gap-6 sm:gap-8">
          <header class="space-y-2">
            <.h1
              id="patient-management-title"
              class="text-3xl sm:text-4xl"
              color_class="text-text"
              no_margin
            >
              {if @patient, do: "Detalle del paciente", else: "Pacientes"}
            </.h1>
            <.text_muted class="text-text-muted dark:text-gray-300">
              {if @patient,
                do: "Consultá los datos administrativos y gestioná el acceso autorizado.",
                else: "Pacientes relacionados con tu práctica, con nombre, apellido y DNI."}
            </.text_muted>
          </header>

          <section
            :if={is_nil(@patient)}
            id="patient-management-list"
            aria-labelledby="patient-list-heading"
          >
            <.card variant="basic">
              <.card_header>
                <.h2 id="patient-list-heading" color_class="text-text dark:text-gray-100" no_margin>
                  Listado de pacientes
                </.h2>
              </.card_header>
              <.card_content>
                <p
                  :if={@patients == []}
                  id="patient-list-empty"
                  class="text-sm text-text-muted dark:text-gray-300"
                >
                  No hay pacientes autorizados para mostrar.
                </p>
                <div :if={@patients != []} class="overflow-x-auto">
                  <table id="patient-management-table" class="w-full text-left text-sm">
                    <thead>
                      <tr class="border-b border-border text-text-muted dark:text-gray-300">
                        <th scope="col" class="px-3 py-2">Nombre</th>
                        <th scope="col" class="px-3 py-2">Apellido</th>
                        <th scope="col" class="px-3 py-2">DNI</th>
                        <th scope="col" class="px-3 py-2"><span class="sr-only">Acción</span></th>
                      </tr>
                    </thead>
                    <tbody>
                      <tr
                        :for={patient <- @patients}
                        id={"patient-row-#{patient.id}"}
                        class="border-b border-border last:border-0"
                      >
                        <td class="px-3 py-3">{patient.first_name}</td>
                        <td class="px-3 py-3">{patient.last_name}</td>
                        <td class="px-3 py-3">{patient.document_number}</td>
                        <td class="px-3 py-3 text-right">
                          <.link
                            id={"patient-detail-link-#{patient.id}"}
                            href={patient_path(@role, patient.id)}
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

          <section :if={@patient} id="patient-detail" aria-labelledby="patient-detail-heading">
            <.card variant="basic">
              <.card_header>
                <.h2 id="patient-detail-heading" color_class="text-text dark:text-gray-100" no_margin>
                  Identificación
                </.h2>
                <:action>
                  <.link
                    href={patient_path(@role, nil)}
                    class="text-sm text-primary underline underline-offset-4"
                  >
                    Volver a pacientes
                  </.link>
                </:action>
              </.card_header>
              <.card_content class="flex flex-col gap-6">
                <dl class="grid gap-x-4 gap-y-3 text-sm sm:grid-cols-[13rem_1fr] sm:items-baseline">
                  <dt class="font-medium text-text-muted dark:text-gray-300">Nombre</dt>
                  <dd id="patient-detail-name" class="font-semibold text-text dark:text-gray-100">
                    {@patient.first_name}
                  </dd>
                  <dt class="font-medium text-text-muted dark:text-gray-300">Apellido</dt>
                  <dd id="patient-detail-last-name" class="font-semibold text-text dark:text-gray-100">
                    {@patient.last_name}
                  </dd>
                  <dt class="font-medium text-text-muted dark:text-gray-300">DNI</dt>
                  <dd id="patient-detail-document" class="font-semibold text-text dark:text-gray-100">
                    {@patient.document_number}
                  </dd>
                  <dt class="font-medium text-text-muted dark:text-gray-300">Teléfono</dt>
                  <dd id="patient-detail-phone" class="text-text dark:text-gray-100">
                    {@patient.phone || "No declarado"}
                  </dd>
                </dl>

                <.alert
                  :if={@access_feedback}
                  id="access-feedback"
                  color={access_feedback_color(@access_feedback)}
                  variant="callout"
                  with_icon
                >
                  {access_feedback_text(@access_feedback)}
                </.alert>

                <PatientManagementComponents.access_maintenance
                  patient={@patient}
                  role={@role}
                  access_action={@access_action}
                  access_form={@access_form}
                  access_error={@access_error}
                  academic_access_url={@academic_access_url}
                />
              </.card_content>
            </.card>
          </section>
        </div>
      </.container>
    </main>
    """
  end

  defp patient_path(:professional, nil), do: ~p"/profesional/pacientes"
  defp patient_path(:secretary, nil), do: ~p"/secretaria/pacientes"
  defp patient_path(:professional, id), do: ~p"/profesional/pacientes/#{id}"
  defp patient_path(:secretary, id), do: ~p"/secretaria/pacientes/#{id}"
end
