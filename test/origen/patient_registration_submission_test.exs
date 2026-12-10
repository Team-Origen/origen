defmodule Origen.PatientRegistrationSubmissionTest do
  use Origen.DataCase, async: false

  alias Origen.PatientRegistration.{RateLimit, RegistrationRequest, Submission}

  @attrs %{
    email: "submission@example.test",
    first_name: "Paciente",
    last_name: "Prueba",
    document_type: "dni",
    document_number: "90000003",
    birthdate: ~D[1990-01-01],
    gender: "prefiero_no_decir"
  }

  defmodule UnavailableLimiter do
    def allow?(_origin, _email), do: exit(:unavailable)
  end

  test "origin quotas span multiple emails and limiter failures fail closed" do
    for number <- 1..20 do
      assert RateLimit.allow?({127, 0, 0, 1}, "mailbox-#{number}@example.test")
    end

    refute RateLimit.allow?({127, 0, 0, 1}, "blocked@example.test")
    assert RateLimit.allow?({127, 0, 0, 2}, "blocked@example.test")

    assert :accepted = Submission.submit(@attrs, {127, 0, 0, 2}, limiter: UnavailableLimiter)
    assert Repo.aggregate(RegistrationRequest, :count) == 0
    refute_receive {:email, _}
  end

  test "submission inside a caller transaction does not deliver or persist" do
    assert {:ok, :accepted} =
             Repo.transaction(fn -> Submission.submit(@attrs, {127, 0, 0, 1}) end)

    assert Repo.aggregate(RegistrationRequest, :count) == 0
    refute_receive {:email, _}
  end
end
