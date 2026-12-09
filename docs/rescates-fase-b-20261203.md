# MIMOS — Rescate, búsqueda comunitaria y avistamientos
## Entrega Fase B: estructura, seguridad, RPC y medios (03-12-2026)

Rama obligatoria: `feature/perfiles-mascotas`. No modificar `main`.

La fuente de requisitos es **MIMOS - Especificacion tecnica - Rescate y avistamientos - 03-12-2026.pdf**, aprobada para avanzar en Fase B. Esta entrega **no habilita todavía un formulario de rescate real en la interfaz ni el mapa**: corresponden a las fases C y D. `ayuda.js` y los avisos antiguos siguen siendo prototipos locales, identificados como tales.

### Estructura entregada

- `mimo_rescates_privado.casos`: autor, tipo (rescate/perdido/encontrado), situación, custodia, especie, necesidad, ubicación pública/privada y estados; «a salvo» no implica cierre.
- `avistamientos`: autor, fecha observada y fecha de informe, ubicación privada separada, nota, revisión inicial `sin_verificar`, revisor y motivo.
- `colaboradores`: invitación y aceptación individual, alcances específicos y revocación.
- `novedades`: actualizaciones cronológicas.
- `medios`: fotografías vinculadas a casos y avistamientos, consentimiento del autor y estado de publicación.
- `seguidores`: por búsqueda, preferencias de alertas internas y autorización futura de push.
- `notificaciones`: avisos internos por avistamiento y novedades. No envía push todavía.
- `denuncias`: reportes relacionados con casos o avistamientos; límite de repetición por usuario.
- `auditoria`: registro de acciones, sin UPDATE/DELETE, no accesible directamente para usuarios comunes.

Todas las tablas están en un **esquema privado con RLS activado y sin políticas de acceso directo** para `anon` ni `authenticated`. Las operaciones pasan por RPC con controles por `auth.uid()`, confirmación de correo, propiedad del caso, roles, consentimiento, límites por hora y permisos de colaborador.

### API

`public.mimo_rescates_v1(accion,datos)`: crear/listar/ver/editar casos, ubicaciones privadas solo a responsables, novedades, invitar/aceptar/revocar colaboradores, seguir/silenciar/dejar de seguir, avistamientos, revisión humana, estados, cierres, denuncias, ocultación por moderadores, reserva y confirmación de fotografías y consultas de notificaciones. `public.mimo_rescates_foto_retirar_v1` permite retirar un archivo con auditoría.

`rescate-api.js` es el **cliente JavaScript reutilizable** listo para conectar las pantallas. Utiliza el cliente Supabase ya instalado; el procesado fotográfico reexporta JPEG mediante canvas para retirar EXIF antes de subir y reduce a un máximo de 500 KB. No existe otro mecanismo de autenticación.

### Ubicación, moderación y verificación

- La API pública muestra localidad y únicamente la zona que no se haya marcado sensible; por defecto la ubicación se trata como sensible.
- Las coordenadas exactas y referencias particulares no salen en las respuestas públicas, tampoco por las consultas de avistamientos.
- Un avistamiento aparece **sin verificar** aun cuando tenga una foto. Se guarda la fecha observada separada de la informada. No existe inferencia de trayectorias.
- Los cierres admiten familia recuperada, resguardado, derivado y «Final no feliz» provisional; este último exige confirmación reforzada.
- Un colaborador revocado no puede escribir novedades, aprobar avistamientos ni cerrar el caso.
- **Los archivos del nuevo bucket son privados.** La política de Storage exige la ruta exacta reservada y el usuario autorizado. La comprobación de lectura respeta propiedad, autorización vigente y estado del contenido.
- **Publicación pública de fotografías bloqueada por trigger hasta verificar saneado en servidor**. El canvas es útil para EXIF, pero no es una garantía ante clientes alterados. La Fase C/E deberá completar un procesador confiable y las reglas de revisión humana antes de habilitar fotos públicas. La función de publicación no puede saltarse ese bloqueo.

### Archivos creados

`rescate-api.js`

Migraciones:

1. `migrations/20261203_rescates_fase_b_01_esquema.sql`
2. `migrations/20261203_rescates_fase_b_02_api.sql`
3. `migrations/20261203_rescates_fase_b_03_storage.sql`
4. `migrations/20261203_rescates_fase_b_04_retirar_fotos.sql`
5. `migrations/20261203_rescates_fase_b_05_validar_ruta_archivo.sql`
6. `migrations/20261203_rescates_fase_b_06_publicacion_foto_segura.sql`

**En un proyecto nuevo** aplicar `01`, `02`, `03`, `04` y `06`; la migración `05` es la corrección histórica aplicada al proyecto conectado, incorporada ya en `03` y `04`. En el proyecto actual se aplicaron las seis en orden.

Pruebas:

- `tests/rescates_fase_b_integracion.sql`
- `tests/rescates_fase_b_denegaciones.sql`
- `tests/rescates_fase_b_fotos_publicacion.sql`

### Resultados verificados

- **3 migraciones iniciales y 3 endurecimientos** aplicados correctamente en Supabase.
- Pruebas reversibles con **tres cuentas confirmadas**: creación de caso, confirmación de publicación, avistamiento de tercero, fecha observada, alertas internas al autor/seguidores, aceptación y revocación de colaborador, denegación de ediciones ajenas, «a salvo» sin cerrar, cierre «Final no feliz» con consentimiento, auditoría y ubicación sensible no divulgada.
- Prueba de denegaciones: usuarios ajenos sin acceso a fotos privadas ni edición/moderación, rutas de Storage arbitrarias rechazadas, retirada propia auditada y preferencias de seguimiento.
- Prueba de fotografía: **no se puede pasar a público una imagen sin saneado acreditado en el servidor**.
- Se verificó que la función RPC no tiene permiso para `anon` y que `authenticated` no tiene `SELECT` ni `INSERT` directo sobre la tabla de casos.
- SQL de las migraciones comprobado antes de aplicarse.
- Todas las operaciones de prueba se hicieron dentro de `BEGIN ... ROLLBACK` sin conservar avisos ficticios.

### Limitaciones y fases siguientes

**Fase C:** formulario de alta rápida con foto o descripción manual, revisión, borradores recuperables, estados y novedades; vinculación con la mensajería real ya existente en `mimo_v13_privado`. Aquí se definirá la experiencia para personas sin perfil completo.

**Fase D:** interfaz comunitaria de avistamientos, mapa Leaflet y cronología sin rutas, filtros, seguimiento, revisión y moderación administrativa.

**Fase E:** servicios push opt-in (incluyendo permisos denegados), protección antiabusos adicional, validación/saneado real de imágenes en servidor, pruebas con dos sesiones reales desde teléfonos, QA móvil y escritorio, revisión de políticas de retención y publicación gradual.

**No probado aún:** subida física de fotos desde Android, publicación de un caso en el navegador y recepción de mensajes entre cuentas a través de este módulo. El backend y la notificación interna se probaron mediante transacciones SQL, no de extremo a extremo desde clientes.

No modificar `main`; no copiar ni convertir automáticamente avisos locales: migrar solo tras diseñar consentimiento y evitar duplicados.
