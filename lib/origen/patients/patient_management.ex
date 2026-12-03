defmodule Origen.Patients.PatientManagement do
  @moduledoc """
  Scoped patient-management operations for Professional and Secretary.

  Professional management is limited to the persisted Professional-Paciente
  relationship over completed patient profiles. Secretary management uses the
  shared installation scope and includes every completed profile, including
  profiles without appointments or relationships. Exact DNI selection remains
  a separate reservation-only operation.

  Every operation revalidates the supplied session and role in the transaction
  that performs the read or write. Writes lock the matched profile (and the
  existing Professional relationship target) before delegating to the existing
  patient access operations.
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

  @doc "Lists completed profiles within the revalidated role scope."
  @spec list(principal()) :: {:ok, [list_projection()]} | {:error, :unauthorized}
  def list(principal) do
    Repo.transact(fn ->
      with {:ok, %{role: role}} <- resolve_staff(principal) do
        case role do
          :professional -> ProfessionalPatientSelection.list_related(principal)
          :secretary -> list_secretary_profiles()
        end
      end
    end)
  end

  @doc "Returns the authorized non-entity detail projection for a patient key."
  @spec detail(principal(), integer()) :: {:ok, detail_projection()} | {:error, :unauthorized}
  def detail(principal, patient_profile_id) when is_id(patient_profile_id) do
    Repo.transact(fn ->
      with {:ok, %{account_id: account_id, role: role}} <- resolve_staff(principal) do
        case role do
          :professional -> authorized_detail(account_id, patient_profile_id)
          :secretary -> secretary_detail(patient_profile_id)
        end
      end
    end)
  end

  def detail(_principal, _patient_profile_id), do: {:error, :unauthorized}

  @doc "Links a patient access email after validating the session and the role's patient scope."
  @spec link_access_email(principal(), integer(), String.t(), keyword()) ::
          {:ok, map()} | {:error, term()}
  def link_access_email(principal, patient_profile_id, email, opts \\ []) do
    defer_mode = if Repo.in_transaction?(), do: :skip, else: true

    scoped_write(principal, patient_profile_id, fn profile, actor_account_id ->
      Origen.Patients.link_patient_access_email(
        profile,
        email,
        actor_account_id,
        Keyword.put(opts, :defer_access_email, defer_mode)
      )
    end)
    |> Origen.Patients.deliver_access_email(opts)
  end

  @doc "Replaces a patient access email after validating the session and the role's patient scope."
  @spec replace_access_email(principal(), integer(), String.t(), String.t(), keyword()) ::
          {:ok, map()} | {:error, term()}
  def replace_access_email(principal, patient_profile_id, email, reason, opts \\ []) do
    defer_mode = if Repo.in_transaction?(), do: :skip, else: true

    scoped_write(principal, patient_profile_id, fn profile, actor_account_id ->
      Origen.Patients.replace_patient_access_email(
        profile,
        email,
        actor_account_id,
        reason,
        Keyword.put(opts, :defer_access_email, defer_mode)
      )
    end)
    |> Origen.Patients.deliver_access_email(opts)
  end

  defp list_secretary_profiles do
    query =
      from(profile in PatientProfile,
        join: persona in Persona,
        on: persona.id == profile.persona_id,
        where: profile.state == "completed",
        order_by: [asc: persona.last_name, asc: persona.first_name, asc: profile.id],
        select: %{
          id: profile.id,
          first_name: persona.first_name,
          last_name: persona.last_name,
          document_number: persona.document_number
        }
      )

    {:ok, Repo.all(query)}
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

    detail_from_query(query)
  end

  defp secretary_detail(patient_profile_id) do
    query =
      from(profile in PatientProfile,
        join: persona in Persona,
        on: persona.id == profile.persona_id,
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

    detail_from_query(query)
  end

  defp detail_from_query(query) do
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
      with {:ok, %{account_id: account_id, role: role}} <- resolve_staff(principal),
           {:ok, profile} <- lock_authorized_profile(role, account_id, patient_profile_id) do
        operation.(profile, account_id)
      end
    end)
  end

  defp scoped_write(_principal, _patient_profile_id, _operation), do: {:error, :unauthorized}

  defp lock_authorized_profile(:professional, professional_id, patient_profile_id) do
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

  defp lock_authorized_profile(:secretary, _secretary_id, patient_profile_id) do
    query =
      from(profile in PatientProfile,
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

  defp resolve_staff(principal) do
    with {:ok, %{session_id: session_id, account_id: account_id}} <- principal_ids(principal),
         {:ok, %{account_id: ^account_id, role: role}} <-
           Sessions.revalidate_principal(session_id, account_id),
         true <- role in [:professional, :secretary] do
      {:ok, %{account_id: account_id, role: role}}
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
