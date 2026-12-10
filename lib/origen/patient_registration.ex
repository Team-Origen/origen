defmodule Origen.PatientRegistration do
  @moduledoc "Intake and email possession for public patient self-registration."

  import Ecto.Query

  alias Ecto.Changeset
  alias Origen.{Authorization, Repo}
  alias Origen.Audit.{Events, Writer}
  alias Origen.Authorization.Request
  alias Origen.PatientRegistration.RegistrationRequest
  alias Origen.Patients.{PatientProfile, Persona}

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

  @doc "Consumes a verification token and creates a patient only for a new identity."
  def verify(token, opts \\ [])

  def verify(token, opts) when is_binary(token) and byte_size(token) == 43 do
    token_digest = digest(token)

    Repo.transaction(fn ->
      registration =
        from(r in RegistrationRequest, where: r.token_digest == ^token_digest, lock: "FOR UPDATE")
        |> Repo.one(log: false)

      now = Keyword.get_lazy(opts, :now, &DateTime.utc_now/0)
      verify_request(registration, now)
    end)
  end

  def verify(_token, _opts), do: {:ok, :discarded}

  defp verify_request(%RegistrationRequest{consumed_at: nil} = request, now) do
    if DateTime.compare(now, request.expires_at) == :lt do
      result = create_patient(request, now)
      {outcome, audit_phase} = verification_outcome(result)

      with {:ok, _} <-
             request
             |> Changeset.change(consumed_at: now, outcome: outcome)
             |> Repo.update(log: false),
           :ok <- audit(request, audit_phase) do
        result
      else
        {:error, reason} -> Repo.rollback(reason)
      end
    else
      :expired
    end
  end

  defp verify_request(_request, _now), do: :discarded

  defp create_patient(request, now) do
    # A profile collision must undo the Persona insert while preserving the
    # outer transaction and its lock on the registration request.
    sql!("SAVEPOINT patient_registration_account")

    identity =
      Map.take(request, [
        :first_name,
        :last_name,
        :document_type,
        :document_number,
        :birthdate,
        :gender
      ])

    result =
      with {:ok, persona} <-
             %Persona{} |> Persona.changeset(identity) |> Repo.insert(log: false),
           {:ok, profile} <-
             %PatientProfile{}
             |> PatientProfile.changeset(%{
               persona_id: persona.id,
               email: request.email,
               phone: request.phone,
               state: "completed"
             })
             |> Changeset.unique_constraint(:email, name: :patient_profiles_email_key)
             |> Changeset.put_change(:email_verified_at, now)
             |> Repo.insert(log: false) do
        {:created, profile}
      else
        {:error, %Changeset{data: %Persona{}, errors: errors}} ->
          classify_collision(errors, "personas_document_unique", :document_conflict)

        {:error, %Changeset{data: %PatientProfile{}, errors: errors}} ->
          classify_collision(errors, "patient_profiles_email_key", :email_conflict)
      end

    if is_atom(result), do: sql!("ROLLBACK TO SAVEPOINT patient_registration_account")
    sql!("RELEASE SAVEPOINT patient_registration_account")
    result
  end

  defp classify_collision(errors, constraint, outcome) do
    if Enum.any?(errors, fn {_, {_, metadata}} -> metadata[:constraint_name] == constraint end) do
      outcome
    else
      Repo.rollback(:account_creation_failed)
    end
  end

  defp verification_outcome({:created, _profile}), do: {:created, :verified}
  defp verification_outcome(collision), do: {collision, :collision}

  defp sql!(statement), do: Ecto.Adapters.SQL.query!(Repo, statement, [], log: false)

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
