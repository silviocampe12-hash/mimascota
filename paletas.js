(()=>{'use strict';
 // Una única identidad visual. Conservamos las preferencias de accesibilidad existentes.
 const temaKey='mimo_tema_v30',legacyKey='mimo_paleta_prueba_v29';
 const media=matchMedia('(prefers-color-scheme: dark)');
 let tema='claro';
 try{
  const guardado=localStorage.getItem(temaKey);
  tema=guardado==='oscuro'||guardado==='claro'?guardado:guardado==='sistema'?(media.matches?'oscuro':'claro'):'claro';
  localStorage.removeItem(legacyKey);
 }catch{}
 document.documentElement.dataset.paleta='mimos';
 function aplicarTema(valor){
  tema=valor==='oscuro'?'oscuro':'claro';
  document.documentElement.dataset.tema=tema;
  try{localStorage.setItem(temaKey,tema);}catch{}
  window.dispatchEvent(new CustomEvent('mimo-tema-aplicado',{detail:tema}));
 }
 const textoKey='mimo_texto_v1',movKey='mimo_movimiento_v1';
 function aplicarAccesibilidad(){
  let texto='normal',movimiento='sistema';
  try{texto=localStorage.getItem(textoKey)||texto;movimiento=localStorage.getItem(movKey)||movimiento;}catch{}
  document.documentElement.dataset.mimoTexto=texto==='grande'?'grande':'normal';
  document.documentElement.dataset.mimoMovimiento=movimiento==='reducido'?'reducido':'sistema';
 }
 aplicarTema(tema);aplicarAccesibilidad();
 window.addEventListener('mimo-tema-cambiar',e=>aplicarTema(e.detail));
 window.addEventListener('mimo-accesibilidad-cambiar',aplicarAccesibilidad);
 window.addEventListener('storage',e=>{
  if(e.key===temaKey)aplicarTema(e.newValue);
  if(e.key===textoKey||e.key===movKey)aplicarAccesibilidad();
 });
})();
