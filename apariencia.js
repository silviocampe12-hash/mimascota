import { h } from './seguridad.js?v=15';
import { almacen } from './almacenamiento.js?v=15';
const KEY='mimo_comunidad_fondo_v1';
const nota=t=>h('p',{class:'suave'},t);
const card=(...x)=>h('article',{class:'tarjeta apariencia-card'},...x);
const btn=(t,fn)=>h('button',{type:'button',class:'chip',onclick:fn},t);
const claveTema='mimo_tema_v30';
function leer(k,def){try{return localStorage.getItem(k)||def}catch{return def}}
export function aparienciaVista(){
 const tema=leer(claveTema,'claro');
 const estado=h('p',{role:'status',class:'suave'},'');
 const preview=h('img',{class:'apariencia-fondo-preview',alt:'Vista previa del fondo de Comunidad',hidden:true});
 function mostrar(){let v='';try{v=almacen.getItem(KEY)||''}catch{}if(/^data:image\/jpeg;base64,[A-Za-z0-9+/]+={0,2}$/.test(v)){preview.src=v;preview.hidden=false;quitar.disabled=false;}else{preview.hidden=true;preview.removeAttribute('src');quitar.disabled=true;}}
 const archivo=h('input',{type:'file',accept:'image/jpeg,image/png,image/webp,image/avif',hidden:true});
 const quitar=btn('Quitar imagen',()=>{try{almacen.removeItem(KEY);mostrar();estado.textContent='Fondo eliminado.';}catch(e){estado.textContent=e.message;}});
 archivo.addEventListener('change',async()=>{const f=archivo.files[0];if(!f)return;archivo.disabled=true;try{if(!f.type.startsWith('image/')||f.size>12*1024*1024)throw Error('Elegí una imagen de hasta 12 MB.');const b=await createImageBitmap(f);try{const c=document.createElement('canvas'),r=Math.min(1,1200/Math.max(b.width,b.height));c.width=Math.max(1,Math.round(b.width*r));c.height=Math.max(1,Math.round(b.height*r));const x=c.getContext('2d');x.fillStyle='#fff';x.fillRect(0,0,c.width,c.height);x.drawImage(b,0,0,c.width,c.height);almacen.setItem(KEY,c.toDataURL('image/jpeg',.72));mostrar();estado.textContent='Fondo guardado.';}finally{b.close();}}catch(e){estado.textContent=e.message;}finally{archivo.disabled=false;archivo.value='';}});
 const modes=h('div',{class:'apariencia-modos'},...['claro','oscuro'].map((v,i)=>h('button',{type:'button',class:'chip','aria-pressed':String(tema===v),onclick:e=>{window.dispatchEvent(new CustomEvent('mimo-tema-cambiar',{detail:v}));for(const b of modes.children)b.setAttribute('aria-pressed',String(b===e.currentTarget));}},['Claro','Oscuro'][i])));

 mostrar();
 return h('section',{class:'mimo-pila apariencia-pagina'},h('h1',{},'Apariencia'),card(h('h2',{},'Modo de pantalla'),modes),card(h('h2',{},'Identidad MIMOS'),nota('Color oficial: naranja #db6500. El logotipo y la huellita se mantienen iguales en modo claro u oscuro.'),h('img',{src:'./img/mimos-logotipo.svg',alt:'Logotipo MIMOS',class:'mimos-identidad-logo'}),h('img',{src:'./img/mimos-huella.svg',alt:'Huellita oficial de MIMOS',class:'mimos-identidad-huella'})),card(h('h2',{},'Fondo de Comunidad'),nota('Solo cambia tu vista de Comunidad en este navegador.'),preview,h('div',{class:'fila'},btn('Elegir imagen',()=>archivo.click()),quitar),archivo,estado));
}
