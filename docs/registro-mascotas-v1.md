# MIMOS — Registro de mascotas 1.0

Implementado en la rama `feature/perfiles-mascotas`. Se conserva el sistema de mascotas y la autenticación de la app, sin duplicar almacenamiento ni introducir dibujos de IA.

## Flujo

1. **Conocemos a tu mascota:** nombre obligatorio, especie buscable mediante `datalist` y entrada `Otro` personalizable, foto opcional.
2. **Conocemos un poquito más:** una pantalla por pregunta, con fecha real o edad aproximada (semanas, meses, años) o desconocida; sexo opcional; raza/variedad según especie y omitida cuando la identificación personalizada ya es específica.
3. **Acta de bienvenida:** vista previa no legal con foto o huella provisional, nombre, datos conocidos, edad calculada cuando hay fecha de nacimiento. Permite volver a cada respuesta sin perder datos; guardado confirmado antes de bienvenida final.

Lola está preparada mediante `[data-ilustracion="lola-*"]` y `[data-expresion]`; las futuras mascotas mediante `[data-ilustracion="mascota"][data-especie]`. No se incluyen imágenes definitivas. Los marcadores visuales usan CSS y huella SVG existente.

## Reutilización y persistencia

- `perfiles.js`: misma ruta `#agregar-mascota`, vista `crearVistaMascotas`, selección de mascota, edición y guardado `persistir`. La vista anterior de alta se reemplazó por `crearRegistroMascota`.
- `mascotas.js`: preserva todos los campos anteriores y añade `edadAproximadaUnidad`, `edadAproximadaEsEstimada` y `edadOrigen`. Datos anteriores que solo tengan `edad` o `edadAproximada` siguen interpretándose como años aproximados.
- `nube.js` y `almacenamiento.js`: siguen guardando el array de mascotas en `public.mimo_cuenta_datos`, clave `mimo_mascotas`, con control optimista de revisiones.
- `multimedia.js`: las fotos del registro se almacenan mediante `guardarArchivoNube` en el bucket privado `mimo-privado-v15`, referenciadas solo mediante `fotoPrincipalId`. No se incrustan archivos base64 en la base de datos ni se publican automáticamente en una red social.
- `registro-mascota.js`: interfaz guiada, vista previa, validaciones, bloqueo de doble pulsación y manejo de errores.
- `registro-mascota.css`: composición móvil y escritorio, colores por variables existentes, modo oscuro y `prefers-reduced-motion`.
- `aplicacion.js`, `sesion.js`, `app.js`, `index.html` y los importadores de sesión `admin.js`, `comunidad.js`, `perfiles-especiales.js`: solo se actualizaron las referencias/versiones de módulos para que todas las pantallas utilicen la misma instancia de autenticación y reciban el nuevo registro.

**Base de datos:** sin migraciones ni cambios destructivos. La tabla ya guarda un `jsonb` extensible y el bucket ya existe con RLS por propietario.

## Comprobaciones efectuadas

- 18 pruebas de lógica y modelo: fechas válidas/bisiestas/futuras, edades en tres unidades, límites, identificación de especies y compatibilidad con datos antiguos. **18/18 correctas.**
- 13 pruebas de DOM simulado: pasos, retrocesos sin perder datos, variedad de tortuga, acta, guardado único, confirmación final y acceso al perfil. **13/13 correctas.**
- 8 comprobaciones adicionales de DOM simulado: edición desde acta, error de red, preservación de respuestas y reintento. **8/8 correctas.**
- 13 comprobaciones estáticas de importaciones, código y CSS. **13/13 correctas.**
- Transacción con rol `authenticated`: agregó y releyó un registro temporal con edad aproximada dentro del array existente; **resultado 1 agregado y 1 recuperado, con `ROLLBACK`**.
- Consulta posterior: **3 cuentas, 4 mascotas reales, 0 mascotas de prueba persistidas**.
- RLS revisadas: `mimo_cuenta_datos` y `storage.objects` limitan operaciones al propietario autenticado.

## Limitaciones de verificación

**No se ejecutó un flujo completo en un navegador con una sesión real de usuario**, ni una subida de imagen autenticada de extremo a extremo. No se pudieron descargar los archivos del repositorio en el navegador local de pruebas por falta de acceso de red desde ese entorno. Por tanto, **no se considera aprobada la prueba visual real en móviles**, aunque hay estilos responsivos y se ha comprobado la navegación simulada. Antes de dar el criterio de aceptación por cerrado, realizar una prueba en Android y escritorio con cuenta de prueba, foto opcional y varias mascotas, verificando recuperación tras recarga, acta y acceso al perfil.

El registro no modifica los contenidos de Comunidad, mensajería, autenticación, reacciones ni datos clínicos.
