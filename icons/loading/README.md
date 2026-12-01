# Animaciones de Mimos

## Archivos
- `perro.svg`: sprite horizontal de 12 fotogramas de 358 × 230, con fondo transparente, vectorizados a partir de la lámina original del usuario (4 × 3). Se recortó el margen vacío y se simplificaron los contornos aproximadamente 2 píxeles en la escala original.
- `loading.css`: reproducción, color, tamaño y recorrido de la cabecera publicitaria.
- `../../menu-unificado.js`: contiene las dos instancias de la animación.

## Editar desde GitHub
Entrá en la rama feature/perfiles-mascotas, carpeta icons/loading. Abrí loading.css y pulsá el lápiz (Edit this file). Confirmá con Commit changes en esta misma rama.

- Velocidad de los cuadros: `--perro-duracion: 1.8s` (12 / 1.8 = 6.67 fps). Subí a 2.4s para 5 fps o bajá a 1.2s para 10 fps. No cambia la duración total de la publicidad.
- Tamaño: `--perro-ancho: 64px`.
- Color: `background-color: var(--mimo-primary)` toma el acento de la paleta y modo actuales. No hace falta generar un archivo por paleta.
- Recorrido: en mimo-carrera-perros, 32.5% a 53% de 20 s = 4.1 s. No cambies el ciclo de 20 s sin revisar el reloj de los anuncios y el menú superior.

## Sumar otro perro
En menu-unificado.js, buscá mimo-carrera-publicitaria y duplicá un span de clase mimo-dog-runner. Si agregás una tercera instancia, ajustá también el desplazamiento inicial de -140px a aproximadamente -210px para que empiece fuera de la pantalla.

## Sumar otro animal
1. Creá un sprite de siluetas con fondo transparente. Para reutilizar estas reglas sin cambios, usá 12 cuadros horizontales de 358 × 230 px (4296 × 230 px en total). Puede ser SVG o PNG.
2. En GitHub, Add file > Upload files, dentro de icons/loading. Por ejemplo, gato.svg.
3. En loading.css, agregá:
   ```css
   .mimo-carrera-publicitaria .mimo-dog-runner--gato {
     -webkit-mask-image: url("./gato.svg");
     mask-image: url("./gato.svg");
   }
   ```
4. En menu-unificado.js, agregá la clase mimo-dog-runner--gato a una de las instancias o duplicala.
5. Si cambia la cantidad de cuadros, adaptá el tamaño de máscara (N × 100% de ancho), los N pasos y posiciones i/(N-1) × 100%, así como la relación de aspecto de cada cuadro.
6. Actualizá el parámetro ?v= de las referencias de los archivos que editaste en index.html, social-v13.html e invitaciones.html, para evitar caché.

La animación se oculta si el dispositivo solicita movimiento reducido. La carga de inicio de sesión y las demás funciones permanecen sin cambios.

## Animales añadidos — 12 fotogramas cada uno

La carpeta incluye ahora `gato.svg`, `caballo.svg`, `vaca.svg`, `paloma.svg` y `tortuga.svg`, además del `perro.svg` ya existente. Son sprites vectoriales de silueta negra con fondo transparente, preparados para recibir el color de la paleta desde CSS. **Cada archivo nuevo contiene 12 fotogramas horizontales de 96×96 px** (lienzo completo de 1152×96).

Se vectorizaron a partir de las secuencias de imágenes previamente preparadas para Mimos, manteniendo el ciclo de movimiento. Para animar los cinco nuevos animales hay un archivo independiente `animales.css` que **no altera** la animación publicitaria del perro.

### Uso de los nuevos sprites

Agregá la hoja de estilos a la página que vaya a mostrarlos:

```html
<link rel="stylesheet" href="./icons/loading/animales.css">
```

Un ejemplo con el gato:

```html
<span class="mimo-animal-loading mimo-animal--gato" role="img" aria-label="Gato corriendo"></span>
```

También se puede usar `mimo-animal--caballo`, `mimo-animal--vaca`, `mimo-animal--paloma` y `mimo-animal--tortuga`.

Personalización sin generar imágenes adicionales:

- `--mimo-animal-tamano: 64px` controla la medida del loader.
- `--mimo-animal-duracion` controla los 12 cuadros; cada animal conserva su ritmo original.
- `--mimo-primary` define el color; si no existe, utiliza `currentColor`.
- Se respeta `prefers-reduced-motion` para mostrar una imagen estática a quienes desactivaron las animaciones.

**Importante:** estos archivos son sprites SVG para la aplicación, no copias binarias de los GIF y PNG originales. Los cinco están preparados para reutilizarse cuando se decida qué pantalla los mostrará; no se insertaron automáticamente en la interfaz.
