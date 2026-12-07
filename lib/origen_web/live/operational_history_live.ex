defmodule OrigenWeb.OperationalHistoryLive do
  use OrigenWeb, :live_view

  alias Origen.Booking
  alias OrigenWeb.Components.OperationalHistory

  @impl true
  def mount(_params, _session, socket) do
    role = socket.assigns.live_action

    if socket.assigns.current_role == role do
      socket =
        socket
        |> assign(
          role: role,
          page_title:
            if(role == :professional, do: "Historial operativo", else: "Historial del centro"),
          selected_appointment: nil,
          history: [],
          history_error: nil,
          organization_timezone: Application.fetch_env!(:origen, :organization_timezone),
          secretary_identity: nil
        )
        |> assign_navigation_identity()
        |> load_history()

      {:ok, socket}
    else
      {:ok, redirect(socket, to: "/")}
    end
  end

  @impl true
  def handle_event("open_turn_detail", %{"appointment_id" => id}, socket) do
    appointment =
      Enum.find(socket.assigns.history, fn appointment ->
        to_string(appointment.id) == id
      end)

    {:noreply, assign(socket, selected_appointment: appointment)}
  end

  def handle_event("close_turn_detail", _params, socket) do
    {:noreply, assign(socket, selected_appointment: nil)}
  end

  def handle_event("retry", _params, %{assigns: %{role: :secretary}} = socket),
    do: {:noreply, load_history(socket)}

  def handle_event(_event, _params, socket), do: {:noreply, socket}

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

  defp load_history(socket) do
    case Booking.list_appointment_history(socket.assigns.current_internal_session) do
      {:ok, history} ->
        assign(socket, history: history, history_error: nil)

      {:error, _reason} ->
        assign(socket, history: [], history_error: :unavailable)
    end
  end

  @impl true
  def render(assigns) do
    ~H"""
    <OrigenWeb.RoleNavigation.navbar
      role={@role}
      active="history"
      professional_identity={@current_professional_identity}
      secretary_identity={@secretary_identity}
    />
    <main class="min-h-screen bg-[#F6F6F4] px-4 py-8 sm:px-6 lg:px-8">
      <div class="mx-auto max-w-5xl space-y-6">
        <OperationalHistory.history
          role={@role}
          history={@history}
          history_error={@history_error}
          organization_timezone={@organization_timezone}
        />
        <.live_component
          :if={@selected_appointment}
          module={OrigenWeb.AppointmentPaymentComponent}
          id={"payment-#{@selected_appointment.id}"}
          appointment={@selected_appointment}
          principal={@current_internal_session}
          timezone={@organization_timezone}
          professional_name={Map.get(@selected_appointment, :professional_name)}
        />
      </div>
    </main>
    """
  end
end
