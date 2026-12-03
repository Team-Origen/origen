defmodule OrigenWeb.PatientBookingWizardHelpers do
  @moduledoc "Public UI navigation helpers for the Patient booking wizard."
  import Phoenix.LiveViewTest

  def advance_patient_booking(view) do
    for id <- ["professional-next", "consultation-next"] do
      if has_element?(view, "##{id}:not([disabled])") do
        view |> element("##{id}") |> render_click()
      end
    end

    render(view)
  end

  def review_patient_booking(view) do
    if has_element?(view, "#slot-next:not([disabled])") do
      view |> element("#slot-next") |> render_click()
    end

    render(view)
  end
end
