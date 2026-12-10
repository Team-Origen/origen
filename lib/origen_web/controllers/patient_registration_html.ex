defmodule OrigenWeb.PatientRegistrationHTML do
  use OrigenWeb, :html

  alias Origen.Patients.Persona

  embed_templates "patient_registration_html/*"
  attr :title, :string, required: true
  attr :description, :string, required: true
  slot :inner_block, required: true

  defp registration_panel(assigns) do
    ~H"""
    <main class="flex min-h-screen items-center justify-center bg-[#F6F6F4] px-4 py-12 font-inter sm:px-6">
      <.card variant="basic" class="w-full max-w-lg rounded-xl border border-[#AFBAB4]/40 bg-white">
        <.card_content class="p-6 sm:p-8">
          <header class="mb-6">
            <h1 class="text-2xl font-semibold tracking-tight text-[#0A3847]">{@title}</h1>
            <p class="mt-2 text-sm text-[#35545A]">{@description}</p>
          </header>
          {render_slot(@inner_block)}
        </.card_content>
      </.card>
    </main>
    """
  end

  defp document_label("dni"), do: "DNI"
  defp document_label("passport"), do: "Pasaporte"
  defp document_label("identity_card"), do: "Cédula de identidad"
  defp document_label("other"), do: "Otro"
end
