defmodule OrigenWeb.RoleNavigationLiveTest do
  use OrigenWeb.LiveViewCase

  alias Origen.{Patients, Repo, Sessions}

  test "professional navigation connects real sections and keeps subpages active", %{conn: conn} do
    conn = internal_conn(conn, "professional")
    {:ok, principal} = Sessions.fetch_session(get_session(conn, :internal_session_token))

    {:ok, _} =
      Origen.ProfessionalProfiles.save_own_profile(principal, %{
        first_name: "Sofía",
        last_name: "Martínez",
        specialty: "Cardiología",
        license_type: "Nacional",
        license_number: "PRIVATE-371"
      })

    for {path, active, page_title} <- [
          {"/profesional/agenda?date=2026-11-09", "agenda", "Agenda Diaria"},
          {"/profesional/agenda/historial", "history", "Historial operativo"},
          {"/profesional/agenda/crear", "agenda", "Crear turno · Paciente"},
          {"/profesional/pacientes", "patients", "Pacientes"},
          {"/profesional/solicitudes", "requests", "Solicitudes"},
          {"/profesional/ajustes", "settings", "Configuración"},
          {"/profesional/ajustes/perfil", "settings", "Perfil profesional"}
        ] do
      {:ok, view, html} = live(conn, path)
      assert_page_title(html, "#{page_title} · Origen - Gestión de turnos")

      if path == "/profesional/agenda?date=2026-11-09" do
        view
        |> element("#btn-today-nav")
        |> render_click()

        assert_patch(view, "/profesional/agenda?date=#{Date.to_iso8601(Date.utc_today())}")
        assert has_element?(view, "h1", page_title)
      end

      assert_sticky_nav(view, "professional")
      assert has_element?(view, "#role-navigation a[href='/profesional/agenda']", "Agenda")
      assert has_element?(view, "#role-navigation a[href='/profesional/ajustes']", "Ajustes")
      assert has_element?(view, "#nav-#{active}[aria-current='page']")
      assert has_element?(view, "#nav-requests[href='/profesional/solicitudes']", "Solicitudes")
      assert has_element?(view, "#nav-history[href='/profesional/agenda/historial']", "Historial")

      assert has_element?(
               view,
               "#nav-summary[href='/profesional/resumen-economico']",
               "Resumen económico"
             )

      assert has_element?(view, "#nav-patients[href='/profesional/pacientes']", "Pacientes")

      assert has_element?(
               view,
               "#navigation-account-menu button[data-pc-dropdown-trigger]",
               "Sofía Martínez"
             )

      assert has_element?(view, "#navigation-professional-avatar", "SM")
      assert has_element?(view, "#navigation-professional-role", "Profesional")
      assert has_element?(view, "#navigation-professional-name", "Sofía Martínez")
      assert has_element?(view, "#navigation-professional-email", "nav-professional@example.test")
      refute has_element?(view, "#navigation-account-menu", "PRIVATE-371")
      assert_logout(view, "Sofía Martínez")
    end
  end

  test "professional without a saved name retains a usable account menu", %{conn: conn} do
    {:ok, view, _} = live(internal_conn(conn, "professional"), "/profesional/agenda")
    assert has_element?(view, "#navigation-professional-name", "Profesional")
    assert has_element?(view, "#navigation-professional-email", "nav-professional@example.test")
    assert_logout(view, "Profesional")
  end

  test "secretary navigation connects agenda, retains patients, and keeps future notices", %{
    conn: conn
  } do
    conn = internal_conn(conn, "secretary")

    for {path, active} <- [
          {"/secretaria/agenda", "agenda"},
          {"/secretaria/agenda/historial", "history"},
          {"/secretaria/pacientes", "patients"}
        ] do
      {:ok, view, _html} = live(conn, path)
      assert_sticky_nav(view, "secretary")
      assert has_element?(view, "#nav-agenda[href='/secretaria/agenda']", "Agenda")
      assert has_element?(view, "#nav-patients[href='/secretaria/pacientes']", "Pacientes")
      assert has_element?(view, "#nav-history[href='/secretaria/agenda/historial']", "Historial")
      assert has_element?(view, "#nav-#{active}[aria-current='page']")

      assert has_element?(
               view,
               "#nav-summary[href='/secretaria/resumen-economico']",
               "Resumen económico"
             )

      refute has_element?(view, "#role-navigation a[href='/administrador/cuentas']")
      assert has_element?(view, "#navigation-secretary-avatar", "S")
      assert has_element?(view, "#navigation-secretary-role", "Secretaría")
      assert has_element?(view, "#navigation-secretary-name", "Secretaría")
      assert has_element?(view, "#navigation-secretary-email", "nav-secretary@example.test")
      assert_logout(view, "Secretaría")

      if path == "/secretaria/pacientes" do
        assert has_element?(view, "#persona-search-form")
      end
    end
  end

  test "secretary session is denied and redirected away from administrator accounts screen", %{
    conn: conn
  } do
    conn = internal_conn(conn, "secretary")
    assert get(conn, "/administrador/cuentas").status == 403
  end

  test "synthetic secretary identity is also denied on administrator accounts screen", %{
    conn: conn
  } do
    real_conn = internal_conn(conn, "secretary")
    {:ok, principal} = Sessions.fetch_session(get_session(real_conn, :internal_session_token))

    forged_conn =
      init_test_session(build_conn(), %{
        current_user: %{"id" => principal.account_id, "role" => "secretary"}
      })

    assert {:error, {:redirect, %{to: "/login"}}} = live(forged_conn, "/administrador/cuentas")
  end

  test "administrator navigation only links to accounts and preserves its form", %{conn: conn} do
    {:ok, view, _html} = live(internal_conn(conn, "administrator"), "/administrador/cuentas")
    assert_sticky_nav(view, "administrator")

    assert has_element?(
             view,
             "#nav-accounts[href='/administrador/cuentas'][aria-current='page']",
             "Cuentas"
           )

    assert has_element?(view, "#role-navigation a", "Cuentas")
    refute has_element?(view, "#nav-agenda")
    refute has_element?(view, "#nav-patients")
    refute has_element?(view, "#nav-summary")
    assert has_element?(view, "form[phx-submit='save']")
    assert_logout(view)
  end

  test "patient navigation connects existing screens without internal logout or fake destinations",
       %{conn: conn} do
    email = "navbar-patient@example.test"

    {:ok, _} =
      Patients.complete_profile(email, %{
        first_name: "Ana",
        last_name: "Pérez",
        document_type: "dni",
        document_number: "43999371",
        birthdate: ~D[1990-01-01],
        phone: "+5491133445566"
      })

    conn =
      init_test_session(conn, %{
        patient_email: email,
        patient_authenticated_at: DateTime.to_iso8601(DateTime.utc_now())
      })

    for {path, active} <- [
          {"/paciente/turnos", "turns"},
          {"/paciente/turnos/historial", "turns"},
          {"/paciente/turnos/crear", "turns"},
          {"/paciente/telefono/verificar", nil}
        ] do
      {:ok, view, _html} = live(conn, path)
      assert_sticky_nav(view, "patient")
      assert has_element?(view, "#nav-turns[href='/paciente/turnos']", "Mis turnos")
      refute has_element?(view, "#nav-book")

      if active do
        assert has_element?(view, "#nav-#{active}[aria-current='page']")
      else
        refute has_element?(view, "#nav-turns[aria-current='page']")
        refute has_element?(view, "#nav-book[aria-current='page']")
      end

      refute has_element?(view, "#role-navigation form[action='/logout']")

      assert has_element?(
               view,
               "#navigation-account-menu button[data-pc-dropdown-trigger]",
               "Ana Pérez"
             )

      assert has_element?(view, "#navigation-patient-avatar", "AP")
      assert has_element?(view, "#navigation-patient-role", "Paciente")
      assert has_element?(view, "#navigation-patient-name", "Ana Pérez")
      assert has_element?(view, "#navigation-patient-email", email)
      refute has_element?(view, "#navigation-account-menu", "43999371")
      refute has_element?(view, "#navigation-account-menu", "+5491133445566")

      assert has_element?(
               view,
               "#navigation-account-menu form[action='/paciente/cerrar-sesion'][method='post']"
             )

      assert has_element?(view, "#navigation-account-menu input[name='_csrf_token']")
      assert has_element?(view, "#navigation-account-menu button[type='submit']", "Cerrar sesión")
      refute has_element?(view, "#nav-settings")
    end
  end

  test "navbar logout invalidates the existing session and protected access", %{conn: conn} do
    conn = internal_conn(conn, "professional")
    token = get_session(conn, :internal_session_token)
    {:ok, view, _html} = live(conn, "/profesional/agenda")
    assert_logout(view, "Profesional")

    logged_out = post(conn, "https://www.example.com/logout")
    assert redirected_to(logged_out) == "/login"
    assert get_session(logged_out, :internal_session_token) == nil
    assert {:error, :unauthenticated} = Sessions.fetch_session(token)
    assert response(get(recycle(logged_out), "/profesional/agenda"), 302)

    stale_conn = build_conn() |> init_test_session(%{internal_session_token: token})
    assert response(get(stale_conn, "/profesional/ajustes"), 302)
  end

  test "unauthenticated navigation remains inaccessible", %{conn: conn} do
    assert response(get(conn, "/profesional/agenda"), 302)
    assert {:error, {:redirect, %{to: "/login"}}} = live(build_conn(), "/secretaria/pacientes")
    assert {:error, {:redirect, %{to: "/login"}}} = live(build_conn(), "/administrador/cuentas")

    assert {:error, {:redirect, %{to: "/paciente/acceso"}}} =
             live(build_conn(), "/paciente/turnos/crear")

    assert {:error, {:redirect, %{to: "/paciente/acceso"}}} =
             live(build_conn(), "/paciente/turnos/historial")
  end

  defp assert_page_title(html, expected) do
    document = LazyHTML.from_document(html)
    assert LazyHTML.query(document, "title") |> LazyHTML.text() |> String.trim() == expected
    refute html =~ "Phoenix Framework"
  end

  defp assert_sticky_nav(view, role) do
    assert has_element?(view, "#role-navigation.sticky.top-0[data-role='#{role}']")
    assert has_element?(view, "#role-navigation nav[aria-label='Navegación principal']")
    assert has_element?(view, "#navigation-account-options.text-black")

    assert has_element?(
             view,
             "#navigation-account-options button[type='submit'].text-black",
             "Cerrar sesión"
           )

    assert has_element?(
             view,
             "#role-navigation img[src='/images/origen-logo-dark.png'][alt='Origen']"
           )

    refute has_element?(view, "#role-navigation a[href='/']")
    assert has_element?(view, "#navigation-future-notice[hidden]", "Próximo en implementar")
  end

  defp assert_logout(view, label \\ "Mi cuenta") do
    assert has_element?(
             view,
             "#navigation-account-menu button[data-pc-dropdown-trigger].pc-button--white",
             label
           )

    assert has_element?(view, "#navigation-account-menu form[action='/logout'][method='post']")
    assert has_element?(view, "#navigation-account-menu input[name='_csrf_token']")
    assert has_element?(view, "#navigation-account-menu button[type='submit']", "Cerrar sesión")
  end

  defp internal_conn(conn, role) do
    %{rows: [[id]]} =
      Repo.query!(
        """
        INSERT INTO internal_accounts (email, role, state, password_hash, totp_secret, activated_at)
        VALUES ($1, $2, 'active', 'hash', decode('0102030405', 'hex'), clock_timestamp())
        RETURNING id
        """,
        ["nav-#{role}@example.test", role]
      )

    {:ok, %{token: token}} = Sessions.create_session(id)
    init_test_session(conn, %{internal_session_token: token})
  end
end
