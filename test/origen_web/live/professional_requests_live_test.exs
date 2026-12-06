defmodule OrigenWeb.ProfessionalRequestsLiveTest do
  use OrigenWeb.LiveViewCase, async: false

  alias Origen.TestSupport.AppointmentLifecycleFixtures, as: Fixtures
  alias Origen.TestSupport.AppointmentLifecycleIntegrationHelpers, as: Helpers

  test "applies the approved white surface and semantic brand heading class" do
    fixture = Fixtures.create!()
    professional = Fixtures.professional_principal(fixture)
    conn = Helpers.internal_conn(Map.fetch!(professional, :token))

    {:ok, view, html} = live(conn, ~p"/profesional/solicitudes")

    assert has_element?(view, "div.min-h-screen.bg-white")
    assert has_element?(view, "h1.text-primary-700", "Solicitudes")
    refute html =~ "#F6F6F4"
    refute html =~ "#0A3847"
  end

  test "uses readable contrast for populated request metadata" do
    fixture = Fixtures.create!()

    appointment =
      Fixtures.appointment!(fixture, start_time: DateTime.add(DateTime.utc_now(), 3600, :second))

    professional = Fixtures.professional_principal(fixture)
    conn = Helpers.internal_conn(Map.fetch!(professional, :token))

    {:ok, view, _html} = live(conn, ~p"/profesional/solicitudes")
    request = "#appointment-#{appointment.id}"

    assert has_element?(view, "#{request} span.text-stone-600", "30 min")
    assert has_element?(view, "#{request} div.text-stone-600", "Paciente")
    refute has_element?(view, "#{request} span.text-stone-400", "30 min")
    refute has_element?(view, "#{request} div.text-stone-400", "Paciente")
  end
end
