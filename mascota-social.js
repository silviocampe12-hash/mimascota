// Perfil social de mascotas: publicaciones autorizadas y archivos separados de la información clínica.
import {h} from './seguridad.js?v=15';
import {sb,resultado} from './supabase.js?v=11';
import {almacen,cuentaAlmacen} from './almacenamiento.js?v=15';
import {leerArchivo} from './multimedia.js?v=15';
const bucket=()=>sb.storage.from('mimo-publicaciones-v24');
const rpc=(accion,datos={})=>resultado(sb.rpc('mimo_mascota_social',{accion,datos}));
const lista=x=>Array.isArray(x)?x:[];
const idValido=x=>/^[A-Za-z0-9_-]{1,100}$/.test(String(x||''));
const propietarioValido=x=>/^[0-9a-f-]{36}$/i.test(String(x||''));
const urls=new Set(),observadores=new Set();
export function limpiarMediosSociales(){for(const io of observadores)io.disconnect();observadores.clear();for(const url of urls)URL.revokeObjectURL(url);urls.clear();for(const d of document.querySelectorAll('dialog.mascota-media-dialog'))if(d.open)d.close();}
export function enlaceMascota(propietario,mascota){
 if(!propietarioValido(propietario)||!mascota||String(mascota).length>100)return '';
 const url=new URL('./social-v13.html',location.href);url.searchParams.set('vista','mascota');url.searchParams.set('usuario',propietario);url.searchParams.set('mascota',mascota);return url.href;
}
export function nombreMascotaLink(nombre,propietario,mascota){const href=enlaceMascota(propietario,mascota);return href?h('a',{href,class:'mascota-nombre-link'},nombre):h('span',{},nombre);}
function ruta(o,p,m){if(!propietarioValido(o)||!idValido(p)||!idValido(m))throw Error('Identificador de archivo inválido');return o+'/'+p+'/'+m;}
export async function subirMediaPublicacion(post,id,blob){await resultado(bucket().upload(ruta(cuentaAlmacen(),post,id),blob,{contentType:blob.type,upsert:false}));return {id,tipo:blob.type};}
export async function leerMediaPublicacion(m){if(m.ruta)return resultado(bucket().download(m.ruta));return leerArchivo(m.id);}
export async function guardarPublicacionNube(p){return rpc('guardar',{id:p.postId||p.id,mascotaId:p.mascotaId,formato:p.formato,texto:p.texto,audiencia:p.audiencia,media:lista(p.media).map(m=>({id:m.id,tipo:m.tipo}))});}
export async function borrarPublicacionNube(p){
 await rpc('eliminar',{id:p.postId||p.id});
 const paths=lista(p.media).map(m=>ruta(cuentaAlmacen(),p.postId||p.id,m.id));
 if(paths.length)await resultado(bucket().remove(paths)).catch(e=>console.warn('Archivos no referenciados, privados: ',e.message));
}
export async function leerPublicacionesNube(accion='mios',datos={}){
 const items=await rpc(accion,datos);
 return lista(items).map(p=>({...p,postId:p.id,id:p.propio?p.id:'nube:'+p.propietario+':'+p.id,remote:true,autorId:p.propietario+':'+p.mascotaId,mascota:p.autor,visibilidad:p.audiencia==='solo_yo'?'Privada':'Comunidad',media:lista(p.media).map(m=>({...m,ruta:ruta(p.propietario,p.id,m.id)}))}));
}
const nota=t=>h('p',{class:'mascota-social-nota'},t);
const card=(...c)=>h('article',{class:'mascota-social-card'},...c);
const btn=(t,fn,props={})=>h('button',{type:'button',class:'mascota-social-boton',...props,onclick:fn},t);
const fecha=x=>{const d=new Date(x);return Number.isFinite(+d)?d.toLocaleString('es-AR',{dateStyle:'medium',timeStyle:'short'}):'';};
function mediaNode(m,{mini=false,video=false}={}){
 const esVideo=String(m.tipo||'').startsWith('video/');
 const box=h('div',{class:'mascota-media'+(mini?' mascota-media-mini':'')+(esVideo?' mascota-media-video':'')},nota(esVideo?'Video':'Cargando foto…'));
 let iniciado=false;
 async function cargar(){
  if(iniciado)return;iniciado=true;
  try{
   if(m.src){if(!/^data:image\/jpeg;base64,[A-Za-z0-9+/]+={0,2}$/.test(m.src))throw Error('Imagen no disponible');if(box.isConnected)box.replaceChildren(h('img',{src:m.src,alt:'Foto de mascota',loading:'lazy'}));return;}
   const blob=await leerMediaPublicacion(m);if(!box.isConnected)return;if(!blob)throw Error('Archivo no disponible');
   const url=URL.createObjectURL(blob);urls.add(url);
   const el=esVideo?h('video',{src:url,controls:!mini,muted:mini,playsinline:true,preload:'metadata',loop:!mini&&video}):h('img',{src:url,alt:'Foto de mascota',loading:'lazy'});
   el.addEventListener('error',()=>{if(box.isConnected)box.replaceChildren(nota('No se pudo reproducir el archivo'));});box.replaceChildren(el);
  }catch(e){if(box.isConnected)box.replaceChildren(nota('Archivo no disponible'));}
 }
 if(typeof IntersectionObserver==='function'){
  const io=new IntersectionObserver(es=>{if(es.some(e=>e.isIntersecting)){io.disconnect();observadores.delete(io);cargar();}},{rootMargin:'140px'});observadores.add(io);io.observe(box);
 }else Promise.resolve().then(cargar);
 return box;
}
function abrirMedia(item){
 const dialog=h('dialog',{class:'mascota-media-dialog','aria-label':'Ver archivo'},h('div',{class:'mascota-media-dialog-head'},h('strong',{},item.autor||'Foto o video'),btn('Cerrar',()=>{if(typeof dialog.close==='function')dialog.close();else dialog.remove();},{'aria-label':'Cerrar archivo'})),mediaNode(item.media,{video:true}),item.texto?h('p',{},item.texto):null,item.etiqueta?nota(item.etiqueta):null);
 dialog.addEventListener('close',()=>dialog.remove(),{once:true});document.body.append(dialog);if(typeof dialog.showModal==='function')dialog.showModal();else dialog.setAttribute('open','');
}
function grilla(items,reels=false){
 if(!items.length)return nota(reels?'Todavía no hay reels.':'Todavía no hay fotos.');
 const area=h('div',{class:'mascota-grid'+(reels?' mascota-grid-reels':'')});
 let n=0;const mas=btn('Ver más',()=>agregar());
 function agregar(){const lote=items.slice(n,n+18);for(const x of lote){
  const tile=btn('',()=>abrirMedia(x),{class:'mascota-grid-item','aria-label':reels?'Abrir reel':'Abrir foto'});
  tile.append(mediaNode(x.media,{mini:true}));if(reels)tile.append(h('span',{class:'mascota-media-icon','aria-hidden':'true'},'▶'));
  if(x.etiqueta)tile.append(h('span',{class:'mascota-media-etiqueta'},x.etiqueta));area.append(tile);
 }n+=lote.length;mas.hidden=n>=items.length;}
 agregar();return h('div',{class:'mascota-grid-contenedor'},area,mas);
}
function legacy(m){
 let ps=[];try{ps=lista(JSON.parse(almacen.getItem('mimo_comunidad_v1')||'{}').posts).filter(p=>p.mascotaId===m.id);}catch{}
 const gallery=lista(m.galeria).filter(x=>x.compartido===true).map(x=>({id:'gal:'+m.id+':'+x.id,formato:String(x.tipo).startsWith('image/')?'Fotos':'Video',texto:x.descripcion||'',media:[{id:x.id,tipo:x.tipo}],fecha:x.creadoEn,audiencia:'publico',origen:'galeria'}));
 return [...ps,...gallery].map(p=>({...p,autor:m.nombre,propio:true,local:true}));
}
function etiqueta(p,propia){
 if(!propia)return '';
 if(p.local)return 'Solo en este dispositivo';
 return p.audiencia==='solo_yo'?'Solo para mí':p.audiencia==='amigos'?'Solo amigos':'Pública';
}
function publicacion(p,propia,propietario,m){
 return card(h('div',{class:'mascota-post-cab'},h('strong',{},nombreMascotaLink(p.autor,p.propietario||propietario,p.mascotaId||m.id)),h('span',{},fecha(p.fecha)),etiqueta(p,propia)?h('span',{class:'mascota-social-badge'},etiqueta(p,propia)):null),
 lista(p.media).length?h('div',{class:'mascota-post-medios'},...lista(p.media).map(m=>mediaNode(m,{video:p.formato==='Reel'}))):null,
 p.texto?h('p',{class:'mascota-post-texto'},p.texto):null,
 propia?h('a',{href:'#social',class:'mascota-social-link'},p.local?'Gestionar publicación local':'Gestionar en Comunidad'):null);
}
// propia=true solo para Mis mascotas; la vista pública nunca recibe la galería privada.
export function panelSocialMascota(m,{propietario,propia=false,pestana='Publicaciones',navegacion=true}={}){
 const root=h('section',{class:'mascota-social-panel'}), nav=h('div',{class:'mascota-social-tabs',role:'group','aria-label':'Pestañas sociales'}), contenido=h('div',{class:'mascota-social-contenido'},nota('Cargando publicaciones…'));
 let actual=pestana,posts=[],cargado=false,error='';
 const opciones=['Publicaciones','Fotos','Reels'];
 function pintar(){
  if(navegacion)nav.replaceChildren(...opciones.map(t=>btn(t,()=>{actual=t;pintar();},{'aria-pressed':String(actual===t)})));
  const local=propia?legacy(m):[];
  const ids=new Set(posts.map(p=>p.postId||p.id));const visibles=[...posts,...local.filter(p=>!ids.has(p.id))].sort((a,b)=>(Date.parse(b.fecha)||0)-(Date.parse(a.fecha)||0));
  const fotos=[],reels=[];
  for(const p of visibles)for(const a of lista(p.media)){
   const item={media:a,autor:p.autor||m.nombre,texto:p.texto,etiqueta:etiqueta(p,propia)};
   if(String(a.tipo).startsWith('image/'))fotos.push(item);
   else if(p.formato==='Reel'&&String(a.tipo).startsWith('video/'))reels.push(item);
  }
  if(propia){const usados=new Set(fotos.map(x=>x.media.ruta||x.media.id));for(const a of lista(m.galeria))if(String(a.tipo).startsWith('image/')&&!usados.has(a.id))fotos.push({media:{id:a.id,tipo:a.tipo},autor:m.nombre,texto:a.descripcion,etiqueta:'Privada'});}
  else for(const s of lista(m.galeria))if(typeof s==='string'&&/^data:image\/jpeg;base64,[A-Za-z0-9+/]+={0,2}$/.test(s))fotos.push({media:{src:s,tipo:'image/jpeg'},autor:m.nombre});
  const estad=h('div',{class:'mascota-social-estad'},...[[visibles.length,'Publicaciones'],[fotos.length,'Fotos'],[reels.length,'Reels']].map(([n,t])=>h('div',{},h('strong',{},String(n)),h('span',{},t))));
  const estado=error?nota('No se pudieron cargar las publicaciones en la nube: '+error):!cargado?nota('Consultando publicaciones en la nube…'):null;
  let body;
  if(actual==='Fotos')body=grilla(fotos);
  else if(actual==='Reels')body=grilla(reels,true);
  else body=visibles.length?h('div',{class:'mascota-posts'},...visibles.map(p=>publicacion(p,propia,propietario,m))):nota('Todavía no hay publicaciones.');
  contenido.replaceChildren(estad,estado,propia?h('a',{class:'mascota-social-boton mascota-social-primario',href:'#social'},'＋ Crear publicación'):null,propia&&actual==='Fotos'?nota('Solo vos ves tus archivos privados. Publicar una foto requiere elegir su audiencia.'):null,body);
 }
 if(navegacion)root.append(nav);root.append(contenido);pintar();
 leerPublicacionesNube(propia?'mios':'perfil',propia?{}:{propietario,mascota:m.id}).then(xs=>{posts=xs.filter(p=>p.mascotaId===m.id);cargado=true;if(root.isConnected)pintar();}).catch(e=>{error=e.message;if(root.isConnected)pintar();});
 return root;
}
