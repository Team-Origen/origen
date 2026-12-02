defmodule OrigenWeb.SecretaryPatientAccessMaintenanceTest do
  use OrigenWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import Swoosh.TestAssertions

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
    Repo.delete_all(PatientProfile)
    Repo.delete_all(Persona)

    secretary_account = insert_active_internal_account!(:secretary)
    conn = build_conn() |> log_in_internal_account(secretary_account)

    %{conn: conn, secretary_account: secretary_account}
  end

  describe "administrative access maintenance relocation" do
    test "search results link to the dedicated authorized detail and hide relocated fields", %{
      conn: conn,
      secretary_account: secretary_account
    } do
      {:ok, %{persona: persona, profile: profile}} =
        Patients.register_absent_patient(@assisted_attrs, secretary_account.id)

      {:ok, _} =
        Patients.link_patient_access_email(
          profile,
          "titular@example.test",
          secretary_account.id
        )

      {:ok, view, _html} = live(conn, @path)

      view
      |> form("#persona-search-form",
        search: %{
          "document_type" => persona.document_type,
          "document_number" => persona.document_number
        }
      )
      |> render_submit()

      assert has_element?(
               view,
               "#patient-summary-detail-link[href='/secretaria/pacientes/#{profile.id}']"
             )

      refute has_element?(view, "#patient-summary-email")
      refute has_element?(view, "#patient-summary-access-email")
      refute has_element?(view, "#patient-summary-phone")
      refute has_element?(view, "#patient-summary-phone-verified")
      refute has_element?(view, "#btn-open-link-access")
      refute has_element?(view, "#btn-open-replace-access")
      refute has_element?(view, "#link-access-section")
      refute has_element?(view, "#replace-access-section")
    end

    test "stale access-maintenance events are ignored without writes or mail", %{
      conn: conn,
      secretary_account: secretary_account
    } do
      {:ok, %{persona: persona, profile: profile}} =
        Patients.register_absent_patient(@assisted_attrs, secretary_account.id)

      {:ok, view, _html} = live(conn, @path)

      view
      |> form("#persona-search-form",
        search: %{
          "document_type" => persona.document_type,
          "document_number" => persona.document_number
        }
      )
      |> render_submit()

      render_click(view, "open_link_access", %{})
      render_click(view, "open_replace_access", %{})
      render_click(view, "submit_link_access", %{"access" => %{"email" => "forged@example.test"}})

      render_click(view, "submit_replace_access", %{
        "access" => %{"new_email" => "forged@example.test", "reason" => "forged"}
      })

      assert Repo.get!(PatientProfile, profile.id).email == nil
      assert_no_email_sent()
      refute has_element?(view, "#link-access-section")
      refute has_element?(view, "#replace-access-section")
    end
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
