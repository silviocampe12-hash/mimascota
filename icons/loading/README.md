# Animaciones de Mimos — base v47 + perro con pelota

Los siete SVG activos son los seis sprites originales de 12 fotogramas (perro, gato, caballo, vaca, paloma y tortuga) y perro_pelota.svg. Ambos perros tienen celdas de 358 × 230 px (4296 × 230 en total); los otros tienen celdas de 96 × 96 (1152 × 96). No deformar las proporciones.

## Funcionamiento
- `../../animales.js`: catálogo de especies, selección aleatoria y rotación de indicadores. Cada anuncio elige dos especies distintas; no se repite inmediatamente la misma pareja, ni siquiera en orden invertido. Cambia al comienzo del ciclo, fuera de pantalla.
- `animales.css`: máscaras SVG, proporciones, tamaños y fotogramas; usa `--mimo-primary` para el color de la paleta activa.
- `loading.css`: sincronización de publicidad, animales y barrido del logo. Conserva 20 s de ciclo, 4,1 s de recorrido y 1,8 s por 12 fotogramas (6,7 FPS).
- Cada indicador empieza con una especie aleatoria; si la espera continúa, cambia a otra tras aproximadamente 2,4 s. No se alarga la carga real. Al salir de la pantalla, deja de rotar.
- Con movimiento reducido, la carga muestra una silueta aleatoria estática y el banner oculta los animales, igual que antes.

## Incorporar otro animal
1. Subí un SVG transparente con 12 cuadros horizontales a esta carpeta, por ejemplo conejo.svg.
2. En animales.css agregá `.mimo-animal--conejo{--mimo-animal-sprite:url("./conejo.svg");--mimo-animal-duracion:1.2s}`. Si la celda no es cuadrada, agregá `--mimo-animal-proporcion:ancho/alto` con sus medidas reales.
3. En ../../animales.js agregá 'conejo' al arreglo especies. A partir de ahí entra tanto en la publicidad como en las cargas.
4. Actualizá la versión de caché de animales.js y animales.css en los tres HTML (index, social-v13, invitaciones).

Para cambiar cada cuánto se transforma durante una carga, editá `const intervalo=2400` en animales.js (milisegundos). Para cambiar la velocidad de cada especie, modificá --mimo-animal-duracion en animales.css; la cabecera conserva su propio ritmo en loading.css. No modificar el reloj publicitario sin revisar también los tiempos del logo y los anuncios.

## Reutilizar en otra carga
Para un nodo de estado existente, usá `MimoAnimales.indicador(nodo)` y retiralo normalmente al completar o fallar la consulta. Si utilizás un mensaje de estado de interfaz con role="status" y texto breve como "Cargando…", el indicador central lo agrega automáticamente. No usar en texto de publicaciones ni en datos del usuario.

El perro con pelota participa en la selección del banner y de las cargas. Las dos animaciones de perro se consideran una misma especie al evitar repeticiones. No se activan otras variantes. Referencias de caché de las animaciones: v50.
