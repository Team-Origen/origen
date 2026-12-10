defmodule OrigenWeb.PatientRegistrationController do
  use OrigenWeb, :controller

  alias Origen.PatientRegistration
  alias Origen.PatientRegistration.Submission
  alias Origen.Patients.Persona

  plug :private_response

  def new(conn, _params) do
    render(conn, :new,
      form: Phoenix.Component.to_form(%{}, as: :registration),
      document_types: Persona.document_types()
    )
  end

  def create(conn, params) do
    case params["registration"] do
      %{} = attrs -> Submission.submit(attrs, conn.remote_ip)
      _ -> :accepted
    end

    render(conn, :submitted)
  end

  def verify(conn, params) do
    case verify_token(params["token"]) do
      {:ok, {:created, profile}} ->
        conn
        |> configure_session(renew: true)
        |> put_session(:patient_email, profile.email)
        |> put_session(:patient_authenticated_at, DateTime.to_iso8601(profile.email_verified_at))
        |> redirect(to: ~p"/paciente/turnos/crear")

      _unavailable ->
        render(conn, :unavailable)
    end
  end

  defp verify_token(token) do
    PatientRegistration.verify(token)
  rescue
    _ -> {:error, :verification_unavailable}
  catch
    :exit, _ -> {:error, :verification_unavailable}
  end

  defp private_response(conn, _opts) do
    conn
    |> put_resp_header("cache-control", "no-store")
    |> put_resp_header("referrer-policy", "no-referrer")
  end
end
