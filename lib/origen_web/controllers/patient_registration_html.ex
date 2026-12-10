defmodule OrigenWeb.PatientRegistrationHTML do
  use OrigenWeb, :html

  embed_templates "patient_registration_html/*"
  defp document_label("dni"), do: "DNI"
  defp document_label("passport"), do: "Pasaporte"
  defp document_label("identity_card"), do: "Cédula de identidad"
  defp document_label("other"), do: "Otro"
end
