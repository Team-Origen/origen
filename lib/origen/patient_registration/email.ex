defmodule Origen.PatientRegistration.Email do
  @moduledoc false

  import Swoosh.Email

  def verification(email, token) do
    config = Application.fetch_env!(:origen, :patient_access_email)
    origin = String.trim_trailing(OrigenWeb.Endpoint.url(), "/")
    link = "#{origin}/paciente/registro/verificar?#{URI.encode_query(%{token: token})}"

    html_link = link |> Phoenix.HTML.html_escape() |> Phoenix.HTML.safe_to_string()

    new()
    |> to(email)
    |> from({"Origen", Keyword.fetch!(config, :from)})
    |> subject("Verificá tu correo para registrarte en Origen")
    |> put_private(:client_options,
      retry: false,
      receive_timeout: 5_000,
      connect_options: [timeout: 5_000]
    )
    |> html_body("""
    <div style="font-family: sans-serif; max-width: 600px; margin: 0 auto;">
      <h2>Verificá tu correo</h2>
      <p>Para completar tu registro como paciente, usá este botón:</p>
      <p style="margin: 24px 0;">
        <a href="#{html_link}" style="background-color: #0A3847; color: #fff; padding: 12px 24px; text-decoration: none; border-radius: 6px; display: inline-block;">
          Verificar mi correo
        </a>
      </p>
      <p>
        Si tenés problemas para ingresar con el botón, podés <a href="#{html_link}">hacer clic aquí</a>.
      </p>
      <p>El enlace vence en 15 minutos y se puede usar una sola vez. Si no solicitaste el registro, podés ignorar este correo.</p>
    </div>
    """)
    |> text_body("""
    Para completar tu registro como paciente, abrí este enlace:
    #{link}

    El enlace vence en 15 minutos y se puede usar una sola vez. Si no solicitaste el registro, podés ignorar este correo.
    """)
  end
end
