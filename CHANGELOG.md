# v30.1 — 10/12/2026

- Consolidación de imágenes en `Imágenes/`, incluidos diseños originales de tiendas.
- Actualización de referencias de identidad, fondos y recursos gráficos.
- Nuevo panel de establecimientos, solicitudes por servicio y revisión administrativa.
- Directorio unificado y turnos directos con horarios publicados por titular.
- Personalización de fachada y catálogo con fotos optimizadas, usando el cartel y marquesina originales.
- Se conservan los datos y módulos anteriores; no se habilitan pagos, historia clínica compartida ni seguimiento GPS.

# Historial de versiones de MIMOS

Este archivo es el registro interno de cambios de la aplicación. La versión actual que muestra MIMOS se define en `version.js`. Las versiones con sufijo `-dev` pertenecen a la rama de desarrollo y no significan que estén publicadas.

Los números añadidos a URLs de módulos (`?v=...`) sirven para renovar la caché, **no** son números de versión de MIMOS.

## [v29.5-dev] — 2026-12-07

- Marca oficial MIMOS basada en **las dos imágenes entregadas**: logotipo vectorial y huellita/isotipo, ambos en naranja fijo **#db6500**.
- Nuevos activos en `Imágenes/identidad/mimos-logotipo.svg`, `Imágenes/identidad/mimos-huella.svg`, `Imágenes/identidad/mimos-icon-192.png`, `Imágenes/identidad/mimos-icon-512.png`. Eliminado el logo anterior `Imágenes/logo.png`.
- Logotipo oficial visible en cabecera y elementos de marca; la **huella oficial sustituye el ícono de Me gusta** en Comunidad.
- Paleta visual única, sin selector multicolor. Se mantiene únicamente elección **Claro / Oscuro** junto con la accesibilidad existente.
- `manifest.webmanifest`, favicon y metadatos PWA para mostrar el isotipo al instalar la web desde Chrome/Android; no implica publicación en Google Play.
- Cambios realizados solo en `feature/perfiles-mascotas`. Pendiente validación visual en Android y comprobación de instalación real sobre un despliegue.

[Documento de identidad visual](docs/identidad-mimos-v29.5.md).

## [v29.4-dev] — 2026-12-07

- Nuevo apartado **Perritos comunitarios** con directorio, fichas individuales, filtros por ciudad/barrio y zona general aproximada en mapa. La ciudad inicial procede del perfil público, sin pedir GPS preciso.
- Historia, necesidades, estado sanitario declarado, cuidadores/comunidad simbólica y referencias externas consultables (OMSA e ICAM); sin señalar domicilios ni ubicaciones individuales.
- **Dos perfiles demostrativos ficticios (Toto y Pepa, Marcos Juárez)** y cuatro novedades verificadas en Supabase. Los ejemplos están marcados como ficticios, sin documentación veterinaria ni fotos auténticas.
- Novedades comunitarias incluidas en **Comunidad**, con enlace a la ficha sin replicar datos ni habilitar falsos comentarios/seguidores entre cuentas.
- Formulario de propuestas en estado pendiente, con revisión y aprobación o descarte administrativo. Publicación de novedades controlada por administración.
- Migraciones aditivas y RLS: tablas `mimo_perritos_comunitarios`, `mimo_perritos_novedades`, `mimo_perritos_propuestas`; escritura pública deshabilitada y acceso por autor o rol, según tabla.
- **Pendientes:** fotos reales, cuidados colaborativos, interacciones sociales con servidor, dispositivos GPS y validación de extremo a extremo con usuarios autorizados. `main` no se modificó.

[Documentación y limitaciones](docs/perritos-comunitarios-v29.4.md).

## [v29.3-dev] — 2026-12-06

**Estado:** desarrollo en `feature/perfiles-mascotas`, sin publicación de `main` ni cambios de registros previos de reservas.

- Turnero veterinario separado de peluquería: las agendas embebidas del directorio quedan restringidas a consulta veterinaria. La estética muestra un enlace al turnero independiente.
- Nuevas vistas **Turnero de paseadores** y **Turnero de peluquería**, accesibles desde Explorar, Inicio y Paseos con cualquier cuenta iniciada (sin autorización profesional adicional, solo para **simulaciones privadas**).
- Confirmación **mixta por servicio** (automática o pendiente de aprobación), capacidad individual o grupal, configuración de días de atención, apertura, cierre, duración, cupos, aprobación, rechazo, cancelación y servicio completado.
- Pendientes de prueba mantienen cupo durante 12 horas. Se comprueban horarios superpuestos por tipo de servicio.
- Se vinculan las reservas y sus estados con la **Agenda privada de cada mascota** en Supabase, con referencias estables e identificación de turnos ficticios. Los turnos veterinarios nuevos también se registran en Agenda, y Mis turnos permite sincronizar reservas antiguas.
- Migración **aditiva** de Supabase `mimo_turneros_demo_privado_con_rls`: tabla propia `public.mimo_turneros_demo` con RLS por dueño, grants exclusivos a usuarios autenticados y sin acceso a `anon`. Sin modificaciones a turnos históricos.
- Mensaje visible: los permisos y la verificación profesional se añadirán después; mientras tanto, las dos nuevas agendas son **demostraciones por usuario**, no reservas confirmadas con un comercio real.
- Pruebas unitarias de cupos, expiración, no superposición y sincronización de Agenda. Pendientes validación con cuentas reales, navegador móvil, backend profesional multiusuario y publicación.

**Límites de esta versión:** el profesional ficticio solo puede gestionar reservas de su propia cuenta; la disponibilidad no se coordina entre cuentas. No habilita cobros, push con la app cerrada ni reservas reales de servicios profesionales.

Guía: [Turneros de paseadores y peluquería](docs/turneros-paseadores-peluqueria.md).

## [v29.2-dev] — 2026-12-04

**Estado:** en `feature/perfiles-mascotas`, sin publicación en `main` ni cambios de esquema o datos de Supabase.

### Configuración reorganizada
- Seis grupos plegables adaptados a celular: **Cuenta y seguridad**, **Privacidad**, **Notificaciones**, **Apariencia y accesibilidad**, **Mis datos**, y **Ayuda y acerca de MIMOS**.
- Cuenta: editar datos personales desde su vista existente; solicitar cambio de correo, actualizar contraseña y cerrar otras sesiones mediante Supabase Auth (sin acceso administrativo).
- Privacidad: controles existentes de visibilidad del perfil, mensajes, presencia, confirmaciones de lectura, publicaciones y audiencia inicial conectados a los RPC ya disponibles; enlace a seguidores, solicitudes y bloqueados.
- Avisos: activar/desactivar banners internos de Agenda, Paseos, Salud y Turnos por cuenta y dispositivo; rango horario silencioso, con soporte de cruces de medianoche. El historial de avisos no se borra.
- Accesibilidad: tamaño de texto ampliado y reducción de animaciones, aplicados desde la paleta compartida a las tres páginas de MIMOS.
- Datos: descarga **parcial y explícita** en JSON de `mimo_persona_v1` y `mimo_mascotas` desde los registros privados de la propia cuenta; estimación aproximada del almacenamiento de este navegador.
- Ayuda: acceso al historial, al manual histórico, al reporte de incidencias en GitHub y copia de información técnica.

### Límites y seguridad
- **No** se implementó eliminación integral de cuenta: faltan un servicio de servidor y verificación del borrado coordinado de Auth, Storage, publicaciones, chats y referencias. No se muestra un botón de eliminación engañoso.
- La exportación **no** incluye imágenes ni videos originales, mensajes, publicaciones, eventos ni una copia completa de la cuenta.
- Los avisos son banners **dentro de la app**, no notificaciones push con la aplicación cerrada; las preferencias locales no se sincronizan entre dispositivos.
- La actualización de correo puede requerir confirmación; el cierre de otras sesiones no invalida JWT vigentes antes de su expiración.
- Pendiente probar con cuentas reales autorizadas, email confirmado y distintos navegadores móviles. Pruebas automatizadas de código, mocks y verificaciones sintácticas en el repositorio.

## [v29.1-dev] — 2026-12-04

**Estado:** desarrollo en `feature/perfiles-mascotas`. No publicada en `main`.

### Modificado
- Un inicio de sesión nuevo, incluido un registro con sesión activa, abre `#inicio` antes de cargar las vistas de la aplicación.
- Al cerrar o abandonar normalmente la página principal, se prepara `#inicio` para la próxima apertura; la navegación dentro de la sesión se mantiene. No se cambia la pantalla al mandar la aplicación a segundo plano.
- Los enlaces profundos abiertos con una sesión ya iniciada se mantienen; el restablecimiento al cerrar depende del evento `pagehide`, que algunos cierres forzados en móviles pueden omitir.

### Verificación pendiente
- Comprobar en navegador y Android los cierres normales, el reinicio desde icono, las rutas compartidas y el comportamiento del historial.

## [v29.0-dev] — 2026-12-04

**Estado:** desarrollo en `feature/perfiles-mascotas`. No publicada en `main`.

### Incorporado
- Pantalla **Inicio** con resumen de paseos registrados, agenda y próximos cuidados, además de accesos rápidos.
- Entrada **Paseos** para acceder a Actividad de cada mascota.
- Componente de miniatura compartida: foto recortada de perfil → foto privada asociada a la ficha, si está disponible → avatar de respaldo.
- Identificación visual propia, todavía provisional, para el mapa comunitario de avistamientos.
- Sección **Configuración → Acerca de MIMOS** con versión, fecha y estado desde `version.js`.

### Modificado
- Barra inferior con siete accesos, con **+ Publicar** en el primer lugar.
- Menú superior reorganizado en **Comunidad y contactos**, **Ayuda y rescate** y **Mi cuenta**. Se retiró el acceso duplicado a Inicio y se mantuvieron las rutas y permisos existentes.
- Estilos de navegación unificados entre las tres páginas principales.
- No se incluyó un módulo de **Logros**, porque todavía no existe.

### Comprobación y pendientes
- Pruebas automatizadas de código sobre navegación, enlaces, versión de recursos y miniaturas.
- Pendiente: comprobar visualmente en Android, validar el comportamiento táctil y la sesión real antes de llevar esta rama a `main`.

## [v28] — 2026-11-28 (referencia histórica)

- Revisión de seguridad documentada en `docs/seguridad-v28.md`.
- La referencia **v28** corresponde a la revisión histórica; no certifica un lanzamiento público ni reemplaza las pruebas pendientes del piloto.

---

**Criterio para próximas versiones:** anotar cada conjunto de cambios aquí cuando se cierre una versión, junto con fecha, pruebas y estado; subir el número en `version.js` cuando corresponda. Actualizar el README con la información final al preparar una versión estable.
