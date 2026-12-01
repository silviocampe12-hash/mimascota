# Animaciones de Mimos — v48

El catálogo activo comprende 12 SVG de 12 fotogramas: seis especies originales (perro, gato, caballo, vaca, paloma y tortuga) y seis variantes de acciones. El perro tiene celdas de 358 × 230 px (4296 × 230 en total); los otros tienen celdas de 96 × 96 (1152 × 96). No deformar las proporciones.

## Funcionamiento
- `../../animales.js`: catálogo de especies, selección aleatoria y rotación de indicadores. Cada anuncio elige dos especies distintas y una variante aleatoria de cada una; no se repite inmediatamente la misma pareja de especies, ni siquiera en orden invertido. Hay 60 combinaciones de sprites sin distinguir el orden. Cambia al comienzo del ciclo, fuera de pantalla.
- `animales.css`: máscaras SVG, proporciones, tamaños y fotogramas; usa `--mimo-primary` para el color de la paleta activa.
- `loading.css`: sincronización de publicidad, animales y barrido del logo. Conserva 20 s de ciclo, 4,1 s de recorrido y 1,8 s por 12 fotogramas (6,7 FPS).
- Cada indicador empieza con una de las 12 animaciones aleatorias; si la espera continúa, cambia a otra especie tras aproximadamente 2,4 s, con posibilidad de utilizar cualquiera de sus variantes. No se alarga la carga real. Al salir de la pantalla, deja de rotar.
- Con movimiento reducido, la carga muestra una silueta aleatoria estática y el banner oculta los animales, igual que antes.

## Incorporar otro animal
1. Subí un SVG transparente con 12 cuadros horizontales a esta carpeta, por ejemplo conejo.svg.
2. En animales.css agregá `.mimo-animal--conejo{--mimo-animal-sprite:url("./conejo.svg");--mimo-animal-duracion:1.2s}`. Si la celda no es cuadrada, agregá `--mimo-animal-proporcion:ancho/alto` con sus medidas reales.
3. En ../../animales.js agregá 'conejo' al arreglo especies. A partir de ahí entra tanto en la publicidad como en las cargas.
4. Actualizá la versión de caché de animales.js y animales.css en los tres HTML (index, social-v13, invitaciones).

Para cambiar cada cuánto se transforma durante una carga, editá `const intervalo=2400` en animales.js (milisegundos). Para cambiar la velocidad de cada especie, modificá --mimo-animal-duracion en animales.css; la cabecera conserva su propio ritmo en loading.css. No modificar el reloj publicitario sin revisar también los tiempos del logo y los anuncios.

## Reutilizar en otra carga
Para un nodo de estado existente, usá `MimoAnimales.indicador(nodo)` y retiralo normalmente al completar o fallar la consulta. Si utilizás un mensaje de estado de interfaz con role="status" y texto breve como "Cargando…", el indicador central lo agrega automáticamente. No usar en texto de publicaciones ni en datos del usuario.


## Variantes de acciones (archivos nuevos, sin reemplazos)

Además de los seis sprites originales, existen estas seis secuencias alternativas de **12 fotogramas horizontales** cada una:

| Archivo | Secuencia |
| --- | --- |
| `perro_pelota.svg` | Corre, se alza para buscar una pelota, la atrapa y continúa con ella |
| `gato_ovillo.svg` | Corre, se detiene a jugar con un ovillo y reanuda |
| `vaca_pasto.svg` | Corre, se detiene, baja la cabeza a comer pasto durante dos cuadros centrales y sigue |
| `caballo_alzado.svg` | Galopa, se levanta sobre las patas traseras y vuelve a galopar |
| `tortuga_caparazon.svg` | Camina, retrae cabeza y patas, sale del caparazón y sigue |
| `paloma_picoteando.svg` | Camina, se detiene, picotea y sigue |

Se conserva `perro.svg`, `gato.svg`, `vaca.svg`, `caballo.svg`, `tortuga.svg` y `paloma.svg` sin cambios. Las variantes son **dibujos vectoriales nuevos inspirados en los anteriores**, no conversiones píxel a píxel de imágenes externas. Son sprites con transparencia, no GIF.

El perro con pelota usa celdas de 358×230 px; las otras variantes, de 96×96 px. Todas funcionan con el mismo `@keyframes mimo-animal-fotogramas` de `animales.css` y toman automáticamente el color de `--mimo-primary`.

Para usar una variante donde corresponda, agregá ambas clases:

```html
<span class="mimo-animal-loading mimo-animal--gato-ovillo"
      role="img" aria-label="Gato jugando con un ovillo"></span>
```

Las otras clases son `mimo-animal--perro-pelota`, `mimo-animal--vaca-pasto`, `mimo-animal--caballo-alzado`, `mimo-animal--tortuga-caparazon` y `mimo-animal--paloma-picoteando`. Las seis variantes ya participan en la selección aleatoria del banner y las cargas, junto a los seis sprites originales. Los identificadores CSS usan guiones; los nombres de archivos de variantes usan guiones bajos. Para sumar una variante, usá el patrón especie-accion en el catálogo y especie_accion.svg para el archivo.
