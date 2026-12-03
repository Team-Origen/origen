# #539 — Filtro por estado del turno en el resumen económico

**Decisión del responsable:** selector de un solo estado a la vez, con «Todos» inicial. El filtro acota por igual Pagado, Pendiente y Total considerado, sin alterar el período, las reglas económicas ni los permisos. Esta decisión está aprobada para implementación; **esta página no certifica código ni pruebas ejecutadas**.

## Recorrido acordado

1. Profesional consulta su propio resumen; Secretaría selecciona un Profesional autorizado. El primer resultado usa «Todos» y coincide exactamente con el resumen anterior a #539.
2. El selector ofrece «Todos», «Solicitado» (`requested`), «Reservado» (`reserved`, legado), «Confirmado» (`confirmed`), «Vencido» (`expired`), «Asistido» (`attended`), «Cancelado» (`cancelled`) y «Ausente» (`no_show`). Una elección restringe el universo a **ese único estado**, intersectado con el Profesional y el período ya autorizados. No se combinan estados; «Todos» quita la restricción. No se agregan parámetros a la URL.
3. Los tres importes resultan de **la misma selección**: Pagado incluye toda marca pagada dentro del universo elegido, incluso cancelados y ausentes; Pendiente incluye únicamente confirmados o asistidos con marca pendiente; Total considerado = Pagado + Pendiente. El estado del turno no es el estado del pago. No se muestran obligaciones nuevas, caja, deuda ni saldo.
4. El texto de contexto indica el estado **efectivamente consultado**, junto con el período consultado. Cambiar de estado vuelve a consultar; mes/rango, cambio de Profesional y restablecimiento a «Todos» conservan su comportamiento previo y aplican el estado elegido al siguiente resultado válido. Los cambios incompletos o inválidos del rango no atribuyen importes anteriores a un filtro o período nuevo.
5. Sin coincidencias, los tres importes muestran ARS 0 y se explica que no hay importes elegibles para el estado/período seleccionado. Cero también puede corresponder a turnos de importe cero o a estados sin pago elegible: el mensaje no afirma que no existan turnos. Las selecciones inválidas no se aceptan ni amplían silenciosamente a «Todos».

## Límites y coordinación

- `#288` y sus hijas `#388`–`#391` están cerradas; [contrato #388](388-resumen-economico-por-fecha-turno.md), [resumen existente](../../booking/ECONOMIC_SUMMARY.md) y [OpenSpec, slice histórico 13/17](../../../openspec/changes/health-center-beta-core/specs/payments-and-period-summary/spec.md) preservan la fecha del turno, el pago vigente y los roles. No se cambia la especificación económica por introducir una selección de lectura.
- `#492` está abierta y es dueña de cantidades en las tarjetas y de la evaluación condicionada de «Ver turno». El resumen actual sólo tiene tres tarjetas de importes; **no tiene un listado de turnos**. #539 no crea listado, conteos, gráficos, modal de pago ni duplicación de #492. Si #492 incorpora tarjetas o listados antes de integrar #539, reconciliar su universo filtrado antes de declarar terminada esta issue.
- Sin filtros nuevos por fecha, rutas, persistencia, cambios de estado/pago, accesos del Administrador o informes globales. Las mejoras de claridad aprobadas son sólo contexto del estado consultado y explicación correcta de importes cero; otras propuestas quedan para decisión aparte.

## Matriz de comprobación pendiente

| Caso | Resultado esperado |
| --- | --- |
| «Todos» y restablecer | Igualdad exacta con los tres importes anteriores; mismo Profesional y período. |
| Cada estado seleccionado | Importes sólo de turnos de ese estado; `paid + pending = total`; pagados cancelados/ausentes se conservan al elegirlos. |
| `requested`, `reserved`, `expired`, `cancelled`, `no_show` impagos | No aportan a Pendiente; cualquier pagado conserva su aporte a Pagado. |
| Día o rango sin importes elegibles, precios cero | Tres importes cero y mensaje que no confunde importes con existencia de turnos. |
| Cambios de período, rango inválido, cambio de Profesional | Controles de fecha intactos; contexto y resultados del último filtro/período válido; sin importes de otra agenda. |
| Profesional ajeno, Secretaría sin selección/selección forjada, Administrador, sesión revocada | Denegación existente; nunca se devuelven importes ajenos. |
| Navegador real con datos ficticios y rol Profesional/Secretaría | Selector, restablecimiento, tarjetas y estados vacíos observados; documentar también lo omitido o bloqueado. |

**Evidencia disponible:** lectura de #288 y #388–#391, #492 y código/documentación existentes; ninguna prueba nueva ejecutada ni verificación en navegador de #539 a la fecha de este contrato.
