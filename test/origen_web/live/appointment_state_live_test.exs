defmodule OrigenWeb.AppointmentStateLiveTest do
  use ExUnit.Case, async: true

  import Phoenix.LiveViewTest, only: [render_component: 2]

  test "shared lifecycle badge keeps real state labels and legacy reserved distinct" do
    for {status, label} <- [
          {"requested", "Pendiente de aprobación"},
          {"confirmed", "Confirmado"},
          {"expired", "Vencido"},
          {"cancelled", "Cancelado"},
          {"attended", "Asistió"},
          {"no_show", "No asistió"},
          {"reserved", "Reservado"}
        ] do
      html = render_component(&OrigenWeb.Components.AppointmentState.badge/1, %{status: status})

      assert html =~ label
      assert html =~ ~s(data-state="#{status}")

      if status == "reserved" do
        refute html =~ "Confirmado"
      end
    end
  end

  test "financial badge labels payment independently from lifecycle state" do
    pending =
      render_component(&OrigenWeb.Components.AppointmentState.payment_badge/1, %{
        status: "pending"
      })

    paid =
      render_component(&OrigenWeb.Components.AppointmentState.payment_badge/1, %{status: "paid"})

    assert pending =~ "Pendiente de pago"
    assert paid =~ "Pagado"
    refute pending =~ "Pendiente de aprobación"
    refute paid =~ "Confirmado"
  end
end
