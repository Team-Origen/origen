defmodule Origen.Repo.Migrations.CreatePatientRegistrationRateLimits do
  use Ecto.Migration

  def change do
    create table(:patient_registration_rate_limits, primary_key: false) do
      add :bucket, :binary, primary_key: true
      add :attempts, :integer, null: false
      add :expires_at, :utc_datetime_usec, null: false
    end

    create index(:patient_registration_rate_limits, [:expires_at])

    execute(
      """
      DO $$
      BEGIN
        IF EXISTS (SELECT FROM pg_roles WHERE rolname = 'origen_runtime') THEN
          GRANT SELECT, INSERT, UPDATE, DELETE ON public.patient_registration_rate_limits TO origen_runtime;
        END IF;
      END
      $$
      """,
      "SELECT 1"
    )
  end
end
