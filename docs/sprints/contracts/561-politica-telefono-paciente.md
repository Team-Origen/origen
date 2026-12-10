# #561 — Teléfono de contacto del paciente

El teléfono es **obligatorio sólo en el alta asistida** por Secretaría o Profesional y **opcional en la finalización autónoma del perfil**. Un valor informado debe tener un formato plausible; no se exige verificarlo para reservar. [Decisión aprobada en #561](https://github.com/Team-Origen/origen/issues/561#issuecomment-7489801174).

## Regla por recorrido

| Recorrido | Vacío u omitido | Valor informado | Momento de guardado |
| --- | --- | --- | --- |
| Secretaría, alta asistida | Rechazado: «no puede estar en blanco». | Se valida antes de registrar. | Al confirmar el alta. |
| Profesional, alta asistida | Rechazado como dato obligatorio. | Se valida al seleccionar el paciente y nuevamente en backend. | Sólo al confirmar el turno; seleccionar no crea una persona. |
| Finalización autónoma | Permitido; un perfil nuevo puede completarse sin teléfono. | Se valida antes de completar. | Al completar el perfil mediante la operación existente. |

La ruta `/patient/profile/complete` continúa denegada, incluso para pacientes autenticados. La política autónoma describe la operación y su componente existente: **no habilita autoedición** ni una nueva ruta. Las pruebas del componente se ejecutan con montaje aislado, no eludiendo permisos en producción.

## Formato y errores

- Entre **6 y 20 dígitos ASCII**, con `+` inicial opcional; admite espacios, guiones, puntos y paréntesis. Ejemplo: `+54 (11) 4444-5555`.
- Rechaza letras, signos sin dígitos, extensiones y cantidades de dígitos fuera del rango. Mensaje: «debe ser un teléfono válido de entre 6 y 20 dígitos».
- Valida plausibilidad, no existencia, titularidad, país ni capacidad de recibir mensajes. No impone un formato nacional ni exclusividad: puede compartirse un teléfono familiar.
- No normaliza ni reescribe masivamente los números guardados. Omitir el dato al completar no solicita borrar un teléfono preexistente. El vacío del formulario autónomo se omite del changeset; no representa una función de borrado.
- Un valor inválido no crea la identidad ni completa el perfil. El montaje autónomo puede crear previamente el perfil pendiente asociado al correo; eso no equivale a completar la identidad.

## Usos actuales y límites

El teléfono se guarda como contacto en `PatientProfile.phone`; el campo de `Persona` es virtual para validar la entrada. No es el identificador documental ni una credencial de ingreso. El acceso del paciente sigue basado en correo y magic link; el alta asistida no crea por sí sola acceso personal.

Existe un recorrido separado de verificación telefónica y el indicador `phone_verified`. Registrar o completar un perfil no lo marca como verificado ni incorpora ese recorrido como condición de reserva. La implementación existente de desafíos entrega el código por correo mediante Swoosh/local mailbox; esta política no promete SMS, WhatsApp ni recordatorios automáticos.

Quedan fuera: cuentas de personal, permisos, URLs, mecanismo de verificación, migraciones de datos y cambios en las reglas de reserva. Se conservan las [convenciones de URLs](../../navigation/URL_CONVENTIONS.md).

## Pruebas y revisión

La validación compartida del backend corresponde a T2, commit `0ca45cb`. T3 alinea etiquetas y ayudas, hace visibles los errores devueltos por el backend y conserva la opcionalidad autónoma.

| Archivo de pruebas | Evidencia protegida |
| --- | --- |
| `secretary_patient_live_test.exs` | Etiqueta obligatoria, ayuda, atributo `required`, rechazo vacío/inválido sin crear persona y altas válidas existentes. |
| `patient_profile_completion_live_test.exs` | Etiqueta opcional, rechazo inválido, finalización aislada sin teléfono, ausencia de textos que exijan verificar para reservar y denegación de ruta conservada. |
| `secretary_booking_integration_test.exs` | Formulario real del Profesional: rechazo inválido, corrección con formato admitido sin guardar anticipadamente; recorridos reales de reserva asistida de Secretaría. |

Comprobación enfocada:

```sh
mix test test/origen_web/live/secretary_patient_live_test.exs test/origen_web/live/patient_profile_completion_live_test.exs test/origen_web/live/secretary_booking_integration_test.exs
```

Las pruebas LiveView verifican HTML, eventos y persistencia, no el diseño visual ni la validación nativa de un navegador. No se realizó una sesión de navegador real. La reversión de T3 se limita a sus tres LiveViews, tres archivos de pruebas y este contrato; no requiere migraciones ni revertir la política del backend de T2.
