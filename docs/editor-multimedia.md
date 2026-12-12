# Editor multimedia: revisión y pruebas
Rama experimental. Integración en Comunidad > Publicar > seleccionar archivo > Editar. No cambia Supabase ni sus reglas de acceso. Al aplicar, se reemplaza el adjunto local; cancelar mantiene el original.
- 20 filtros, brillo/contraste/saturación, texto, movimiento, rotación, escala, 8 SVG de Mimos, 30 emojis del dispositivo y colecciones Noto, Twemoji, OpenMoji y Fluent estático.
- Fabric y Konva se cargan bajo demanda; el editor usa Canvas de reserva. MediaPipe se carga al solicitar detección; el modelo EfficientDet-Lite0 detecta animales completos, no puntos faciales. Corona sugerida en un fotograma, sin seguimiento. 
- Video: Canvas/MediaRecorder/Web Audio, salida MP4 o WebM según navegador, hasta 30 segundos y resolución máxima de 720 px por lado mayor. Archivo original se conserva si se cancela. El audio se reenvía al stream; comprobar sincronía. No se usan FFmpeg.wasm ni WebCodecs; no se incorporó Fluent Animated (APNG/LFS y exportación animada pendiente). No se agregan servicios de pago.
- Los gráficos de terceros se descargan desde jsDelivr con versiones fijadas; se guardaron seis gráficos de terceros en stickers-terceros/ y ocho propios en stickers-mimos/. Las colecciones restantes se cargan desde CDN; no se copió la biblioteca completa. Ver licencias-multimedia.html y textos. Revisar compatibilidad CC BY-SA cuando se exportan composiciones; Noto README y LICENSE raíz no coinciden en la denominación de licencia, revisar antes de producción. No incorporar banderas.
- CSP: autoriza compilación WASM y descargas de modelo en la ruta mediapipe-models de storage.googleapis.com y jsDelivr. No se autoriza unsafe-eval general. Evaluar integridad y alojamiento local de dependencias antes de producción.
## Pruebas requeridas (sin realizar todavía)
En navegador real, con cuenta y datos ficticios en backend de pruebas, sin tocar producción:
1. Abrir publicación con una y cuatro fotos, editar/cancelar, seleccionar cada colección; comprobar que no se pierde el archivo ni su visibilidad.
2. Filtros y ajustes, texto, arrastrar y eliminar stickers, créditos legibles, modo claro/oscuro y celular de 360 px.
3. Foto GIF/AVIF y PNG con transparencia; salida JPEG prevista. Probar foto con EXIF y revisar calidad.
4. Videos con/sin audio, MP4/WebM, duración 5 y 30 s, video de >30 s debe ofrecer cancelar. Revisar audio, duración, reproducción, relación de aspecto y subida; no publicar pruebas en datos reales.
5. Probar Chrome Android, Safari iOS y escritorio, falla CDN, falla modelo y cancelación durante exportación. Si el navegador no exporta, el original queda disponible.
6. Revisar almacenamiento, rendimiento, dependencias, licencias y privacidad; confirmar que no hay carga de medios a dominios externos. No fusionar hasta verificar.

## v30.1.2: texto creativo
11 estilos tipográficos (8 familias OFL, 3 genéricas), 9 efectos, dos colores, opacidad, edición y selección de capas. Video: tres animaciones y opción fija. Texto y stickers se dibujan en Canvas con el mismo motor de previsualización/exportación; Konva se mantiene para composiciones sin texto. Tipografías descargadas de Google Fonts. Comprobar en Android/iOS colores, acentos, carga de fuentes, animación, selección y exportación; aún no hay prueba en navegador real.
