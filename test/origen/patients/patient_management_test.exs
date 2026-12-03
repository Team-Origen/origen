defmodule Origen.Patients.PatientManagementTest do
  use Origen.DataCase, async: false

  import Swoosh.TestAssertions

  alias Origen.Patients.{PatientManagement, PatientProfile, Persona}
  alias Origen.Repo
  alias Origen.Sessions

  defmodule CompatibilityMailer do
    def deliver(email) do
      send(self(), {:compat_mail, email, Origen.Repo.in_transaction?()})
      Process.get(:compat_result, {:ok, %{id: "accepted"}})
    end
  end

  test "management delivers after commit and preserves failed and accepted outcomes", ctx do
    Process.put(:compat_result, {:error, :provider_unavailable})

    assert {:ok, %{delivery: :failed}} =
             PatientManagement.link_access_email(
               ctx.professional_a,
               ctx.related,
               "compat-first@example.test",
               mailer: CompatibilityMailer
             )

    assert_receive {:compat_mail, first, false}
    assert first.to == [{"", "compat-first@example.test"}]

    Process.put(:compat_result, {:ok, %{id: "accepted"}})

    assert {:ok, %{delivery: :accepted}} =
             PatientManagement.replace_access_email(
               ctx.professional_a,
               ctx.related,
               "compat-second@example.test",
               "Confirmed patient request",
               mailer: CompatibilityMailer
             )

    assert_receive {:compat_mail, second, false}
    assert second.to == [{"", "compat-second@example.test"}]
    refute_receive {:compat_mail, _, _}
  end

  test "a caller rollback never dispatches a management access link", ctx do
    assert {:error, :caller_rollback} =
             Repo.transaction(fn ->
               assert {:ok, %{delivery: :not_issued}} =
                        PatientManagement.link_access_email(
                          ctx.professional_a,
                          ctx.related,
                          "rollback@example.test",
                          mailer: CompatibilityMailer
                        )

               Repo.rollback(:caller_rollback)
             end)

    assert {:ok, %{email: nil, access_status: :unlinked}} =
             PatientManagement.detail(ctx.professional_a, ctx.related)

    refute_receive {:compat_mail, _, _}
  end

  setup do
    professional_a = professional_principal!()
    professional_b = professional_principal!()
    secretary = :secretary |> insert_active_account!() |> principal_for!()
    administrator = :administrator |> insert_active_account!() |> principal_for!()

    related = insert_patient!("Ana", "Relacionada", "30111222", nil)
    foreign = insert_patient!("Bruno", "Ajeno", "30222333", "bruno@example.test")
    secretary_patient = insert_patient!("Carla", "SinTurnos", "30555666", nil)
    incomplete = insert_incomplete_patient!("30333444")

    insert_relationship!(professional_a.account_id, related)
    insert_relationship!(professional_b.account_id, foreign)

    %{
      professional_a: professional_a,
      professional_b: professional_b,
      secretary: secretary,
      administrator: administrator,
      related: related,
      foreign: foreign,
      secretary_patient: secretary_patient,
      incomplete: incomplete
    }
  end

  describe "list/1" do
    test "lists only completed patients related to the revalidated professional", ctx do
      assert {:ok, [patient]} = PatientManagement.list(ctx.professional_a)

      assert patient == %{
               id: ctx.related,
               first_name: "Ana",
               last_name: "Relacionada",
               document_number: "30111222"
             }

      assert Enum.sort(Map.keys(patient)) ==
               [:document_number, :first_name, :id, :last_name]
    end

    test "rejects out-of-range session and account identifiers without querying by them", ctx do
      out_of_range = 9_223_372_036_854_775_808
      before = state_counts()

      for principal <- [
            %{ctx.professional_a | session_id: out_of_range},
            %{ctx.professional_a | account_id: out_of_range}
          ] do
        assert {:error, :unauthorized} = PatientManagement.list(principal)
        assert {:error, :unauthorized} = PatientManagement.detail(principal, ctx.related)
      end

      assert state_counts() == before
    end

    test "Secretary lists every completed profile in the installation, including one without appointments",
         ctx do
      assert {:ok, patients} = PatientManagement.list(ctx.secretary)

      assert Enum.map(patients, & &1.id) |> MapSet.new() ==
               MapSet.new([ctx.related, ctx.foreign, ctx.secretary_patient])

      assert Enum.all?(patients, fn patient ->
               Map.keys(patient) |> Enum.sort() ==
                 [:document_number, :first_name, :id, :last_name]
             end)

      refute Enum.any?(patients, &(&1.id == ctx.incomplete))
    end

    test "Secretary list and detail reject invalid, revoked, and wrong-role principals", ctx do
      Repo.query!(
        "UPDATE internal_account_sessions SET revoked_at = clock_timestamp() WHERE id = $1",
        [ctx.secretary.session_id]
      )

      before = state_counts()

      for principal <- [
            %{ctx.secretary | session_id: 0},
            ctx.administrator,
            ctx.secretary
          ] do
        assert {:error, :unauthorized} = PatientManagement.list(principal)

        assert {:error, :unauthorized} =
                 PatientManagement.detail(principal, ctx.secretary_patient)
      end

      assert state_counts() == before
    end
  end

  describe "detail/2" do
    test "returns the authorized detail projection without raw entities or birthdate", ctx do
      assert {:ok, detail} = PatientManagement.detail(ctx.professional_a, ctx.related)

      assert detail == %{
               id: ctx.related,
               first_name: "Ana",
               last_name: "Relacionada",
               document_number: "30111222",
               phone: "+5491100000000",
               email: nil,
               access_status: :unlinked
             }

      refute Map.has_key?(detail, :birthdate)
      refute Map.has_key?(detail, :persona_id)
      refute Map.has_key?(detail, :profile)
    end

    test "returns the same denial for identifiers outside the database range", ctx do
      before = state_counts()

      for id <- [0, -1, 9_223_372_036_854_775_808] do
        assert {:error, :unauthorized} = PatientManagement.detail(ctx.professional_a, id)
      end

      assert state_counts() == before
    end

    test "uses one non-disclosing error for a patient outside the professional scope", ctx do
      before = state_counts()

      assert {:error, :unauthorized} = PatientManagement.detail(ctx.professional_a, ctx.foreign)
      assert state_counts() == before
    end

    test "does not disclose incomplete targets or targets without a profile", ctx do
      persona_without_profile = insert_persona!("Sin", "Perfil", "30444555")
      before = state_counts()

      assert {:error, :unauthorized} =
               PatientManagement.detail(ctx.professional_a, ctx.incomplete)

      assert {:error, :unauthorized} =
               PatientManagement.detail(ctx.professional_a, persona_without_profile)

      assert state_counts() == before
    end

    test "Secretary does not disclose incomplete or missing profiles", ctx do
      persona_without_profile = insert_persona!("Sin", "Perfil", "30444555")
      before = state_counts()

      assert {:error, :unauthorized} =
               PatientManagement.detail(ctx.secretary, ctx.incomplete)

      assert {:error, :unauthorized} =
               PatientManagement.detail(ctx.secretary, persona_without_profile)

      assert {:error, :unauthorized} = PatientManagement.detail(ctx.secretary, 999_999)
      assert state_counts() == before
    end

    test "revalidates the same session and role on every call", ctx do
      Repo.query!(
        "UPDATE internal_account_sessions SET revoked_at = clock_timestamp() WHERE id = $1",
        [
          ctx.professional_a.session_id
        ]
      )

      before = state_counts()
      assert {:error, :unauthorized} = PatientManagement.detail(ctx.professional_a, ctx.related)
      assert state_counts() == before
    end
  end

  describe "email mutation target identifiers" do
    test "rejects oversized target identifiers without changing state or delivering mail", ctx do
      out_of_range = 9_223_372_036_854_775_808
      before = state_counts()
      profile = Repo.get!(PatientProfile, ctx.related)

      assert {:error, :unauthorized} =
               PatientManagement.link_access_email(
                 ctx.professional_a,
                 out_of_range,
                 "new@example.test"
               )

      assert {:error, :unauthorized} =
               PatientManagement.replace_access_email(
                 ctx.professional_a,
                 out_of_range,
                 "new@example.test",
                 "Confirmed identity"
               )

      assert Repo.get!(PatientProfile, ctx.related) == profile
      assert state_counts() == before
      assert_no_email_sent()
    end
  end

  describe "link_access_email/4" do
    test "Secretary can link access email for a completed profile without appointments", ctx do
      assert {:ok, %{patient_profile: updated, outcome: :linked}} =
               PatientManagement.link_access_email(
                 ctx.secretary,
                 ctx.secretary_patient,
                 "carla.noappointments@example.test"
               )

      assert updated.email == "carla.noappointments@example.test"

      assert {:ok, detail} =
               PatientManagement.detail(ctx.secretary, ctx.secretary_patient)

      assert detail.email == "carla.noappointments@example.test"
      assert detail.access_status == :pending_verification
    end

    test "Secretary rejects invalid email without changing the target", ctx do
      before = state_counts()
      profile = Repo.get!(PatientProfile, ctx.secretary_patient)

      assert {:error, :invalid_email} =
               PatientManagement.link_access_email(
                 ctx.secretary,
                 ctx.secretary_patient,
                 "correo-invalido"
               )

      assert Repo.get!(PatientProfile, ctx.secretary_patient) == profile
      assert state_counts() == before
      assert_no_email_sent()
    end

    test "links access only for an in-scope professional and preserves the identity projection",
         ctx do
      assert {:ok, %{patient_profile: updated, outcome: :linked}} =
               PatientManagement.link_access_email(
                 ctx.professional_a,
                 ctx.related,
                 "ana@example.test"
               )

      assert updated.email == "ana@example.test"
      assert updated.persona_id != nil
      assert_email_sent(fn email -> email.to == [{"", "ana@example.test"}] end)

      assert {:ok, detail} = PatientManagement.detail(ctx.professional_a, ctx.related)
      assert detail.email == "ana@example.test"
      assert detail.access_status == :pending_verification
    end

    test "rejects an out-of-scope target without changing email, links, or audit state", ctx do
      before = state_counts()

      assert {:error, :unauthorized} =
               PatientManagement.link_access_email(
                 ctx.professional_a,
                 ctx.foreign,
                 "stolen@example.test"
               )

      assert state_counts() == before
      assert Repo.get!(PatientProfile, ctx.foreign).email == "bruno@example.test"
      refute_email_sent()
    end

    test "rejects administrator and a revoked professional before any write", ctx do
      revoked = ctx.professional_b

      Repo.query!(
        "UPDATE internal_account_sessions SET revoked_at = clock_timestamp() WHERE id = $1",
        [
          revoked.session_id
        ]
      )

      before = state_counts()

      for principal <- [ctx.administrator, revoked] do
        assert {:error, :unauthorized} =
                 PatientManagement.link_access_email(principal, ctx.related, "nope@example.test")
      end

      assert state_counts() == before
      refute_email_sent()
    end
  end

  describe "replace_access_email/5" do
    test "replaces access only for an in-scope professional and keeps existing effects", ctx do
      {:ok, _} =
        PatientManagement.link_access_email(ctx.professional_a, ctx.related, "old@example.test")

      assert_email_sent(fn email -> email.to == [{"", "old@example.test"}] end)

      assert {:ok, %{patient_profile: updated, outcome: :replaced}} =
               PatientManagement.replace_access_email(
                 ctx.professional_a,
                 ctx.related,
                 "new@example.test",
                 "Paciente solicita actualización"
               )

      assert updated.email == "new@example.test"
      assert updated.sessions_invalidated_at != nil
      assert_email_sent(fn email -> email.to == [{"", "new@example.test"}] end)

      assert Repo.get!(PatientProfile, ctx.related).email == "new@example.test"

      assert Repo.get!(Persona, Repo.get!(PatientProfile, ctx.related).persona_id).first_name ==
               "Ana"
    end

    test "rejects replacement for a foreign target without partial mutation", ctx do
      before = state_counts()

      assert {:error, :unauthorized} =
               PatientManagement.replace_access_email(
                 ctx.professional_a,
                 ctx.foreign,
                 "new@example.test",
                 "Motivo"
               )

      assert state_counts() == before
      assert Repo.get!(PatientProfile, ctx.foreign).email == "bruno@example.test"
      refute_email_sent()
    end

    test "revalidates a revoked professional before replacement", ctx do
      {:ok, _} =
        PatientManagement.link_access_email(ctx.professional_a, ctx.related, "old@example.test")

      Repo.query!(
        "UPDATE internal_account_sessions SET revoked_at = clock_timestamp() WHERE id = $1",
        [
          ctx.professional_a.session_id
        ]
      )

      before = state_counts()

      assert {:error, :unauthorized} =
               PatientManagement.replace_access_email(
                 ctx.professional_a,
                 ctx.related,
                 "new@example.test",
                 "Motivo"
               )

      assert state_counts() == before
      assert Repo.get!(PatientProfile, ctx.related).email == "old@example.test"
    end

    test "Secretary can replace access email for a completed profile without appointments", ctx do
      {:ok, _} =
        PatientManagement.link_access_email(
          ctx.secretary,
          ctx.secretary_patient,
          "old.carla@example.test"
        )

      assert {:ok, %{patient_profile: updated, outcome: :replaced}} =
               PatientManagement.replace_access_email(
                 ctx.secretary,
                 ctx.secretary_patient,
                 "new.carla@example.test",
                 "Paciente solicita actualización"
               )

      assert updated.email == "new.carla@example.test"
      assert updated.sessions_invalidated_at != nil
      assert Repo.get!(PatientProfile, ctx.secretary_patient).email == "new.carla@example.test"
    end
  end

  defp professional_principal!, do: :professional |> insert_active_account!() |> principal_for!()

  defp insert_active_account!(role) do
    Repo.query!(
      """
      INSERT INTO internal_accounts (role, state, password_hash, totp_secret, activated_at)
      VALUES ($1, 'active', 'hash', decode('0102', 'hex'), NOW())
      RETURNING id
      """,
      [Atom.to_string(role)]
    ).rows
    |> hd()
    |> hd()
  end

  defp principal_for!(account_id) do
    {:ok, %{session: principal}} = Sessions.create_session(account_id)
    principal
  end

  defp insert_patient!(first_name, last_name, document_number, email) do
    persona_id = insert_persona!(first_name, last_name, document_number)

    Repo.query!(
      """
      INSERT INTO patient_profiles (persona_id, email, state, phone, phone_verified)
      VALUES ($1, $2, 'completed', '+5491100000000', true)
      RETURNING id
      """,
      [persona_id, email]
    ).rows
    |> hd()
    |> hd()
  end

  defp insert_incomplete_patient!(document_number) do
    persona_id = insert_persona!("Incompleto", "Paciente", document_number)

    Repo.query!(
      """
      INSERT INTO patient_profiles (persona_id, email, state, phone, phone_verified)
      VALUES ($1, NULL, 'pending_completion', '+5491100000000', false)
      RETURNING id
      """,
      [persona_id]
    ).rows
    |> hd()
    |> hd()
  end

  defp insert_persona!(first_name, last_name, document_number) do
    Repo.query!(
      """
      INSERT INTO personas (first_name, last_name, document_type, document_number, birthdate)
      VALUES ($1, $2, 'dni', $3, '1990-01-01')
      RETURNING id
      """,
      [first_name, last_name, document_number]
    ).rows
    |> hd()
    |> hd()
  end

  defp insert_relationship!(professional_id, patient_id) do
    appointment_id = insert_appointment_stub!(professional_id, patient_id)

    Repo.query!(
      """
      INSERT INTO professional_patient_relationships
        (professional_account_id, patient_profile_id, first_appointment_id)
      VALUES ($1, $2, $3)
      """,
      [professional_id, patient_id, appointment_id]
    )
  end

  defp insert_appointment_stub!(professional_id, patient_id) do
    consultation_type_id = Ecto.UUID.bingenerate()

    Repo.query!(
      """
      INSERT INTO consultation_types
        (id, owner_account_id, name, exact_price_ars, color, interval_count, status)
      VALUES ($1, $2, 'Consulta', 1000, '#112233', 1, 'active')
      """,
      [consultation_type_id, professional_id]
    )

    Repo.query!(
      """
      INSERT INTO appointments
        (patient_profile_id, professional_account_id, consultation_type_id,
         start_time, end_time, status,
         snapshot_consultation_type_name, snapshot_duration_minutes, snapshot_exact_price_ars)
      VALUES ($1, $2, $3, '2035-01-01 09:00:00Z', '2035-01-01 09:30:00Z', 'confirmed',
              'Consulta', 30, 1000)
      RETURNING id
      """,
      [patient_id, professional_id, consultation_type_id]
    ).rows
    |> hd()
    |> hd()
  end

  defp state_counts do
    %{
      profiles: scalar!("SELECT count(*) FROM patient_profiles"),
      relationships: scalar!("SELECT count(*) FROM professional_patient_relationships"),
      links: scalar!("SELECT count(*) FROM patient_magic_links"),
      audits: scalar!("SELECT count(*) FROM audit_events")
    }
  end

  defp scalar!(sql), do: Repo.query!(sql).rows |> hd() |> hd()
end
