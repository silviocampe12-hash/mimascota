# MIMOS — Rescate, búsqueda comunitaria y avistamientos
## Fases C, D y E · 03-12-2026

**Fuente principal:** `MIMOS - Especificacion tecnica - Rescate y avistamientos - 03-12-2026.pdf` (5 páginas; decisiones de arquitectura y privacidad aprobadas).

**Repositorio:** `silviocampe12-hash/mimascota`  
**Rama exclusiva de implementación:** `feature/perfiles-mascotas`. No se modificó `main` ni se publicaron los cambios de la interfaz en el sitio GitHub Pages basado en `main`.

### Fase C — Crear, publicar, seguir y gestionar rescates

**Implementado y conectado:**

- Dos entradas de navegación: `#ayuda` para rescates y `#perdidos` para búsquedas. No se publican automáticamente los prototipos anteriores: quedan en `#ayuda-local` y `#perdidos-local`.
- Formulario guiado en `#rescate/crear` con cinco pantallas: situación y custodia, localidad y referencia privada, especie con fotos opcionales o descripción manual, ayuda necesaria, revisión y publicación. Permite continuar sin fotos y sin información desconocida. Borradores de texto de sesión por cuenta; las fotos permanecen en memoria hasta el envío.
- Vínculo **opcional** con una mascota del perfil actual, validado del lado servidor; no se aceptan identificadores de otras cuentas ni se publican IDs privados.
- Ficha de caso `#rescate/caso/:id`: estado, historial, fotos accesibles, novedades, corrección de la necesidad y referencia privada, seguimiento, denuncias y cierres con desenlaces. El cierre «Final no feliz» requiere confirmación reforzada; también se admite mantener activo un caso resguardado o derivado.
- Contacto con el autor mediante la **misma mensajería `mimo_v13` de MIMOS**, incluyendo sus solicitudes de mensajes y bloqueos. No se muestran automáticamente correos ni teléfonos.
- Colaboradores buscados en cuentas MIMOS, invitación aceptada individualmente, permisos granulares y revocación inmediata comprobada en servidor. La edición y la publicación de novedades son autorizaciones diferentes.
- Invitaciones recibidas y seguimientos en `#rescate/seguimientos`; estados de lectura y bandeja interna `#rescate/notificaciones`.

**Archivos:** `rescate-formulario.js`, `rescate-ficha.js`, `rescate-vistas.js`, `rescate-api.js`.

### Fase D — Avistamientos, mapa, cronología y moderación

- Formulario `#rescate/avistar/:id` con hora observada, localidad, zona general, referencia exacta privada, notas y foto opcional con vista previa. Los reportes nacen **sin verificar**, incluso cuando incluyen fotos.
- Mapa `#rescate/mapa` con **centros municipales/localidades aproximados**, nunca puntos exactos sensibles. Geocodificación Open-Meteo, Leaflet existente y filtros por estado de revisión, foto pública y fecha. Las fechas observada e informada se muestran por separado, sin rutas de desplazamiento inferidas.
- Moderación `#rescate/moderacion` integrada en Administración: denuncias, ocultación, resolución y restauración de casos ocultos. Toda acción administrativa sensible requiere motivo y deja auditoría.
- Fotos públicas requieren consentimiento expreso del aportante, saneado JPEG en servidor y revisión humana del responsable; para avistamientos, primero debe revisarse el propio avistamiento.

**Archivos:** `rescate-mapa.js`, `rescate-vistas.js`, `rescate-ficha.js`, `rescate-estilos.css`, `admin.js`, `menu-unificado.js`.

### Fase E — Seguridad, notificaciones y preparación de producción

**Supabase**:
- Tablas privadas y API para rescates, avistamientos, colaboradores, seguidores, notificaciones, denuncias y auditoría, sin acceso directo de `anon` ni `authenticated`. La API exige sesión confirmada, verifica pertenencia o permisos, respeta bloqueos y aplica límites conservadores de frecuencia.
- Storage privado `mimo-rescates-v1`, JPG máximo 500 KB y rutas reservadas por servidor.
- Función Edge `rescate-fotos`: autenticación real, lectura de objeto privado, decodificación de píxeles JPEG con `jpeg-js`, regeneración independiente de metadatos EXIF, verificación del archivo y registro seguro `saneada_en`. Un usuario común no puede establecer ese indicador directamente. La publicación posterior es explícita y revisada.
- Suscripciones Web Push de hasta cuatro dispositivos por cuenta, consentimiento por búsqueda, cola privada y limitación de hasta un envío cada diez minutos por dispositivo/caso; reintentos y baja de suscripciones caducadas.
- Función Edge `rescate-push` con VAPID privado y token de ejecución en **Supabase Vault**, no en GitHub; despacho periódico con `pg_cron` y `pg_net` cada minuto.
- Service Worker `rescate-sw.js` registra avisos genéricos y dirige a los casos. Las alertas internas funcionan aunque el dispositivo rechace push o no lo soporte.

**Frontend y navegación:** `rescate-push.js`, `rescate-sw.js`, `rescate-api.js`, `rescate-estilos.css`, `aplicacion.js`, `sesion.js`, `app.js`, `index.html`, `ayuda.js`. Se conservaron las rutas previas bajo nombres nuevos, sin borrar los registros locales existentes.

### Migraciones nuevas aplicadas tras Fase B

- `20261203_rescates_fase_c_d_consultas.sql` + parche de alias SQL `20261203_rescates_fase_c_d_alias_fix.sql`.
- `20261203_rescates_fase_c_permisos_media.sql`, `20261203_rescates_fase_c_vinculo_mascota.sql`.
- `20261203_rescates_fase_d_moderacion_restaurar.sql`.
- `20261203_rescates_fase_e_push.sql` + `20261203_rescates_fase_e_push_worker_fix.sql`, `20261203_rescates_fase_e_push_cron.sql`, `20261203_rescates_fase_e_alertas_estado.sql`.
- `20261203_rescates_fase_e_saneado_fotografias.sql`.

**Importante sobre migraciones:** los archivos base de esta rama se actualizaron para incorporar las correcciones. Los parches se conservan como historial de cambios del proyecto conectado. En una base nueva, las migraciones deben aplicarse en orden controlado, sin ejecutar dos veces definiciones ya consolidadas si no corresponde.

### Pruebas efectivamente ejecutadas

Todas las pruebas SQL se ejecutaron en transacciones con `ROLLBACK`, sobre cuentas confirmadas, sin dejar casos de prueba.

| Requisito | Evidencia |
|---|---|
| Permisos entre tres cuentas, casos, novedades, avistamientos | `tests/rescates_fase_b_integracion.sql` — aprobado |
| Bloqueos, prohibiciones y fotografías privadas | `tests/rescates_fase_b_denegaciones.sql` — aprobado después de corregir validación de rutas |
| Fotografías sin saneado no publicables | `tests/rescates_fase_b_fotos_publicacion.sql` — aprobado |
| Mapa, invitaciones, seguimiento, auditoría y reapertura | `tests/rescates_fases_c_d_integracion.sql` — aprobado |
| Saneado, autorización y revisión para foto de avistamiento | `tests/rescates_fotos_revision_publicacion.sql` — aprobado con almacenamiento simulado dentro de transacción |
| Cambios de estado, cierre y preferencias internas | `tests/rescates_fase_e_alertas_estado.sql` — aprobado |
| Moderación, ocultación, restauración, autor no privilegiado | `tests/rescates_fase_d_moderacion_restaurar.sql` — aprobado |
| Mascota propia y rechazo de mascota ajena | `tests/rescates_vinculo_mascota_propietario.sql` — aprobado |
| Opt-in, cola por avistamiento, worker y estado entregado | `tests/rescates_fase_e_push_integracion.sql` — aprobado; no se envió a dispositivo real |
| Formulario guiado | Prueba DOM simulada: 9/9, incluyendo consentimiento y foto opcional |
| Mensajería existente `mimo_v13('enviar')` | Prueba transaccional entre dos cuentas: devuelve objeto, sin conservar mensaje |
| Procesador JPEG Edge `rescate-fotos` | Autoprueba por HTTP 200: JPEG válido con segmento EXIF APP1 inyectado, resultado regenerado sin EXIF (`exif_eliminado:true`) |
| Despacho Web Push Edge y cron | HTTP 200 con cola vacía, `cron.job` activo; worker probó cola temporal y resultado |
| JavaScript y referencias de versiones | Sintaxis comprobada en módulos principales, sesión única y rutas actualizadas |

### Limitaciones: no declarar «probado» antes de comprobar

- **Falta prueba visual real con navegador Android y escritorio.** Se prepararon CSS móvil, contraste, accesibilidad y reducción de movimiento, y hubo pruebas de DOM simulado, pero todavía no se ejecutó una sesión manual completa en esos dispositivos.
- **Falta envío push real a un dispositivo suscripto.** El sistema de servidor, cola y cron pasó, pero la recepción visible depende del permiso, navegador y entrega del proveedor.
- **Falta subir fotografías reales desde un navegador autenticado y medir los tiempos/compatibilidad del procesador Edge en Android.** Su autoprueba EXIF pasó, pero no equivale a una prueba punta a punta.
- La geocodificación del mapa depende de un servicio externo y representa el **centro de localidades**, nunca coordenadas privadas.
- **Retención de auditoría y política legal definitiva**, incluidos derechos de supresión, deben definirse antes del despliegue abierto; se evitó eliminar registros históricos automáticamente o imponer plazos no aprobados.
- Las fotos deben seguir siendo revisadas por personas: quitar EXIF no descubre rostros, patentes ni datos visuales sensibles de manera automática.
- `main` no se tocó: la interfaz queda en la rama de desarrollo y el sitio GitHub Pages de producción no incorporará las rutas nuevas hasta que se apruebe su despliegue.

### Recorrido de QA manual antes de habilitar a toda la comunidad

1. Iniciar sesión en Android; acceder a `#ayuda`, crear un caso sin foto, corregir un paso, publicar y abrir su ficha.
2. Repetir con foto autorizada: confirmar JPEG saneado, revisar y publicar; comprobar que otra cuenta ve solo esa foto.
3. Desde otra cuenta, informar avistamiento, comprobar fecha/estado y que el mapa no revela domicilio ni trayectoria.
4. Enviar mensaje privado desde la ficha, verificar solicitud y bloqueo cruzado.
5. Invitar a colaborador, aceptar y luego revocar permisos; comprobar que no puede seguir editando.
6. Seguir búsqueda, activar avisos internos, autorizar/rechazar push, comprobar recepción real en Android y desactivación.
7. Probar reportes, ocultar/restaurar como administrador y comprobar auditoría.
8. Cerrar, reabrir y verificar que la cronología anterior se conserva.
