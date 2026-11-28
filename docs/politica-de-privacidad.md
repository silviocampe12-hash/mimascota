# Política de privacidad de Mimos — borrador para revisión

**Versión:** 0.1 · 28/11/2026 · base funcional v28. **No vigente.** Texto de trabajo para revisión legal y técnica; no se ha aprobado ni implementado su aceptación. Los compromisos futuros no describen capacidades actuales.

## 1. Responsable y contacto

Mimos es un proyecto independiente dedicado al bienestar animal. Antes de que esta política entre en vigor deben definirse: **titular legal/razón social, identificación fiscal cuando corresponda, domicilio, correo de privacidad, canal de soporte y fecha de vigencia**. No se presume responsabilidad de una municipalidad, albergue, veterinario o socio sin acuerdo formal.

## 2. Qué información trata el piloto

| Categoría | Datos y finalidad | Visibilidad actual |
| --- | --- | --- |
| Cuenta | Correo, identificador, credenciales gestionadas por Auth, sesión y rol; acceso, seguridad y recuperación. | Cuenta y proveedor autorizado; no se publica el correo como dato social. |
| Perfil personal | Nombre, apellido, edad, fotografía, país/provincia/ciudad, roles; identidad y participación. | Original privado; nombre social y miniatura pueden mostrarse en espacios sociales autorizados. |
| Colaboración/adopción | Ficha de vivienda y coordenadas, precisión y momento de captura si se proporciona ubicación; requisitos del formulario de colaboración. | Registro privado de cuenta. No se comparte esa ficha con rescatistas actualmente. |
| Mascota | Nombre, especie, raza, características, edad, foto, descripción, cuidados, agenda, actividad y adjuntos. | Registro privado; una ficha social separada expone datos básicos e imágenes autorizadas, no registros clínicos privados. |
| Publicaciones | Texto, foto/video, mascota, audiencia, identificadores y fechas; mostrar contenido autorizado. | Según audiencia, privacidad de cuenta y bloqueos. Las copias descargadas por terceros no pueden recuperarse automáticamente. |
| Interacciones | Huellitas, comentarios, guardados, reportes y estado de feed; interacción. | Muchos siguen en navegador; no se envían necesariamente a otros usuarios o moderadores. |
| Mensajes y eventos | Conversaciones de texto, estado de solicitud/entrega/lectura, presencia según ajustes; eventos, asistentes, lugares e imágenes. | Participantes o usuarios autorizados según módulo; chat sin cifrado de extremo a extremo. |
| Profesionales y rescate | Nombre institucional, matrícula/autoridad, datos de contacto y gestión, responsables, invitaciones, voluntarios y animales. | Ficha publicada y permisos restringidos; correo de invitación y notas internas no son públicos. |
| Turnos y avisos | Servicio, mascota, fecha/hora, duración, estado de reserva, avisos y marcas de lectura. | Propietario de reserva y gestor autorizado; visitantes ven disponibilidad, no el listado privado. |
| Información técnica | Solicitudes web, navegador, IP/logs que los servicios de infraestructura pueden procesar, almacenamiento local y copias de migración. | Según proveedores y configuración; alcance y retención de logs por confirmar. |

Datos de animales vinculados a una cuenta pueden identificar a una persona. No solicitar datos de salud humana, documentos de identidad, datos financieros ni información de terceros innecesaria. Los adjuntos clínicos del piloto deben ser ficticios mientras se valida el sistema.

## 3. Finalidades, necesidad y consentimiento

Usar los datos para operar cuentas, cuidados, publicaciones, comunicaciones, reservas, seguridad y colaboración. Definir para cada finalidad la base legal aplicable; solicitar consentimiento libre, informado y específico cuando corresponda, separar los usos opcionales y explicar consecuencias de no proporcionar datos. El piloto todavía no registra aceptación versionada de esta política. El formulario exige ubicación precisa para adoptantes y hogares provisorios; revisar proporcionalidad y alternativa antes de lanzar. La ubicación no acredita domicilio. El permiso del navegador no reemplaza un consentimiento informado.

## 4. Privacidad social y almacenamiento

El perfil público de Mimos es visible para usuarios autenticados según reglas de acceso, no necesariamente toda internet. Perfil privado requiere seguimiento aceptado para acceder a sus contenidos de mascota; bloqueos restringen accesos. La audiencia Solo amigos corresponde a personas que sigue el autor, junto con las demás restricciones de privacidad; Solo para mí limita al propietario; Público no elimina bloqueos ni otras restricciones. Mostrar en Comunidad controla publicaciones, no necesariamente toda la ficha o el nombre de búsqueda. La foto personal reducida se puede sincronizar automáticamente; la foto de mascota elegida en el encuadrador se usa también en su ficha social. Revisá los ajustes antes de publicar.

Se usan sessionStorage para sesión, localStorage por cuenta e IndexedDB para archivos o datos anteriores, además de almacenamiento remoto. No se identificó un rastreador publicitario específico en el código revisado; los anuncios actuales son ficticios y no incluyen seguimiento publicitario implementado. No prometer ausencia de tecnologías de terceros sin verificar tráfico y configuración. Borrar datos del navegador puede perder contenido local pendiente. Cerrar sesión en dispositivos compartidos.

## 5. Proveedores y destinatarios

Supabase: autenticación, base y archivos (proyecto consultado en región São Paulo, Brasil). GitHub Pages: alojamiento del frontend. jsDelivr: bibliotecas; Google Fonts: fuentes; Leaflet/OpenStreetMap: mapas; enlaces externos a WhatsApp, sitios de referencia y mapas según acción del usuario. El proveedor de correo efectivo debe confirmarse antes de publicar esta política. Al cargar recursos o seguir enlaces, terceros pueden recibir información técnica o datos que el usuario decida enviar.

No presumir que existe un convenio municipal, cesión a albergue, publicidad segmentada, venta de datos ni integración de pagos. Cualquier nuevo destinatario, finalidad o transferencia exige revisión e información previa. Verificar contratos de tratamiento, subencargados, ubicaciones, país adecuado o salvaguardas y base legal de transferencias internacionales de acuerdo con normativa argentina; no afirmar que alojar en Brasil satisface por sí solo todos los requisitos.

## 6. Retención y seguridad

Los períodos de conservación aún no están aprobados. Definir tabla de retención para cuenta, actividad, adjuntos, chat, turnos, reportes, logs, copias locales y backups; eliminar o disociar cuando ya no sean necesarios, salvo obligación legítima de conservación. Al borrar un post el sistema registra un identificador de eliminación para evitar reaparición; la supresión de archivos puede requerir limpieza posterior. No prometer borrado inmediato de toda copia ni restauración garantizada.

Existen RLS, autenticación y depósitos privados. No son garantía absoluta: ver [revisión de seguridad](seguridad-v28.md). El equipo debe adoptar medidas de confidencialidad, control de acceso, revisión, recuperación e incidentes antes de ampliar usuarios.

## 7. Derechos de las personas

La normativa argentina reconoce acceso, rectificación, actualización y supresión, con límites legales. La Ley 25.326 prevé respuesta al acceso en 10 días corridos y a rectificación/actualización/supresión en un máximo de 5 días hábiles, según el trámite aplicable. Debe habilitarse un contacto real del responsable, un procedimiento de verificación proporcional de identidad, registro de solicitudes y cumplimiento de esos plazos. Hoy no hay flujo completo de exportación o eliminación de cuenta en la interfaz. La baja de una cuenta deberá contemplar datos de Auth, relaciones, archivos, copias y conservación legítima. Las personas pueden consultar y reclamar ante la AAIP y ejercer acción de hábeas data cuando corresponda.

## 8. Menores y cambios de política

Propuesta pendiente: limitar piloto a mayores de edad y no captar intencionalmente datos de menores hasta diseñar salvaguardas. No es una restricción implementada por v28. Definir cambios, publicación, fecha, aceptación versionada y aviso de modificaciones relevantes antes de hacer vigente esta política.

## Referencias oficiales y tareas de aprobación

- [Ley 25.326, texto actualizado](https://www.argentina.gob.ar/normativa/nacional/ley-25326-64790/actualizacion)
- [AAIP — derechos sobre datos personales](https://www.argentina.gob.ar/aaip/datospersonales/derechos)
- [AAIP — obligaciones del responsable](https://www.argentina.gob.ar/aaip/datospersonales/responsables/obligaciones)
- [AAIP — transferencias internacionales](https://www.argentina.gob.ar/transferencias-internacionales)

Completar responsable y contacto; revisar registro de bases cuando corresponda, legitimación, información al titular, contratos, geolocalización, menores y retención. Revisión jurídica argentina indispensable antes de usar como política definitiva.
