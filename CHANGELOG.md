# Historial de versiones de MIMOS

Este archivo es el registro interno de cambios de la aplicación. La versión actual que muestra MIMOS se define en `version.js`. Las versiones con sufijo `-dev` pertenecen a la rama de desarrollo y no significan que estén publicadas.

Los números añadidos a URLs de módulos (`?v=...`) sirven para renovar la caché, **no** son números de versión de MIMOS.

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
