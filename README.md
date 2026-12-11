# Mimos 🐾

Plataforma independiente para el cuidado responsable de mascotas, el bienestar animal y la colaboración entre personas, profesionales veterinarios y organizaciones de rescate.

**Identidad v30.1:** marca oficial naranja `#db6500`, logotipo MIMOS + isotipo de huellita, tema claro/oscuro e íconos de instalación 192/512. Ver [guía de identidad](docs/identidad-mimos-v29.5.md).

**Estado:** prototipo funcional / piloto en desarrollo. **Última revisión de seguridad documentada:** v28 · 28/11/2026. No es todavía un servicio de emergencias, un directorio profesional verificado ni una plataforma lista para un lanzamiento masivo.

- [Abrir Mimos (entorno de pruebas)](https://silviocampe12-hash.github.io/mimascota/)
- Rama activa y publicada: `main`.
- [Alcance y pendientes del rediseño v30](docs/redisenio-v30.md). Música: interfaz piloto; servidor de música aún no habilitado.
- Código de referencia auditado: `55eebe9327ae2e90abf50f814adf8c0157a33b1f`.

## Qué ofrece hoy

| Área | Estado actual |
| --- | --- |
| Cuenta y perfil personal | Autenticación Supabase, recuperación de contraseña, datos privados por cuenta. |
| Mis mascotas | Perfiles, foto encuadrable, salud, agenda, actividad, galería privada; guardado en Supabase. |
| Perfil social | Ficha pública autorizada, estados escritos, cuadrícula de fotos, videos/reels y vinculación automática. |
| Comunidad | Publicaciones y medios en Supabase con audiencia; reacciones, comentarios, guardados, seguimiento del feed y denuncias aún locales. |
| Búsqueda, privacidad y mensajes | Búsqueda por persona/mascota, seguidores, solicitudes, bloqueos, preferencias, chat de texto y eventos respaldados por Supabase. |
| Profesionales y rescate | Directorios, invitaciones, responsables, equipos de voluntarios y gestión limitada a cada ficha. Identidad/matrícula todavía requieren verificación operativa. |
| Turneros | Consultas veterinarias separadas; paseadores y peluquería tienen prototipos privados de reservas y agenda. No son turnos reales multiusuario. |
| Perritos comunitarios | Directorio por ciudad y barrio, fichas y mapa general, novedades vinculadas a Comunidad y propuestas moderadas. Toto y Pepa son dos ejemplos ficticios. GPS y comentarios compartidos aún pendientes. |
| Recordatorios | Agenda, salud, paseos y turnos; avisos internos al abrir/usar la aplicación. No hay push con la aplicación cerrada. |
| Ayuda, guardias, catálogo y tienda | Prototipos locales o datos de ejemplo. No garantizan publicación, atención, compra o contacto real. |
| Biblioteca | Fichas informativas con fuentes, pendientes de revisión profesional. |

## v30.1 · Perfiles especiales

Establecimientos con varios servicios, aprobación por servicio, catálogo con productos y fachada configurable, directorio y turneros directos. Los nuevos datos se guardan en tablas `mimo_*_v301` de Supabase. Los turneros históricos y el registro veterinario anterior se conservan como transición. Las solicitudes requieren confirmación manual. Todavía no se habilitaron historia clínica compartida, permisos por empleado, pagos ni GPS profesional.

## Documentación

| Documento | Para qué sirve |
| --- | --- |
| [Manual de uso](docs/manual-de-uso.md) | Guía de las pantallas y funciones para personas, profesionales y equipos. |
| [Arquitectura y mantenimiento](docs/arquitectura-y-mantenimiento.md) | Módulos, almacenamiento, instalación, despliegue, recuperación y pruebas. |
| [Revisión de seguridad v28](docs/seguridad-v28.md) | Resultados comprobados, límites y prioridades de corrección. |
| [Política de privacidad — borrador](docs/politica-de-privacidad.md) | Datos tratados, finalidades, visibilidad, proveedores y derechos. |
| [Condiciones de uso — borrador](docs/condiciones-de-uso.md) | Alcance del piloto, responsabilidades y reglas de servicio. |
| [Normas de convivencia y moderación — borrador](docs/normas-de-convivencia.md) | Bienestar animal, conducta, reportes y proceso propuesto. |
| [Hoja de ruta y control de salida](docs/hoja-de-ruta.md) | Tareas prioritarias, criterios de aceptación y decisiones pendientes. |
| [Auditoría histórica del 27/11](docs/auditoria-tecnica-mimos-2026-11-27.md) | Registro histórico; consultar el informe v28 para el estado actualizado. |

Los borradores legales no son políticas vigentes ni constituyen una certificación de cumplimiento. Deben completarse con el responsable legal, contacto, plazos y procesos reales; luego revisarse y aprobarse antes de publicarlos como condiciones vinculantes.

## Tecnología y desarrollo

HTML, CSS y JavaScript ES modules sin proceso de compilación. GitHub Pages sirve el frontend estático; Supabase ofrece Auth, PostgreSQL/RLS, RPC y Storage. Leaflet 1.9.4 para mapas; Supabase JS 2.89.0 desde CDN. El navegador conserva parte del estado local.

Para explorar una copia del frontend:

```bash
git clone https://github.com/silviocampe12-hash/mimascota.git
cd mimascota
git switch feature/perfiles-mascotas
python -m http.server 8000
```

Abrir `http://localhost:8000/`. **Advertencia:** una copia sin reconfigurar sigue apuntando al backend del piloto. No hacer escrituras de prueba contra datos reales; usar proyecto Supabase separado, URL/clave publicable propias, redirecciones permitidas y CSP coherente. La recuperación de contraseña usa la URL configurada en `supabase.js`. No abrir con `file://`. La carpeta `migrations/` no reconstruye por sí sola todo el esquema actual: consultar el manual técnico antes de ejecutar SQL.

## Reglas del equipo

Cambios acotados a la tarea, revisión de permisos del servidor antes de modificar funcionalidades, commits descriptivos, pruebas con datos ficticios, verificación de la rama y despliegue. No copiar contraseñas, tokens, claves secretas, datos personales ni exportaciones reales a GitHub. No alterar `main` ni Supabase de producción por defecto.

No se identificó un archivo LICENSE en la raíz. La licencia y titularidad del código, marca y recursos deberán definirse expresamente; que el código sea consultable no equivale a una autorización general de reutilización.
