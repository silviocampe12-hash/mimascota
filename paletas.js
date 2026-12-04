(()=>{'use strict';
 const opciones=['mandarina','salvia','uva','mango','cacao','oceano','lavanda','oliva','frambuesa'];
 const key='mimo_paleta_prueba_v29',temaKey='mimo_tema_v30',media=matchMedia('(prefers-color-scheme: dark)');
 let tema='claro',actual='salvia';try{actual=localStorage.getItem(key)||actual;tema=localStorage.getItem(temaKey)||tema;}catch{}
 function aplicar(v){if(!opciones.includes(v))v='salvia';document.documentElement.dataset.paleta=v;try{localStorage.setItem(key,v);}catch{}}
 function aplicarTema(v){if(!['claro','oscuro','sistema'].includes(v))v='claro';tema=v;document.documentElement.dataset.tema=v==='sistema'?(media.matches?'oscuro':'claro'):v;try{localStorage.setItem(temaKey,v);}catch{}}
 // Las opciones de accesibilidad son locales a este dispositivo, no por cuenta.
 const textoKey='mimo_texto_v1',movKey='mimo_movimiento_v1';
 function aplicarAccesibilidad(){
  let texto='normal',movimiento='sistema';
  try{texto=localStorage.getItem(textoKey)||texto;movimiento=localStorage.getItem(movKey)||movimiento;}catch{}
  document.documentElement.dataset.mimoTexto=texto==='grande'?'grande':'normal';
  document.documentElement.dataset.mimoMovimiento=movimiento==='reducido'?'reducido':'sistema';
 }
 aplicar(actual);aplicarTema(tema);aplicarAccesibilidad();
 window.addEventListener('mimo-paleta-cambiar',e=>aplicar(e.detail));window.addEventListener('mimo-tema-cambiar',e=>aplicarTema(e.detail));
 media.addEventListener('change',()=>{if(tema==='sistema')aplicarTema(tema);});
 window.addEventListener('mimo-accesibilidad-cambiar',aplicarAccesibilidad);
 window.addEventListener('storage',e=>{if(e.key===temaKey)aplicarTema(e.newValue);if(e.key===key)aplicar(e.newValue);if(e.key===textoKey||e.key===movKey)aplicarAccesibilidad();});
})();
