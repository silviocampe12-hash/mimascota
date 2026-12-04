# MIMOS — pendiente de eliminación integral de cuenta

**Estado:** especificación de seguridad, **no implementada ni desplegada**. Actualizada el 04/12/2026 para v29.2-dev.

## Por qué no hay un botón de eliminación definitivo todavía

MIMOS combina Supabase Auth, datos privados del titular, mascotas y salud, archivos en Storage, perfiles públicos y sociales, publicaciones, chats, eventos, turnos, seguimientos, roles e información local. Eliminar únicamente la cuenta de Auth o una fila del perfil puede dejar datos o referencias huérfanas, o impedir que el propietario vuelva a gestionarlos.

No se debe invocar `auth.admin.deleteUser` desde el navegador ni exponer una clave `service_role`. No se debe ejecutar un `DELETE` general desde el cliente.

## Condiciones para habilitar la función

1. Inventario verificado de tablas, funciones, referencias, archivos y políticas de retención reales. La carpeta `migrations/` actual no reconstruye por sí sola todo el esquema.
2. Endpoint de servidor autenticado, con autorización basada en la identidad verificada del token y **nunca** en un `usuario_id` enviado por el cliente. Confirmación explícita de una operación destructiva, más verificación reciente de identidad cuando corresponda.
3. Plan de borrado o anonimización aprobado para cada sistema: `mimo_cuenta_datos`, fotos y medios en Storage, publicaciones, mensajes, relaciones, notificaciones, turnos, directorios y registros que deban retenerse por razones operativas o legales.
4. Borrado idempotente o con estado de progreso para recuperar fallas parciales, sin exponer detalles sensibles en registros de servidor; limpieza segura de archivos privados y copias locales únicamente después de confirmar las operaciones remotas.
5. Garantizar que una persona no pueda eliminar los datos de otra: pruebas con cuentas independientes, filas sin autorización, archivos de otros propietarios y tokens caducados.
6. Definir la política de retención, los plazos y el tratamiento de datos compartidos con terceros antes de publicar condiciones legales definitivas.
7. Probar el proceso de punta a punta en **un Supabase de desarrollo separado**, con datos sintéticos; recién después revisar el procedimiento de despliegue a producción.

## Criterios de aceptación

- Ningún dato de otra cuenta se modifica.
- Ningún archivo privado queda accesible a terceros por referencias huérfanas.
- Se explica al usuario qué se borrará, qué se conservará y por cuánto tiempo.
- Se obtiene confirmación explícita antes de comenzar.
- Se informa con precisión si la operación fue completa, parcial o falló.
- No se afirma que el borrado es irreversible o instantáneo si subsisten copias de seguridad sujetas a retención.
- El botón solo se habilita cuando el endpoint de servidor está implementado, auditado y desplegado con permisos restringidos.

## Alternativa actualmente disponible

En **Configuración → Mis datos**, el usuario puede obtener una **exportación parcial** en JSON de sus registros personales y mascotas, siempre que su sesión esté autenticada. No es una copia integral de la cuenta y no habilita eliminación automática.
