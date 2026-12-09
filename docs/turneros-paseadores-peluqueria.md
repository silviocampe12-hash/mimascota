# MIMOS — Turneros separados: paseadores, peluquería y veterinaria

**Versión de desarrollo:** v29.3-dev · 06/12/2026  
**Estado:** código en `feature/perfiles-mascotas`, todavía no publicado en `main`.

## Accesos visibles

- `#turnero-paseador`: prueba de paseadores.
- `#turnero-peluqueria`: prueba de peluquería y estética canina.
- `#profesionales`: directorio y turnero exclusivamente **veterinarios**.
- `#turnos`: turnos veterinarios existentes y reservas simuladas de paseadores/peluquería.
- En el menú **Explorar**, Inicio y Paseos se exponen los dos nuevos turneros.

Cualquier **cuenta con sesión iniciada en MIMOS** puede ver y probar las pantallas y el rol de profesional, sin un permiso especial de trabajo. El acceso externo sin sesión sigue cerrado por la pantalla de autenticación general. El texto de las pantallas indica explícitamente que, más adelante, se aplicarán los permisos y la verificación profesional correspondientes.

## Funcionalidad de la demostración

- **Reservas de prueba:** elegir mascota real propia, servicio, fecha y horario disponible.
- **Confirmación mixta por servicio:** automática o pendiente de aprobación por el profesional ficticio.
- **Paseos grupales:** cupos máximos configurables. Los turnos individuales ocupan su propia franja.
- **Duraciones:** configurables entre 15 y 240 minutos, en múltiplos de 15 minutos.
- **Días y horario laboral:** seleccionables desde la agenda de prueba.
- **Gestión de prueba:** confirmar, rechazar, cancelar o marcar como completado.
- **Pendientes:** reservan cupo provisionalmente por hasta 12 horas; al vencer, liberan disponibilidad.
- **Agenda de mascota:** al crear y al modificar la reserva, se agrega o actualiza un registro en la agenda privada almacenada en Supabase, identificado por el ID único de la reserva. Lleva la etiqueta **[DEMO]** para evitar confundirlo con una prestación profesional real.
- **Turnos veterinarios:** el nuevo flujo solicita una mascota registrada y guarda el turno en su agenda. En **Mis turnos** se agregó **Actualizar agenda de mascota** para reconciliar registros anteriores o cambios de estado.

## Datos y seguridad

Se creó por una migración aditiva de Supabase (`mimo_turneros_demo_privado_con_rls`) la tabla `public.mimo_turneros_demo`.

- No se modificaron ni borraron reservas existentes de `mimo_turnos_privado`.
- Cada usuario tiene una sola fila identificada por `propietario`.
- RLS: lectura, inserción y actualización restringidas a `auth.uid() = propietario`.
- El rol `anon` no tiene acceso a la tabla; los usuarios autenticados no pueden leer ni editar datos de otras cuentas.
- Límite de 1 MiB para el documento de simulación y control de revisión para evitar sobrescrituras accidentales desde otro dispositivo.
- No se permite gestionar reservas reales de otros profesionales desde la pantalla de demostración.

## Limitaciones antes de abrir el servicio real

**Las reservas nuevas de paseadores y peluquería todavía no se comparten entre las cuentas de clientes y profesionales.** Cada usuario simula ambos roles sobre sus propios datos privados. Por eso, estas pantallas no se anuncian como agenda de un prestador real y no garantizan disponibilidad entre diferentes usuarios.

Pendiente para una fase posterior: alta y verificación de profesionales, roles de gestión, agenda central por prestador, autorizaciones y cupos transaccionales de servidor, reservas recurrentes y pruebas reales con dos cuentas, política de cancelaciones y notificaciones push. No hay pagos online, confirmaciones por email ni GPS.

No se ejecutaron pruebas con cuentas reales autorizadas ni una revisión visual completa en Android. Las verificaciones efectuadas hasta el momento son unitarias/de código y de estructura RLS. Antes de publicarlo en `main`, validar flujos de punta a punta y resoluciones móviles.

## Pruebas

`tests/turneros-servicios.test.cjs` cubre: cupos simultáneos, horarios superpuestos, caducidad, separación de veterinaria y actualización idempotente de la agenda.

El personal podrá revisar los enlaces desde Inicio / Explorar en la rama de desarrollo. **GitHub Pages que sirve `main` no cambia hasta realizar una publicación posterior.**
