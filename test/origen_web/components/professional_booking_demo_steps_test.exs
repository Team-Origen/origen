defmodule OrigenWeb.ProfessionalBookingDemoStepsTest do
  use ExUnit.Case, async: true

  import Phoenix.LiveViewTest, only: [render_component: 2]

  alias OrigenWeb.ProfessionalBookingDemoSteps

  test "progress renders the current step and makes progress non-interactive" do
    html = render_component(&ProfessionalBookingDemoSteps.progress/1, %{step: 2, result: nil})

    assert html =~ "Paso 2 de 4 · Consulta"
    assert html =~ ~s(id="booking-step-2")
    assert html =~ ~s(aria-current="step")
    assert html =~ ~s(data-state="completed")
    refute html =~ "<button"
    refute html =~ "phx-click"
  end

  test "consultation renders catalog amounts, colors, and guarded advance" do
    consultation = %{
      id: "initial",
      name: "Consulta inicial",
      duration_minutes: 45,
      exact_price_ars: Decimal.new("25000.00"),
      color: "#0A7C86"
    }

    html =
      render_component(&ProfessionalBookingDemoSteps.consultation/1, %{
        patient: %{first_name: "Ana", last_name: "Ejemplo", document_number: "30111222"},
        consultations: [consultation],
        selected: nil
      })

    assert html =~ "ARS 25.000,00"
    assert html =~ ~s(background-color: #0A7C86)
    assert html =~ ~s(id="consultation-next")
    assert html =~ "disabled"
  end

  test "confirmation labels the result as simulated and retains the selected amount" do
    html =
      render_component(&ProfessionalBookingDemoSteps.confirmation/1, %{
        patient: %{first_name: "Lucía", last_name: "Ejemplo", document_number: "99000123"},
        consultation: %{
          name: "Seguimiento",
          duration_minutes: 30,
          exact_price_ars: Decimal.new("18000.00")
        },
        date: "2026-10-27",
        slot: %{label: "10:30"},
        result: %{simulated: true}
      })

    assert html =~ "Simulación de turno confirmado"
    assert html =~ "No se creó ningún turno ni relación en la base de datos."
    assert html =~ "ARS 18.000,00"
    assert [result] = find(document(html), "#booking-demo-result")

    assert LazyHTML.attribute(result, "class") == [
             "mt-4 rounded-lg border border-emerald-200 bg-emerald-50 p-4 text-emerald-900"
           ]

    refute html =~ "simulate-booking"
  end

  test "step actions use the shared primary and secondary outline buttons" do
    consultation = %{
      id: "initial",
      name: "Consulta inicial",
      duration_minutes: 45,
      exact_price_ars: Decimal.new("25000.00"),
      color: "#0A7C86"
    }

    html =
      render_component(&ProfessionalBookingDemoSteps.consultation/1, %{
        patient: %{first_name: "Ana", last_name: "Ejemplo", document_number: "30111222"},
        consultations: [consultation],
        selected: nil
      })

    assert [next] = find(document(html), "button#consultation-next")
    assert pc_classes(next) == ["pc-button--primary"]
    assert LazyHTML.attribute(next, "disabled") != []

    assert [back] = find(document(html), "button[phx-value-step='1']")
    assert pc_classes(back) == ["pc-button--secondary-outline"]
  end

  test "selection list choice buttons use the secondary outline button" do
    html =
      render_component(&ProfessionalBookingDemoSteps.selection_list/1, %{
        items: [%{id: 7}],
        label: "Pacientes disponibles",
        id_prefix: "patient",
        select_event: "select_patient",
        selected_id: nil,
        inner_block: [%{inner_block: fn _, _ -> "Ana" end, __slot__: :inner_block}]
      })

    assert [choose] = find(document(html), "button#patient-7")
    assert pc_classes(choose) == ["pc-button--secondary-outline"]
    assert LazyHTML.attribute(choose, "aria-pressed") == ["false"]
  end

  test "confirmation actions keep their intent: primary confirmation, outline return" do
    base = %{
      patient: %{first_name: "Lucía", last_name: "Ejemplo", document_number: "99000123"},
      consultation: %{
        name: "Seguimiento",
        duration_minutes: 30,
        exact_price_ars: Decimal.new("18000.00")
      },
      date: "2026-10-27",
      slot: %{label: "10:30"},
      result: nil
    }

    demo = document(render_component(&ProfessionalBookingDemoSteps.confirmation/1, base))
    assert [simulate] = find(demo, "button#simulate-booking")
    assert pc_classes(simulate) == ["pc-button--primary"]
    assert [back] = find(demo, "button[phx-value-step='3']")
    assert pc_classes(back) == ["pc-button--secondary-outline"]

    real =
      document(
        render_component(
          &ProfessionalBookingDemoSteps.confirmation/1,
          Map.merge(base, %{demo: false, disabled: true})
        )
      )

    assert [confirm] = find(real, "button#confirm-booking")
    assert pc_classes(confirm) == ["pc-button--primary"]
    assert LazyHTML.attribute(confirm, "disabled") != []
    assert LazyHTML.attribute(confirm, "phx-disable-with") == ["Confirmando…"]
  end

  defp document(html), do: LazyHTML.from_fragment(html)

  defp find(document, selector), do: document |> LazyHTML.query(selector) |> Enum.to_list()

  defp pc_classes(element) do
    element
    |> LazyHTML.attribute("class")
    |> Enum.flat_map(&String.split/1)
    |> Enum.filter(&String.match?(&1, ~r/^pc-button--(primary|secondary|danger|gray|white)/))
  end
end
