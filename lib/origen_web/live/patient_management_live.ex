defmodule OrigenWeb.PatientManagementLive do
  @moduledoc """
  Shared, role-scoped patient list and detail screens.
  """

  use OrigenWeb, :live_view

  alias Origen.Patients.PatientManagement
  alias OrigenWeb.Components.PatientManagementComponents

  on_mount {OrigenWeb.InternalAuthLive, :ensure_authenticated}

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
      {:ok, patient_id} -> {:noreply, load_detail(socket, patient_id)}
      :error -> {:noreply, deny(socket)}
    end
  end

  defp load_list(socket) do
    case PatientManagement.list(socket.assigns.current_internal_session) do
      {:ok, patients} ->
        assign(socket, patients: patients, patient: nil)

      {:error, :unauthorized} ->
        deny(socket)
    end
  end

  defp load_detail(socket, patient_id) do
    case PatientManagement.detail(socket.assigns.current_internal_session, patient_id) do
      {:ok, patient} ->
        assign(socket, patient: patient, patients: [])

      {:error, :unauthorized} ->
        deny(socket)
    end
  end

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

                <PatientManagementComponents.access_maintenance patient={@patient} />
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
