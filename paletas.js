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
  document.documentElement.dataset.mimoTexto=['pequeno','normal','grande','muy-grande'].includes(texto)?texto:'normal';
  document.documentElement.dataset.mimoMovimiento=movimiento==='reducido'?'reducido':'sistema';
 }
 const animalesKey='mimo_animales_coleccion_v1';
 function aplicarAnimales(valor){
  const n=valor==='2'?'2':'1';
  document.documentElement.dataset.mimoAnimales=n;
  try{if(localStorage.getItem(animalesKey)!==n)localStorage.setItem(animalesKey,n);}catch{}
  window.dispatchEvent(new CustomEvent('mimo-animales-aplicados',{detail:n}));
 }
 let animales='1';try{animales=localStorage.getItem(animalesKey)||'1';}catch{}
 aplicarAnimales(animales);
 window.addEventListener('mimo-animales-cambiar',e=>aplicarAnimales(e.detail));
 const fondoKey='mimo_fondo_global_v1';
 function aplicarFondo(activo){
  document.documentElement.dataset.mimoFondo=activo?'si':'no';
  try{localStorage.setItem(fondoKey,activo?'si':'no');}catch{}
  window.dispatchEvent(new CustomEvent('mimo-fondo-aplicado',{detail:activo}));
 }
 let fondo=true;try{fondo=localStorage.getItem(fondoKey)!=='no';}catch{}
 aplicarTema(tema);aplicarAccesibilidad();aplicarFondo(fondo);
 window.addEventListener('mimo-fondo-cambiar',e=>aplicarFondo(e.detail===true));
 window.addEventListener('mimo-tema-cambiar',e=>aplicarTema(e.detail));
 window.addEventListener('mimo-accesibilidad-cambiar',aplicarAccesibilidad);
 window.addEventListener('storage',e=>{
  if(e.key===temaKey)aplicarTema(e.newValue);
  if(e.key===animalesKey)aplicarAnimales(e.newValue);
  if(e.key===fondoKey)aplicarFondo(e.newValue!=='no');
  if(e.key===textoKey||e.key===movKey)aplicarAccesibilidad();
 });
})();
