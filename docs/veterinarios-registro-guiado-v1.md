# MIMOS — Inscripción veterinaria guiada

**Rama:** `feature/perfiles-mascotas`  
**Alcance:** formulario profesional real, separado de generación de invitaciones, turneros y guardias.

## Arquitectura reutilizada

- Misma autenticación Supabase que los usuarios habituales; sin cuentas veterinarias paralelas.
- Misma ficha en `public.perfiles_especiales` con `tipo='veterinario'`.
- Misma tabla privada de vínculos `mimo_v12_privado.responsables`.
- Misma tabla privada `mimo_v12_privado.invitaciones`, ampliada con `finalidad='veterinario'`.
- Nueva tabla **privada** `mimo_v12_privado.vet_registros` vinculada a la ficha y al titular; JSONB estructurado para varias clínicas, horarios por día, modalidades, contactos, animales, servicios y presentación.
- RPC pública **`mimo_vet_registro_v1`** con `aceptar`, `mi`, `guardar`, `enviar`, `publico` y `revisar_estado`, con control del usuario autenticado y correo confirmado en servidor.
- Bucket público **`mimo-veterinarios-publico-v1`** separado del privado de mascotas, únicamente JPG optimizado, máximo 300 KB. La subida solo se autoriza para el perfil cuyo titular sea el usuario que inicia sesión. El usuario acepta que esa foto sea pública.

## Experiencia implementada

1. Nombre y apellido (se recuperan del perfil personal existente, cuando está disponible).
2. Matrícula declarada y jurisdicción.
3. Selección múltiple de modalidades, varios consultorios independientes (nombre, calle, ciudad, provincia y contacto propio o heredado), zonas de domicilio y canales remotos; guardias solo como declaración de servicio futuro.
4. Horarios por consultorio o modalidad: días, múltiples franjas, «a coordinar» y «variables», incluso por día.
5. WhatsApp y teléfono con visibilidad individual; el correo de cuenta permanece privado y el correo profesional público es opcional.
6. Animales atendidos como lista estructurada.
7. Servicios como lista estructurada, sin otorgar especialidades acreditadas.
8. Foto opcional y presentación, con avatar de estetoscopio SVG creado por código cuando no hay foto.
9. Vista previa pública filtrada, edición de respuestas y aceptación expresa no premarcada.
10. Bienvenida **solo después** de confirmar el envío y estado recibido desde Supabase.

El borrador se guarda al avanzar. Las respuestas permanecen al retroceder. Para perfiles ya verificados, las modificaciones se confirman al final: los cambios ordinarios conservan verificación, los cambios en identidad/matrícula vuelven a revisión.

## Seguridad

- Una invitación **genérica** para administrar un perfil no habilita el registro veterinario. Requiere invitación con finalidad `veterinario`, válida, no vencida ni revocada, para el mismo correo confirmado.
- Los tokens de invitación se comprueban en el servidor mediante SHA-256; nunca basta cambiar la URL.
- `vet_registros` no concede INSERT/SELECT/UPDATE directos a usuarios comunes. Todo pasa por una RPC restringida a autenticados.
- Enviar crea estado `pendiente`, no `verificado`. El estado no puede establecerse desde el navegador. La aprobación administrativa requiere comprobación explícita de matrícula y justificación.
- La consulta pública solo devuelve campos explícitamente permitidos. Los contactos de clínicas heredados incluyen **exclusivamente** números marcados como visibles. Nunca se devuelve el correo de acceso ni datos privados.
- No activa nuevas reservas, agendas ni publicación de guardias.

## Archivos de aplicación

- Nuevos: `veterinarios-registro.js`, `veterinarios-registro.css`.
- Actualizados: `veterinarios.js`, `invitaciones.js`, `invitaciones.html`, `perfiles-especiales.js`, `guardias.js`, `aplicacion.js`, `sesion.js`, `app.js`, `admin.js`, `comunidad.js`, `index.html`.
- No se cambió `main` ni se borraron perfiles o registros de mascotas.

## Migraciones aplicadas en Supabase

Las versiones **consolidadas** del esquema están en:
- `migrations/20261203_veterinarios_registro_guiado.sql`
- `migrations/20261203_veterinarios_fotos_publicas.sql`

Durante las pruebas se aplicaron también migraciones correctivas de la RPC (alias SQL, privacidad pública, validaciones, edición posterior y fotos de verificados). Quedaron registradas históricamente en Supabase. **En un entorno nuevo se deben aplicar únicamente los dos archivos consolidados** de esta entrega en ese orden; no ejecutar de nuevo las correcciones intermedias que están incluidas en las versiones consolidadas.

Las antiguas migraciones `20261130_veterinarios_*.sql` del proyecto no se aplicaron en este trabajo. Contienen además funciones de turnos y guardias fuera del alcance.

## Pruebas ejecutadas

- Compilación del SQL en una transacción sin efectos.
- Migraciones aplicadas en el proyecto Supabase.
- Transacción reversible como usuario autenticado: aceptación por invitación, borrador, envío a estado pendiente, consulta pública, foto propia autorizada, rechazo de revisión por usuario común.
- Transacción reversible: rechazo de alta sin invitación, token inventado, ejecución por `anon` y escritura directa privada.
- Transacción reversible: **dos consultorios**, horarios independientes, sanitización de contactos privados y campos no autorizados.
- Transacción reversible: edición ordinaria de verificado conserva estado; cambio de matrícula vuelve a pendiente.
- Pruebas de JavaScript de validación: 15 casos, incluyendo campos obligatorios, varias modalidades y consultorios.
- DOM simulado: 7 casos, incluyendo avance y retroceso sin perder nombre, matrícula ni clínica.
- Consulta de integridad: al finalizar las transacciones, 0 registros veterinarios temporales y 0 invitaciones veterinarias persistidas. No se borró ni modificó el perfil histórico existente.

## Limitaciones conocidas

**No se implementó la generación de enlaces ni el panel administrativo específico**, tal como se solicitó; por eso todavía no existe una invitación veterinaria real emitida para probar todo el proceso con una persona externa. La aceptación y las comprobaciones están implementadas y probadas mediante invitaciones de prueba reversibles.

**No se probó desde un navegador Android ni desde una cuenta invitada real**, ni se subió una imagen a Storage desde la interfaz. La maquetación móvil, modo oscuro, navegación y validación de archivo se revisaron por código y simulación. Antes de aprobar para producción son necesarias pruebas manuales de esos recorridos.

La declaración de privacidad en el formulario es un consentimiento explícito provisional; las condiciones legales y la política de tratamiento de datos profesionales deben revisarse antes de publicar el registro masivamente.
