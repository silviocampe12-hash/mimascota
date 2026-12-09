# Arquitectura y mantenimiento

Versión 0.1 · corte v28 (28/11/2026) · rama feature/perfiles-mascotas

## 1. Arquitectura

Frontend estático GitHub Pages → navegador (HTML, CSS, ES modules) → Supabase Auth, API REST/RPC y Storage → PostgreSQL. No hay servidor de aplicación propio ni compilación. Los módulos cargan con parámetros de versión; los módulos con estado deben compartir exactamente la misma URL de importación en una página. Dependencias CDN: Supabase JS 2.89.0, Leaflet 1.9.4, Google Fonts; mapas de OpenStreetMap. Mantener versiones fijadas, evaluar integridad SRI o servir localmente las dependencias.

| Archivos | Responsabilidad |
| --- | --- |
| index.html, app.js, aplicacion.js | Entrada, autenticación y rutas hash. |
| social-v13.html/js | Mensajes, eventos, búsqueda, ficha pública y configuración. |
| invitaciones.html/js, perfiles-especiales.js, perfiles-v17.js | Directorios, altas, invitaciones, propuestas, equipos y fichas. |
| menu-unificado.js, menu-v14.css | Navegación compartida por las tres páginas; publicidad de ejemplo. |
| supabase.js, sesion.js, admin.js, seguridad.js, almacenamiento.js | Cliente, sesión, rol, DOM seguro y alcance de cuenta. |
| nube.js, multimedia.js | Datos privados con revisión optimista; IndexedDB y Storage. |
| usuario.js, ubicacion.js, social-publico.js, preferencias-comunidad.js | Perfil, roles, ubicación, miniatura social, preferencias. |
| mascotas.js, perfiles.js, foto-mascota.js | Modelo de mascota, cuidados, galería, recorte de foto. |
| comunidad.js, mascota-social.js, mascota-social.css | Publicaciones y adjuntos, fuente común y pestañas; interacciones locales. |
| turnos.js, turnos-avisos.js, avisos-mascotas.js, avisos-mascotas-inicio.js | Agendas, reservas y avisos internos. |
| guardias.js, ayuda.js, biblioteca.js, datos.js | Prototipos de urgencias, ayuda, información y catálogo. |
| _headers | Intención de políticas HTTP; no asumir que GitHub Pages aplica este archivo. |
| docs/, migrations/ | Documentación e historial SQL parcial. |

El antiguo menu-v14.js se conserva sin referencia en las entradas actuales. Evitar eliminarlo sin revisión de historial/caché.

## 2. Inventario de datos

| Recurso | Ubicación y alcance |
| --- | --- |
| Identidad y rol | Auth, public.usuarios y public.permisos. La cuenta consulta su rol; no puede autoasignarlo. |
| Persona y mascotas | public.mimo_cuenta_datos, claves mimo_persona_v1 y mimo_mascotas. JSON privado, revisión para evitar conflicto de guardado. |
| Instituciones | public.perfiles_especiales y perfiles_especiales_privados; esquemas mimo_v12_privado y mimo_v17_privado. |
| Perfil social, búsqueda, chat y eventos | mimo_v13_privado; RPC mimo_v13, mimo_v14, mimo_v16, mimo_buscar_v2, mimo_ficha_mascota_v1 y preferencias. |
| Fichas ampliadas y foto de mascota | mimo_v17_privado.mascotas_publicas; mimo_v17. Foto pública reducida en JSON, no original clínico. |
| Publicaciones y borrados | mimo_mascota_social_privado; RPC mimo_mascota_social. Identificador estable, audiencia y registro de borrados para evitar resurrección. |
| Reservas | mimo_turnos_privado; mimo_turnos, mimo_turnos_extra. |
| Avisos leídos de cuidados | public.mimo_avisos_mascota_leidos; reglas por usuario. |
| Originales privados | Storage mimo-privado-v15 (no público), carpetas por cuenta. |
| Adjuntos sociales | Storage mimo-publicaciones-v24 (no público), autorización según publicación. |
| Local | localStorage por cuenta, IndexedDB, reacciones, comentarios, guardados, denuncias, seguimiento del feed, guardias, perdidos/ayuda, parte de biblioteca, catálogo y copias antiguas. sessionStorage conserva sesión. |

No publicar identificadores reales, ubicaciones, archivos, backups o correos de usuarios en documentación. La región consultada del proyecto es sa-east-1 (São Paulo). La ubicación del resto de proveedores, condiciones contractuales y transferencias requieren validación.

## 3. Instalación y entornos

Clonar y cambiar a la rama indicada en [README](../README.md). Servir por HTTP local. Crear un Supabase de desarrollo separado para pruebas. Configurar URL, clave **publicable**, redirecciones autorizadas de Auth, CSP en las tres entradas y política de envío de correo. Nunca usar claves service_role, secretos SMTP o tokens GitHub en código cliente. No ejecutar scripts históricos sobre una base con datos reales sin verificar su estado.

**Inventario de migraciones a la fecha:** 14 entradas en el historial de Supabase; 4 archivos en migrations/ del repositorio. No existe una reconstrucción completa verificada. Entre ellas, identidad/permisos, perfiles especiales, datos privados v15, privacidad v16, equipos v17, turnos, publicaciones v24, vinculación v26 y foto/avisos v28. Las versiones intermedias pueden contener cambios ejecutados fuera de ese historial. Prioridad: extraer esquema sin datos, funciones, grants, políticas y configuración de buckets; conciliar historial y generar baseline reproducible en una instancia vacía. No copiar auth.users, datos de prueba reales, objetos Storage ni secretos. No ejecutar automáticamente las cuatro migraciones existentes.

## 4. Flujo de cambios

1. Confirmar rama y SHA actual, leer los archivos y contratos de datos antes de editar.
2. Delimitar alcance, respaldar datos cuando corresponda, trabajar en rama de desarrollo.
3. Revisar reglas servidor, no confiar solo en botones ocultos. Probar autenticado propietario, no propietario, administrador y anónimo.
4. Probar JavaScript, DOM, enlaces, caché, carga/descarga de archivos, móvil y escritorio. Versionar imports coordinadamente.
5. Para SQL: probar transacción revertida o proyecto aislado, aplicar migración con nombre y revisión, conservar fuente en GitHub, registrar resultados. No reejecutar una migración aplicada.
6. Crear commit sin force-push; comprobar que el HEAD no cambió mientras se trabajaba. Publicar en la rama de desarrollo y esperar GitHub Pages. Confirmar conclusión del workflow y probar la URL.
7. Actualizar README/manual/auditoría si cambia el comportamiento. Verificar main sin cambios.

## 5. Respaldo, recuperación y reversión

Pendiente implementar y ensayar un plan completo de copias: PostgreSQL, Auth/configuración y objetos de Storage por separado, copias cifradas de acceso limitado, inventario y calendario de retención, simulacro de recuperación en entorno aislado. No se verificó que el plan contratado cubra una recuperación específica ni que una copia de base incluya los archivos.

Para revertir frontend, revisar commit afectado y crear revert en desarrollo, sin reset destructivo ni cambiar main. Las migraciones de base no se revierten solo con revert de Git: evaluar compatibilidad de versiones, usar cambios compensatorios revisados y recuperar con procedimiento aprobado. No borrar tablas ni buckets como solución a un error de relación existente.

## 6. Pruebas mínimas de regresión

| Escenario | Resultado esperado |
| --- | --- |
| Registro / confirmar / recuperar | Flujo válido, sin sesión ajena ni exposición de token. |
| Rol común y admin | Menú correcto, operación admin denegada en servidor para común. |
| Mascota y foto | Encuadre correcto, guardado y relectura, ficha pública autorizada; sin filtración clínica. |
| Publicación / editar / eliminar | Audiencia respetada, sin duplicados ni resurrección; estado/fotos/reels separados, fechas conservadas. |
| Dos cuentas | Perfil privado, seguimiento pendiente y aceptado, bloqueo, descarga de archivo ajeno denegada. |
| Dos dispositivos | Guardado y conflicto controlado, recuperación de archivos; reacciones locales identificadas como tales. |
| Turnos | Reservas simultáneas sin solapamiento, duración, cancelación y acceso por responsable. |
| Avisos | Día, 30 min e inicio, lectura por cuenta y ausencia al completar/cancelar; aplicación cerrada no promete alerta. |
| Navegación | Tres páginas a 320/390 px y escritorio, teclado, zoom, accesibilidad y logout. |
| Recuperación | Restauración verificada en entorno de pruebas; no basta existencia de backup. |

La [auditoría v28](seguridad-v28.md) distingue lo comprobado de lo pendiente. Todavía no hay una suite CI completa de regresión ni pruebas de restauración acreditadas.
