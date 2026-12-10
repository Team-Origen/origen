defmodule Origen.PatientRegistrationTest do
  use Origen.DataCase, async: false

  alias Origen.{PatientRegistration, Patients}
  alias Origen.PatientRegistration.RegistrationRequest
  alias Origen.Patients.{PatientProfile, Persona}

  @attrs %{
    email: "  REGISTRO@EXAMPLE.TEST ",
    first_name: "Paciente",
    last_name: "Prueba",
    document_type: "passport",
    document_number: "a-123.45",
    birthdate: ~D[1990-01-01],
    gender: "prefiero_no_decir"
  }
  @opts [rate_limit_satisfied: true]

  test "resending discards earlier requests and retains expired requests" do
    old = DateTime.add(DateTime.utc_now(), -901, :second)

    {:ok, %{request: expired, token: expired_token}} =
      PatientRegistration.request(@attrs, Keyword.put(@opts, :now, old))

    assert {:ok, :expired} = PatientRegistration.verify(expired_token)
    assert Repo.get!(RegistrationRequest, expired.id).consumed_at == nil

    {:ok, %{request: pending, token: token}} = PatientRegistration.request(@attrs, @opts)
    assert Repo.get!(RegistrationRequest, expired.id).outcome == :discarded
    assert {:ok, :discarded} = PatientRegistration.verify(expired_token)
    assert Repo.get!(RegistrationRequest, pending.id).outcome == nil

    assert {:ok, {:created, %{email_verified_at: %DateTime{}}}} =
             PatientRegistration.verify(token)

    assert {:ok, :discarded} = PatientRegistration.verify(token)
    assert Repo.aggregate(PatientProfile, :count) == 1
  end

  test "document collision after intake never modifies assisted identity" do
    {:ok, %{request: pending, token: token}} = PatientRegistration.request(@attrs, @opts)
    secretary = staff!("secretary")

    assert {:error, %Ecto.Changeset{}} = Patients.register_absent_patient(@attrs, secretary)

    {:ok, %{persona: original, profile: profile}} =
      Patients.register_absent_patient(Map.put(@attrs, :phone, "+5491100000000"), secretary)

    assert profile.email_verified_at == nil
    assert {:ok, :document_conflict} = PatientRegistration.verify(token)
    assert Repo.get!(RegistrationRequest, pending.id).outcome == :document_conflict
    assert Repo.get!(Persona, original.id) == %{original | phone: nil, email: nil}
    assert Repo.get!(PatientProfile, profile.id) == profile
    assert Repo.aggregate(PatientProfile, :count) == 1
  end

  test "an email collision rolls back the new Persona and records an opaque collision" do
    {:ok, %{request: pending, token: token}} = PatientRegistration.request(@attrs, @opts)
    {:ok, existing} = Patients.get_or_create_profile(pending.email)
    assert {:ok, :email_conflict} = PatientRegistration.verify(token)
    assert Repo.get!(RegistrationRequest, pending.id).outcome == :email_conflict
    assert Repo.get!(PatientProfile, existing.id) |> Repo.preload(:persona) == existing
    assert Repo.aggregate(Persona, :count) == 0

    assert ["failed"] =
             Repo.all(
               from a in "audit_events",
                 where:
                   a.entity_ref == ^pending.id and a.event == "patient_registration_collision",
                 select: a.result
             )
  end

  test "required audit failure rolls back intake, invalidations and account creation" do
    {:ok, %{request: pending, token: token}} = PatientRegistration.request(@attrs, @opts)

    Repo.query!("""
    CREATE FUNCTION pg_temp.reject_registration_audit() RETURNS trigger LANGUAGE plpgsql AS $$
    BEGIN RAISE EXCEPTION 'audit unavailable' USING ERRCODE = '55000'; END $$;
    """)

    Repo.query!("""
    CREATE TRIGGER reject_registration_audit BEFORE INSERT ON audit_events
    FOR EACH ROW EXECUTE FUNCTION pg_temp.reject_registration_audit()
    """)

    assert {:error, :audit_unavailable} = PatientRegistration.request(@attrs, @opts)
    assert {:error, :audit_unavailable} = PatientRegistration.verify(token)
    assert Repo.aggregate(RegistrationRequest, :count) == 1
    assert Repo.get!(RegistrationRequest, pending.id).consumed_at == nil
    assert Repo.aggregate(Persona, :count) == 0
    assert Repo.aggregate(PatientProfile, :count) == 0
  end

  test "staff replacement clears the registration proof and leaves magic link login intact" do
    {:ok, %{token: token}} = PatientRegistration.request(@attrs, @opts)
    assert {:ok, {:created, profile}} = PatientRegistration.verify(token)

    assert {:ok, :delivered} = Origen.PatientAccess.request_magic_link("unlinked@example.test")
    refute_receive {:email, _}

    email = "replacement@example.test"

    assert {:ok, %{patient_profile: updated}} =
             Patients.replace_patient_access_email(
               profile,
               email,
               staff!("secretary"),
               "Corrección"
             )

    assert updated.email_verified_at == nil
    assert Origen.PatientAccess.access_status(updated) == :pending_verification
    assert_receive {:email, message}
    [_, login_token] = Regex.run(~r/token=([A-Za-z0-9_-]+)/, message.text_body)
    assert {:ok, %{email: ^email}} = Origen.PatientAccess.consume_magic_link(login_token)
    assert Origen.PatientAccess.access_status(updated) == :verified
    assert Repo.get!(PatientProfile, updated.id).email_verified_at == nil
  end

  defp staff!(role) do
    %{rows: [[id]]} =
      Repo.query!(
        """
        INSERT INTO internal_accounts (role, state, password_hash, totp_secret, activated_at)
        VALUES ($1, 'active', 'test-hash', decode('0102030405', 'hex'), NOW())
        RETURNING id
        """,
        [role]
      )

    id
  end
end
