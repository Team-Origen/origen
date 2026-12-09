defmodule OrigenWeb.PatientBookingCalendarLiveTest do
  use OrigenWeb.LiveViewCase

  import OrigenWeb.PatientBookingWizardHelpers

  alias Origen.{Booking, Patients, Repo}
  alias Origen.Appointments.{AssistedBooking, BookingService}
  alias Origen.Booking.{Appointment, ProfessionalPatientRelationship}
  alias Origen.Patients.{PatientProfile, Persona}
  alias Origen.Sessions
  alias OrigenWeb.PatientBookingCalendarFixtures

  @email "ana_cal@example.test"

  defmodule PersistedCatalog do
    def execute({:list, %{professional_reference: professional_reference}}) do
      {professional_id, ""} = Integer.parse(professional_reference)

      [[interval]] =
        Origen.Repo.query!(
          "SELECT interval_minutes FROM agenda_settings WHERE owner_account_id = $1",
          [professional_id]
        ).rows

      types =
        Origen.Repo.query!(
          """
          SELECT id, name, interval_count, exact_price_ars, status
          FROM consultation_types
          WHERE owner_account_id = $1
          ORDER BY created_at, id
          """,
          [professional_id]
        ).rows
        |> Enum.map(fn [id, name, interval_count, exact_price_ars, status] ->
          %{
            id: Ecto.UUID.load!(id),
            name: name,
            interval_count: interval_count,
            exact_price_ars: exact_price_ars,
            status: String.to_existing_atom(status)
          }
        end)

      {:ok,
       %{
         source: :database,
         professional_reference: professional_reference,
         agenda_interval_minutes: interval,
         consultation_types: types
       }}
    end
  end

  setup %{conn: conn} do
    previous_calendar = Application.get_env(:origen, :appointments_calendar_adapter)
    previous_catalog = Application.get_env(:origen, :consultation_type_catalog_adapter)

    on_exit(fn ->
      Application.put_env(:origen, :appointments_calendar_adapter, previous_calendar)
      Application.put_env(:origen, :consultation_type_catalog_adapter, previous_catalog)
    end)

    Repo.query!("DELETE FROM professional_patient_relationships")
    Repo.query!("DELETE FROM appointments")
    Repo.query!("DELETE FROM consultation_types")
    Repo.query!("DELETE FROM agenda_settings")
    Repo.query!("DELETE FROM professional_profiles")
    Enum.each([PatientProfile, Persona], &Repo.delete_all/1)
    Repo.query!("DELETE FROM internal_accounts WHERE role = 'professional'")

    prof_res =
      Repo.query!("""
      INSERT INTO internal_accounts (role, state, email, password_hash, totp_secret, activated_at)
      VALUES ('professional', 'active', 'dra.martinez@example.test', 'hash', decode('0102030405', 'hex'), clock_timestamp())
      RETURNING id
      """)

    prof_id = hd(prof_res.rows) |> hd()

    {:ok, %{session: principal}} = Origen.Sessions.create_session(prof_id)

    assert {:ok, _} =
             Origen.ProfessionalProfiles.save_own_profile(principal, %{
               first_name: "Sofía",
               last_name: "Martínez",
               specialty: "Medicina General",
               license_type: "Libre",
               license_number: "AB/001"
             })

    week =
      ~s({"monday":[{"start":"08:00","end":"18:00"}],"tuesday":[{"start":"08:00","end":"18:00"}],"wednesday":[{"start":"08:00","end":"18:00"}],"thursday":[{"start":"08:00","end":"18:00"}],"friday":[{"start":"08:00","end":"18:00"}],"saturday":[],"sunday":[]})

    Repo.query!(
      """
      INSERT INTO agenda_settings
        (owner_account_id, interval_minutes, weekly_availability, booking_horizon_days,
         minimum_lead_minutes, approval_mode, secretary_approval_mode)
      VALUES ($1, 30, $2::jsonb, 30, 0, 'automatic', 'confirmed')
      """,
      [prof_id, week]
    )

    Application.put_env(
      :origen,
      :appointments_calendar_adapter,
      Origen.Appointments.DatabaseCalendar
    )

    Application.put_env(:origen, :consultation_type_catalog_adapter, PersistedCatalog)

    type_uuid = "018f4a5b-0d62-7a44-8e32-2f608bfcb001"

    Repo.query!(
      """
      INSERT INTO consultation_types (id, owner_account_id, name, exact_price_ars, color, interval_count, status)
      VALUES ($1, $2, 'Consulta general', 18000.00, '#0A3847', 2, 'active')
      """,
      [Ecto.UUID.dump!(type_uuid), prof_id]
    )

    attrs = %{
      first_name: "Ana",
      last_name: "GÃ³mez",
      document_type: "dni",
      document_number: "38123456",
      birthdate: ~D[1994-05-20],
      phone: "+5491133445566"
    }

    {:ok, %{profile: p}} = Patients.complete_profile(@email, attrs)

    authed =
      conn
      |> Phoenix.ConnTest.init_test_session(%{})
      |> Plug.Conn.put_session(:patient_email, @email)
      |> Plug.Conn.put_session(:patient_authenticated_at, DateTime.to_iso8601(DateTime.utc_now()))

    %{conn: authed, profile: p, prof_id: prof_id}
  end

  describe "guided patient booking" do
    test "successful patient summary uses the snapshot persisted at confirmation", %{
      conn: conn,
      prof_id: prof_id
    } do
      {:ok, view, _} = live(conn, ~p"/paciente/turnos/crear")
      view |> element("#professional-next") |> render_click()
      view |> element("#consultation-next") |> render_click()
      date = next_booking_weekday(Date.utc_today())
      view |> form("#booking-date-form", date: Date.to_iso8601(date)) |> render_change()
      view |> element("#slot-SLOT-#{date}-0800") |> render_click()
      view |> element("#slot-next") |> render_click()

      Repo.query!(
        "UPDATE consultation_types SET name = 'Revised consultation', exact_price_ars = 22000.00 WHERE owner_account_id = $1",
        [prof_id]
      )

      view |> element("#confirm-booking") |> render_click()

      patient = %{
        patient_email: @email,
        patient_authenticated_at: get_session(conn, :patient_authenticated_at)
      }

      assert {:ok, [appointment]} = Booking.list_appointment_history(patient)
      assert appointment.consultation_type_name == "Revised consultation"
      assert Decimal.equal?(appointment.price_ars, Decimal.new("22000.00"))
      assert has_element?(view, "#booking-summary", appointment.consultation_type_name)
      assert has_element?(view, "#booking-summary", "ARS 22.000,00")
      assert has_element?(view, "#booking-summary", "60 minutos")
    end

    test "lists eligible professionals with the shared Choose action instead of a dropdown", %{
      conn: conn,
      prof_id: prof_id
    } do
      {:ok, view, _} = live(conn, ~p"/paciente/turnos/crear")
      assert has_element?(view, "ul[aria-label='Profesionales disponibles']", "Sofía Martínez")
      assert has_element?(view, "ul[aria-label='Profesionales disponibles']", "Medicina General")
      refute has_element?(view, "select[name='prof_id']")
      view |> element("#professional-#{prof_id}", "Elegir") |> render_click()
      assert has_element?(view, "#professional-#{prof_id}[aria-pressed='true']")
      assert view |> element("#professional-next") |> render_click() =~ "Paso 2 de 4"

      patient = %{
        patient_email: @email,
        patient_authenticated_at: get_session(conn, :patient_authenticated_at)
      }

      assert {:ok, []} = Booking.list_appointment_history(patient)
      assert {:ok, %{session: professional}} = Sessions.create_session(prof_id)
      assert {:ok, []} = Booking.list_professional_patients(professional)
    end

    test "walks through four steps without booking until confirmation", %{
      conn: conn,
      prof_id: prof_id
    } do
      {:ok, view, html} = live(conn, ~p"/paciente/turnos/crear")
      assert html =~ "Paso 1 de 4 · Profesional"
      refute has_element?(view, "#booking-date-form")
      refute has_element?(view, "#confirm-booking")

      assert render_click(view, "next_booking_step") =~ "Paso 2 de 4"
      assert has_element?(view, "#consultation-018f4a5b-0d62-7a44-8e32-2f608bfcb001")
      assert render_click(view, "next_booking_step") =~ "Paso 3 de 4"
      date = next_booking_weekday(Date.utc_today())
      render_change(view, "change_booking_date", %{"date" => Date.to_iso8601(date)})

      {:ok, before} =
        Origen.Appointments.Calendar.get_daily_schedule(to_string(prof_id), date,
          duration_minutes: 60
        )

      slot = Enum.find(before.slots, &(&1.start_formatted == "08:00"))
      render_click(view, "select_booking_slot", %{"id" => slot.id})
      refute has_element?(view, "#confirm-booking")

      assert render_click(view, "confirm_booking") =~
               "Seleccioná un horario disponible para reservar"

      assert render_click(view, "next_booking_step") =~ "Paso 4 de 4"
      assert has_element?(view, "#booking-summary", "Sofía Martínez")

      {:ok, preparatory} =
        Origen.Appointments.Calendar.get_daily_schedule(to_string(prof_id), date,
          duration_minutes: 60
        )

      assert preparatory.slots == before.slots

      patient = %{
        patient_email: @email,
        patient_authenticated_at: get_session(conn, :patient_authenticated_at)
      }

      assert {:ok, []} = Booking.list_appointment_history(patient)
      {:ok, %{session: professional}} = Sessions.create_session(prof_id)
      assert {:ok, []} = Booking.list_professional_patients(professional)
      render_click(view, "go_booking_step", %{"step" => "3"})
      render_click(view, "next_booking_step")
      assert render_click(view, "confirm_booking") =~ "Turno confirmado"

      {:ok, booked} =
        Origen.Appointments.Calendar.get_daily_schedule(to_string(prof_id), date,
          duration_minutes: 60
        )

      refute Enum.any?(booked.slots, &(&1.id == slot.id))
      refute has_element?(view, "#confirm-booking")
      result_html = render(view)
      send(view.pid, :refresh)
      assert render(view) == result_html
      assert {:ok, [_appointment]} = Booking.list_appointment_history(patient)
      assert {:ok, [_relationship]} = Booking.list_professional_patients(professional)
    end

    test "back navigation and selection changes discard dependent choices", %{
      conn: conn,
      prof_id: prof_id
    } do
      {:ok, view, _} = live(conn, ~p"/paciente/turnos/crear")
      initial = render(view)
      render_click(view, "go_booking_step", %{"step" => "4"})
      assert render(view) == initial
      advance_patient_booking(view)
      date = next_booking_weekday(Date.utc_today())
      render_change(view, "change_booking_date", %{"date" => Date.to_iso8601(date)})
      view |> element("#slot-SLOT-#{date}-0800") |> render_click()
      review_patient_booking(view)
      assert has_element?(view, "#confirm-booking")
      render_click(view, "go_booking_step", %{"step" => "2"})
      view |> element("#consultation-018f4a5b-0d62-7a44-8e32-2f608bfcb001") |> render_click()
      advance_patient_booking(view)
      assert has_element?(view, "#slot-next[disabled]")
      refute has_element?(view, "#confirm-booking")
      render_click(view, "go_booking_step", %{"step" => "1"})
      view |> element("#professional-#{prof_id}") |> render_click()
      advance_patient_booking(view)
      assert has_element?(view, "#slot-next[disabled]")
      assert has_element?(view, "#cancel-patient-booking[href='/paciente/turnos']")
      assert has_element?(view, "#cancel-patient-booking[class~='whitespace-normal']")

      patient = %{
        patient_email: @email,
        patient_authenticated_at: get_session(conn, :patient_authenticated_at)
      }

      assert {:ok, []} = Booking.list_appointment_history(patient)
    end
  end

  describe "patient session authorization" do
    test "redirects when the patient session is absent", %{} do
      unauthenticated_conn =
        Phoenix.ConnTest.build_conn() |> Phoenix.ConnTest.init_test_session(%{})

      assert {:error, {:redirect, %{to: "/paciente/acceso"}}} =
               live(unauthenticated_conn, ~p"/paciente/turnos/crear")
    end

    test "redirects when the patient session was invalidated", %{conn: conn, profile: profile} do
      invalidated_at = DateTime.add(DateTime.utc_now(), 1, :second)
      Repo.update!(Ecto.Changeset.change(profile, sessions_invalidated_at: invalidated_at))

      assert {:error, {:redirect, %{to: "/paciente/acceso"}}} =
               live(conn, ~p"/paciente/turnos/crear")
    end
  end

  describe "calendar view rendering and navigation" do
    test "professional list failures render a safe generic error", %{conn: conn} do
      Application.put_env(
        :origen,
        :appointments_calendar_adapter,
        PatientBookingCalendarFixtures.ErrorCalendar
      )

      {:ok, view, _initial_html} = live(conn, ~p"/paciente/turnos/crear")
      html = advance_patient_booking(view)

      assert html =~ "No se pudo cargar la lista de profesionales"
      assert has_element?(view, "#patient-professionals-error")
      refute has_element?(view, "button[phx-click='confirm_booking']")
    end

    test "catalog failures render an honest error without fabricated slots", %{conn: conn} do
      Application.put_env(
        :origen,
        :consultation_type_catalog_adapter,
        PatientBookingCalendarFixtures.UnavailableCatalog
      )

      {:ok, view, _initial_html} = live(conn, ~p"/paciente/turnos/crear")
      html = advance_patient_booking(view)

      assert html =~ "No se pudieron cargar los tipos de consulta"
      assert has_element?(view, "#patient-catalog-error")
      refute has_element?(view, "button[phx-click='select_booking_slot']")
    end

    test "empty catalogs render a clear empty state without fabricated slots", %{conn: conn} do
      Application.put_env(
        :origen,
        :consultation_type_catalog_adapter,
        PatientBookingCalendarFixtures.EmptyCatalog
      )

      {:ok, view, _initial_html} = live(conn, ~p"/paciente/turnos/crear")
      html = advance_patient_booking(view)

      assert html =~ "No hay tipos de consulta disponibles"
      assert has_element?(view, "#patient-catalog-empty")
      refute has_element?(view, "button[phx-click='select_booking_slot']")
    end

    test "daily schedule failures render an honest availability error", %{conn: conn} do
      Application.put_env(
        :origen,
        :appointments_calendar_adapter,
        PatientBookingCalendarFixtures.ScheduleErrorCalendar
      )

      Application.put_env(
        :origen,
        :consultation_type_catalog_adapter,
        PatientBookingCalendarFixtures.AvailableCatalog
      )

      {:ok, view, _initial_html} = live(conn, ~p"/paciente/turnos/crear")
      html = advance_patient_booking(view)

      assert html =~ "No pudimos cargar la disponibilidad"
      refute has_element?(view, "button[phx-click='select_booking_slot']")
    end

    test "empty eligible list renders safely and forged events cannot create a booking", %{
      conn: conn,
      prof_id: prof_id
    } do
      Application.put_env(
        :origen,
        :appointments_calendar_adapter,
        PatientBookingCalendarFixtures.EmptyCalendar
      )

      before = Repo.query!("SELECT count(*) FROM appointments").rows
      {:ok, view, _initial_html} = live(conn, ~p"/paciente/turnos/crear")
      html = advance_patient_booking(view)
      assert html =~ "No hay profesionales disponibles"
      refute has_element?(view, "#professional-form")
      refute has_element?(view, "button[phx-click='select_booking_slot']")
      refute has_element?(view, "button[phx-click='confirm_booking']")

      for {event, params} <- [
            {"change_prof", %{"prof_id" => to_string(prof_id)}},
            {"change_type", %{"type_id" => "forged"}},
            {"change_date", %{"date" => "2026-09-25"}},
            {"nav_date", %{"step" => "1"}},
            {"select_slot", %{"slot_id" => "forged"}},
            {"confirm_booking", %{}}
          ] do
        assert render_click(view, event, params) =~ "No hay profesionales disponibles"
      end

      assert Repo.query!("SELECT count(*) FROM appointments").rows == before
    end

    test "rejects forged selections and malformed navigation without changing state", %{
      conn: conn,
      prof_id: prof_id
    } do
      {:ok, view, _} = live(conn, ~p"/paciente/turnos/crear")
      _ = advance_patient_booking(view)
      booking_date = next_booking_weekday(Date.utc_today())
      render_change(view, "change_date", %{"date" => Date.to_iso8601(booking_date)})

      view
      |> element(~s(button[phx-value-id="SLOT-#{Date.to_iso8601(booking_date)}-0800"]))
      |> render_click()

      selected = render(view)
      render_click(view, "select_slot", %{"slot_id" => "forged-slot"})
      render_change(view, "change_type", %{"type_id" => "forged-type"})
      render_change(view, "change_prof", %{"prof_id" => "forged-professional"})
      render_change(view, "change_date", %{"date" => "not-a-date"})
      render_click(view, "nav_date", %{"step" => "not-a-number"})

      assert render(view) == selected
      render_click(view, "go_booking_step", %{"step" => "1"})
      assert has_element?(view, "#professional-#{prof_id}[aria-pressed='true']")
    end

    test "rejects a forged Professional selection without changing the selected schedule", %{
      conn: conn,
      prof_id: prof_id
    } do
      {:ok, view, _} = live(conn, ~p"/paciente/turnos/crear")
      _ = advance_patient_booking(view)
      booking_date = next_booking_weekday(Date.utc_today())
      render_change(view, "change_date", %{"date" => Date.to_iso8601(booking_date)})
      before = render(view)
      render_change(view, "change_prof", %{"prof_id" => "999999"})
      assert render(view) == before
      render_click(view, "go_booking_step", %{"step" => "1"})
      assert has_element?(view, "#professional-#{prof_id}[aria-pressed='true']")
      advance_patient_booking(view)
      assert has_element?(view, "button[phx-click='select_booking_slot']")
    end

    test "confirming without a selected slot is rejected without changing availability", %{
      conn: conn,
      prof_id: prof_id
    } do
      {:ok, view, _html} = live(conn, ~p"/paciente/turnos/crear")
      _ = advance_patient_booking(view)
      booking_date = next_booking_weekday(Date.utc_today())
      render_change(view, "change_date", %{"date" => Date.to_iso8601(booking_date)})

      {:ok, before} =
        Origen.Appointments.Calendar.get_daily_schedule(to_string(prof_id), booking_date,
          duration_minutes: 60
        )

      review_patient_booking(view)
      html = render_click(view, "confirm_booking")
      assert html =~ "Seleccioná un horario disponible para reservar"
      refute html =~ "No se pudo realizar la reserva:"

      {:ok, after_attempt} =
        Origen.Appointments.Calendar.get_daily_schedule(to_string(prof_id), booking_date,
          duration_minutes: 60
        )

      assert Enum.map(after_attempt.slots, & &1.id) == Enum.map(before.slots, & &1.id)
    end

    test "an incomplete profile receives a completion reminder without phone verification copy",
         %{
           conn: conn,
           profile: profile
         } do
      Repo.update!(Ecto.Changeset.change(profile, state: "pending_completion"))

      {:ok, view, _initial_html} = live(conn, ~p"/paciente/turnos/crear")
      html = advance_patient_booking(view)

      assert html =~ "Completá tu perfil para reservar"
      refute html =~ "verificar tu teléfono"
      refute html =~ "Verificar Teléfono"
    end

    test "booking fixture chooses a configured weekday for booking journeys", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/paciente/turnos/crear")
      _ = advance_patient_booking(view)

      for offset <- 0..6 do
        reference_date = Date.add(Date.utc_today(), offset)
        booking_date = next_booking_weekday(reference_date)

        assert Date.day_of_week(booking_date) in 1..5

        assert render_change(view, "change_date", %{
                 "date" => Date.to_iso8601(booking_date)
               }) =~ "08:00"
      end
    end

    test "renders the real profile and slots and navigates dates", %{conn: conn} do
      {:ok, view, _initial_html} = live(conn, ~p"/paciente/turnos/crear")
      html = advance_patient_booking(view)
      booking_date = next_booking_weekday(Date.utc_today())

      assert html =~ "Crear turno" and html =~ "Medicina General"
      refute html =~ "Perfil pendiente de verificación"
      html_future = render_change(view, "change_date", %{"date" => Date.to_iso8601(booking_date)})
      assert html_future =~ "09:00"
      assert has_element?(view, "button[phx-click='select_booking_slot']")

      saturday = next_weekday(booking_date, 6)

      assert render_change(view, "change_date", %{"date" => Date.to_iso8601(saturday)}) =~
               "No hay horarios disponibles"

      assert render_click(view, "nav_date", %{"step" => "1"}) =~ "Elegí fecha y horario"
      assert render_click(view, "nav_date", %{"step" => "-1"}) =~ "Elegí fecha y horario"
    end

    test "uses a persisted non-default slot grid while keeping duration contiguous", %{
      conn: conn,
      prof_id: prof_id
    } do
      Application.put_env(
        :origen,
        :appointments_calendar_adapter,
        Origen.Appointments.DatabaseCalendar
      )

      Application.put_env(:origen, :consultation_type_catalog_adapter, PersistedCatalog)

      {:ok, %{session: owner}} = Origen.Sessions.create_session(prof_id)

      assert {:ok, _} =
               Origen.ProfessionalProfiles.save_own_profile(owner, %{
                 first_name: "Sofía",
                 last_name: "Martínez",
                 specialty: "Cardiología",
                 license_type: "Nacional",
                 license_number: "AB/001"
               })

      friday = next_weekday(Date.utc_today(), 5)

      week =
        Map.new(~w(monday tuesday wednesday thursday friday saturday sunday), &{&1, []})
        |> Map.put("friday", [%{"start" => "09:00", "end" => "12:00"}])

      Repo.query!(
        """
        UPDATE agenda_settings
        SET interval_minutes = 20,
            weekly_availability = $2::jsonb,
            booking_horizon_days = 30,
            minimum_lead_minutes = 0
        WHERE owner_account_id = $1
        """,
        [prof_id, week]
      )

      Repo.query!(
        "UPDATE consultation_types SET interval_count = 3 WHERE owner_account_id = $1",
        [prof_id]
      )

      {:ok, view, _initial_html} = live(conn, ~p"/paciente/turnos/crear")
      html = advance_patient_booking(view)
      assert html =~ "60 minutos"

      html = render_change(view, "change_date", %{"date" => Date.to_iso8601(friday)})
      assert html =~ "09:20"
      assert html =~ "10:20"

      view
      |> element(~s(button[phx-value-id="SLOT-#{Date.to_iso8601(friday)}-0920"]))
      |> render_click()

      assert render(view) =~ "09:20 a 10:20"
    end
  end

  for {origin, approval_mode} <- [
        {:patient, "automatic"},
        {:patient, "manual"},
        {:professional, "automatic"},
        {:professional, "manual"},
        {:secretary, "automatic"},
        {:secretary, "manual"}
      ] do
    test "reuses the original relationship after a #{origin} first booking in #{approval_mode} mode",
         %{
           conn: conn,
           profile: profile,
           prof_id: prof_id
         } do
      Repo.query!(
        "UPDATE agenda_settings SET approval_mode = $1 WHERE owner_account_id = $2",
        [unquote(approval_mode), prof_id]
      )

      booking_date = next_booking_weekday(Date.utc_today())
      first_start = DateTime.new!(booking_date, ~T[08:00:00], "Etc/UTC")
      second_start = DateTime.new!(booking_date, ~T[09:00:00], "Etc/UTC")

      assert {:ok, _first_result} =
               first_booking_from!(unquote(origin), profile, prof_id, booking_date, first_start)

      first_appointment =
        Repo.get_by!(Appointment,
          professional_account_id: prof_id,
          patient_profile_id: profile.id,
          start_time: first_start
        )

      original_relationship =
        Repo.get_by!(ProfessionalPatientRelationship,
          professional_account_id: prof_id,
          patient_profile_id: profile.id
        )

      assert original_relationship.first_appointment_id == first_appointment.id

      {:ok, view, _html} = live(conn, ~p"/paciente/turnos/crear")
      _ = advance_patient_booking(view)
      render_change(view, "change_date", %{"date" => Date.to_iso8601(booking_date)})

      view
      |> element(~s(button[phx-value-id="SLOT-#{Date.to_iso8601(booking_date)}-0900"]))
      |> render_click()

      review_patient_booking(view)
      html = render_click(view, "confirm_booking")

      expected_status = if unquote(approval_mode) == "manual", do: "requested", else: "confirmed"

      if expected_status == "requested" do
        assert html =~ "Solicitud enviada"
      else
        assert html =~ "Turno confirmado"
      end

      second_appointment =
        Repo.get_by!(Appointment,
          professional_account_id: prof_id,
          patient_profile_id: profile.id,
          start_time: second_start
        )

      assert second_appointment.status == expected_status
      assert Repo.aggregate(Appointment, :count, :id) == 2
      assert Repo.aggregate(ProfessionalPatientRelationship, :count, :id) == 1

      assert Repo.get!(ProfessionalPatientRelationship, original_relationship.id) ==
               original_relationship
    end
  end

  describe "slot selection, policies and booking confirmation" do
    test "selecting a slot shows confirmation panel with policies and clears slot", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/paciente/turnos/crear")
      _ = advance_patient_booking(view)
      booking_date = next_booking_weekday(Date.utc_today())

      render_change(view, "change_date", %{"date" => Date.to_iso8601(booking_date)})

      view
      |> element(~s(button[phx-value-id="SLOT-#{Date.to_iso8601(booking_date)}-0800"]))
      |> render_click()

      html = review_patient_booking(view)
      assert html =~ "Revisá el turno"
      assert html =~ Calendar.strftime(booking_date, "%d/%m/%Y")
      refute html =~ "Políticas de Cancelación y Asistencia"
      refute html =~ "D-1"
      refute html =~ "Verificación de Teléfono"

      assert render_click(view, "clear_slot") =~
               "Elegí fecha y horario"
    end

    test "an unverified patient confirms once and keeps the result and occupied slot stable", %{
      conn: conn,
      profile: profile,
      prof_id: prof_id
    } do
      {:ok, view, _html} = live(conn, ~p"/paciente/turnos/crear")
      _ = advance_patient_booking(view)
      booking_date = next_booking_weekday(Date.utc_today())
      render_change(view, "change_date", %{"date" => Date.to_iso8601(booking_date)})

      {:ok, before} =
        Origen.Appointments.Calendar.get_daily_schedule(to_string(prof_id), booking_date,
          duration_minutes: 60
        )

      slot = Enum.find(before.slots, &(&1.start_formatted == "08:00"))

      view
      |> element(~s(button[phx-value-id="#{slot.id}"]))
      |> render_click()

      review_patient_booking(view)
      first_html = render_click(view, "confirm_booking")
      assert first_html =~ "Turno confirmado"
      assert first_html =~ "Sofía Martínez"
      assert first_html =~ "Consulta general"
      assert first_html =~ "ARS 18.000,00"
      refute first_html =~ "D-1"
      refute first_html =~ "RF-10"

      {:ok, after_first} =
        Origen.Appointments.Calendar.get_daily_schedule(to_string(prof_id), booking_date,
          duration_minutes: 60
        )

      refute Enum.any?(after_first.slots, &(&1.id == slot.id))

      assert {:error, :overlap_detected} =
               Origen.Appointments.BookingService.reserve(profile, %{
                 professional_id: prof_id,
                 consultation_type_id: "018f4a5b-0d62-7a44-8e32-2f608bfcb001",
                 date: booking_date,
                 slot: slot
               })

      review_patient_booking(view)
      assert render_click(view, "confirm_booking") == first_html

      {:ok, after_duplicate} =
        Origen.Appointments.Calendar.get_daily_schedule(to_string(prof_id), booking_date,
          duration_minutes: 60
        )

      refute Enum.any?(after_duplicate.slots, &(&1.id == slot.id))

      html_after_clear = render_click(view, "clear_slot")
      refute html_after_clear =~ "Turno confirmado"
      refute has_element?(view, "button[phx-value-id='#{slot.id}']")
    end

    test "booking failures use a generic sanitized message and preserve availability", %{
      conn: conn,
      prof_id: prof_id
    } do
      {:ok, view, _html} = live(conn, ~p"/paciente/turnos/crear")
      _ = advance_patient_booking(view)
      booking_date = next_booking_weekday(Date.utc_today())
      render_change(view, "change_date", %{"date" => Date.to_iso8601(booking_date)})

      {:ok, before} =
        Origen.Appointments.Calendar.get_daily_schedule(to_string(prof_id), booking_date,
          duration_minutes: 60
        )

      slot = Enum.find(before.slots, &(&1.start_formatted == "08:00"))

      view
      |> element(~s(button[phx-value-id="#{slot.id}"]))
      |> render_click()

      Repo.query!("UPDATE professional_profiles SET specialty = '' WHERE owner_account_id = $1", [
        prof_id
      ])

      review_patient_booking(view)
      html = render_click(view, "confirm_booking")
      assert html =~ "No se pudo completar la reserva"
      refute html =~ "professional_not_eligible"
      refute html =~ "No se pudo realizar la reserva:"

      {:ok, after_attempt} =
        Origen.Appointments.Calendar.get_daily_schedule(to_string(prof_id), booking_date,
          duration_minutes: 60
        )

      assert Enum.any?(after_attempt.slots, &(&1.id == slot.id))
    end

    test "manual approval renders a pending request result", %{conn: conn, prof_id: prof_id} do
      Repo.query!(
        "UPDATE agenda_settings SET approval_mode = 'manual' WHERE owner_account_id = $1",
        [prof_id]
      )

      {:ok, view, _html} = live(conn, ~p"/paciente/turnos/crear")
      _ = advance_patient_booking(view)
      booking_date = next_booking_weekday(Date.utc_today())
      render_change(view, "change_date", %{"date" => Date.to_iso8601(booking_date)})

      view
      |> element(~s(button[phx-value-id="SLOT-#{Date.to_iso8601(booking_date)}-0800"]))
      |> render_click()

      review_patient_booking(view)
      html = render_click(view, "confirm_booking")
      assert html =~ "Solicitud enviada"
      assert html =~ "Pendiente de aprobación"
      refute html =~ "Estado inicial (RF-10)"
    end

    test "a stale slot reports a conflict and refreshes availability", %{
      conn: conn,
      prof_id: prof_id
    } do
      {:ok, view, _html} = live(conn, ~p"/paciente/turnos/crear")
      _ = advance_patient_booking(view)
      booking_date = next_booking_weekday(Date.utc_today())
      render_change(view, "change_date", %{"date" => Date.to_iso8601(booking_date)})

      slot =
        %{id: slot_id, start_formatted: start_formatted} =
        view
        |> render()
        |> then(fn _ ->
          {:ok, schedule} =
            Origen.Appointments.Calendar.get_daily_schedule(to_string(prof_id), booking_date,
              duration_minutes: 60
            )

          Enum.find(schedule.slots, &(&1.start_formatted == "08:00"))
        end)

      view |> element(~s(button[phx-value-id="#{slot_id}"])) |> render_click()

      other_email = "stale_other@example.test"

      {:ok, %{profile: other}} =
        Patients.complete_profile(other_email, %{
          first_name: "Otro",
          last_name: "Paciente",
          document_type: "dni",
          document_number: "38123457",
          birthdate: ~D[1994-05-20],
          phone: "+5491133445567"
        })

      assert {:ok, _} =
               Origen.Appointments.BookingService.reserve(other, %{
                 professional_id: prof_id,
                 consultation_type_id: "018f4a5b-0d62-7a44-8e32-2f608bfcb001",
                 date: booking_date,
                 slot: Map.put(slot, :start_time, Time.from_iso8601!(start_formatted <> ":00"))
               })

      review_patient_booking(view)
      html = render_click(view, "confirm_booking")
      assert html =~ "Ese horario ya no está disponible"
      refute has_element?(view, "button[phx-value-id='#{slot_id}']")
      refute html =~ "No se pudo realizar la reserva:"
    end

    test "stale booking feedback clears when another slot is selected", %{
      conn: conn,
      prof_id: prof_id
    } do
      {:ok, view, _html} = live(conn, ~p"/paciente/turnos/crear")
      _ = advance_patient_booking(view)
      booking_date = next_booking_weekday(Date.utc_today())
      render_change(view, "change_date", %{"date" => Date.to_iso8601(booking_date)})

      slot =
        view
        |> render()
        |> then(fn _ ->
          {:ok, schedule} =
            Origen.Appointments.Calendar.get_daily_schedule(to_string(prof_id), booking_date,
              duration_minutes: 60
            )

          Enum.find(schedule.slots, &(&1.start_formatted == "08:00"))
        end)

      view |> element(~s(button[phx-value-id="#{slot.id}"])) |> render_click()

      {:ok, %{profile: other}} =
        Patients.complete_profile("stale-feedback-other@example.test", %{
          first_name: "Otro",
          last_name: "Paciente",
          document_type: "dni",
          document_number: "38123457",
          birthdate: ~D[1994-05-20],
          phone: "+5491133445567"
        })

      assert {:ok, _} =
               BookingService.reserve(other, %{
                 professional_id: prof_id,
                 consultation_type_id: "018f4a5b-0d62-7a44-8e32-2f608bfcb001",
                 date: booking_date,
                 slot:
                   Map.put(slot, :start_time, Time.from_iso8601!(slot.start_formatted <> ":00"))
               })

      review_patient_booking(view)
      assert render_click(view, "confirm_booking") =~ "Ese horario ya no está disponible"

      alternate_id = "SLOT-#{Date.to_iso8601(booking_date)}-0900"
      html = render_click(view, "select_slot", %{"slot_id" => alternate_id})
      refute html =~ "Ese horario ya no está disponible"
      html = review_patient_booking(view)
      assert html =~ "Revisá el turno"
    end

    test "refreshes availability after external bookings and cancellations", %{
      conn: conn,
      prof_id: prof_id
    } do
      {:ok, view, _html} = live(conn, ~p"/paciente/turnos/crear")
      _ = advance_patient_booking(view)
      booking_date = next_booking_weekday(Date.utc_today())
      render_change(view, "change_date", %{"date" => Date.to_iso8601(booking_date)})

      {:ok, schedule} =
        Origen.Appointments.Calendar.get_daily_schedule(to_string(prof_id), booking_date,
          duration_minutes: 60
        )

      slot = Enum.find(schedule.slots, &(&1.start_formatted == "08:00"))
      view |> element(~s(button[phx-value-id="#{slot.id}"])) |> render_click()

      {:ok, %{profile: other}} =
        Patients.complete_profile("refresh-other@example.test", %{
          first_name: "Otro",
          last_name: "Paciente",
          document_type: "dni",
          document_number: "38123458",
          birthdate: ~D[1994-05-20],
          phone: "+5491133445568"
        })

      assert {:ok, reservation} =
               BookingService.reserve(other, %{
                 professional_id: prof_id,
                 consultation_type_id: "018f4a5b-0d62-7a44-8e32-2f608bfcb001",
                 date: booking_date,
                 slot:
                   Map.put(slot, :start_time, Time.from_iso8601!(slot.start_formatted <> ":00"))
               })

      send(view.pid, :refresh)
      refute has_element?(view, "button[phx-click='confirm_booking']")
      refute has_element?(view, "button[phx-value-id='#{slot.id}']")

      {:ok, %{session: professional}} = Sessions.create_session(prof_id)

      assert {:ok, _} =
               Booking.cancel_appointment(professional, reservation.appointment_id,
                 reason: "Cambio operativo",
                 now: DateTime.utc_now()
               )

      send(view.pid, :refresh)
      assert has_element?(view, "button[phx-value-id='#{slot.id}']")
    end

    test "changing consultation type recalculates slot availability", %{
      conn: conn,
      prof_id: prof_id
    } do
      control_id = "018f4a5b-0d62-7a44-8e32-2f608bfcb002"

      Repo.query!(
        """
        INSERT INTO consultation_types
          (id, owner_account_id, name, exact_price_ars, color, interval_count, status)
        VALUES ($1, $2, 'Control', 12000.00, '#0A3847', 2, 'active')
        """,
        [Ecto.UUID.dump!(control_id), prof_id]
      )

      {:ok, view, _initial_html} = live(conn, ~p"/paciente/turnos/crear")
      html = advance_patient_booking(view)
      booking_date = next_booking_weekday(Date.utc_today())

      assert html =~ "Elegí fecha y horario"
      assert html =~ "Consulta general"

      html_control =
        view
        |> render_change("change_type", %{"type_id" => control_id})

      assert html_control =~ "Control"

      advance_patient_booking(view)

      assert render_change(view, "change_date", %{"date" => Date.to_iso8601(booking_date)}) =~
               "09:00"
    end
  end

  defp first_booking_from!(:patient, profile, prof_id, booking_date, first_start) do
    BookingService.reserve(profile, %{
      professional_id: prof_id,
      consultation_type_id: "018f4a5b-0d62-7a44-8e32-2f608bfcb001",
      date: booking_date,
      slot: %{start_time: DateTime.to_time(first_start)},
      now: DateTime.utc_now()
    })
  end

  defp first_booking_from!(:professional, profile, prof_id, _booking_date, first_start) do
    {:ok, %{session: principal}} = Sessions.create_session(prof_id)

    Booking.reserve_professional_appointment(
      principal,
      %{
        patient_id: profile.id,
        consultation_type_id: "018f4a5b-0d62-7a44-8e32-2f608bfcb001",
        start_time: first_start,
        patient_document_number: "38123456"
      },
      now: DateTime.utc_now()
    )
  end

  defp first_booking_from!(:secretary, profile, prof_id, _booking_date, first_start) do
    secretary_id = insert_secretary!()

    AssistedBooking.reserve(
      secretary_id,
      profile.id,
      %{
        professional_id: prof_id,
        consultation_type_id: "018f4a5b-0d62-7a44-8e32-2f608bfcb001",
        start_time: first_start
      },
      now: DateTime.utc_now()
    )
  end

  defp insert_secretary! do
    Repo.query!(
      """
      INSERT INTO internal_accounts
        (role, state, email, password_hash, totp_secret, activated_at)
      VALUES ('secretary', 'active', $1, 'hash', decode('0102030405', 'hex'), clock_timestamp())
      RETURNING id
      """,
      ["secretary-#{System.unique_integer([:positive])}@example.test"]
    ).rows
    |> hd()
    |> hd()
  end

  defp next_booking_weekday(date) do
    candidate = next_weekday(date, Date.day_of_week(date))

    case Date.day_of_week(candidate) do
      6 -> Date.add(candidate, 2)
      7 -> Date.add(candidate, 1)
      _ -> candidate
    end
  end

  defp next_weekday(date, target_day) do
    offset = rem(target_day - Date.day_of_week(date) + 7, 7)
    Date.add(date, if(offset == 0, do: 7, else: offset))
  end
end
