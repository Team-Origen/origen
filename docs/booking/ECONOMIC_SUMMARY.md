# Resumen económico por fecha de turno

`Origen.Booking.economic_summary/4` devuelve un resumen económico de sólo lectura para un único Profesional, un período válido y, opcionalmente, un estado del turno. La pantalla permite consultar la agenda propia como Profesional o seleccionar un Profesional activo como Secretaría.

## API pública

```elixir
Origen.Booking.economic_summary(principal, professional_id, period_params, appointment_status \\ nil)
```

- `principal`: mapa de sesión (`%{session_id: integer(), account_id: integer()}`), `%Origen.Sessions.InternalSession{}` o el mapa producido por `Origen.Sessions.create_session/1`.
- `professional_id`: entero positivo de una cuenta activa con rol `professional`. No acepta listas, mapas, cadenas ni un identificador global.
- `period_params`: la entrada exacta de `Origen.Booking.EconomicSummaryPeriod.validate/1`.
- `appointment_status`: `nil` (Todos, valor predeterminado) o una única cadena: `requested`, `reserved`, `confirmed`, `expired`, `attended`, `cancelled` o `no_show`. `/3` conserva el comportamiento anterior sin filtro. Valores inválidos devuelven `{:error, :invalid_appointment_status}`; no se interpretan como Todos.

Una consulta válida devuelve:

```elixir
{:ok,
 %{
   professional: %{id: professional_id},
   period: %Origen.Booking.EconomicSummaryPeriod{},
   paid: %Decimal{},
   pending: %Decimal{},
   total: %Decimal{}
 }}
```

`paid`, `pending` y `total` son importes ARS exactos. `total` es siempre `paid + pending`; no representa deuda, caja, ingreso neto ni saldo disponible.

## Selector de estado en pantalla

El selector comienza en **Todos** y ofrece Solicitado, Reservado (legado), Confirmado, Vencido, Asistido, Cancelado y Ausente. La selección acota por igual Pagado, Pendiente y Total considerado, sin cambiar las reglas económicas. Volver a Todos elimina sólo esa restricción; conserva el Profesional y el período.

El contexto muestra el estado y período **efectivamente consultados**. Un rango incompleto o inválido conserva los importes y el contexto de la última consulta válida, aunque el selector ya muestre otra elección. La siguiente consulta válida aplica el estado elegido. Los valores de estado forjados se rechazan con un mensaje, sin ampliar la selección a Todos.

Cuando los tres importes son cero, el mensaje indica que no hay **importes elegibles**, no que falten turnos: puede haber precios cero o turnos sin pagos elegibles. No se agregan parámetros de URL, conteos ni un listado de turnos.

## Períodos

La operación reutiliza `EconomicSummaryPeriod.validate/1` sin reinterpretar sus entradas:

- `%{"mode" => "month", "month" => "YYYY-MM"}`: mes calendario completo.
- `%{"mode" => "range", "from" => "YYYY-MM-DD", "to" => "YYYY-MM-DD"}`: rango inclusivo; fechas iguales representan un día completo.
- Los límites son `[period.start_at, period.end_at)` en UTC y se derivan con `:organization_timezone`.
- Los errores de período son `:invalid_period`, `:range_reversed`, `:invalid_timezone`, `:ambiguous_period_boundary` y `:nonexistent_period_boundary`.

## Cálculo

La agregación intersecta el Profesional autorizado, `appointments.start_time` dentro de los límites validados y el estado del turno seleccionado (si no es Todos). Usa una sola consulta agregada sobre el turno y su marca de pago vigente:

| Estado del turno | Marca vigente | Resultado |
| --- | --- | --- |
| `confirmed`, `attended` | `paid` | `paid += final_price_ars` |
| `confirmed`, `attended` | `pending` | `pending += final_price_ars` |
| `cancelled`, `no_show`, `requested`, `reserved`, `expired` | `pending` | Excluido |
| cualquier estado | `paid` | `paid += final_price_ars` |

La fecha del pago no participa. Un pago tardío cambia el resumen del período del turno, no el del mes de cobro. Una reversión elimina el importe de `paid`; sólo un turno que continúe `confirmed` o `attended` vuelve a `pending`. Las acciones históricas revertidas no se suman.

El precio es `appointments.final_price_ars`: refleja las ediciones autorizadas antes del pago y no usa el catálogo ni `snapshot_exact_price_ars`. El precio cero sigue las mismas reglas y aporta `Decimal.new("0")`.

## Autorización y errores

La identidad se revalida en cada llamada mediante `Origen.Sessions.revalidate_principal/2`; no se confían los campos `role` ni una cuenta reclamada por el cliente.

| Situación | Resultado |
| --- | --- |
| Profesional activo y selección propia | Permitido |
| Profesional activo y selección ajena | `{:error, :unauthorized}` |
| Secretaría activa y un Profesional activo existente | Permitido |
| Secretaría con múltiples/todo el centro o selección no entera | `{:error, :invalid_professional_selection}` |
| Selección inexistente, inactiva o que no es Profesional | `{:error, :invalid_professional_selection}` |
| Administrador, Paciente, anónimo, sesión inválida/revocada o cuenta inactiva | `{:error, :unauthorized}` |

La autorización también está declarada en `Origen.Authorization.Rules` como `:read_economic_summary` y se aplica antes de la agregación. Las denegaciones no devuelven importes ni detalles de otros Profesionales.

## Sólo lectura

La operación no escribe turnos, precios, pagos, catálogo ni historial de acciones. Los cambios de estado usados para preparar datos de prueba deben pasar por las operaciones públicas existentes (`record_payment/4`, `revert_payment/4`, `update_final_price/3`, `cancel_appointment/3` y `record_attendance/4`), no por el resumen.
