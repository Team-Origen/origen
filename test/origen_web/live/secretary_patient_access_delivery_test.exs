defmodule OrigenWeb.SecretaryPatientAccessDeliveryTest.ErrorMailer do
  def deliver(_email), do: {:error, :smtp_unavailable}
end

defmodule OrigenWeb.SecretaryPatientAccessDeliveryTest do
  @moduledoc """
  Issue #562 review: "Vincular" and "Reemplazar" from the patient summary only
  claim the magic link was sent when the provider accepted it.
  """
  use OrigenWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import Swoosh.TestAssertions

  alias Origen.PatientAccess.MagicLink
  alias Origen.Patients
  alias Origen.Patients.{PatientProfile, Persona}
  alias Origen.Repo

  @path "/secretaria/pacientes"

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

  defp open_summary(conn, persona) do
    {:ok, view, _html} = live(conn, @path)

    view
    |> form("#persona-search-form",
      search: %{
        "document_type" => persona.document_type,
        "document_number" => persona.document_number
      }
    )
    |> render_submit()

    view
  end

  test "linking an access email whose link could not be issued does not claim it was sent", %{
    conn: conn,
    persona: persona,
    profile: profile
  } do
    view = open_summary(conn, persona)
    reject_audit_event!("magic_link_issued")

    view |> element("#btn-open-link-access") |> render_click()

    view
    |> form("#link-access-form", access: %{"email" => "lucia.vazquez@example.test"})
    |> render_submit()

    assert has_element?(view, "#access-feedback", "no se pudo generar el enlace")
    refute has_element?(view, "#access-feedback", "Se ha enviado")
    assert Repo.get!(PatientProfile, profile.id).email == "lucia.vazquez@example.test"
    refute_email_sent()
  end

  test "replacing an access email whose link could not be issued does not claim it was sent", %{
    conn: conn,
    persona: persona,
    profile: profile,
    secretary_account: secretary_account
  } do
    {:ok, _} =
      Patients.link_patient_access_email(profile, "antiguo@example.test", secretary_account.id)

    assert_email_sent()
    view = open_summary(conn, persona)
    reject_audit_event!("magic_link_issued")

    render_click(view, "open_replace_access")

    view
    |> form("#replace-access-form",
      access: %{"new_email" => "renovado@example.test", "reason" => "Cambio presencial"}
    )
    |> render_submit()

    assert has_element?(view, "#access-feedback", "no se pudo generar el enlace")
    refute has_element?(view, "#access-feedback", "se envió el enlace")
    assert Repo.get!(PatientProfile, profile.id).email == "renovado@example.test"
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
      persona: persona,
      profile: profile
    } do
      view = open_summary(conn, persona)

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
      persona: persona,
      profile: profile,
      secretary_account: secretary_account
    } do
      {:ok, _} =
        Patients.link_patient_access_email(profile, "antiguo@example.test", secretary_account.id)

      assert_email_sent()
      view = open_summary(conn, persona)

      render_click(view, "open_replace_access")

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
