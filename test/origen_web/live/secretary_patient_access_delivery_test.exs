defmodule OrigenWeb.SecretaryPatientAccessDeliveryTest.ErrorMailer do
  def deliver(_email), do: {:error, :smtp_unavailable}
end

defmodule OrigenWeb.SecretaryPatientAccessDeliveryTest do
  @moduledoc """
  Issue #562 review: "Vincular" and "Reemplazar" from the patient detail page
  never mail a link that was not committed. The detail page runs the change in
  one scoped transaction, so a link-audit failure rolls the whole change back
  and reports an error instead of a sent link.
  """
  use OrigenWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import Swoosh.TestAssertions

  alias Origen.PatientAccess.MagicLink
  alias Origen.Patients
  alias Origen.Patients.{PatientProfile, Persona}
  alias Origen.Repo

  @assisted_attrs %{
    first_name: "Lucía",
    last_name: "Vázquez",
    document_type: "dni",
    document_number: "39.111.222",
    birthdate: ~D[1994-08-12],
    phone: "+5491166667777",
    email: nil
  }

  setup do
    Repo.delete_all(MagicLink)
    Repo.delete_all(PatientProfile)
    Repo.delete_all(Persona)

    secretary_account = insert_active_internal_account!(:secretary)
    conn = build_conn() |> log_in_internal_account(secretary_account)

    {:ok, %{persona: persona, profile: profile}} =
      Patients.register_absent_patient(@assisted_attrs, secretary_account.id)

    %{conn: conn, secretary_account: secretary_account, persona: persona, profile: profile}
  end

  defp open_detail(conn, profile) do
    {:ok, view, _html} = live(conn, "/secretaria/pacientes/#{profile.id}")
    view
  end

  test "a link-audit failure while linking rolls back, shows an error and sends nothing", %{
    conn: conn,
    profile: profile
  } do
    view = open_detail(conn, profile)
    reject_audit_event!("magic_link_issued")

    view |> element("#btn-open-link-access") |> render_click()

    view
    |> form("#link-access-form", access: %{"email" => "lucia.vazquez@example.test"})
    |> render_submit()

    assert has_element?(view, "#link-access-error")
    refute has_element?(view, "#access-feedback")
    assert Repo.get!(PatientProfile, profile.id).email == nil
    assert Repo.aggregate(MagicLink, :count) == 0
    refute_email_sent()
  end

  test "a link-audit failure while replacing rolls back, shows an error and sends nothing", %{
    conn: conn,
    profile: profile,
    secretary_account: secretary_account
  } do
    {:ok, _} =
      Patients.link_patient_access_email(profile, "antiguo@example.test", secretary_account.id)

    assert_email_sent()
    view = open_detail(conn, profile)
    reject_audit_event!("magic_link_issued")

    view |> element("#btn-open-replace-access") |> render_click()

    view
    |> form("#replace-access-form",
      access: %{"new_email" => "renovado@example.test", "reason" => "Cambio presencial"}
    )
    |> render_submit()

    assert has_element?(view, "#replace-access-error")
    refute has_element?(view, "#access-feedback")
    assert Repo.get!(PatientProfile, profile.id).email == "antiguo@example.test"
    refute_email_sent()
  end

  describe "provider failure" do
    setup do
      previous = Application.fetch_env(:origen, :secretary_access_mailer)

      Application.put_env(
        :origen,
        :secretary_access_mailer,
        OrigenWeb.SecretaryPatientAccessDeliveryTest.ErrorMailer
      )

      on_exit(fn ->
        case previous do
          {:ok, value} -> Application.put_env(:origen, :secretary_access_mailer, value)
          :error -> Application.delete_env(:origen, :secretary_access_mailer)
        end
      end)
    end

    test "linking an access email whose mail failed does not claim it was sent", %{
      conn: conn,
      profile: profile
    } do
      view = open_detail(conn, profile)

      view |> element("#btn-open-link-access") |> render_click()

      view
      |> form("#link-access-form", access: %{"email" => "lucia.vazquez@example.test"})
      |> render_submit()

      assert has_element?(view, "#access-feedback", "No se pudo enviar el enlace de comprobación")
      refute has_element?(view, "#access-feedback", "Se ha enviado")
      assert Repo.get!(PatientProfile, profile.id).email == "lucia.vazquez@example.test"
    end

    test "replacing an access email whose mail failed does not claim it was sent", %{
      conn: conn,
      profile: profile,
      secretary_account: secretary_account
    } do
      {:ok, _} =
        Patients.link_patient_access_email(profile, "antiguo@example.test", secretary_account.id)

      assert_email_sent()
      view = open_detail(conn, profile)

      view |> element("#btn-open-replace-access") |> render_click()

      view
      |> form("#replace-access-form",
        access: %{"new_email" => "renovado@example.test", "reason" => "Cambio presencial"}
      )
      |> render_submit()

      assert has_element?(view, "#access-feedback", "No se pudo enviar el enlace de comprobación")
      refute has_element?(view, "#access-feedback", "se envió el enlace")
      assert Repo.get!(PatientProfile, profile.id).email == "renovado@example.test"
      refute_email_sent()
    end
  end

  defp reject_audit_event!(event) do
    Repo.query!("""
    CREATE OR REPLACE FUNCTION pg_temp.reject_access_delivery_audit() RETURNS trigger
    LANGUAGE plpgsql AS $$
    BEGIN
      IF NEW.event = '#{event}' THEN
        RAISE EXCEPTION 'audit unavailable' USING ERRCODE = '55000';
      END IF;
      RETURN NEW;
    END $$
    """)

    Repo.query!("""
    CREATE TRIGGER reject_access_delivery_audit BEFORE INSERT ON audit_events
    FOR EACH ROW EXECUTE FUNCTION pg_temp.reject_access_delivery_audit()
    """)
  end

  defp insert_active_internal_account!(role) do
    %{rows: [[account_id]]} =
      Repo.query!(
        """
        INSERT INTO internal_accounts
          (role, state, password_hash, totp_secret, activated_at)
        VALUES
          ($1, 'active', 'argon2_hash_dummy', decode('0102030405', 'hex'), NOW())
        RETURNING id
        """,
        [Atom.to_string(role)]
      )

    %{id: account_id, role: role, state: :active}
  end
end
