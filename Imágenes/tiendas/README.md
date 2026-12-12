# Biblioteca modular Mimos

Dos familias originales de SVG: `clasico` (colores y proporciones inspirados en v30) y `lapiz` (textura de trazos inspirada en la referencia). Cada pieza está separada por categoría; los grupos `art` se reutilizan con SVG use y variables CSS --pc-primario, --pc-secundario, --pc-borde, --pc-vidrio, --pc-sombra. Las mascotas originales de Catálogos están en mascotas/. Los dibujos son rediseños vectoriales, no recortes de las láminas PNG. Sin fuentes externas en los SVG; el texto de cartel se superpone mediante HTML. Los recursos anteriores se conservan en el historial Git.


## Láminas originales
71 piezas WebP transparentes recortadas individualmente de las ilustraciones generadas: `clasico-ilustrado/` y `lapiz-ilustrado/`. Los estilos clásicos y lápiz del editor muestran estos archivos primero; cuando falta una variante se conserva el SVG correspondiente. Las bibliotecas vectoriales siguen disponibles por separado. El color personalizado se aplica localmente a una copia de la ilustración sin modificar el original. Los sprites arcade viven en `mascotas/arcade/` y sólo rotan en Catálogos; los ocho sprites históricos se conservan.


## Colección Mimos naranja y crema
50 recortes WebP transparentes de las siete láminas nuevas: 44 piezas de tienda y 6 mascotas. `naranja/` es la biblioteca principal del editor (estilo guardado `clasico`). Las molduras opcionales se conservan de la biblioteca anterior. Las puertas y vidrieras son los módulos completos de las láminas, incluyendo sus adornos dibujados. El color se adapta sobre una copia local, con el original intacto. Las mascotas nuevas alternan con los sprites arcade y los animales originales solamente en Catálogos.
