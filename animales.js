// Ilustraciones vectoriales originales de Mimos. Sin imágenes remotas.
(() => {
 const drawings={
 perro:'<path d="M19 34Q7 27 9 15" fill="none" stroke="currentColor" stroke-width="5" stroke-linecap="round"/><ellipse cx="35" cy="33" rx="20" ry="12"/><circle cx="56" cy="23" r="11"/><path d="M50 14 45 7q-8 2-4 19l10 1Z"/><path d="M62 23h10q5 6-7 9h-9Z"/><circle cx="59" cy="20" r="1.7" fill="var(--mimo-surface,#fff)"/>',
 gato:'<path d="M18 34Q3 31 8 14Q11 7 15 11" fill="none" stroke="currentColor" stroke-width="4" stroke-linecap="round"/><ellipse cx="35" cy="34" rx="20" ry="10"/><circle cx="56" cy="24" r="10"/><path d="m48 18 1-12 9 9 8-8 1 14Z"/><circle cx="59" cy="22" r="1.6" fill="var(--mimo-surface,#fff)"/>',
 caballo:'<path d="M17 30Q3 22 8 15l7 11Z"/><ellipse cx="35" cy="34" rx="22" ry="11"/><path d="M48 34 48 17 56 9 65 12 70 22 64 28 55 24 55 36Z"/><path d="m51 13 1-9 5 6 5-7 1 9Z"/><circle cx="62" cy="16" r="1.5" fill="var(--mimo-surface,#fff)"/>'
 };
 function animal(tipo){
 const shape=drawings[tipo]||drawings.perro;
 return '<svg class="mimo-animal mimo-animal-'+tipo+'" viewBox="0 0 80 60" aria-hidden="true" fill="currentColor">'+shape+
 '<g class="mimo-patas-atras" stroke="currentColor" stroke-width="5" stroke-linecap="round" fill="none"><path d="M25 39 20 49 13 53"/><path d="M30 39 35 47 42 51"/></g><g class="mimo-patas-adelante" stroke="currentColor" stroke-width="5" stroke-linecap="round" fill="none"><path d="M46 39 51 47 60 50"/><path d="M50 38 47 48 42 53"/></g></svg>';
 }
 globalThis.MimoAnimales=Object.freeze({animal,duo:()=>animal('perro')+animal('gato'),carga:()=>'<div class="mimo-carga-animales" aria-hidden="true">'+animal('perro')+animal('gato')+animal('caballo')+'<span class="mimo-animal mimo-animal-pelota" aria-hidden="true"></span></div>'});
})();
