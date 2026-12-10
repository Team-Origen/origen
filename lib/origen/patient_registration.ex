defmodule Origen.PatientRegistration do
  @moduledoc "Intake and email possession for public patient self-registration."

  import Ecto.Query

  alias Ecto.Changeset
  alias Origen.{Authorization, Repo}
  alias Origen.Audit.{Events, Writer}
  alias Origen.Authorization.Request
  alias Origen.PatientRegistration.RegistrationRequest

  @ttl_seconds 900

  @doc "Stores a pending request and returns a transient delivery token."
  def request(attrs, opts \\ []) do
    changeset = RegistrationRequest.changeset(%RegistrationRequest{}, attrs)

    decision =
      Authorization.decide(
        Request.new(
          operation: {:known, :request_patient_registration},
          subject: {:known, {:channel, :public_possession}},
          account_state: :not_applicable,
          target: {:known, %{state: :pending}},
          scope:
            {:known,
             %{
               data_valid: changeset.valid?,
               rate_limit_satisfied: opts[:rate_limit_satisfied] == true
             }}
        )
      )

    case decision do
      {:allow, :reg_01} -> persist_request(changeset, opts)
      {:deny, _reason} -> {:error, :denied}
    end
  end

  defp persist_request(changeset, opts) do
    email = Changeset.get_field(changeset, :email)
    now = Keyword.get_lazy(opts, :now, &DateTime.utc_now/0)
    token = :crypto.strong_rand_bytes(32) |> Base.url_encode64(padding: false)

    Repo.transaction(fn ->
      Ecto.Adapters.SQL.query!(
        Repo,
        "SELECT pg_advisory_xact_lock(hashtextextended($1, 628))",
        [email],
        log: false
      )

      from(r in RegistrationRequest, where: r.email == ^email and is_nil(r.consumed_at))
      |> Repo.update_all([set: [consumed_at: now, outcome: :discarded]], log: false)

      changeset =
        Changeset.change(changeset,
          token_digest: digest(token),
          expires_at: DateTime.add(now, @ttl_seconds, :second),
          inserted_at: now
        )

      with {:ok, request} <- Repo.insert(changeset, log: false),
           :ok <- audit(request, :requested) do
        %{request: request, token: token}
      else
        {:error, reason} -> Repo.rollback(reason)
      end
    end)
  end

  defp digest(token), do: :crypto.hash(:sha256, token)

  defp audit(request, phase) do
    with {:ok, event} <- Events.patient_registration(phase, request.id),
         {:ok, _} <- Writer.append(event, {:allow, :sys_01}) do
      :ok
    else
      _ -> {:error, :audit_unavailable}
    end
  end
end
