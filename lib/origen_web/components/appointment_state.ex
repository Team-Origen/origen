defmodule OrigenWeb.Components.AppointmentState do
  use OrigenWeb, :html

  attr :status, :any, required: true
  attr :id, :string, default: nil

  def badge(assigns) do
    ~H"""
    <span
      id={@id}
      data-state={state_value(@status)}
      class={"inline-flex w-fit rounded-full border px-3 py-1 text-xs font-semibold #{lifecycle_class(@status)}"}
    >
      {lifecycle_label(@status)}
    </span>
    """
  end

  attr :status, :any, required: true
  attr :id, :string, default: nil

  def payment_badge(assigns) do
    ~H"""
    <span
      id={@id}
      data-payment-state={state_value(@status)}
      class={"inline-flex w-fit rounded-full border px-2 py-1 text-xs font-semibold #{payment_class(@status)}"}
    >
      {payment_label(@status)}
    </span>
    """
  end

  def lifecycle_label(status) do
    case state_value(status) do
      "requested" -> "Pendiente de aprobación"
      "reserved" -> "Reservado"
      "confirmed" -> "Confirmado"
      "expired" -> "Vencido"
      "cancelled" -> "Cancelado"
      "attended" -> "Asistió"
      "no_show" -> "No asistió"
      _ -> "Estado no disponible"
    end
  end

  def lifecycle_class(status) do
    case state_value(status) do
      "requested" -> "bg-amber-100 text-amber-800 border-amber-200"
      "reserved" -> "bg-sky-50 text-sky-700 border-sky-200"
      "confirmed" -> "bg-emerald-100 text-emerald-800 border-emerald-200"
      "expired" -> "bg-stone-200 text-stone-700 border-stone-300"
      "cancelled" -> "bg-red-100 text-red-800 border-red-200"
      state when state in ["attended", "no_show"] -> "bg-blue-100 text-blue-800 border-blue-200"
      _ -> "bg-stone-100 text-stone-700 border-stone-200"
    end
  end

  def payment_label(status) do
    case state_value(status) do
      "paid" -> "Pagado"
      "pending" -> "Pendiente de pago"
      _ -> "Estado de pago no disponible"
    end
  end

  def payment_class(status) do
    case state_value(status) do
      "paid" -> "bg-emerald-50 text-emerald-800 border-emerald-200"
      "pending" -> "bg-amber-50 text-amber-800 border-amber-200"
      _ -> "bg-stone-50 text-stone-700 border-stone-200"
    end
  end

  defp state_value(status), do: to_string(status)
end
