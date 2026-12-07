defmodule OrigenWeb.AccessMailer do
  @moduledoc """
  Mailer used by the secretary's patient access flows (assisted registration,
  link and replace).

  Test builds read `config :origen, :secretary_access_mailer` so LiveView tests
  can inject a failing provider. Every other build always uses `Origen.PatientAccess.Mailer`,
  so a stray setting cannot swap the production mailer.
  """

  if Application.compile_env(:origen, :env) == :test do
    @spec mailer() :: module()
    def mailer,
      do: Application.get_env(:origen, :secretary_access_mailer, Origen.PatientAccess.Mailer)
  else
    @spec mailer() :: module()
    def mailer, do: Origen.PatientAccess.Mailer
  end
end
