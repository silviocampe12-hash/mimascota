# Revisión de seguridad y preparación para lanzamiento — v28

**Fecha:** 28/11/2026. **Base:** commit 55eebe9327ae2e90abf50f814adf8c0157a33b1f, rama feature/perfiles-mascotas; Supabase conectado.  
**Alcance:** revisión documental, inspección estática de archivos fuente, metadatos y políticas de PostgreSQL/Storage, definiciones de cuatro RPC privilegiadas, Security Advisor y prueba transaccional con dos cuentas sintéticas. No es pentest, certificación, revisión de todo el historial Git, prueba de carga ni test E2E con credenciales reales. Esta revisión no cambia funcionalidades ni configuración del backend.

## 1. Resultados comprobados

| Control | Resultado |
| --- | --- |
| 30 archivos JavaScript de raíz | Comprobación sintáctica de los cuerpos tras quitar imports/exports: sin errores detectados. No valida resolución de módulos ni ejecución real. |
| Secretos | Búsqueda de patrones de claves secretas Supabase, tokens GitHub, Resend y claves privadas en esos JS: sin coincidencias. supabase.js utiliza clave publicable. No equivale a escaneo de todo el repo/historial. |
| DOM | seguridad.js utiliza creación de nodos y texto; tres asignaciones innerHTML localizadas en mascotas.js y menu-unificado.js, con plantillas de avatar/menú y colores restringidos. Mantener entradas no confiables fuera de HTML. |
| RLS | 29 tablas de aplicación consultadas (6 public y 23 en esquemas privados) con RLS habilitado. Anónimo sin SELECT directo en las 29. |
| Tablas internas | 23 sin políticas directas y sin grants CRUD a authenticated; es consistente con acceso mediado por funciones. No agregar políticas abiertas para borrar el INFO del Advisor. |
| Storage | Dos buckets no públicos, 50 MiB por objeto, tipos limitados, seis políticas para propietarios y acceso social autorizado. No se probó transferencia física de archivo real en esta revisión. |
| RPC public | Las 13 RPC de aplicación inspeccionadas no permiten EXECUTE a anon; cuatro privilegiadas accesibles a authenticated requieren revisión de diseño. |
| Pruebas transaccionales | Cuenta propia con rol; no lectura ajena de mimo_cuenta_datos; no lectura ajena de rol; autoasignación admin rechazada; publicación solo_yo invisible para visitante; ficha pública sin campos clínicos o ubicación; edición de foto ajena rechazada; publicación pública visible; perfil privado bloquea ficha y publicación a no seguidor. ROLLBACK al finalizar. |
| Sesión | Auth.getUser() y lectura de permisos; sessionStorage y cierre local; flujo implícito de Auth. |
| Concurrencia | nube.js utiliza revisión de fila y detecta conflicto al guardar; turnos utiliza lógica de bloqueo/validación servidor previamente implementada. No se repitieron pruebas simultáneas de turnos en esta revisión. |

## 2. Hallazgos y prioridades

**P0:** bloquea lanzamiento del servicio afectado o incorporación general de datos reales. **P1:** alta prioridad antes de ampliar piloto. **P2:** mantenimiento. Las advertencias no son por sí mismas evidencia de explotación.

| ID | Prioridad | Hallazgo y acción recomendada |
| --- | --- | --- |
| S01 | P0 | Guardias de guardias.js y casos de ayuda.js siguen locales, no verificados. Mantener explícitamente demo y no presentarlos como emergencias/adopciones reales; incorporar verificación, difusión real y responsables. |
| S02 | P0 | Denuncias de Comunidad y sugerencias de Biblioteca son locales. Crear canal real de soporte/reportes, cola protegida, trazabilidad, responsables, plazos y revisión de medidas. No prometer atención de denuncias inexistente. |
| S03 | P0 | No existe flujo integral de acceso/exportación/supresión de cuenta y objetos, ni política de retención/backup restaurado verificada. Diseñar proceso integral antes de captar datos reales a escala. |
| S04 | P0 | Datos de menores: usuario.js valida edad entre 1 y 120; no hay barrera de mayoría de edad ni flujo de tutor verificado. Definir edad, consentimiento, protección y controles antes del lanzamiento. Propuesta: piloto solo adultos, no regla técnica actual. |
| S05 | P0 | Requiere ubicación precisa en roles adoptante/provi; guarda vivienda y GPS. Revisar necesidad/proporcionalidad, evitar recolectar más de lo necesario, ofrecer alternativa de entrevista/ubicación aproximada, consentimiento informado y retención. No es prueba de domicilio. |
| S06 | P1 | Cuatro WARN authenticated_security_definer_function_executable: mimo_buscar_v2, mimo_ficha_mascota_v1, mimo_preferencias_publicaciones, mimo_v16. Tienen search_path restringido y reglas, pero deben uniformar validación de cuenta confirmada/activa y mínimo privilegio; considerar wrapper invoker con implementación interna. No revocar sin probar funciones dependientes. |
| S07 | P1 | La búsqueda vacía se evita en UI, pero servidor admite consulta vacía; revisar minimización, límites de consultas y abuso de enumeración. La miniatura personal se sincroniza automáticamente si hay perfil social: informar y ofrecer control separado. |
| S08 | P1 | Advisor indica protección contra contraseñas filtradas desactivada. Habilitar según plan/configuración disponible y comprobar políticas de contraseña, límites, SMTP, recuperación, MFA de administradores y revocación de sesión. No se inspeccionó configuración SMTP ni se comprobaron envíos reales. |
| S09 | P1 | _headers contiene frame-ancestors, X-Frame-Options, nosniff, HSTS, Permissions-Policy y referrer, pero GitHub Pages no garantiza interpretarlo como configuración de cabeceras. CSP meta existe en las tres páginas, con diferencias. Medir cabeceras HTTP reales, unificar políticas y elegir hosting que permita configurar respuestas si hace falta. Validar mapas, capturas, blob y estilos. |
| S10 | P1 | Dependencias CDN fijadas por versión, sin SRI en las entradas; evaluar alojamiento propio/integridad y seguimiento de vulnerabilidades. sessionStorage/flujo implícito son accesibles a JS del origen; endurecer CSP, evaluar PKCE con pruebas y proteger XSS. |
| S11 | P1 | Tipos y tamaños multimedia se limitan, pero MIME del cliente no prueba contenido; faltan validación real del archivo, cuotas por cuenta, retirada de huérfanos, control de abuso y pruebas de revocación de acceso/descarga. No anunciar archivos libres de malware. |
| S12 | P1 | Reacciones, comentarios, denuncias, seguimiento del feed y otros estados siguen locales. Unificar servidor, integridad y moderación sin alterar IDs ni audiencias. No confundir privacidad del feed con visibilidad de ficha social ni la opción de no mostrar en Comunidad con ocultar toda la identidad. |
| S13 | P1 | Directorios y agenda requieren validación de identidad y matrícula y separación de demos. Revisar permisos de cada responsable/voluntario, revocación, auditoría y exportaciones antes de turnos reales. |
| S14 | P1 | Los mensajes son texto protegido por autorización de servidor, no E2EE. Definir acceso excepcional, confidencialidad, retención y respuesta a abuso. Verificar restricciones con dos cuentas y bloqueos. |
| S15 | P1 | Historial SQL incompleto (14 migraciones registradas frente a 4 archivos en repo). Consolidar baseline, entornos aislados, backups y restauración ensayada. |
| S16 | P1 | No se ha verificado E2E registro/recuperación, subida real de archivos, concurrencia de dispositivos, vencimientos, notificaciones ni accesibilidad en navegador. Crear suite automatizada y control manual antes de ampliar el piloto. |
| S17 | P2 | Revisar manejo de errores, mensajes de guardado y funciones DOM; quedan avisos técnicos, datos de muestra, deuda de navegación/caché y helpers duplicados. Añadir linter, pruebas de módulos y escaneo de secretos en CI. |

## 3. Resultado Security Advisor

23 INFO `rls_enabled_no_policy` en tablas internas; se contrastaron con ausencia de grants CRUD. 4 WARN de funciones privileged accesibles a authenticated; 1 WARN de contraseñas filtradas. No se modificaron estos controles en esta revisión. Un estado sin errores del advisor no sustituye revisión de autorización ni pentest.

## 4. Procedimiento propuesto de incidentes

1. Registrar fecha, sistema afectado, evidencia mínima y responsable; no incluir datos privados ni tokens en issues públicos.
2. Contener según gravedad: revocar credenciales comprometidas, limitar acceso/función afectada, preservar registros bajo acceso restringido.
3. Determinar alcance y datos afectados, revisar obligaciones legales y notificaciones con el responsable.
4. Corregir causa en entorno aislado, probar separación de cuentas, desplegar con rollback preparado.
5. Informar a las personas afectadas y autoridad cuando corresponda; documentar causa, medidas y prevención.

Antes de abrir el piloto: definir canal privado de seguridad y soporte, responsables técnicos y suplentes, frecuencia de revisión, aprobación de políticas y plan de continuidad. No hay canal formal confirmado a esta fecha; no publicar correos ficticios.

## 5. Referencias

- [Supabase — Row Level Security](https://supabase.com/docs/guides/database/postgres/row-level-security)
- [Supabase — Storage access control](https://supabase.com/docs/guides/storage/security/access-control)
- [Supabase — Password security](https://supabase.com/docs/guides/auth/password-security)
- [Ley 25.326 — texto actualizado](https://www.argentina.gob.ar/normativa/nacional/ley-25326-64790/actualizacion)
- [AAIP — obligaciones de responsables](https://www.argentina.gob.ar/aaip/datospersonales/responsables/obligaciones)

Actualizar el informe al cambiar código/infraestructura. El informe anterior del 27/11 se conserva como antecedente: publicaciones compartidas y foto pública ya evolucionaron desde aquella revisión.
