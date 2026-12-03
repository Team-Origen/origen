defmodule OrigenWeb.AccessMailerTest do
  use ExUnit.Case, async: false

  test "patient screens use the patient mailer and retain test-only injection" do
    previous = Application.get_env(:origen, :secretary_access_mailer)

    on_exit(fn ->
      if previous do
        Application.put_env(:origen, :secretary_access_mailer, previous)
      else
        Application.delete_env(:origen, :secretary_access_mailer)
      end
    end)

    Application.delete_env(:origen, :secretary_access_mailer)
    assert OrigenWeb.AccessMailer.mailer() == Origen.PatientAccess.Mailer

    Application.put_env(:origen, :secretary_access_mailer, __MODULE__)
    assert OrigenWeb.AccessMailer.mailer() == __MODULE__
  end
end
