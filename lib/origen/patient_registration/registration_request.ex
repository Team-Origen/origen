defmodule Origen.PatientRegistration.RegistrationRequest do
  @moduledoc false

  use Ecto.Schema
  import Ecto.Changeset

  alias Origen.Patients.Persona

  @primary_key {:id, :binary_id, autogenerate: true}
  schema "patient_registration_requests" do
    field :email, :string, redact: true
    field :token_digest, :binary, redact: true
    field :expires_at, :utc_datetime_usec
    field :consumed_at, :utc_datetime_usec
    field :outcome, Ecto.Enum, values: [:discarded, :created, :document_conflict, :email_conflict]
    field :first_name, :string, redact: true
    field :last_name, :string, redact: true
    field :document_type, :string
    field :document_number, :string, redact: true
    field :birthdate, :date, redact: true
    field :phone, :string, redact: true
    field :gender, :string, redact: true

    timestamps(type: :utc_datetime_usec, updated_at: false)
  end

  def changeset(request, attrs) do
    identity = Persona.changeset(%Persona{document_type: nil}, attrs)

    changeset =
      request
      |> change(identity.changes)
      |> cast(attrs, [:email, :phone])
      |> update_change(:email, &normalize_email/1)
      |> validate_required([:email, :gender])
      |> validate_inclusion(:gender, Enum.map(Persona.gender_options(), &elem(&1, 1)))
      |> validate_format(:email, ~r/\A[A-Za-z0-9_.+-]+@[A-Za-z0-9-]+\.[A-Za-z0-9.-]+\z/)
      |> validate_length(:email, max: 254)
      |> validate_length(:first_name, max: 255)
      |> validate_length(:last_name, max: 255)
      |> validate_length(:phone, max: 255)

    Enum.reduce(identity.errors, changeset, fn {field, {message, options}}, acc ->
      add_error(acc, field, message, options)
    end)
  end

  defp normalize_email(email),
    do: email |> String.trim() |> String.downcase()
end
