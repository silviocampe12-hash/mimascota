# Perritos comunitarios — MIMOS v29.4-dev

**Fecha:** 7 de diciembre de 2026. **Rama:** `feature/perfiles-mascotas` (sin publicar en `main`).

## Concepto

Los perritos comunitarios son perros de presencia habitual en una ciudad o barrio, sin propietario identificado, conocidos y cuidados por personas de la comunidad. La **ciudad o barrio figuran como comunidad de pertenencia simbólica**, no como dueños legales. La app no debe afirmar que un perro no tiene propietario sin verificación.

## Navegación

- `#perritos`: directorio exclusivo y filtro por ciudad/barrio, nombre e historia.
- `#perritos/<slug>`: ficha individual, historia, necesidades, salud, zona aproximada, novedades y fuentes.
- `#social`: las publicaciones comunitarias se integran al feed de Comunidad, desde su fuente de Supabase, y enlazan a la ficha; no se crean cuentas de mascotas ficticias.
- Inicio y menú principal ofrecen accesos visibles.
- En la sección, **Mapa aproximado** usa el centro de la ciudad publicado por Open-Meteo y OpenStreetMap. No ubica ningún perro individualmente; no se recopilan coordenadas privadas.

La ciudad inicial surge de la ubicación **pública** guardada en el perfil del usuario, no de su GPS. Si no hay un perfil geográfico, se muestra Marcos Juárez como ciudad de demostración, siempre con cambio manual disponible. El filtro de Comunidad «Local» usa el perfil del usuario; «Global» muestra novedades de todas las ciudades.

## Datos de cada ficha

Nombre, apodos, provincia/ciudad/barrio, zona pública aproximada, historia, edad aproximada, sexo, tamaño, peso y color, situación de castración y vacunación, salud, conducta, cuidados, necesidades, comunidad simbólica, fuentes externas y novedades con fecha. Los campos desconocidos indican **sin confirmar** en vez de afirmar cuidados inexistentes.

Las fuentes educativas de la ficha enlazan a la OMSA y la guía ICAM. No son certificados médicos del perro. Documentos clínicos privados, contactos de cuidadores y datos sensibles no se exponen.

## Ejemplos incluidos

1. **Toto**, barrio Centro, Marcos Juárez: macho mediano, 7 años aproximadamente; publicación de presentación y otra sobre cuidados.
2. **Pepa**, zona norte, Marcos Juárez: hembra pequeña, 3 años aproximadamente; presentación y solicitud ilustrativa de abrigo.

**Ambos son personajes totalmente ficticios**, marcados como DEMO en base de datos, fichas y publicaciones. No se les asignaron ubicaciones individuales, fotos auténticas ni documentación veterinaria. Sus avatares son ilustrativos.

## Propuestas y moderación

- Cualquier usuario autenticado puede **proponer un perrito**: nombre, provincia, ciudad, barrio opcional e historia; jamás dirección exacta ni contactos privados.
- Las propuestas no se publican automáticamente. Solo quien las creó y los administradores pueden consultarlas (RLS).
- Los administradores existentes pueden aprobar o descartar. Una aprobada crea la ficha publicada, con identidad de origen estable, sin revelar autor al público.
- Solo los administradores pueden crear novedades publicadas. Se reflejan en el feed social.
- La moderación humana debe revisar duplicados, existencia de dueño y seguridad antes de aprobar. La primera versión no tiene verificación de campo automatizada.

## Privacidad y esquema

Nuevas tablas en Supabase: `public.mimo_perritos_comunitarios`, `public.mimo_perritos_novedades` y `public.mimo_perritos_propuestas`. Se creó una migración aditiva `mimo_perritos_comunitarios_primera_version` y una corrección de política `mimo_perritos_propuestas_sin_consulta_auth_users`.

Todas tienen RLS activo. Los visitantes anónimos no tienen `SELECT`. Los perfiles publicados y sus novedades son legibles por usuarios autenticados. La inserción y edición de perfiles publicados está restringida a los roles administrativos existentes. Las propuestas propias están restringidas a su autor y a administradores.

No se modificaron tablas existentes de mascotas particulares ni se publican datos privados. No hay seguimiento GPS activo.

## Fuera del alcance de esta primera versión

- Seguimiento y «seguidores» comunitarios persistentes entre usuarios (se muestra un enlace a la ficha, no un falso seguimiento).
- Likes y comentarios compartidos con almacenamiento en servidor. Se reserva para una integración social posterior.
- Carga de fotos y verificación de documentos individuales.
- Gestión participativa de cuidadores, turnos, voluntarios, notificaciones y aportes.
- Collares GPS, ubicaciones precisas, geocercas y monitoreo remoto.

Los avatares de demostración no son fotografías reales. Antes de habilitar producción, probar en navegador móvil, revisar carga y acceso con cuentas de prueba no administrativas, completar procedimientos de moderación y políticas legales.

## Pruebas

`tests/perritos-comunitarios.test.cjs` comprueba normalización por ciudad, separación local/global, proyección social, privacidad visual y rutas.

El repositorio en `feature/perfiles-mascotas` contiene las pantallas nuevas. La web actualmente desplegada con `main` no se modifica por estos commits.
