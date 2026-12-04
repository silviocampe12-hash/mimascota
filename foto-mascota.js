import {sb,resultado} from './supabase.js?v=11';
// La misma foto pública encuadrada se utiliza en Mis mascotas y en la ficha pública.
import {h} from './seguridad.js?v=15';
import {rpcPerfiles} from './perfiles-v17.js?v=47';
import {avatar} from './mascotas.js?v=54';
import {leerArchivo} from './multimedia.js?v=15';
const valido=s=>typeof s==='string'&&s.length<=180000&&/^data:image\/jpeg;base64,[A-Za-z0-9+/]+={0,2}$/.test(s);
const SIZE=320;

// Compartimos las solicitudes de la foto recortada para que cada lista no
// vuelva a descargar lo mismo varias veces. Solo se consultan mascotas propias.
const fotoPerfilCache = new Map();
function fotoPerfil(m){
 if(m.demo)return Promise.resolve(null);
 if(!fotoPerfilCache.has(m.id)){
  fotoPerfilCache.set(m.id,rpcPerfiles('mi_mascota',{mascota:m.id})
   .then(d=>valido(d?.foto)?d.foto:null).catch(()=>null));
 }
 return fotoPerfilCache.get(m.id);
}
function avatarDeRespaldo(m){
 const especie=String(m.especie||'').toLowerCase();
 if(['perro','gato'].includes(especie))return avatar({...m,tipo:especie},true);
 return h('span',{class:'mimo-miniatura-generica','aria-hidden':'true'},'🐾');
}

// Esta misma miniatura se usa en Inicio, Paseos, Mis mascotas y el submenú.
// Si la foto recortada no existe, intenta la fotografía privada asociada
// al registro. Los enlaces privados nunca se insertan como enlaces públicos.
export function miniaturaMascota(m){
 const box=h('span',{class:'mimo-miniatura-mascota',role:'img','aria-label':'Foto o avatar de '+m.nombre},
   avatarDeRespaldo(m));
 const mostrarFoto=src=>{
  if(!box.isConnected)return;
  box.replaceChildren(h('img',{src,alt:'',loading:'lazy',decoding:'async'}));
 };
 async function cargar(){
  const foto=await fotoPerfil(m);
  if(!box.isConnected)return;
  if(foto){mostrarFoto(foto);return;}
  if(!m.fotoPrincipalId||m.demo)return;
  try{
   const blob=await leerArchivo(m.fotoPrincipalId);
   if(!box.isConnected||!blob||!['image/jpeg','image/png','image/webp','image/gif','image/avif'].includes(blob.type))return;
   const url=URL.createObjectURL(blob);
   const img=h('img',{src:url,alt:'',loading:'lazy',decoding:'async'});
   img.addEventListener('load',()=>URL.revokeObjectURL(url),{once:true});
   img.addEventListener('error',()=>{URL.revokeObjectURL(url);if(box.isConnected)box.replaceChildren(avatarDeRespaldo(m));},{once:true});
   if(!box.isConnected){URL.revokeObjectURL(url);return;}
   box.replaceChildren(img);
  }catch{ /* Si la foto ya no está disponible, queda el avatar */ }
 }
 if(!m.demo)cargar();
 return box;
}
export function encuadre(w,h,zoom=1,x=0,y=0){
 if(!(w>0&&h>0))throw Error('Foto inválida');
 const escala=SIZE/Math.min(w,h)*Math.max(1,Math.min(3,zoom));
 const ancho=w*escala,alto=h*escala;
 return {ancho,alto,x:(SIZE-ancho)/2+(ancho-SIZE)/2*Math.max(-1,Math.min(1,x)),y:(SIZE-alto)/2+(alto-SIZE)/2*Math.max(-1,Math.min(1,y))};
}
export function retratoPublicoPropio(m,fallback){
 const box=h('div',{class:'mascota-foto-circulo'},fallback);
 if(!m.demo)fotoPerfil(m).then(foto=>{if(box.isConnected&&foto)box.replaceChildren(h('img',{src:foto,alt:'Foto de '+m.nombre}));});
 return box;
}
export function abrirEncuadrador(m,alGuardar){
 const dialog=h('dialog',{class:'mascota-media-dialog mascota-recorte-dialog','aria-label':'Cambiar foto de perfil'});
 const archivo=h('input',{type:'file',accept:'image/jpeg,image/png,image/webp,image/avif,image/gif'});
 const canvas=h('canvas',{width:SIZE,height:SIZE,'aria-label':'Vista previa circular de la foto'});
 const estado=h('p',{class:'mascota-social-nota',role:'status','aria-live':'polite'},'Elegí una imagen para ajustar el encuadre.');
 const rango=(label,min,max,step,value)=>{const input=h('input',{type:'range',min,max,step,value,disabled:true,'aria-label':label});return {input,node:h('label',{},label,input)};};
 const z=rango('Zoom',1,3,.01,1),x=rango('Posición horizontal',-1,1,.01,0),y=rango('Posición vertical',-1,1,.01,0);
 let imagen=null,cargando=false,guardando=false,revision=0;
 const guardar=h('button',{type:'button',class:'mascota-social-boton mascota-social-primario',disabled:true},'Guardar foto de perfil');
 const cerrar=h('button',{type:'button',class:'mascota-social-boton',onclick:()=>{if(!guardando)dialog.close();}},'Cancelar');
 function pintar(){
  if(!imagen)return;
  const r=encuadre(imagen.width,imagen.height,Number(z.input.value),Number(x.input.value),Number(y.input.value)),ctx=canvas.getContext('2d');
  ctx.fillStyle='#fff';ctx.fillRect(0,0,SIZE,SIZE);ctx.drawImage(imagen,r.x,r.y,r.ancho,r.alto);
 }
 function habilitar(si){for(const r of [z,x,y])r.input.disabled=!si;guardar.disabled=!si;}
 for(const r of [z,x,y])r.input.addEventListener('input',pintar);
 let arrastre=null;
 canvas.addEventListener('pointerdown',e=>{if(!imagen||guardando)return;arrastre={x:e.clientX,y:e.clientY,px:Number(x.input.value),py:Number(y.input.value)};canvas.setPointerCapture(e.pointerId);});
 canvas.addEventListener('pointermove',e=>{if(!arrastre||!imagen)return;const r=encuadre(imagen.width,imagen.height,Number(z.input.value)),k=SIZE/canvas.getBoundingClientRect().width;x.input.value=String(Math.max(-1,Math.min(1,arrastre.px+(e.clientX-arrastre.x)*k*2/Math.max(1,r.ancho-SIZE))));y.input.value=String(Math.max(-1,Math.min(1,arrastre.py+(e.clientY-arrastre.y)*k*2/Math.max(1,r.alto-SIZE))));pintar();});
 for(const ev of ['pointerup','pointercancel','lostpointercapture'])canvas.addEventListener(ev,()=>{arrastre=null;});
 archivo.addEventListener('change',async()=>{
  const v=++revision;habilitar(false);cargando=true;if(imagen){imagen.close();imagen=null;}
  try{const f=archivo.files[0];if(!f||!['image/jpeg','image/png','image/webp','image/avif','image/gif'].includes(f.type)||f.size>12*1024*1024)throw Error('Elegí una imagen JPG, PNG, WebP, AVIF o GIF de hasta 12 MB.');
   const b=await createImageBitmap(f);if(v!==revision||!dialog.isConnected){b.close();return;}imagen=b;z.input.value='1';x.input.value='0';y.input.value='0';pintar();habilitar(true);estado.textContent='Arrastrá la foto o ajustá los controles hasta que quede como querés.';
  }catch(e){if(v===revision)estado.textContent=e.message;}finally{if(v===revision)cargando=false;}
 });
 guardar.addEventListener('click',async()=>{
  if(!imagen||cargando||guardando)return;
  guardando=true;habilitar(false);cerrar.disabled=true;archivo.disabled=true;estado.textContent='Guardando…';
  try{pintar();let foto='';for(const q of [.92,.8,.65,.45,.3]){foto=canvas.toDataURL('image/jpeg',q);if(valido(foto))break;}if(!valido(foto))throw Error('No se pudo comprimir la imagen.');
   await rpcPerfiles('foto_mascota',{mascota:m.id,foto});
   fotoPerfilCache.delete(m.id);
   window.dispatchEvent(new Event('mimo-mascotas-cambio'));
   guardando=false;dialog.close();alGuardar();
  }catch(e){estado.textContent=e.message;guardando=false;habilitar(true);cerrar.disabled=false;archivo.disabled=false;}
 });
 dialog.addEventListener('cancel',e=>{if(guardando)e.preventDefault();});
 dialog.addEventListener('close',()=>{revision++;if(imagen)imagen.close();dialog.remove();},{once:true});
 dialog.append(h('h2',{},'Cambiar foto de perfil'),h('p',{class:'mascota-social-nota'},'La foto se verá así en el círculo del perfil. Se mostrará también en el perfil público según tu privacidad; no se creará una publicación.'),archivo,h('div',{class:'mascota-recorte-preview'},canvas),z.node,x.node,y.node,estado,h('div',{class:'fila'},cerrar,guardar));
 document.body.append(dialog);dialog.showModal();
}

export function portadaMascotaPropia(m,alGuardar){
 const box=h('section',{class:'mascota-portada-propia'},h('div',{class:'mascota-portada-vacia'},'Foto de portada'));
 const imagen=h('img',{class:'mascota-publica-portada',alt:'Portada de '+m.nombre,hidden:true});
 box.append(imagen);
 const estado=h('p',{class:'mascota-social-nota',role:'status'},'');
 const archivo=h('input',{type:'file',accept:'image/jpeg,image/png,image/webp,image/avif',hidden:true});
 const guardar=async portada=>{await resultado(sb.rpc('mimo_portada_mascota_v1',{mascota:m.id,portada}));alGuardar();};
 archivo.addEventListener('change',async()=>{const f=archivo.files[0];if(!f)return;archivo.disabled=true;estado.textContent='Guardando portada…';try{if(!f.type.startsWith('image/')||f.size>12*1024*1024)throw Error('Elegí una imagen de hasta 12 MB.');const b=await createImageBitmap(f);try{const c=document.createElement('canvas');c.width=900;c.height=360;const x=c.getContext('2d'),r=Math.max(c.width/b.width,c.height/b.height);x.fillStyle='#fff';x.fillRect(0,0,c.width,c.height);x.drawImage(b,(c.width-b.width*r)/2,(c.height-b.height*r)/2,b.width*r,b.height*r);let portada='';for(const q of [.85,.65,.45,.25]){portada=c.toDataURL('image/jpeg',q);if(valido(portada))break;}if(!valido(portada))throw Error('No se pudo comprimir la portada');await guardar(portada);}finally{b.close();}}catch(e){estado.textContent=e.message;}finally{archivo.disabled=false;archivo.value='';}});
 const quitar=h('button',{type:'button',disabled:true,onclick:async()=>{menu.open=false;if(!confirm('¿Quitar la portada?'))return;quitar.disabled=true;try{await guardar('');}catch(e){estado.textContent=e.message;}finally{quitar.disabled=false;}}},'Quitar portada');
 const resumen=h('summary',{'aria-label':'Opciones de foto de portada',title:'Opciones de portada'},'⋮');
 const cambiar=h('button',{type:'button',onclick:()=>{menu.open=false;archivo.click();}},'Cambiar portada');
 const menu=h('details',{class:'mascota-portada-menu'},resumen,h('div',{class:'mascota-portada-opciones'},cambiar,quitar));
 menu.addEventListener('keydown',e=>{if(e.key==='Escape'&&menu.open){e.preventDefault();menu.open=false;resumen.focus();}});
 menu.addEventListener('focusout',e=>{if(e.relatedTarget&&!menu.contains(e.relatedTarget))menu.open=false;});
 box.append(menu,archivo,estado);
 rpcPerfiles('mi_mascota',{mascota:m.id}).then(d=>{if(box.isConnected&&valido(d.portada)){imagen.src=d.portada;imagen.hidden=false;box.querySelector('.mascota-portada-vacia').hidden=true;quitar.disabled=false;}}).catch(e=>{estado.textContent=e.message;});
 return box;
}
