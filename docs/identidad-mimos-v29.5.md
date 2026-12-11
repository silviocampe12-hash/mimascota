# Identidad visual oficial de MIMOS — v29.5-dev

**Base aprobada:** imágenes entregadas por el usuario el 7/12/2026. **Naranja único:** `#db6500`.

## Activos

- `Imágenes/identidad/mimos-logotipo.svg`: **logotipo** o marca denominativa (MIMOS escrito con huellita).
- `Imágenes/identidad/mimos-huella.svg`: **isotipo** (huellita sola), para favicon y reacción «Me gusta».
- `Imágenes/identidad/mimos-icon-192.png`: icono instalable 192x192 para Chrome/Android.
- `Imágenes/identidad/mimos-icon-512.png`: icono instalable 512x512 para Chrome/Android.

Se vectorizaron los dibujos aportados para evitar bordes de fondo de la captura y aplicar el color hexadecimal exacto. Los PNG optimizados se derivan del isotipo. El archivo reemplazado `Imágenes/logo.png` fue eliminado de la rama de desarrollo.

## Dónde se usa

- Todo componente que lleva la clase `.mimo-logo` utiliza el logotipo vectorial oficial, también en acceso, cabecera y estado vacío.
- La utilidad `huella()` de `mascotas.js` muestra `Imágenes/identidad/mimos-huella.svg` por defecto para todas las especies en las reacciones «Me gusta».
- Las tres páginas HTML (`index.html`, `social-v13.html` e `invitaciones.html`) cargan `manifest.webmanifest`, favicon, `apple-touch-icon` y el color de navegador.
- El manifiesto PWA incluye tamaños 192x192 y 512x512, modo `standalone`, idioma es-AR, nombre «MIMOS» y `theme_color: #db6500`. La instalación depende de navegador, HTTPS y publicación del código; **no significa que exista una app en Google Play**.

## Tema

Se eliminaron las nueve combinaciones antiguas: no hay selector multicolor. Existe una sola paleta derivada de `#db6500`, con dos estados visuales:

- **Claro:** fondos crema y blanco, textos oscuros y naranja de marca.
- **Oscuro:** fondos marrón oscuro, textos claros y el mismo naranja de marca.

Los botones mantienen contraste legible con texto oscuro sobre naranja. La elección se guarda localmente en `mimo_tema_v30`. Se preservan sin cambios los ajustes `mimo_texto_v1` y `mimo_movimiento_v1` para accesibilidad. La clave de paleta anterior se abandona.

## Alcance y control

Se trabajó en la rama `feature/perfiles-mascotas` sin modificar `main`. Los archivos y enlaces fueron comprobados en GitHub; faltan pruebas visuales reales en Android y verificar el flujo de instalación tras desplegar la rama. Si el navegador conserva un icono previo de una instalación anterior, puede requerir actualizar o volver a instalar el acceso directo.

El manifiesto y los íconos para PWA no publican un paquete en Google Play. No se añadió un service worker de caché que pudiera guardar datos privados sin una estrategia de privacidad.
