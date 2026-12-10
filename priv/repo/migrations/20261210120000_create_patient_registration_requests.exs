defmodule Origen.Repo.Migrations.CreatePatientRegistrationRequests do
  use Ecto.Migration

  def change do
    alter table(:patient_profiles) do
      add :email_verified_at, :utc_datetime_usec
    end

    create table(:patient_registration_requests, primary_key: false) do
      add :id, :uuid, primary_key: true
      add :email, :string, null: false
      add :token_digest, :binary, null: false
      add :expires_at, :utc_datetime_usec, null: false
      add :consumed_at, :utc_datetime_usec
      add :outcome, :string
      add :first_name, :string, null: false
      add :last_name, :string, null: false
      add :document_type, :string, null: false
      add :document_number, :string, null: false
      add :birthdate, :date, null: false
      add :phone, :string
      add :gender, :string
      timestamps(type: :utc_datetime_usec, updated_at: false)
    end

    create unique_index(:patient_registration_requests, [:token_digest])
    create index(:patient_registration_requests, [:expires_at])

    create unique_index(:patient_registration_requests, [:email],
             where: "consumed_at IS NULL",
             name: :patient_registration_requests_pending_email
           )

    execute(
      """
      DO $$
      BEGIN
        IF EXISTS (SELECT FROM pg_roles WHERE rolname = 'origen_runtime') THEN
          GRANT SELECT, INSERT, UPDATE ON public.patient_registration_requests TO origen_runtime;
        END IF;
      END
      $$
      """,
      "SELECT 1"
    )
  end
end
