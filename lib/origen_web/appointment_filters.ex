defmodule OrigenWeb.AppointmentFilters do
  @moduledoc """
  Combinable filters and ordering for appointment lists shown to Secretaría.

  Filters run in memory over rows already returned by the authorized
  `Origen.Booking.list_appointment_history/1` query, so they can only narrow
  the authorized scope. Options are derived from those same rows, which keeps
  the selectors from exposing anything outside that scope. Nothing here reads
  or writes appointment data.

  Every active filter must match (intersection). Rows are ordered by start
  time, ties broken by id, in the direction given by `"sort"`.
  """

  alias OrigenWeb.Components.AppointmentState

  @filter_keys ~w(professional patient consultation_type status from to)
  @sort_values ~w(asc desc)

  @type filters :: %{optional(String.t()) => String.t()}

  @doc "Empty filters with the given initial order (`\"asc\"` or `\"desc\"`)."
  @spec defaults(String.t()) :: filters()
  def defaults(sort) when sort in @sort_values do
    @filter_keys |> Map.new(&{&1, ""}) |> Map.put("sort", sort)
  end

  @doc "Keeps only known keys as strings; an unknown order falls back to `default_sort`."
  @spec normalize(map(), String.t()) :: filters()
  def normalize(params, default_sort) when is_map(params) do
    filters =
      Map.new(@filter_keys, fn key ->
        {key, params |> Map.get(key, "") |> to_param()}
      end)

    sort = Map.get(params, "sort")
    Map.put(filters, "sort", if(sort in @sort_values, do: sort, else: default_sort))
  end

  @doc """
  Clears selected values that are no longer among `options`, for example after
  a reload removes the last row with that status, so no filter stays active
  behind a selector that shows "Todos". Dates and order are kept.
  """
  @spec prune(filters(), map()) :: filters()
  def prune(filters, options) do
    allowed = %{
      "professional" => values(options.professionals),
      "patient" => values(options.patients),
      "consultation_type" => options.consultation_types,
      "status" => values(options.statuses)
    }

    Enum.reduce(allowed, filters, fn {key, values}, acc ->
      if Map.get(acc, key, "") in ["" | values], do: acc, else: Map.put(acc, key, "")
    end)
  end

  defp values(pairs), do: Enum.map(pairs, &elem(&1, 1))

  @doc "True when any filter other than the order is set."
  @spec active?(filters()) :: boolean()
  def active?(filters), do: Enum.any?(@filter_keys, &(Map.get(filters, &1, "") != ""))

  @doc "Applies every active filter and sorts the result."
  @spec apply([map()], filters(), String.t()) :: [map()]
  def apply(rows, filters, timezone) do
    from = parse_date(filters["from"])
    to = parse_date(filters["to"])

    rows
    |> Enum.filter(fn row ->
      matches?(row.professional_account_id, filters["professional"]) and
        matches?(row.patient_profile_id, filters["patient"]) and
        matches?(row.consultation_type_name, filters["consultation_type"]) and
        matches?(row.status, filters["status"]) and
        within_range?(row.start_time, from, to, timezone)
    end)
    |> Enum.sort_by(&{DateTime.to_unix(&1.start_time, :microsecond), &1.id}, sort_order(filters))
  end

  @doc "Select options derived from the loaded rows, as `{label, value}` pairs."
  @spec options([map()]) :: %{
          professionals: [{String.t(), String.t()}],
          patients: [{String.t(), String.t()}],
          consultation_types: [String.t()],
          statuses: [{String.t(), String.t()}]
        }
  def options(rows) do
    %{
      professionals: labelled(rows, &{&1.professional_name, &1.professional_account_id}),
      patients: labelled(rows, &{&1.patient_name, &1.patient_profile_id}),
      consultation_types:
        rows
        |> Enum.map(& &1.consultation_type_name)
        |> Enum.reject(&blank?/1)
        |> Enum.uniq()
        |> Enum.sort_by(&sort_key/1),
      statuses:
        labelled(rows, fn row -> {AppointmentState.lifecycle_label(row.status), row.status} end)
    }
  end

  defp labelled(rows, fun) do
    rows
    |> Enum.map(fun)
    |> Enum.reject(fn {_label, value} -> blank?(value) end)
    |> Enum.map(fn {label, value} -> {to_string(label), to_param(value)} end)
    |> Enum.uniq_by(fn {_label, value} -> value end)
    |> Enum.sort_by(fn {label, value} -> {sort_key(label), value_key(value)} end)
    |> number_repeated_labels()
  end

  # Labels that repeat (e.g. several "Paciente no identificado") get an ordinal
  # suffix so options stay distinguishable without exposing internal ids.
  defp number_repeated_labels(pairs) do
    counts = Enum.frequencies_by(pairs, &elem(&1, 0))

    {numbered, _seen} =
      Enum.map_reduce(pairs, %{}, fn {label, value}, seen ->
        if counts[label] > 1 do
          n = Map.get(seen, label, 0) + 1
          {{"#{label} (#{n})", value}, Map.put(seen, label, n)}
        else
          {{label, value}, seen}
        end
      end)

    numbered
  end

  # Accent- and case-insensitive key, so "Álvarez" sorts before "Gómez".
  defp sort_key(label) do
    label
    |> :unicode.characters_to_nfd_binary()
    |> String.replace(~r/\p{Mn}/u, "")
    |> String.downcase()
  end

  defp value_key(value) do
    case Integer.parse(value) do
      {int, ""} -> {0, int, value}
      _ -> {1, 0, value}
    end
  end

  defp matches?(_value, ""), do: true
  defp matches?(_value, nil), do: true
  defp matches?(value, expected), do: to_param(value) == expected

  defp within_range?(_start, nil, nil, _timezone), do: true

  defp within_range?(%DateTime{} = start, from, to, timezone) do
    date = start |> DateTime.shift_zone!(timezone) |> DateTime.to_date()

    (is_nil(from) or Date.compare(date, from) != :lt) and
      (is_nil(to) or Date.compare(date, to) != :gt)
  end

  defp within_range?(_start, _from, _to, _timezone), do: false

  defp parse_date(value) when is_binary(value) do
    case Date.from_iso8601(value) do
      {:ok, date} -> date
      {:error, _} -> nil
    end
  end

  defp parse_date(_value), do: nil

  defp sort_order(%{"sort" => "desc"}), do: :desc
  defp sort_order(_filters), do: :asc

  defp to_param(nil), do: ""
  defp to_param(value) when is_binary(value), do: value
  defp to_param(value) when is_atom(value) or is_integer(value), do: to_string(value)
  defp to_param(_value), do: ""

  defp blank?(value), do: value in [nil, ""]
end
