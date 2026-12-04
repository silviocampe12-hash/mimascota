import { h } from './seguridad.js?v=15';
import { almacen } from './almacenamiento.js?v=15';
import { MIMOS_VERSION, MIMOS_FECHA, MIMOS_ESTADO } from './version.js?v=1';
const KEY='mimo_comunidad_fondo_v1';
const opciones=[
 ['mandarina','Abrazo (Mandarina y crema)','#C74917','#6247C7','#FFF8F0'],
 ['salvia','Huellas de hogar (Salvia y naranja)','#BF4D25','#357665','#F9F7EF'],
 ['uva','Compañía (Uva y lima)','#5637C4','#67801C','#F5F2FF'],
 ['mango','Energía (Mango y jade)','#236A55','#D96632','#F1FBF4'],
 ['cacao','Refugio (Cacao y damasco)','#8D5139','#F0A46D','#FFF7EB'],
 ['oceano','Confianza (Océano y mandarina)','#27687C','#E77B48','#F1F8FB'],
 ['lavanda','Serenidad (Lavanda y melocotón)','#7051B8','#FFB38A','#F7F2FF'],
 ['oliva','Raíces (Oliva y sol)','#64723B','#E6B44D','#FAF8EB'],
 ['frambuesa','Vínculo (Frambuesa y crema)','#A43F68','#FFC1A8','#FFF5F5']
];
const nota=t=>h('p',{class:'suave'},t);
const card=(...x)=>h('article',{class:'tarjeta apariencia-card'},...x);
const btn=(t,fn)=>h('button',{type:'button',class:'chip',onclick:fn},t);
const clavePaleta='mimo_paleta_prueba_v29',claveTema='mimo_tema_v30';
function leer(k,def){try{return localStorage.getItem(k)||def}catch{return def}}
export function aparienciaVista(){
 const actual=leer(clavePaleta,'salvia'),tema=leer(claveTema,'claro');
 const estado=h('p',{role:'status',class:'suave'},'');
 const preview=h('img',{class:'apariencia-fondo-preview',alt:'Vista previa del fondo de Comunidad',hidden:true});
 function mostrar(){let v='';try{v=almacen.getItem(KEY)||''}catch{}if(/^data:image\/jpeg;base64,[A-Za-z0-9+/]+={0,2}$/.test(v)){preview.src=v;preview.hidden=false;quitar.disabled=false;}else{preview.hidden=true;preview.removeAttribute('src');quitar.disabled=true;}}
 const archivo=h('input',{type:'file',accept:'image/jpeg,image/png,image/webp,image/avif',hidden:true});
 const quitar=btn('Quitar imagen',()=>{try{almacen.removeItem(KEY);mostrar();estado.textContent='Fondo eliminado.';}catch(e){estado.textContent=e.message;}});
 archivo.addEventListener('change',async()=>{const f=archivo.files[0];if(!f)return;archivo.disabled=true;try{if(!f.type.startsWith('image/')||f.size>12*1024*1024)throw Error('Elegí una imagen de hasta 12 MB.');const b=await createImageBitmap(f);try{const c=document.createElement('canvas'),r=Math.min(1,1200/Math.max(b.width,b.height));c.width=Math.max(1,Math.round(b.width*r));c.height=Math.max(1,Math.round(b.height*r));const x=c.getContext('2d');x.fillStyle='#fff';x.fillRect(0,0,c.width,c.height);x.drawImage(b,0,0,c.width,c.height);almacen.setItem(KEY,c.toDataURL('image/jpeg',.72));mostrar();estado.textContent='Fondo guardado.';}finally{b.close();}}catch(e){estado.textContent=e.message;}finally{archivo.disabled=false;archivo.value='';}});
 const modes=h('div',{class:'apariencia-modos'},...['claro','oscuro','sistema'].map((v,i)=>h('button',{type:'button',class:'chip','aria-pressed':String(tema===v),onclick:e=>{window.dispatchEvent(new CustomEvent('mimo-tema-cambiar',{detail:v}));for(const b of modes.children)b.setAttribute('aria-pressed',String(b===e.currentTarget));}},['Claro','Oscuro','Según dispositivo'][i])));
 const grid=h('div',{class:'apariencia-paletas'},...opciones.map(([v,n,a,b,c])=>h('button',{type:'button',class:'apariencia-paleta','aria-pressed':String(actual===v),onclick:e=>{window.dispatchEvent(new CustomEvent('mimo-paleta-cambiar',{detail:v}));for(const b of grid.children)b.setAttribute('aria-pressed',String(b===e.currentTarget));}},h('span',{class:'apariencia-muestras','data-muestra':v,'aria-hidden':'true'},h('i',{}),h('i',{}),h('i',{})),h('span',{},n))));
 mostrar();
 return h('section',{class:'mimo-pila apariencia-pagina'},h('h1',{},'Apariencia'),card(h('h2',{},'Modo de pantalla'),modes),card(h('h2',{},'Paletas de Mimos'),nota('Elegí cómo querés sentir Mimos.'),grid),card(h('h2',{},'Fondo de Comunidad'),nota('Solo cambia tu vista de Comunidad en este navegador.'),preview,h('div',{class:'fila'},btn('Elegir imagen',()=>archivo.click()),quitar),archivo,estado));
}
export const configuracionVista=()=>h('section',{class:'mimo-pila apariencia-pagina'},h('h1',{},'Configuración'),card(h('h2',{},'Apariencia'),nota('Paletas, modo de pantalla y fondo de Comunidad.'),h('a',{class:'btn',href:'#apariencia'},'Personalizar apariencia')),card(h('h2',{},'Cuenta y privacidad'),h('a',{class:'chip',href:'./social-v13.html?vista=privacidad'},'Privacidad social'),h('a',{class:'chip',href:'#persona'},'Datos personales')),card(h('h2',{},'Acerca de MIMOS'),h('p',{},'Versión '+MIMOS_VERSION),nota('Actualizada el '+MIMOS_FECHA+' · '+MIMOS_ESTADO)));
