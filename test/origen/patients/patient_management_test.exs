defmodule Origen.Patients.PatientManagementTest do
  use Origen.DataCase, async: false

  alias Origen.Patients.PatientManagement
  alias Origen.Repo
  alias Origen.Sessions

  setup do
    professional_a = professional_principal!()
    professional_b = professional_principal!()
    secretary = :secretary |> insert_active_account!() |> principal_for!()
    administrator = :administrator |> insert_active_account!() |> principal_for!()

    related = insert_patient!("Ana", "Relacionada", "30111222", nil)
    foreign = insert_patient!("Bruno", "Ajeno", "30222333", "bruno@example.test")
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

    test "fails closed for Secretary because no authoritative per-record scope exists", ctx do
      before = state_counts()

      assert {:error, :unauthorized} = PatientManagement.list(ctx.secretary)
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
