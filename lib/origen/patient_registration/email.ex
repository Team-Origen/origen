defmodule Origen.PatientRegistration.Email do
  @moduledoc false

  import Swoosh.Email

  def verification(email, token) do
    config = Application.fetch_env!(:origen, :patient_access_email)
    origin = String.trim_trailing(OrigenWeb.Endpoint.url(), "/")
    link = "#{origin}/paciente/registro/verificar?#{URI.encode_query(%{token: token})}"

    new()
    |> to(email)
    |> from({"Origen", Keyword.fetch!(config, :from)})
    |> subject("Verificá tu correo para registrarte en Origen")
    |> put_private(:client_options,
      retry: false,
      receive_timeout: 5_000,
      connect_options: [timeout: 5_000]
    )
    |> text_body("""
    Para completar tu registro como paciente, abrí este enlace:
    #{link}

    El enlace vence en 15 minutos y se puede usar una sola vez. Si no solicitaste el registro, podés ignorar este correo.
    """)
  end
end
