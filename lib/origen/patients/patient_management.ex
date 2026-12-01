defmodule Origen.Patients.PatientManagement do
  @moduledoc """
  Scoped patient-management operations for the Professional role.

  This context deliberately does not expose the existing broad Secretary patient
  queries: no authoritative per-record Secretary scope is available yet. The
  Professional population is the persisted Professional-Paciente relationship
  over completed patient profiles. Exact DNI selection remains a separate
  reservation-only operation.

  Every operation revalidates the supplied session and role in the transaction
  that performs the read or write. Writes also lock the matched profile and
  relationship before delegating to the existing patient access operations.
  """

  import Ecto.Query, only: [from: 2]

  alias Origen.Booking.{ProfessionalPatientRelationship, ProfessionalPatientSelection}
  alias Origen.Patients.{PatientProfile, Persona}
  alias Origen.Repo
  alias Origen.Sessions
  alias Origen.Sessions.InternalSession

  @max_id 9_223_372_036_854_775_807
  defguardp is_id(value) when is_integer(value) and value > 0 and value <= @max_id

  @type principal :: map() | InternalSession.t()

  @type list_projection :: %{
          required(:id) => integer(),
          required(:first_name) => String.t(),
          required(:last_name) => String.t(),
          required(:document_number) => String.t()
        }

  @type detail_projection :: %{
          required(:id) => integer(),
          required(:first_name) => String.t(),
          required(:last_name) => String.t(),
          required(:document_number) => String.t(),
          required(:phone) => String.t() | nil,
          required(:email) => String.t() | nil,
          required(:access_status) => :unlinked | :pending_verification | :verified
        }

  @doc "Lists only completed profiles related to the revalidated Professional."
  @spec list(principal()) :: {:ok, [list_projection()]} | {:error, :unauthorized}
  def list(principal) do
    with {:ok, session} <- principal_ids(principal) do
      Repo.transact(fn -> ProfessionalPatientSelection.list_related(session) end)
    end
  end

  @doc "Returns the authorized non-entity detail projection for a Professional patient key."
  @spec detail(principal(), integer()) :: {:ok, detail_projection()} | {:error, :unauthorized}
  def detail(principal, patient_profile_id) when is_id(patient_profile_id) do
    Repo.transact(fn ->
      with {:ok, professional_id} <- resolve_professional(principal) do
        authorized_detail(professional_id, patient_profile_id)
      end
    end)
  end

  def detail(_principal, _patient_profile_id), do: {:error, :unauthorized}

  @doc "Links a patient access email after session and relationship authorization."
  @spec link_access_email(principal(), integer(), String.t(), keyword()) ::
          {:ok, map()} | {:error, term()}
  def link_access_email(principal, patient_profile_id, email, opts \\ []) do
    scoped_write(principal, patient_profile_id, fn profile, professional_id ->
      Origen.Patients.link_patient_access_email(profile, email, professional_id, opts)
    end)
  end

  @doc "Replaces a patient access email after session and relationship authorization."
  @spec replace_access_email(principal(), integer(), String.t(), String.t(), keyword()) ::
          {:ok, map()} | {:error, term()}
  def replace_access_email(principal, patient_profile_id, email, reason, opts \\ []) do
    scoped_write(principal, patient_profile_id, fn profile, professional_id ->
      Origen.Patients.replace_patient_access_email(
        profile,
        email,
        professional_id,
        reason,
        opts
      )
    end)
  end

  defp authorized_detail(professional_id, patient_profile_id) do
    query =
      from(r in ProfessionalPatientRelationship,
        join: profile in PatientProfile,
        on: profile.id == r.patient_profile_id,
        join: persona in Persona,
        on: persona.id == profile.persona_id,
        where: r.professional_account_id == ^professional_id,
        where: profile.id == ^patient_profile_id,
        where: profile.state == "completed",
        select: %{
          id: profile.id,
          first_name: persona.first_name,
          last_name: persona.last_name,
          document_number: persona.document_number,
          phone: profile.phone,
          email: profile.email
        }
      )

    case Repo.one(query) do
      nil ->
        {:error, :unauthorized}

      projection ->
        {:ok,
         Map.put(projection, :access_status, Origen.PatientAccess.access_status(projection.email))}
    end
  end

  defp scoped_write(principal, patient_profile_id, operation) when is_id(patient_profile_id) do
    Repo.transact(fn ->
      with {:ok, professional_id} <- resolve_professional(principal),
           {:ok, profile} <- lock_authorized_profile(professional_id, patient_profile_id) do
        operation.(profile, professional_id)
      end
    end)
  end

  defp scoped_write(_principal, _patient_profile_id, _operation), do: {:error, :unauthorized}

  defp lock_authorized_profile(professional_id, patient_profile_id) do
    query =
      from(r in ProfessionalPatientRelationship,
        join: profile in PatientProfile,
        on: profile.id == r.patient_profile_id,
        where: r.professional_account_id == ^professional_id,
        where: profile.id == ^patient_profile_id,
        where: profile.state == "completed",
        lock: "FOR UPDATE",
        select: profile
      )

    case Repo.one(query) do
      %PatientProfile{} = profile -> {:ok, profile}
      nil -> {:error, :unauthorized}
    end
  end

  defp resolve_professional(principal) do
    with {:ok, %{session_id: session_id, account_id: account_id}} <- principal_ids(principal),
         {:ok, %{role: :professional}} <- Sessions.revalidate_principal(session_id, account_id) do
      {:ok, account_id}
    else
      _ -> {:error, :unauthorized}
    end
  end

  defp principal_ids(%InternalSession{id: session_id, account_id: account_id}),
    do: principal_ids(%{session_id: session_id, account_id: account_id})

  defp principal_ids(%{session_id: session_id, account_id: account_id})
       when is_id(session_id) and is_id(account_id),
       do: {:ok, %{session_id: session_id, account_id: account_id}}

  defp principal_ids(_principal), do: {:error, :unauthorized}
end
