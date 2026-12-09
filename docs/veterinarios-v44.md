# Alta veterinaria integral — v44

## Estado de entrega y activación

Código de interfaz y migraciones preparados en feature/perfiles-mascotas. NO se han aplicado las migraciones al proyecto Supabase compartido. No se han eliminado perfiles, usuarios, turnos ni guardias locales. No se ha modificado main. La validación integral de permisos y SQL requiere una instancia aislada con el esquema histórico completo; no existe una rama de desarrollo disponible en el proyecto conectado.

## Arquitectura y uso

- Administración → Veterinarios → Invitar veterinario. Enlace de 48 horas, generado con 32 bytes de Web Crypto; el servidor guarda una huella, no el token original. El fragmento se elimina del historial al cargar invitaciones.html; no se guarda en almacenamiento local. Si la persona debe confirmar un correo nuevo, debe volver a abrir el enlace original después de la confirmación. La invitación no concede rol de administrador.
- El alta se integra en invitaciones.js y Perfiles institucionales, utilizando la relación de responsables y el registro de perfiles especiales existentes. Se guarda por pasos en Supabase. Si se indica que no hay clínica, se omite estética. Ningún establecimiento requiere comprar publicidad.
- Matrícula declarada hasta revisión expresa de otro administrador, con motivo y fuente registrados. Los datos personales están separados; no se piden DNI, CUIL ni domicilio particular. Clínica y estética tienen identificadores propios y consentimiento independiente. Publicar estética implica mostrar nombre y localidad del establecimiento; no publica el resto de la ficha de una clínica privada.
- Si una ficha aprobada se modifica, se avisa que vuelve a revisión y se pausa publicación, nuevas reservas y guardias hasta aprobación. Se conservan reservas previas. La vinculación automática de una ficha histórica ya publicada queda bloqueada para evitar interrumpir su agenda; requiere transición administrativa revisada.
- PDF informativo A4, generado en navegador con paginación, sin credencial oficial ni datos privados de contacto. La foto profesional es explícitamente pública; no se usa la foto privada. PDF basado en páginas rasterizadas; el texto no es seleccionable. Se intenta la descarga tras el envío y se ofrece descarga posterior.
- Turnos: se conservan agendas y turnos existentes; nueva configuración por tipo de agenda, días, horas, servicios, intervalos de 15 a 240 minutos, bloqueos y reprogramación. Argentina inicialmente. Las agendas de estética son separadas. No se permite reservar sin aprobación y publicación correspondiente. No hay nueva tabla de reservas.
- Guardias: persistencia compartida, titular verificado, inicio/fin con zona horaria, cancelación e indisponibilidad, confirmación fechada, búsqueda por localidad. La consulta de servidor solo devuelve contacto exclusivo mientras esté vigente; próxima guardia desde una hora antes. La interfaz actualiza periódicamente cada 30 segundos. El prototipo anterior y sus datos locales se conservan, pero ya no se ofrecen como guardias verificadas. Sin migración, el directorio de guardias nuevas no está disponible. No se importan automáticamente declaraciones históricas locales.

## Migraciones (orden obligatorio)

1. migrations/20261130_veterinarios_alta.sql
2. migrations/20261130_veterinarios_guardias_turnos.sql
3. migrations/20261130_veterinarios_seguridad_compatibilidad.sql

Las tres deben revisarse y probarse en entorno aislado antes de autorizar el despliegue compartido. No ejecutarlas parcialmente. Los cambios crean tablas privadas con RLS y RPC con comprobaciones explícitas; extienden invitaciones, perfiles especiales y el turnero existentes. Los endpoints históricos se conservan para fichas no gestionadas por el flujo nuevo. El acceso público al directorio y guardias se limita inicialmente a cuentas autenticadas con correo confirmado, siguiendo el modelo de acceso existente.

## Archivos

Nuevos: veterinarios.js, veterinarios-pdf.js, veterinarios.css, las tres migraciones anteriores, tests/veterinarios_integracion.sql y esta documentación.

Integración: invitaciones.js, perfiles-especiales.js, guardias.js, admin.js, aplicacion.js, turnos.js. Referencias de versión: sesion.js, app.js, comunidad.js, turnos-avisos.js, index.html, social-v13.html, invitaciones.html. Se conservan supabase.js, usuario.js, perfiles-v17.js y menu-unificado.js.

## Pruebas efectivamente realizadas

- Análisis de catálogo, definiciones, restricciones y permisos del esquema real mediante consultas de solo lectura.
- Revisión sintáctica de los módulos JavaScript (eliminando imports/exports para analizar el cuerpo). No equivale a prueba del grafo completo en navegador.
- Tres flujos de formulario con DOM y RPC simulados: sin clínica, clínica sin estética, clínica privada con estética pública. Se verifican los datos enviados a revisión y llamada de descarga. No equivale a validación de servidor.
- Generador PDF probado con datos ficticios en Chromium: escritorio 1280x800 y emulación móvil 390x844. Descarga y apertura correctas, dos páginas A4 con texto largo; inspección de página y comprobación de que teléfono privado y contacto adicional no se dibujan. No se probó en dispositivos físicos.
- Consultas PostgreSQL de solo lectura sobre primitivas: SHA-256, conversión horaria con cruce de medianoche, generación de intervalos de 30 minutos y ocultamiento condicional del contacto. No se ejecutaron las funciones nuevas.
- Comprobación estructural de migraciones: una transacción por archivo, sin declaraciones de funciones duplicadas dentro de cada archivo. No equivale a compilación PL/pgSQL.

## Pendiente antes de habilitar

Ejecutar las tres migraciones y tests/veterinarios_integracion.sql exclusivamente en un entorno aislado. El test contiene fixtures sintéticos y ROLLBACK; comprobar también el login real (cuenta nueva, existente y confirmación de correo), RLS con JWT de terceros, las rutas completas de agenda y guardia, la descarga móvil real y regresión de fichas, reservas e invitaciones antiguas. Revisar logs, exposición de esquemas y concurrencia. Después solicitar aprobación expresa para aplicar al proyecto compartido.

Futuro: guardias recurrentes, varios profesionales autorizados por establecimiento, más franjas horarias por día y zonas horarias de turneros fuera de Argentina. El esquema de clínica tiene identificador independiente para esa ampliación; no se concede acceso a otros profesionales en esta versión.

## Ajustes finales de compatibilidad (v45)

La huella transmitida se vuelve a hashear en el servidor antes de almacenarse. No registrar cuerpos RPC: la huella transmitida es sensible, aunque la aceptación requiere el correo confirmado. Se añade tests/veterinarios_smoke.sql, con cuatro cuentas de ensayo confirmadas y ROLLBACK, no ejecutado. En v45 se actualizan las referencias coordinadas de módulos afectados. Las migraciones continúan sin aplicar. El informe de pruebas SQL no constituye validación de ejecución de las nuevas funciones.
