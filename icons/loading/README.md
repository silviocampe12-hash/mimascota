# Animaciones de Mimos — v51

Seis animales originales, perro_pelota.svg (12 cuadros) y gato_jugando.svg (16 cuadros vectorizados de la lámina gato_jugando.jpg). Se conserva el JPG original. El gato tiene cuadros de 180 × 126, los perros 358 × 230 y los restantes 96 × 96.

- Las especies originales aparecen en parejas aleatorias distintas, sin repetir inmediatamente la pareja. Las dos variantes de juego aparecen individualmente y también participan de la rotación aleatoria de carga.
- Perro: pausa en el cuadro 8 durante dos cuadros adicionales, luego sigue con 9–12. Gato: 1–16, pausa en 11 durante dos cuadros adicionales, reinicio 1–8; termina en el 8.
- El recorrido publicitario sigue durando 4,1 s, dentro del ciclo de 20 s. Las pausas sincronizan animales, logo y publicidad mediante linear() en navegadores compatibles; en navegadores antiguos se mantienen las pausas de fotogramas aunque el desplazamiento no se detiene.
- Carga común: rotación cada 2,4 s; carga de juego: cada 4,1 s si sigue pendiente. No se demora ninguna operación real. La rotación evita la misma especie inmediatamente después, incluso sus variantes.
- Para agregar otro animal, subí un SVG transparente, agregalo al catálogo de animales.js y define su máscara, proporción y fotogramas en animales.css. Actualizá las referencias de caché en index.html, social-v13.html e invitaciones.html. Para cambiar una pausa, modifica las secuencias CSS de juego y su curva de recorrido en loading.css conjuntamente.
