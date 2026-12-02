defmodule Origen.Patients.RegistrationAccessTest.ErrorMailer do
  def deliver(_email), do: {:error, :smtp_unavailable}
end

defmodule Origen.Patients.RegistrationAccessTest.RaisingMailer do
  def deliver(_email), do: raise("provider unavailable")
end

defmodule Origen.Patients.RegistrationAccessTest.ExitingMailer do
  def deliver(_email), do: exit(:noproc)
end

defmodule Origen.Patients.RegistrationAccessTest do
  @moduledoc """
  Issue #562: a successful assisted registration with an optional personal
  access email links it and sends the patient's magic link automatically.
  """
  use Origen.DataCase, async: false

  import Ecto.Query
  import Swoosh.TestAssertions

  alias Origen.PatientAccess.MagicLink
  alias Origen.Patients
  alias Origen.Patients.{PatientProfile, Persona}
  alias Origen.Repo

  @base_attrs %{
    "first_name" => "Mateo",
    "last_name" => "Fernández",
    "document_type" => "dni",
    "document_number" => "38222333",
    "birthdate" => "1992-05-15",
    "phone" => "+5491133334444",
    "email" => "familia.fernandez@example.test"
  }

  setup do
    Repo.delete_all(MagicLink)
    Repo.delete_all(PatientProfile)
    Repo.delete_all(Persona)

    %{secretary_id: insert_internal_account!("secretary", "active")}
  end

  defp links_for(email),
    do: Repo.all(from m in MagicLink, where: m.email == ^email)

  test "without an access email registers only and sends nothing", %{secretary_id: secretary_id} do
    assert {:ok, %{outcome: :created, profile: profile, access: :not_requested, access_url: nil}} =
             Patients.register_absent_patient_with_access(@base_attrs, secretary_id)

    assert profile.email == nil
    assert profile.contact_email == "familia.fernandez@example.test"
    assert Repo.aggregate(MagicLink, :count) == 0
    refute_email_sent()
  end

  test "with an access email links it after the registration and sends the magic link", %{
    secretary_id: secretary_id
  } do
    attrs = Map.put(@base_attrs, "access_email", " Mateo.Fernandez@Example.test ")

    assert {:ok, %{outcome: :created, profile: profile, access: :sent}} =
             Patients.register_absent_patient_with_access(attrs, secretary_id)

    assert profile.email == "mateo.fernandez@example.test"
    assert profile.contact_email == "familia.fernandez@example.test"
    assert Repo.get!(PatientProfile, profile.id).email == "mateo.fernandez@example.test"

    assert [%MagicLink{consumed_at: nil}] = links_for("mateo.fernandez@example.test")
    assert links_for("familia.fernandez@example.test") == []

    assert_email_sent(fn email ->
      assert email.to == [{"", "mateo.fernandez@example.test"}]
    end)
  end

  test "an invalid access email rejects before creating anything", %{secretary_id: secretary_id} do
    attrs = Map.put(@base_attrs, "access_email", "not-an-email")

    assert {:error, :invalid_access_email} =
             Patients.register_absent_patient_with_access(attrs, secretary_id)

    assert Repo.aggregate(Persona, :count) == 0
    assert Repo.aggregate(MagicLink, :count) == 0
    refute_email_sent()
  end

  test "a non-string access email rejects before creating anything", %{
    secretary_id: secretary_id
  } do
    attrs = Map.put(@base_attrs, "access_email", ["mateo.fernandez@example.test"])

    assert {:error, :invalid_access_email} =
             Patients.register_absent_patient_with_access(attrs, secretary_id)

    assert Repo.aggregate(Persona, :count) == 0
    refute_email_sent()
  end

  test "a rejected registration sends nothing", %{secretary_id: secretary_id} do
    attrs = Map.put(@base_attrs, "access_email", "mateo.fernandez@example.test")
    {:ok, _} = Patients.register_absent_patient(@base_attrs, secretary_id)

    assert {:error, %Ecto.Changeset{}} =
             Patients.register_absent_patient_with_access(attrs, secretary_id)

    assert Repo.aggregate(MagicLink, :count) == 0
    refute_email_sent()
  end

  test "an unauthorized actor creates nothing and sends nothing" do
    admin_id = insert_internal_account!("administrator", "active")
    attrs = Map.put(@base_attrs, "access_email", "mateo.fernandez@example.test")

    assert {:error, :unauthorized} =
             Patients.register_absent_patient_with_access(attrs, admin_id)

    assert Repo.aggregate(Persona, :count) == 0
    refute_email_sent()
  end

  test "an access email owned by another patient keeps the registration and sends nothing", %{
    secretary_id: secretary_id
  } do
    other =
      @base_attrs
      |> Map.put("document_number", "30111222")
      |> Map.put("access_email", "mateo.fernandez@example.test")

    {:ok, %{access: :sent}} = Patients.register_absent_patient_with_access(other, secretary_id)
    assert_email_sent()

    attrs = Map.put(@base_attrs, "access_email", "mateo.fernandez@example.test")

    assert {:ok,
            %{outcome: :created, profile: profile, access: {:not_linked, :email_already_in_use}}} =
             Patients.register_absent_patient_with_access(attrs, secretary_id)

    assert Repo.get!(PatientProfile, profile.id).email == nil
    assert length(links_for("mateo.fernandez@example.test")) == 1
    refute_email_sent()
  end

  for mailer <- [
        __MODULE__.ErrorMailer,
        __MODULE__.RaisingMailer,
        __MODULE__.ExitingMailer
      ] do
    @mailer mailer
    test "a provider failure (#{inspect(mailer)}) keeps the registration and the link and reports it",
         %{secretary_id: secretary_id} do
      attrs = Map.put(@base_attrs, "access_email", "mateo.fernandez@example.test")

      assert {:ok, %{outcome: :created, profile: profile, access: :delivery_failed}} =
               Patients.register_absent_patient_with_access(attrs, secretary_id, mailer: @mailer)

      assert Repo.aggregate(Persona, :count) == 1
      assert Repo.get!(PatientProfile, profile.id).email == "mateo.fernandez@example.test"
      assert [%MagicLink{consumed_at: nil}] = links_for("mateo.fernandez@example.test")
    end
  end

  test "a linked email whose link could not be issued is not reported as a valid link", %{
    secretary_id: secretary_id
  } do
    attrs = Map.put(@base_attrs, "access_email", "mateo.fernandez@example.test")

    # An invalid issuance clock makes the link issuance fail after the email
    # was linked, so no magic link exists for it.
    assert {:ok,
            %{outcome: :created, profile: profile, access: :link_not_issued, access_url: nil}} =
             Patients.register_absent_patient_with_access(attrs, secretary_id, now: :invalid)

    assert Repo.get!(PatientProfile, profile.id).email == "mateo.fernandez@example.test"
    assert links_for("mateo.fernandez@example.test") == []
    refute_email_sent()
  end

  test "an unauthorized actor with a malformed access email is rejected as unauthorized" do
    admin_id = insert_internal_account!("administrator", "active")
    attrs = Map.put(@base_attrs, "access_email", "not-an-email")

    assert {:error, :unauthorized} =
             Patients.register_absent_patient_with_access(attrs, admin_id)

    assert Repo.aggregate(Persona, :count) == 0
  end

  describe "mail leaves only after the audited link is committed" do
    test "an access-link audit failure keeps the registration and sends nothing", %{
      secretary_id: secretary_id
    } do
      reject_audit_event!("patient_access_email_linked")
      attrs = Map.put(@base_attrs, "access_email", "mateo.fernandez@example.test")

      assert {:ok, %{outcome: :created, profile: profile, access: {:not_linked, _reason}}} =
               Patients.register_absent_patient_with_access(attrs, secretary_id)

      assert Repo.get!(PatientProfile, profile.id).email == nil
      assert Repo.aggregate(MagicLink, :count) == 0
      refute_email_sent()
    end

    test "an access-replacement audit failure sends nothing", %{secretary_id: secretary_id} do
      {:ok, %{profile: profile}} =
        Patients.register_absent_patient_with_access(
          Map.put(@base_attrs, "access_email", "mateo.fernandez@example.test"),
          secretary_id
        )

      assert_email_sent()
      reject_audit_event!("patient_access_email_replaced")

      assert {:error, _reason} =
               Patients.replace_patient_access_email(
                 profile.id,
                 "mateo.nuevo@example.test",
                 secretary_id,
                 "Cambio solicitado por el paciente"
               )

      assert Repo.get!(PatientProfile, profile.id).email == "mateo.fernandez@example.test"
      assert links_for("mateo.nuevo@example.test") == []
      refute_email_sent()
    end

    test "a link-issuance audit failure during registration links the email but sends nothing",
         %{secretary_id: secretary_id} do
      reject_audit_event!("magic_link_issued")
      attrs = Map.put(@base_attrs, "access_email", "mateo.fernandez@example.test")

      assert {:ok,
              %{outcome: :created, profile: profile, access: :link_not_issued, access_url: nil}} =
               Patients.register_absent_patient_with_access(attrs, secretary_id)

      assert Repo.get!(PatientProfile, profile.id).email == "mateo.fernandez@example.test"
      assert links_for("mateo.fernandez@example.test") == []
      refute_email_sent()
    end

    test "replacing an access email reports a link that could not be issued", %{
      secretary_id: secretary_id
    } do
      {:ok, %{profile: profile}} =
        Patients.register_absent_patient_with_access(
          Map.put(@base_attrs, "access_email", "mateo.fernandez@example.test"),
          secretary_id
        )

      assert_email_sent()
      reject_audit_event!("magic_link_issued")

      assert {:ok, %{outcome: :replaced, access_url: nil, delivery: :not_issued}} =
               Patients.replace_patient_access_email(
                 profile.id,
                 "mateo.nuevo@example.test",
                 secretary_id,
                 "Cambio solicitado por el paciente"
               )

      assert Repo.get!(PatientProfile, profile.id).email == "mateo.nuevo@example.test"
      assert links_for("mateo.nuevo@example.test") == []
      refute_email_sent()
    end

    test "a link-issuance audit failure on self-request sends nothing", %{
      secretary_id: secretary_id
    } do
      {:ok, _} =
        Patients.register_absent_patient_with_access(
          Map.put(@base_attrs, "access_email", "mateo.fernandez@example.test"),
          secretary_id
        )

      assert_email_sent()
      reject_audit_event!("magic_link_issued")

      assert {:ok, :delivered} =
               Origen.PatientAccess.request_magic_link("mateo.fernandez@example.test")

      refute_email_sent()
    end
  end

  test "link_patient_access_email keeps its previous result and adds the delivery status", %{
    secretary_id: secretary_id
  } do
    {:ok, %{profile: profile}} = Patients.register_absent_patient(@base_attrs, secretary_id)

    assert {:ok, %{outcome: :linked, access_url: nil, delivery: :accepted}} =
             Patients.link_patient_access_email(
               profile.id,
               "mateo.fernandez@example.test",
               secretary_id
             )
  end

  defp insert_internal_account!(role, "active") do
    %{rows: [[account_id]]} =
      Repo.query!(
        """
        INSERT INTO internal_accounts
          (role, state, password_hash, totp_secret, activated_at)
        VALUES
          ($1, 'active', 'argon2_hash_dummy', decode('0102030405', 'hex'), NOW())
        RETURNING id
        """,
        [role]
      )

    account_id
  end

  defp reject_audit_event!(event) do
    Repo.query!("""
    CREATE OR REPLACE FUNCTION pg_temp.reject_registration_access_audit() RETURNS trigger
    LANGUAGE plpgsql AS $$
    BEGIN
      IF NEW.event = '#{event}' THEN
        RAISE EXCEPTION 'audit unavailable' USING ERRCODE = '55000';
      END IF;
      RETURN NEW;
    END $$
    """)

    Repo.query!("""
    CREATE TRIGGER reject_registration_access_audit BEFORE INSERT ON audit_events
    FOR EACH ROW EXECUTE FUNCTION pg_temp.reject_registration_access_audit()
    """)
  end
end
