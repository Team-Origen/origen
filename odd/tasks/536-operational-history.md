# #536 — Historial operativo separado
Fuente: https://github.com/Team-Origen/origen/issues/536. Work branch: `feat/536-operational-history`.

## Specs

- S1: «Se registra el inventario del historial actual: datos, filtros, acciones, consultas y permisos de ambos roles.»
- S2: «Profesional y Secretaría pueden acceder al historial operativo en una pantalla separada mediante su navegación autorizada.»
- S3: «Se conserva la información, filtros, acciones y alcance autorizado existentes, sin ampliar permisos.»
- S4: «Mi agenda deja de mostrar el bloque trasladado y conserva su funcionamiento y recorridos de turnos.»
- S5: «Se reutilizan componentes y consultas; no se crea un segundo historial ni una auditoría nueva.»
- S6: «Rutas, enlaces y acceso directo respetan la convención y autorización por rol; no se pierden los parámetros y filtros aplicables.»
- S7: «Las pruebas cubren ambos roles, rechazos de acceso y regresiones de Agenda. Se verifica en navegador el recorrido real, no únicamente mocks.»
- S8: «Se documentan resultados, evidencia sanitizada y toda comprobación fallida, omitida o pendiente antes del cierre.» «Inventario y referencias de componentes reutilizados; capturas sanitizadas antes/después con datos ficticios; resultados de pruebas de ambos roles y restricciones; verificación en navegador de acceso al historial separado y conservación de Agenda. No incluir datos personales reales, credenciales ni tokens.»

## Tasks

- T1 [x] S1–S7 (automatización): inventario, implementación y RED/GREEN; worker + parent; `25e4d12`.
- T2 [blocked] S7–S8: suite, verificación independiente y navegador, evidencia; parent/verifier; `ee2f79f`.

## Log

- L1: Tengo que hacer la issue #536 "Separar el historial operativo de Mi agenda para Profesional y Secretaría". Éste es el link de la issue en el repositorio remoto de github "https://github.com/Team-Origen/origen/issues/536". Lee la issue, también lee la documentación e implementa la separación entre profesional y secretaria para el historial operativo.
- L2: #285 cerrada; #289 abierta, sin PR abierto coincidente detectado. No hay nuevo slice OpenSpec acordado. Rutas role-first `/<rol>/agenda/historial`; `date` continúa solo en Agenda de Profesional y Agenda de Secretaría conserva su estado local.
- L3: `25e4d12` agrupa el recorte vertical de los dos roles con sus pruebas (533 altas, 156 bajas); 0/5 RED en la base por rutas ausentes o historial embebido, 81/81 GREEN focalizado. Evidencia de QA y capturas se registran aparte.
- L4: `ee2f79f` agrega evidencia de Chromium y la regresión de aislamiento de sesión. 82/82 pruebas enfocadas. Suite final: 1264/1265; 35 omitidas y 8 excluidas. Bloqueos de cierre: falla de fecha fija del Resumen Económico reproducida en `e2d7763`, fuera de #536; verificación independiente estática disponible, sin ejecución de ExUnit por falta de un entorno Mix/Hex funcional. Ver `docs/qa/qa-536-historial-operativo.md`.
