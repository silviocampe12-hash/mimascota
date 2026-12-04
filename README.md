# Mimos 🐾

Plataforma independiente para el cuidado responsable de mascotas, el bienestar animal y la colaboración entre personas, profesionales veterinarios y organizaciones de rescate.

**Estado:** prototipo funcional / piloto en desarrollo. **Versión de desarrollo actual:** v29.0-dev · 04/12/2026 (`feature/perfiles-mascotas`). **Última revisión de seguridad documentada:** v28 · 28/11/2026. No es todavía un servicio de emergencias, un directorio profesional verificado ni una plataforma lista para un lanzamiento masivo.

- [Abrir Mimos (entorno de pruebas)](https://silviocampe12-hash.github.io/mimascota/)
- Rama de desarrollo: `feature/perfiles-mascotas`. No desarrollar directamente sobre `main`.
- Código de referencia auditado: `55eebe9327ae2e90abf50f814adf8c0157a33b1f`.

## Control de versiones

La versión general de MIMOS se define en `version.js` y aparece en **Configuración → Acerca de MIMOS**. Al completar un conjunto de cambios, se actualizan `version.js` y este README con una breve descripción. El sufijo `-dev` señala cambios de desarrollo, no publicados en `main`. Los números `?v=...` de los archivos JS/CSS son solo para invalidar la caché del navegador y **no son versiones de la aplicación**.

- **v29.0-dev · 04/12/2026:** Inicio y Paseos visibles, + Publicar primero en la barra inferior, miniaturas de mascotas con foto preferente, mapa de avistamientos identificado, menú superior reorganizado en tres grupos y estilos unificados. Pruebas de código realizadas; prueba visual y de sesión real pendiente.
- **v28 · 28/11/2026:** revisión de seguridad y documentación histórica de referencia.

## Qué ofrece hoy

| Área | Estado actual |
| --- | --- |
| Cuenta y perfil personal | Autenticación Supabase, recuperación de contraseña, datos privados por cuenta. |
| Mis mascotas | Perfiles, foto encuadrable, salud, agenda, actividad, galería privada; guardado en Supabase. |
| Perfil social | Ficha pública autorizada, estados escritos, cuadrícula de fotos, videos/reels y vinculación automática. |
| Comunidad | Publicaciones y medios en Supabase con audiencia; reacciones, comentarios, guardados, seguimiento del feed y denuncias aún locales. |
| Búsqueda, privacidad y mensajes | Búsqueda por persona/mascota, seguidores, solicitudes, bloqueos, preferencias, chat de texto y eventos respaldados por Supabase. |
| Profesionales y rescate | Directorios, invitaciones, responsables, equipos de voluntarios y gestión limitada a cada ficha. Identidad/matrícula todavía requieren verificación operativa. |
| Turneros | Piloto de consultas y peluquería; agendas, reservas, duración, cancelación y avisos. Clínica de demostración ficticia. |
| Recordatorios | Agenda, salud, paseos y turnos; avisos internos al abrir/usar la aplicación. No hay push con la aplicación cerrada. |
| Ayuda, guardias, catálogo y tienda | Prototipos locales o datos de ejemplo. No garantizan publicación, atención, compra o contacto real. |
| Biblioteca | Fichas informativas con fuentes, pendientes de revisión profesional. |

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

### Acceso rápido, miniaturas y mapa comunitario (04/12/2026)

El botón **+ Publicar** aparece **primero en la barra inferior** de las tres páginas, antes de Inicio, y no está oculto en el desplegable. La navegación tiene siete accesos, también en móviles. El mapa general y el mapa comunitario de avistamientos usan íconos distintos (el segundo es provisional). Las listas de mascotas propias de Inicio, Paseos, menú Mascotas y publicaciones propias usan una miniatura común que prioriza la foto recortada de perfil, después la foto privada guardada en el registro y, finalmente, el avatar de respaldo. La lectura privada se hace dentro de la sesión del propietario, sin hacer públicos los archivos de galería. Cambios solo en la rama de desarrollo, pendientes de validación visual en teléfono y sesión real.

### Inicio y navegación (04/12/2026)

La rama de desarrollo incluye una nueva pantalla **Inicio** con información registrada (paseos de los últimos 7 días, agenda y salud), accesos rápidos y una entrada **Paseos** que reutiliza Actividad del perfil. No existe módulo de Logros, por lo que no se muestran metas o insignias ficticias. El menú inferior utiliza **siete accesos**: + Publicar, Inicio, Mascotas, Paseos, Comunidad, Explorar y SOS. El menú superior organiza sus enlaces en **Comunidad y contactos** (Buscar personas y mascotas, Mensajes), **Ayuda y rescate** (Adopción y ayuda, Rescatistas y protectoras, Perfiles institucionales) y **Mi cuenta** (Mi perfil, Mis turnos, Configuración, Administración para usuarios autorizados, Cerrar sesión). Inicio ya no se duplica arriba. Los tres documentos HTML comparten los estilos de navegación y paleta. **No desplegar a main ni anunciar como producción sin pruebas móviles y de autenticación.**

### Actualización visual v29

Navegación simplificada, editor de publicaciones plegable, audiencia predeterminada local por cuenta, pestañas sociales con contadores y selector temporal de nueve paletas en Perfil. No modifica el esquema de datos. Los documentos de seguridad v28 conservan su alcance histórico.
