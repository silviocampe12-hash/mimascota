import {leerMusicas,selectorMusica,guardarMusica,controlMusica,detenerMusica} from './musica.js?v=80';
import {opcionesAudiencia,audienciaValida} from './audiencia-publicaciones.js?v=52';
// Perfil social de mascotas: publicaciones autorizadas y archivos separados de la información clínica.
import {h} from './seguridad.js?v=15';
import {sb,resultado} from './supabase.js?v=11';
import {almacen,cuentaAlmacen} from './almacenamiento.js?v=15';
import {leerArchivo,validarArchivo} from './multimedia.js?v=15';
const bucket=()=>sb.storage.from('mimo-publicaciones-v24');
const rpc=(accion,datos={})=>resultado(sb.rpc('mimo_mascota_social',{accion,datos}));
const lista=x=>Array.isArray(x)?x:[];
const idValido=x=>/^[A-Za-z0-9_-]{1,100}$/.test(String(x||''));
const propietarioValido=x=>/^[0-9a-f-]{36}$/i.test(String(x||''));
const urls=new Set(),observadores=new Set();
export function limpiarMediosSociales(){for(const io of observadores)io.disconnect();observadores.clear();for(const url of urls)URL.revokeObjectURL(url);urls.clear();for(const d of document.querySelectorAll('dialog.mascota-media-dialog'))if(d.open)d.close();}
export function enlaceMascota(propietario,mascota){
 if(!propietarioValido(propietario)||!mascota||String(mascota).length>100)return '';
 if(propietario===cuentaAlmacen()){const propia=new URL('./index.html',location.href);propia.searchParams.set('mascota',mascota);propia.hash='mascota';return propia.href;}
 const url=new URL('./social-v13.html',location.href);url.searchParams.set('vista','mascota');url.searchParams.set('usuario',propietario);url.searchParams.set('mascota',mascota);return url.href;
}
export function nombreMascotaLink(nombre,propietario,mascota){const href=enlaceMascota(propietario,mascota);return href?h('a',{href,class:'mascota-nombre-link'},nombre):h('span',{},nombre);}
function ruta(o,p,m){if(!propietarioValido(o)||!idValido(p)||!idValido(m))throw Error('Identificador de archivo inválido');return o+'/'+p+'/'+m;}
export async function subirMediaPublicacion(post,id,blob){await resultado(bucket().upload(ruta(cuentaAlmacen(),post,id),blob,{contentType:blob.type,upsert:false}));return {id,tipo:blob.type};}
export const idPublicacionGaleria=a=>'gal-'+String(a.id);
export const esVideoPublicacion=p=>lista(p.media).some(a=>String(a.tipo||'').startsWith('video/'));
const clavePost=p=>p.postId||p.id;
const KEY='mimo_comunidad_v1';
function estadoLocal(){const raw=almacen.getItem(KEY);return raw?JSON.parse(raw):{posts:[],likes:[],comentarios:[]};}
function mascotasLocales(){return lista(JSON.parse(almacen.getItem('mimo_mascotas')||'[]')).filter(m=>m?.id&&!m.demo);}
const audienciaAnterior=p=>['solo_yo','amigos','publico'].includes(p.audiencia)?p.audiencia:(p.visibilidad==='Comunidad'?'publico':'solo_yo');
function fechaOriginal(p){const t=Date.parse(p.fecha);return Number.isFinite(t)&&t>=Date.UTC(2000,0,1)&&t<=Date.now()+300000?new Date(t).toISOString():null;}
export function postGaleria(m,a){return {id:'gal:'+m.id+':'+a.id,postId:idPublicacionGaleria(a),mascotaId:m.id,autor:m.nombre,propietario:cuentaAlmacen(),formato:String(a.tipo||'').startsWith('video/')?'Video':'Fotos',texto:String(a.descripcion||'').slice(0,2000),media:[{id:a.id,tipo:a.tipo}],fecha:a.creadoEn,audiencia:'publico',visibilidad:'Comunidad',origen:'galeria',propio:true,autorId:'local'};}
function asociar(p,mascotas){
 // Solo se deduce una asociación ausente cuando hay una única mascota real.
 const m=mascotas.find(m=>m.id===p.mascotaId)||(!p.mascotaId&&mascotas.length===1?mascotas[0]:null);
 if(!m)return null;
 return {...p,postId:clavePost(p),mascotaId:m.id,autor:m.nombre,mascota:m.nombre,propietario:cuentaAlmacen(),propio:true,local:true,autorId:'local',audiencia:audienciaAnterior(p),visibilidad:audienciaAnterior(p)==='solo_yo'?'Privada':'Comunidad'};
}
export function publicacionesAnteriores(){
 const mascotas=mascotasLocales(),estado=estadoLocal();
 const antiguas=lista(estado.posts).map(p=>asociar(p,mascotas)).filter(Boolean);
 const galeria=mascotas.flatMap(m=>lista(m.galeria).filter(a=>a.compartido===true).map(a=>({...postGaleria(m,a),local:true})));
 return [...new Map([...antiguas,...galeria].map(p=>[clavePost(p),p])).values()];
}
function preservarLocal(p){
 if(p.origen==='galeria')return;
 const d=estadoLocal(),id=clavePost(p);
 const originales=lista(d.posts).filter(x=>x.id===p.id||clavePost(x)===id);
 if(!originales.length)return;
 const respaldo=new Map(lista(d.respaldoMigradas).map(x=>[clavePost(x),x]));
 for(const x of originales)respaldo.set(clavePost(x),{...x,mascotaId:p.mascotaId});
 // Conservar todos los campos, incluidas huellitas, comentarios y guardados.
 d.respaldoMigradas=[...respaldo.values()];d.posts=lista(d.posts).filter(x=>!originales.includes(x));
 almacen.setItem(KEY,JSON.stringify(d));
}
export async function leerMediaPublicacion(m){if(m.ruta)return resultado(bucket().download(m.ruta));return leerArchivo(m.id);}
const payload=p=>({id:clavePost(p),mascotaId:p.mascotaId,formato:p.formato,texto:p.texto||'',audiencia:p.audiencia,media:lista(p.media).map(m=>({id:m.id,tipo:m.tipo}))});
export async function guardarPublicacionNube(p){return rpc('guardar',payload(p));}
export async function borrarPublicacionNube(p){
 await rpc('eliminar',{id:clavePost(p)});
 const paths=lista(p.media).map(m=>ruta(cuentaAlmacen(),clavePost(p),m.id));
 if(paths.length)await resultado(bucket().remove(paths)).catch(e=>console.warn('Archivos no referenciados, privados: ',e.message));
}
export async function leerPublicacionesNube(accion='mios',datos={}){
 const items=accion==='feed_local'?await resultado(sb.rpc('mimo_feed_local_v1')):await rpc(accion,datos);
 const musica=await leerMusicas(lista(items));
 return lista(items).map(p=>{
  const galeria=p.propio&&String(p.id).startsWith('gal-')&&p.media?.[0]?.id;
  // Mantener la clave histórica de las interacciones de la galería.
  return {...p,musica:musica.get(p.propietario+':'+p.id)||null,origen:galeria?'galeria':undefined,postId:p.id,id:galeria?'gal:'+p.mascotaId+':'+p.media[0].id:p.propio?p.id:'nube:'+p.propietario+':'+p.id,remote:true,autorId:p.propietario+':'+p.mascotaId,mascota:p.autor,visibilidad:p.audiencia==='solo_yo'?'Privada':'Comunidad',media:lista(p.media).map(m=>({...m,ruta:ruta(p.propietario,p.id,m.id)}))};
 });
}
export async function sincronizarPublicacionAnterior(p,{existente,restaurar=false}={}){
 const id=clavePost(p);
 if(!idValido(id)||!p.mascotaId)throw Error('Publicación anterior sin asociación válida');
 if(existente&&!restaurar){
  // Reparar solo la fecha original, sin sobrescribir ediciones ni audiencia de la nube.
  const f=fechaOriginal(p);
  if(f&&Date.parse(f)<Date.parse(existente.fecha)&&p.mascotaId===existente.mascotaId)await rpc('importar',{id,mascotaId:p.mascotaId,fecha:f});
  preservarLocal(p);return {ok:true,existente:true};
 }
 const media=[];
 for(const a of lista(p.media)){
  if(!idValido(a.id))throw Error('Identificador de archivo anterior inválido');
  const blob=await leerArchivo(a.id);if(!blob)throw Error('Falta un archivo original en este dispositivo.');
  validarArchivo(blob);
  const path=ruta(cuentaAlmacen(),id,a.id);
  let anterior;try{anterior=await resultado(bucket().download(path));}catch{}
  if(!anterior){
   try{await subirMediaPublicacion(id,a.id,blob);}catch(e){
    // Otra pestaña puede haber terminado la misma carga. Comprobar, no sobrescribir.
    try{anterior=await resultado(bucket().download(path));}catch{throw e;}
   }
  }
  if(anterior&&(anterior.type!==blob.type||anterior.size!==blob.size))throw Error('Ya existe un archivo diferente; no se sobrescribió.');
  media.push({id:a.id,tipo:blob.type});
 }
 let formato=p.formato;
 if(!['Texto','Fotos','Video','Reel'].includes(formato))formato=!media.length?'Texto':media.every(x=>x.tipo.startsWith('image/'))?'Fotos':'Video';
 const r=await rpc(restaurar?'restaurar':'importar',{...payload({...p,formato,media,audiencia:audienciaAnterior(p)}),fecha:fechaOriginal(p)});
 preservarLocal(p);return r;
}
export async function dejarDeCompartirGaleria(a){await borrarPublicacionNube({id:idPublicacionGaleria(a),media:[{id:a.id,tipo:a.tipo}]});}
let importacion=null,eliminadasConocidas=new Set();
export function sincronizarAutomaticamente(){
 if(importacion)return importacion;
 importacion=(async()=>{
  let remotas=[],error='',fallos=0;
  try{
   const [mios,borradas]=await Promise.all([leerPublicacionesNube('mios'),rpc('eliminadas')]);
   remotas=mios;eliminadasConocidas=new Set(lista(borradas));
   const existentes=new Map(mios.map(p=>[clavePost(p),p]));
   const locales=publicacionesAnteriores(), estado=estadoLocal(), mascotas=mascotasLocales();
   // Los respaldos sirven para recuperar fechas de copias ya existentes, nunca para resucitar borrados.
   const respaldos=lista(estado.respaldoMigradas).map(p=>asociar(p,mascotas)).filter(p=>p&&existentes.has(clavePost(p)));
   const candidatos=[...new Map([...respaldos,...locales].map(p=>[clavePost(p),p])).values()];
   let cambio=false;
   for(const p of candidatos){
    const id=clavePost(p),existente=existentes.get(id);
    if(eliminadasConocidas.has(id)){if(!existente)preservarLocal(p);continue;}
    try{
     const r=await sincronizarPublicacionAnterior(p,{existente});
     if(r?.omitido)eliminadasConocidas.add(id);
     if(!existente||fechaOriginal(p)&&Date.parse(fechaOriginal(p))<Date.parse(existente.fecha))cambio=true;
    }catch(e){fallos++;error=e.message;}
   }
   if(cambio)remotas=await leerPublicacionesNube('mios');
  }catch(e){error=e.message;}
  // La copia pendiente es solo visible para el dueño; no se duplica con la versión remota.
  const ids=new Set(remotas.map(clavePost));
  let pendientes=[];try{pendientes=publicacionesAnteriores().filter(p=>!ids.has(clavePost(p))&&!eliminadasConocidas.has(clavePost(p)));}catch(e){error=error||e.message;}
  return {propias:[...remotas,...pendientes],error:error?(fallos?fallos+' publicación(es) no recuperadas: ':'')+error:'',pendientes:pendientes.length};
 })().finally(()=>{importacion=null;});
 return importacion;
}
export async function fuentePublicaciones({propietario=cuentaAlmacen(),mascota=null,propia=true,feed=false,ambito='global'}={}){
 if(propietario!==cuentaAlmacen()){
  return {posts:await leerPublicacionesNube('perfil',{propietario,mascota}),error:'',pendientes:0};
 }
 const s=await sincronizarAutomaticamente();
 const propias=s.propias;
 const pendientesMascota=mascota?propias.filter(p=>p.mascotaId===mascota&&p.local).length:s.pendientes;
 if(feed){
  let otras=[],error=s.error;
  try{otras=await leerPublicacionesNube(ambito==='local'?'feed_local':'feed');}catch(e){error=error||e.message;}
  return {posts:[...new Map([...otras.filter(p=>!p.propio),...propias].map(p=>[p.id,p])).values()],propias,error,pendientes:s.pendientes};
 }
 let posts=propias;
 if(!propia){
  // La vista pública del dueño usa exactamente la misma política que cualquier visitante.
  try{posts=await leerPublicacionesNube('perfil',{propietario,mascota});}
  catch(e){return {posts:[],error:s.error||e.message,pendientes:pendientesMascota};}
 }
 return {posts:mascota?posts.filter(p=>p.mascotaId===mascota):posts,error:s.error,pendientes:pendientesMascota};
}
export function separarPublicaciones(posts){
 const estados=[],fotos=[],reels=[],vistos=new Set();
 for(const p of [...posts].sort((a,b)=>(Date.parse(b.fecha)||0)-(Date.parse(a.fecha)||0))){
  const key=(p.propietario||'')+'/'+clavePost(p);if(vistos.has(key))continue;vistos.add(key);
  const media=lista(p.media);
  if(!media.length&&String(p.texto||'').trim()&&(p.formato==='Texto'||!p.formato))estados.push(p);
  for(const a of media){
   const item={media:a,autor:p.autor,texto:p.texto,post:p,etiqueta:''};
   if(String(a.tipo||'').startsWith('image/'))fotos.push(item);
   else if(String(a.tipo||'').startsWith('video/'))reels.push(item);
  }
 }
 return {estados,fotos,reels};
}
function interacciones(p){
 try{const d=estadoLocal();return {likes:lista(d.likes).includes(p.id)?1:0,comentarios:lista(d.comentarios).filter(c=>c.post===p.id).length};}
 catch{return {likes:0,comentarios:0};}
}
const nota=t=>h('p',{class:'mascota-social-nota'},t);
const card=(...c)=>h('article',{class:'mascota-social-card'},...c);
const btn=(t,fn,props={})=>h('button',{type:'button',class:'mascota-social-boton',...props,onclick:fn},t);
const fecha=x=>{const d=new Date(x);return Number.isFinite(+d)?d.toLocaleString('es-AR',{dateStyle:'medium',timeStyle:'short'}):'';};
function mediaNode(m,{mini=false,video=false}={}){
 const esVideo=String(m.tipo||'').startsWith('video/');
 const box=h('div',{class:'mascota-media'+(mini?' mascota-media-mini':'')+(esVideo?' mascota-media-video':'')},esVideo?nota('Video'):globalThis.MimoAnimales.indicador(nota('Cargando foto…')));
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

// Usa la misma publicación y RPC de siempre; nunca duplica contenido ni borra archivos de la galería privada.
async function publicacionGestionable(p){
 if(!p.propio||p.propietario!==cuentaAlmacen())throw Error('Solo podés modificar tus publicaciones.');
 const r=p.remote?{propias:await leerPublicacionesNube('mios')}:await sincronizarAutomaticamente(),actual=r.propias.find(x=>clavePost(x)===clavePost(p)&&x.remote);
 if(!actual)throw Error('Primero debe recuperarse esta publicación desde el dispositivo original.');
 return actual;
}
export function menuPublicacionPropia(p,actualizar){
 if(!p.propio)return null;
 const menu=h('details',{class:'mimo-post-opciones'},h('summary',{'aria-label':'Opciones de publicación',title:'Opciones de publicación'},'⋮'));
 const opciones=h('div',{class:'mimo-post-opciones-lista'});
 const actuar=async(accion)=>{
  menu.open=false;
  const msg=h('p',{role:'status'}),dialog=h('dialog',{class:'mascota-media-dialog mimo-post-dialog','aria-label':accion});
  const cerrar=()=>dialog.close();
  const texto=h('textarea',{rows:4,maxlength:2000,name:'texto','aria-label':'Texto de la publicación'},p.texto||'');
  const selector=accion==='Cambiar música'?selectorMusica(p.musica):null;
  if(selector)selector.elemento.open=true;
  const vis=h('select',{name:'audiencia','aria-label':'Visibilidad'},opcionesAudiencia.map(([v,t])=>h('option',{value:v,selected:v===audienciaAnterior(p)},t)));
  const guardar=btn(accion==='Borrar'?'Borrar publicación':'Guardar',async()=>{guardar.disabled=true;try{
    const actual=await publicacionGestionable(p);
    if(accion==='Borrar'){await borrarPublicacionNube(actual);}
    else if(accion==='Cambiar música'){if(!lista(actual.media).length)throw Error('Solo se puede añadir música a fotos o videos.');await guardarMusica(clavePost(actual),selector.valor());}
    else{
      const body=accion==='Editar'?texto.value.trim():actual.texto||'',aud=accion==='Cambiar visibilidad'?vis.value:audienciaAnterior(actual);
      if(!audienciaValida(aud)||(!lista(actual.media).length&&!body))throw Error('Completá el texto y la visibilidad.');
      await guardarPublicacionNube({...actual,texto:body,audiencia:aud});
    }
  }catch(e){msg.textContent=e.message;guardar.disabled=false;return;}
    cerrar();try{await actualizar();}catch(e){alert('Cambio guardado. Volvé a abrir el perfil para actualizar la vista.');}});
  dialog.append(h('h2',{},accion),accion==='Editar'?h('label',{class:'mimo-campo'},'Texto',texto):accion==='Cambiar visibilidad'?h('label',{class:'mimo-campo'},'Quién puede ver esta publicación',vis):accion==='Cambiar música'?selector.elemento:nota('Se quitará la publicación y sus adjuntos compartidos. La galería privada no se elimina.'),msg,h('div',{class:'mimo-post-dialog-acciones'},guardar,btn('Cancelar',cerrar)));
  dialog.addEventListener('close',()=>{detenerMusica();dialog.remove();},{once:true});document.body.append(dialog);dialog.showModal();
 };
 for(const accion of ['Editar','Cambiar visibilidad',...(lista(p.media).length?['Cambiar música']:[]),'Borrar'])opciones.append(btn(accion,()=>actuar(accion)));
 menu.append(opciones);return menu;
}

function abrirMedia(item,actualizar){
 const dialog=h('dialog',{class:'mascota-media-dialog','aria-label':'Ver archivo'},h('div',{class:'mascota-media-dialog-head'},h('strong',{},item.autor||'Foto o video'),btn('Cerrar',()=>{if(typeof dialog.close==='function')dialog.close();else dialog.remove();},{'aria-label':'Cerrar archivo'})),mediaNode(item.media,{video:true}),controlMusica(item.post?.musica),item.texto?h('p',{},item.texto):null,item.post?resumenInteracciones(item.post):null,item.etiqueta?nota(item.etiqueta):null,item.post?.propio&&actualizar?menuPublicacionPropia(item.post,async()=>{if(dialog.open)dialog.close();await actualizar();}):null);
 dialog.addEventListener('close',()=>{detenerMusica();dialog.remove();},{once:true});document.body.append(dialog);if(typeof dialog.showModal==='function')dialog.showModal();else dialog.setAttribute('open','');
}
function grilla(items,reels=false,actualizar=null){
 if(!items.length)return nota(reels?'Todavía no hay reels.':'Todavía no hay fotos.');
 const area=h('div',{class:'mascota-grid'+(reels?' mascota-grid-reels':'')});
 let n=0;const mas=btn('Ver más',()=>agregar());
 function agregar(){const lote=items.slice(n,n+18);for(const x of lote){
  const tile=btn('',()=>abrirMedia(x,actualizar),{class:'mascota-grid-item','aria-label':reels?'Abrir reel':'Abrir foto'});
  tile.append(mediaNode(x.media,{mini:true}));if(reels)tile.append(h('span',{class:'mascota-media-icon','aria-hidden':'true'},'▶'));
  if(x.etiqueta)tile.append(h('span',{class:'mascota-media-etiqueta'},x.etiqueta));const celda=h('div',{class:'mimo-post-celda'},tile,x.post.propio&&actualizar?menuPublicacionPropia(x.post,actualizar):null);area.append(celda);
 }n+=lote.length;mas.hidden=n>=items.length;}
 agregar();return h('div',{class:'mascota-grid-contenedor'},area,mas);
}
function etiqueta(p,propia){
 if(p.local)return 'Pendiente de recuperar';
 if(!propia)return '';
 return p.audiencia==='solo_yo'?'Solo para mí':p.audiencia==='amigos'?'Seguidos':'Pública';
}
function resumenInteracciones(p){const x=interacciones(p);return nota(x.likes+' huellita(s) · '+x.comentarios+' comentario(s)');}
function publicacion(p,propia,propietario,m,actualizar){
 return card(h('div',{class:'mascota-post-cab'},h('strong',{},nombreMascotaLink(p.autor,p.propietario||propietario,p.mascotaId||m.id)),h('span',{},fecha(p.fecha)),etiqueta(p,propia)?h('span',{class:'mascota-social-badge'},etiqueta(p,propia)):null,propia?menuPublicacionPropia(p,actualizar):null),
 h('p',{class:'mascota-post-texto'},p.texto),resumenInteracciones(p));
}
// Las tres pestañas y sus contadores se derivan exclusivamente del mismo listado de Comunidad.
export function panelSocialMascota(m,{propietario,propia=false,pestana='Fotos',navegacion=true}={}){
 const root=h('section',{class:'mascota-social-panel'}),nav=h('div',{class:'mascota-social-tabs',role:'group','aria-label':'Pestañas sociales'}),contenido=h('div',{class:'mascota-social-contenido'},globalThis.MimoAnimales.indicador(nota('Cargando publicaciones…')));
 let actual=pestana,posts=[],cargado=false,error='',pendientes=0,peticion=0,ocupado=false;
 function pintar(){
  const {estados,fotos,reels}=separarPublicaciones(posts);
  for(const item of [...fotos,...reels])item.etiqueta=etiqueta(item.post,propia);
  nav.replaceChildren(...[[fotos.length,'Fotos'],[reels.length,'Reels'],[estados.length,'Publicaciones']].map(([n,t])=>h('button',{type:'button',class:'mascota-social-boton','aria-pressed':String(actual===t),onclick:()=>{actual=t;pintar();}},h('strong',{},cargado?String(n):'—'),h('span',{},t))));
  const estado=error?nota('No se completó la recuperación automática: '+error):!cargado?globalThis.MimoAnimales.indicador(nota('Consultando publicaciones…')):pendientes?nota('Hay contenido anterior pendiente de recuperar desde el dispositivo original.'):null;
  const body=actual==='Fotos'?grilla(fotos,false,propia?cargar:null):actual==='Reels'?grilla(reels,true,propia?cargar:null):estados.length?h('div',{class:'mascota-posts'},...estados.map(p=>publicacion(p,propia,propietario,m,cargar))):nota('Todavía no hay estados escritos.');
  contenido.replaceChildren(...[estado,propia?h('a',{class:'mascota-social-boton mascota-social-primario',href:'#publicar/nueva'},'＋ Crear publicación'):null,cargado?body:null].filter(x=>x!=null));
 }
 async function cargar(){
  if(ocupado)return;ocupado=true;const v=++peticion;
  try{
   const r=await fuentePublicaciones({propietario,mascota:m.id,propia});
   if(v!==peticion)return;
   const cambio=JSON.stringify(posts)!==JSON.stringify(r.posts)||error!==r.error||pendientes!==r.pendientes||!cargado;
   posts=r.posts;error=r.error;pendientes=r.pendientes;cargado=true;
   if(root.isConnected&&cambio)pintar();
  }catch(e){if(v===peticion){error=e.message;cargado=true;if(root.isConnected)pintar();}}finally{ocupado=false;}
 }
 root.append(nav);root.append(contenido);pintar();cargar();
 // Actualizar automáticamente si se publica desde otra pestaña o dispositivo.
 const reloj=setInterval(()=>{if(!root.isConnected){clearInterval(reloj);return;}if(!document.hidden&&!document.querySelector('dialog.mascota-media-dialog[open]'))cargar();},15000);
 return root;
}

// Los seguimientos existentes pertenecen a la cuenta responsable, no a cada mascota.
export function contadoresSeguimiento(propietario,mascota){
 const seguidores=h('strong',{},'—'),seguidos=h('strong',{},'—');
 const box=h('div',{class:'mascota-seguimientos',title:'Seguimientos de la cuenta responsable'},h('span',{},seguidores,' Seguidores'),h('span',{},seguidos,' Seguidos'));
 sb.rpc('mimo_contadores_seguimiento_v1',{propietario,mascota}).then(({data,error})=>{if(error||!data){box.title='Contadores no disponibles';return;}seguidores.textContent=String(data.seguidores);seguidos.textContent=String(data.seguidos);}).catch(()=>{box.title='Contadores no disponibles';});return box;
}

export async function moderarPublicacion(p){return resultado(sb.rpc('mimo_moderar_publicacion_v1',{propietario:p.propietario,publicacion:clavePost(p)}));}
