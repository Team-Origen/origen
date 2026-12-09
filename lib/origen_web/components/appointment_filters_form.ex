defmodule OrigenWeb.Components.AppointmentFiltersForm do
  @moduledoc """
  Filter and order controls for Secretaría appointment lists.

  Emits `phx-change="filter"` with every value under `filters[...]`, so each
  change carries the full set and no filter replaces another, and
  `phx-click="clear_filters"`. With `date_range` set it also renders the
  inclusive Desde/Hasta inputs; Agenda omits them and keeps its daily navigation.
  """

  use OrigenWeb, :html

  attr :id, :string, required: true
  attr :filters, :map, required: true
  attr :options, :map, required: true
  attr :date_range, :boolean, default: false
  attr :active, :boolean, default: false

  def filters(assigns) do
    ~H"""
    <section
      class="rounded-xl border border-stone-200 bg-white p-5 shadow-sm"
      aria-labelledby={"#{@id}-heading"}
    >
      <div class="flex items-center justify-between">
        <h2 id={"#{@id}-heading"} class="text-lg font-semibold text-[#0A3847]">Filtros</h2>
        <button
          :if={@active}
          type="button"
          id={"#{@id}-clear"}
          phx-click="clear_filters"
          class="rounded-lg border border-stone-300 px-3 py-2 text-sm text-stone-700 hover:bg-stone-50"
        >Limpiar filtros</button>
      </div>

      <form id={@id} phx-change="filter" class="mt-4 grid gap-3 sm:grid-cols-2 lg:grid-cols-3">
        <.select_field
          id={"#{@id}-professional"}
          name="professional"
          label="Profesional"
          value={@filters["professional"]}
          options={@options.professionals}
        />
        <.select_field
          id={"#{@id}-patient"}
          name="patient"
          label="Paciente"
          value={@filters["patient"]}
          options={@options.patients}
        />
        <.select_field
          id={"#{@id}-consultation-type"}
          name="consultation_type"
          label="Tipo de consulta"
          value={@filters["consultation_type"]}
          options={Enum.map(@options.consultation_types, &{&1, &1})}
        />
        <.select_field
          id={"#{@id}-status"}
          name="status"
          label="Estado"
          value={@filters["status"]}
          options={@options.statuses}
        />
        <div :if={@date_range}>
          <label for={"#{@id}-from"} class="block text-xs font-semibold text-stone-700">Desde</label>
          <input
            id={"#{@id}-from"}
            type="date"
            name="filters[from]"
            value={@filters["from"]}
            class="mt-1 w-full rounded-lg border-stone-300 bg-white px-3 py-2 text-sm text-stone-900 [color-scheme:light]"
          />
        </div>
        <div :if={@date_range}>
          <label for={"#{@id}-to"} class="block text-xs font-semibold text-stone-700">Hasta</label>
          <input
            id={"#{@id}-to"}
            type="date"
            name="filters[to]"
            value={@filters["to"]}
            class="mt-1 w-full rounded-lg border-stone-300 bg-white px-3 py-2 text-sm text-stone-900 [color-scheme:light]"
          />
        </div>
        <div>
          <label for={"#{@id}-sort"} class="block text-xs font-semibold text-stone-700">
            Orden por fecha y hora
          </label>
          <select
            id={"#{@id}-sort"}
            name="filters[sort]"
            class="mt-1 w-full rounded-lg border-stone-300 bg-white px-3 py-2 text-sm text-stone-900"
          >
            {Phoenix.HTML.Form.options_for_select(
              [
                {"Ascendente (más antiguos primero)", "asc"},
                {"Descendente (más recientes primero)", "desc"}
              ],
              @filters["sort"]
            )}
          </select>
        </div>
      </form>
    </section>
    """
  end

  attr :id, :string, required: true
  attr :name, :string, required: true
  attr :label, :string, required: true
  attr :value, :string, required: true
  attr :options, :list, required: true

  defp select_field(assigns) do
    ~H"""
    <div>
      <label for={@id} class="block text-xs font-semibold text-stone-700">{@label}</label>
      <select
        id={@id}
        name={"filters[#{@name}]"}
        class="mt-1 w-full rounded-lg border-stone-300 bg-white px-3 py-2 text-sm text-stone-900"
      >
        {Phoenix.HTML.Form.options_for_select([{"Todos", ""} | @options], @value)}
      </select>
    </div>
    """
  end
end
