defmodule Origen.PatientRegistrationIntakeTest do
  use Origen.DataCase, async: false

  alias Origen.{Authorization, PatientRegistration}
  alias Origen.Authorization.Request
  alias Origen.PatientRegistration.RegistrationRequest
  alias Origen.Patients.{PatientProfile, Persona}

  @attrs %{
    email: "  REGISTRO@EXAMPLE.TEST ",
    first_name: "Paciente",
    last_name: "Prueba",
    document_type: "passport",
    document_number: "a-123.45",
    birthdate: ~D[1990-01-01],
    gender: "prefiero_no_decir"
  }
  @opts [rate_limit_satisfied: true]

  test "public intake validates, normalizes and persists without creating an account" do
    for attrs <- [
          %{email: "invalid"},
          %{document_type: "invalid"},
          %{document_type: nil},
          %{birthdate: Date.utc_today()},
          %{gender: nil},
          %{gender: "texto libre"},
          %{first_name: " "}
        ] do
      assert {:error, :denied} = PatientRegistration.request(Map.merge(@attrs, attrs), @opts)
    end

    assert Repo.aggregate(RegistrationRequest, :count) == 0
    assert {:ok, %{request: pending, token: token}} = PatientRegistration.request(@attrs, @opts)
    assert pending.email == "registro@example.test"
    assert pending.document_number == "A12345"
    assert pending.token_digest == :crypto.hash(:sha256, token)
    assert pending.consumed_at == nil
    assert pending.phone == nil
    assert pending.gender == "prefiero_no_decir"
    assert Repo.aggregate(Persona, :count) == 0
    assert Repo.aggregate(PatientProfile, :count) == 0
  end

  test "reg_01 requires complete data and a rate-limit allowance on the public channel" do
    request =
      Request.new(
        operation: {:known, :request_patient_registration},
        subject: {:known, {:channel, :public_possession}},
        account_state: :not_applicable,
        target: {:known, %{state: :pending}},
        scope: {:known, %{data_valid: true, rate_limit_satisfied: true}}
      )

    assert {:allow, :reg_01} = Authorization.decide(request)

    for fact <- [:data_valid, :rate_limit_satisfied] do
      {:known, scope} = request.scope

      assert {:deny, _} =
               Authorization.decide(%{request | scope: {:known, Map.put(scope, fact, false)}})
    end

    for role <- [:administrator, :professional, :secretary, :patient] do
      assert {:deny, _} =
               Authorization.decide(%{
                 request
                 | subject: {:known, {:role, role}},
                   account_state: {:known, :active}
               })
    end
  end
end
