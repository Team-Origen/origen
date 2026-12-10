defmodule OrigenWeb.AppointmentFiltersTest do
  use ExUnit.Case, async: true

  alias OrigenWeb.AppointmentFilters

  @timezone "America/Argentina/Buenos_Aires"

  # 13:00 UTC is 10:00 in Buenos Aires, so every row stays on its local day.
  defp row(id, attrs) do
    Map.merge(
      %{
        id: id,
        professional_account_id: 1,
        professional_name: "Ana Gómez",
        patient_profile_id: 10,
        patient_name: "Juan Pérez",
        consultation_type_name: "Primera consulta",
        status: "confirmed",
        start_time: ~U[2026-12-01 13:00:00Z]
      },
      Map.new(attrs)
    )
  end

  defp rows do
    [
      row(1, start_time: ~U[2026-12-01 13:00:00Z]),
      row(2,
        professional_account_id: 2,
        professional_name: "Lucía Díaz",
        start_time: ~U[2026-12-02 13:00:00Z]
      ),
      row(3,
        patient_profile_id: 11,
        patient_name: "Sofía Ruiz",
        consultation_type_name: "Control",
        start_time: ~U[2026-12-03 13:00:00Z]
      ),
      row(4, status: "cancelled", start_time: ~U[2026-12-04 13:00:00Z]),
      row(5,
        professional_account_id: 2,
        professional_name: "Lucía Díaz",
        patient_profile_id: 11,
        patient_name: "Sofía Ruiz",
        consultation_type_name: "Control",
        status: "attended",
        start_time: ~U[2026-12-05 13:00:00Z]
      )
    ]
  end

  defp ids(filters),
    do: rows() |> AppointmentFilters.apply(filters, @timezone) |> Enum.map(& &1.id)

  defp filters(overrides, sort \\ "asc"),
    do: Map.merge(AppointmentFilters.defaults(sort), overrides)

  describe "defaults/1" do
    test "starts with every filter empty and the requested initial order" do
      assert AppointmentFilters.defaults("asc") == %{
               "professional" => "",
               "patient" => "",
               "consultation_type" => "",
               "status" => "",
               "from" => "",
               "to" => "",
               "sort" => "asc"
             }

      assert AppointmentFilters.defaults("desc")["sort"] == "desc"
    end
  end

  describe "apply/3 with a single filter" do
    test "without filters returns every row in ascending start order" do
      assert ids(filters(%{})) == [1, 2, 3, 4, 5]
    end

    test "filters by professional" do
      assert ids(filters(%{"professional" => "2"})) == [2, 5]
    end

    test "filters by patient" do
      assert ids(filters(%{"patient" => "11"})) == [3, 5]
    end

    test "filters by consultation type" do
      assert ids(filters(%{"consultation_type" => "Control"})) == [3, 5]
    end

    test "filters by status" do
      assert ids(filters(%{"status" => "cancelled"})) == [4]
    end

    test "filters by an inclusive date range in the organization timezone" do
      assert ids(filters(%{"from" => "2026-12-02", "to" => "2026-12-04"})) == [2, 3, 4]
      assert ids(filters(%{"from" => "2026-12-04"})) == [4, 5]
      assert ids(filters(%{"to" => "2026-12-01"})) == [1]
    end

    test "uses the local day, not the UTC day, for the date range" do
      # 02:00 UTC on Dec 6 is still Dec 5 at 23:00 in Buenos Aires.
      late = row(6, start_time: ~U[2026-12-06 02:00:00Z])

      assert [late]
             |> AppointmentFilters.apply(filters(%{"to" => "2026-12-05"}), @timezone)
             |> Enum.map(& &1.id) == [6]
    end

    test "an inverted date range has no matches" do
      assert ids(filters(%{"from" => "2026-12-05", "to" => "2026-12-01"})) == []
    end

    test "ignores an unparsable date instead of failing" do
      assert ids(filters(%{"from" => "not-a-date"})) == [1, 2, 3, 4, 5]
    end
  end

  describe "apply/3 combining filters" do
    test "returns only rows that satisfy every active filter" do
      assert ids(
               filters(%{
                 "professional" => "2",
                 "patient" => "11",
                 "consultation_type" => "Control",
                 "status" => "attended",
                 "from" => "2026-12-05",
                 "to" => "2026-12-05"
               })
             ) == [5]
    end

    test "combinations without matches return an empty list" do
      assert ids(filters(%{"professional" => "1", "patient" => "11", "status" => "attended"})) ==
               []
    end
  end

  describe "apply/3 ordering" do
    test "descending order reverses the filtered result by start time" do
      assert ids(filters(%{}, "desc")) == [5, 4, 3, 2, 1]
      assert ids(filters(%{"professional" => "2"}, "desc")) == [5, 2]
    end

    test "ties on start time are broken by id in the chosen direction" do
      same = ~U[2026-12-01 13:00:00Z]
      tied = [row(8, start_time: same), row(7, start_time: same)]

      assert tied |> AppointmentFilters.apply(filters(%{}), @timezone) |> Enum.map(& &1.id) ==
               [7, 8]

      assert tied
             |> AppointmentFilters.apply(filters(%{}, "desc"), @timezone)
             |> Enum.map(& &1.id) == [8, 7]
    end
  end

  describe "normalize/2" do
    test "keeps known keys, drops unknown ones and falls back to the default order" do
      assert AppointmentFilters.normalize(
               %{"professional" => "2", "sort" => "sideways", "evil" => "x"},
               "desc"
             ) == filters(%{"professional" => "2"}, "desc")
    end

    test "changing one filter keeps the remaining ones" do
      current = filters(%{"professional" => "2", "status" => "attended"})

      assert AppointmentFilters.normalize(Map.put(current, "status", ""), "asc") ==
               filters(%{"professional" => "2"})
    end
  end

  describe "active?/1" do
    test "is true only when a filter other than the order is set" do
      refute AppointmentFilters.active?(filters(%{}, "desc"))
      assert AppointmentFilters.active?(filters(%{"status" => "cancelled"}))
    end
  end

  describe "prune/2" do
    test "drops selected values that are no longer among the options and keeps the rest" do
      options = AppointmentFilters.options(rows())

      current =
        filters(
          %{
            "professional" => "2",
            "patient" => "99",
            "consultation_type" => "Gone",
            "status" => "requested",
            "from" => "2026-12-01"
          },
          "desc"
        )

      assert AppointmentFilters.prune(current, options) ==
               filters(%{"professional" => "2", "from" => "2026-12-01"}, "desc")
    end
  end

  describe "options/1 labels" do
    test "sorts labels ignoring accents and case" do
      options =
        AppointmentFilters.options([
          row(1, professional_account_id: 1, professional_name: "Gómez Ana"),
          row(2, professional_account_id: 2, professional_name: "Álvarez Luis"),
          row(3, professional_account_id: 3, professional_name: "díaz Sol")
        ])

      assert Enum.map(options.professionals, &elem(&1, 0)) ==
               ["Álvarez Luis", "díaz Sol", "Gómez Ana"]
    end

    test "numbers repeated labels so each option stays distinguishable" do
      options =
        AppointmentFilters.options([
          row(1, patient_profile_id: 12, patient_name: "Paciente no identificado"),
          row(2, patient_profile_id: 10, patient_name: "Juan Pérez"),
          row(3, patient_profile_id: 11, patient_name: "Paciente no identificado")
        ])

      assert options.patients == [
               {"Juan Pérez", "10"},
               {"Paciente no identificado (1)", "11"},
               {"Paciente no identificado (2)", "12"}
             ]
    end
  end

  describe "options/1" do
    test "derives sorted, unique options only from the loaded rows" do
      options = AppointmentFilters.options(rows())

      assert options.professionals == [{"Ana Gómez", "1"}, {"Lucía Díaz", "2"}]
      assert options.patients == [{"Juan Pérez", "10"}, {"Sofía Ruiz", "11"}]
      assert options.consultation_types == ["Control", "Primera consulta"]

      assert options.statuses == [
               {"Asistió", "attended"},
               {"Cancelado", "cancelled"},
               {"Confirmado", "confirmed"}
             ]
    end
  end
end
