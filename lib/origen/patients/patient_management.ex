defmodule Origen.Patients.PatientManagement do
  @moduledoc """
  Scoped patient-management operations for the Professional role.

  This context deliberately does not expose the existing broad Secretary patient
  queries: no authoritative per-record Secretary scope is available yet. The
  Professional population is the persisted Professional-Paciente relationship
  over completed patient profiles. Exact DNI selection remains a separate
  reservation-only operation.

  Every operation revalidates the supplied session and role in the transaction
  that reads the authorized projection.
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
