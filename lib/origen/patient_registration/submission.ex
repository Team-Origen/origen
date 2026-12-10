defmodule Origen.PatientRegistration.Submission do
  @moduledoc "Produces a uniform public response for all registration submissions."

  require Logger

  alias Ecto.Changeset
  alias Origen.{PatientRegistration, Repo}
  alias Origen.PatientRegistration.{Email, RateLimit, RegistrationRequest}

  def submit(attrs, origin, opts \\ []) do
    changeset = RegistrationRequest.changeset(%RegistrationRequest{}, attrs)
    limiter = Keyword.get(opts, :limiter, RateLimit)

    with false <- Repo.in_transaction?(),
         true <- changeset.valid?,
         email = Changeset.get_field(changeset, :email),
         true <- limiter.allow?(origin, email),
         {:ok, %{request: request, token: token}} <-
           PatientRegistration.request(attrs, rate_limit_satisfied: true) do
      deliver(request.email, token, opts)
    end

    :accepted
  rescue
    _ -> :accepted
  catch
    :exit, _ -> :accepted
  end

  defp deliver(email, token, opts) do
    mailer = Keyword.get(opts, :mailer, Origen.PatientAccess.Mailer)

    case mailer.deliver(Email.verification(email, token)) do
      {:ok, _receipt} -> :ok
      _failure -> log_delivery_failure()
    end
  rescue
    _ -> log_delivery_failure()
  catch
    :exit, _ -> log_delivery_failure()
  end

  defp log_delivery_failure, do: Logger.warning("patient_registration_delivery_failed")
end
