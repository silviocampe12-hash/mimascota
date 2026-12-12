import {selectorMusica,controlMusica,musicaDisponible,guardarMusica,detenerMusica} from './musica.js?v=86';
import { esAdmin } from './sesion.js?v=30.1.6-local';
import { datosMascotaPublica,rpcPerfiles } from './perfiles-v17.js?v=47';
import {audienciaPredeterminada,opcionesAudiencia,audienciaValida} from './audiencia-publicaciones.js?v=52';
import { almacen,cuentaAlmacen } from './almacenamiento.js?v=15';
import { obtenerMascotaSeleccionadaId } from './mascotas.js?v=80';
import { nombreMascotaLink,fuentePublicaciones,subirMediaPublicacion,leerMediaPublicacion,guardarPublicacionNube,borrarPublicacionNube,moderarPublicacion,esVideoPublicacion,menuPublicacionPropia } from './mascota-social.js?v=80';
// Comunidad y perfiles consumen la misma fuente de publicaciones; las interacciones conservan su almacenamiento local.
import { h } from './seguridad.js?v=15';
import { POSTS } from './datos.js';
import { avatar, huella, nuevoId } from './mascotas.js?v=80';
import { perfilVisible } from './usuario.js?v=80';
import { miniaturaMascota } from './foto-mascota.js?v=48';
import {leerFeedPerritos} from './perritos-comunitarios.js?v=30.1.6-local';
import { preferenciasComunidad } from './preferencias-comunidad.js?v=53';
import { validarArchivo, guardarArchivo, leerArchivo, borrarArchivo } from './multimedia.js?v=15';
const KEY='mimo_comunidad_v1';
const tiposFeed=['Todos','Publicaciones','Fotos','Reels'];
const lista=x=>Array.isArray(x)?x:[];
const leer=(k,def)=>{try{return JSON.parse(almacen.getItem(k))??def;}catch{return def;}};
const texto=(x,n=2000)=>String(x??'').trim().slice(0,n);
const fecha=x=>{const d=new Date(x);return Number.isFinite(+d)?d.toLocaleString('es-AR',{dateStyle:'short',timeStyle:'short'}):'Sin fecha';};
const btn=(label,fn,props={})=>h('button',{type:'button',class:'social-accion',onclick:fn,...props},label);
const fila=(...c)=>h('div',{class:'social-fila'},...c);
const nota=t=>h('p',{class:'suave'},t);
const card=(...c)=>h('article',{class:'social-card'},...c);
const option=(v,sel,t=v)=>h('option',{value:v,selected:v===sel},t);
const label=(t,el)=>h('label',{class:'mimo-campo'},t,el);
const inicial=()=>({posts:[],likes:[],guardados:[],siguiendo:[],ocultos:[],comentarios:[],denuncias:[]});
export function cargarComunidad(){
  const raw=almacen.getItem(KEY);if(raw===null)return inicial();
  const d=JSON.parse(raw);if(!d||!Object.keys(inicial()).every(k=>Array.isArray(d[k])))throw Error('Datos de Comunidad inválidos.');return d;
}
// Las publicaciones de otros módulos se proyectan sin copiar la historia clínica ni la galería privada.
export function fuentes(){
  const perfil=perfilVisible();
  const mascotas=lista(leer('mimo_mascotas',[]));
  const nombre=texto(perfil.nombre,80)||'Mi perfil';
  const roles=perfil.roles;
  const demos=POSTS.map(p=>({id:'demo:'+p.id,autor:p.autor,autorId:'demo:'+p.id,mascota:p.autor,avatarPet:p,formato:'Texto',texto:p.texto,media:[],demo:true,baseLikes:p.likes,visibilidad:'Comunidad'}));
  return {nombre,roles,mascotas,perfil,externos:demos};
}
export function filtrarFeed(posts,estado,filtro,q=''){
  const combinado=typeof filtro==='object'&&filtro!==null;
  const norm=x=>String(x??'').normalize('NFD').replace(/[\u0300-\u036f]/g,'').toLowerCase();
  const prefs=preferenciasComunidad();
  return posts.filter(p=>{
    const audiencia=p.audiencia||(p.visibilidad==='Privada'?'solo_yo':'publico');
    // El modo privado se mantiene fuera del feed. Las publicaciones siguen siendo locales
    // hasta contar con una distribución entre cuentas controlada por el servidor.
    const feedVisible=audiencia!=='solo_yo'&&(!p.propio||prefs.mostrar);
    if(estado.ocultos.includes(p.id)||!((filtro==='Mis publicaciones'&&p.propio)||feedVisible))return false;
    if(!norm([p.autor,p.mascota,p.texto].join(' ')).includes(norm(q)))return false;
    if(combinado){
      if(filtro.seguidos==='Seguidos'&&!estado.siguiendo.includes(p.autorId))return false;
      const media=lista(p.media);
      return filtro.tipo==='Todos'||filtro.tipo==='Publicaciones'&&!media.length&&(p.formato==='Texto'||!p.formato)
        ||filtro.tipo==='Fotos'&&media.some(a=>String(a.tipo||'').startsWith('image/'))
        ||filtro.tipo==='Reels'&&esVideoPublicacion(p);
    }
    return filtro==='Todo'||filtro==='Siguiendo'&&estado.siguiendo.includes(p.autorId)
      ||filtro==='Reels'&&esVideoPublicacion(p)||filtro==='Favoritos'&&estado.guardados.includes(p.id)
      ||filtro==='Mis publicaciones'&&p.propio;
  }).sort((a,b)=>(Date.parse(b.fecha)||0)-(Date.parse(a.fecha)||0));
}
// La recodificación de imágenes no conserva el EXIF original. Los videos se guardan sin recodificar.
async function prepararFoto(file){
  validarArchivo(file,true);if(!file.type.startsWith('image/'))throw Error('Elegí una foto compatible.');
  const b=await createImageBitmap(file);try{const c=document.createElement('canvas'),s=Math.min(1,1800/Math.max(b.width,b.height));c.width=Math.max(1,Math.round(b.width*s));c.height=Math.max(1,Math.round(b.height*s));c.getContext('2d').drawImage(b,0,0,c.width,c.height);const blob=await new Promise(r=>c.toBlob(r,'image/jpeg',.88));if(!blob)throw Error('No se pudo convertir la foto.');return blob;}finally{b.close();}
}
// Detecta el formato a partir del archivo, no de una opción elegida por el usuario.
export function detectarFormato(files){
  if(!files.length)return 'Texto';
  if(files.every(f=>['image/jpeg','image/png','image/webp','image/gif','image/avif'].includes(f.type))){
    if(files.length>4)throw Error('Podés adjuntar hasta cuatro fotos.');
    for(const f of files)validarArchivo(f,true);
    return 'Fotos';
  }
  if(files.length===1&&['video/mp4','video/webm','video/ogg','video/quicktime'].includes(files[0].type)){
    validarArchivo(files[0]);return 'Video';
  }
  throw Error('Elegí hasta cuatro fotos o un solo video compatible, sin mezclarlos.');
}
export function formatoVideo(duracion,ancho,alto){
  if(!Number.isFinite(duracion)||duracion<=0||!ancho||!alto)throw Error('Video inválido.');
  return alto>ancho&&duracion<=90?'Reel':'Video';
}
function revisarVideo(file){
  validarArchivo(file);
  return new Promise((resolve,reject)=>{
    const v=document.createElement('video'),u=URL.createObjectURL(file);let terminado=false;
    const fin=(e,resultado)=>{if(terminado)return;terminado=true;clearTimeout(timer);v.onloadedmetadata=v.onerror=null;v.removeAttribute('src');v.load();URL.revokeObjectURL(u);e?reject(e):resolve(resultado);};
    const timer=setTimeout(()=>fin(Error('No se pudo comprobar el video.')),10000);
    v.preload='metadata';v.onloadedmetadata=()=>{try{fin(null,formatoVideo(v.duration,v.videoWidth,v.videoHeight));}catch(e){fin(e);}};
    v.onerror=()=>fin(Error('El navegador no puede abrir este video. Probá con MP4 o WebM.'));v.src=u;
  });
}
// Ícono propio, sin dependencias de fuentes ni imágenes externas.
function iconoCamara(){
  const svg=document.createElementNS('http://www.w3.org/2000/svg','svg');
  for(const [k,v] of Object.entries({viewBox:'0 0 24 24',width:'25',height:'25',fill:'none',stroke:'currentColor','stroke-width':'1.8','stroke-linecap':'round','stroke-linejoin':'round','aria-hidden':'true'}))svg.setAttribute(k,v);
  const path=document.createElementNS('http://www.w3.org/2000/svg','path');path.setAttribute('d','M4 6h4l2-3h4l2 3h4a2 2 0 0 1 2 2v11a2 2 0 0 1-2 2H4a2 2 0 0 1-2-2V8a2 2 0 0 1 2-2z');
  const circle=document.createElementNS('http://www.w3.org/2000/svg','circle');circle.setAttribute('cx','12');circle.setAttribute('cy','13');circle.setAttribute('r','4');svg.append(path,circle);return svg;
}
export function crearComunidad(render){
  let estado,fallo='',filtro={seguidos:'Todos',tipo:'Todos'},q='',editId=null,comentando=null,cloudPosts=[],compositorAbierto=false,ambito='local',filtrosAbiertos=false;
  try{estado=cargarComunidad();}catch(e){fallo=e.message;}
  const urls=new Set();
  const limpiar=()=>{for(const u of urls)URL.revokeObjectURL(u);urls.clear();};
  const guardar=next=>{const actual=cargarComunidad();const respaldos=new Map([...(actual.respaldoMigradas||[]),...(next.respaldoMigradas||[])].map(p=>[p.postId||p.id,p]));const final={...next,respaldoMigradas:[...respaldos.values()],posts:next.posts.filter(p=>!respaldos.has(p.postId||p.id))};almacen.setItem(KEY,JSON.stringify(final));estado=final;};
  const cambiar=(k,v)=>guardar({...cargarComunidad(),[k]:v});
  const intentar=fn=>async(...args)=>{try{await fn(...args);}catch(e){alert(e.message||String(e));}};
  let actualizarLocal=()=>render();
  const toggle=(k,id)=>intentar(()=>{const actual=cargarComunidad()[k];cambiar(k,actual.includes(id)?actual.filter(x=>x!==id):[...actual,id]);actualizarLocal();});
  function medio(m,reel){
    const box=h('div',{class:reel?'social-reel':'social-media'},globalThis.MimoAnimales.indicador(nota('Cargando archivo…')));
    leerMediaPublicacion(m).then(blob=>{if(!box.isConnected)return;if(!blob){box.replaceChildren(nota('Archivo no disponible'));return;}const u=URL.createObjectURL(blob);urls.add(u);const el=m.tipo.startsWith('video/')?h('video',{src:u,controls:true,playsinline:true,preload:'metadata',loop:reel}):h('img',{src:u,alt:'Imagen de la publicación',loading:'lazy'});el.addEventListener('error',()=>box.replaceChildren(nota('No se pudo reproducir este archivo.')));box.replaceChildren(el);}).catch(()=>{if(box.isConnected)box.replaceChildren(nota('Archivo no disponible'));});return box;
  }
  const fotosPublicas=new Map();
  function cargarFoto(p,img){
    if(!p.propietario||!p.mascotaId||p.demo)return;
    const k=p.propietario+':'+p.mascotaId;
    if(!fotosPublicas.has(k)){const solicitud=(p.propio?rpcPerfiles('mi_mascota',{mascota:p.mascotaId}):datosMascotaPublica(p.propietario,p.mascotaId)).catch(()=>null);fotosPublicas.set(k,solicitud);}
    fotosPublicas.get(k).then(d=>{if(img.isConnected&&typeof d?.foto==='string'&&/^data:image\/jpeg;base64,[A-Za-z0-9+/]+={0,2}$/.test(d.foto))img.replaceChildren(h('img',{src:d.foto,alt:'Foto de '+p.autor,loading:'lazy'}));});
  }
  function autor(p){
    const pet=p.avatarPet;
    const fallback=p.comunitario?'🐕':pet&&['perro','gato'].includes(String(pet.tipo||pet.especie).toLowerCase())?avatar({...pet,tipo:String(pet.tipo||pet.especie).toLowerCase()},true):(p.autor||'M').slice(0,1).toUpperCase();
    // Las publicaciones propias usan la misma foto o avatar del resto de MIMOS.
    // Para otros usuarios se conserva el control de privacidad del perfil público.
    const img=p.propio&&pet?miniaturaMascota(pet):h('div',{class:'social-avatar social-inicial'},fallback);
    if(!(p.propio&&pet))cargarFoto(p,img);
    return h('div',{class:'social-autor'},img,h('div',{},h('strong',{},p.comunitario?h('a',{href:'#perritos/'+encodeURIComponent(p.perritoSlug)},p.autor+' · Comunitario'):nombreMascotaLink(p.autor,p.propietario,p.mascotaId)),nota(p.comunitario?(p.demo?'Publicación comunitaria ficticia':'Perrito comunitario · '+fecha(p.fecha)):p.demo?'Perfil ficticio':fecha(p.fecha))),!p.propio&&!p.comunitario?btn(estado.siguiendo.includes(p.autorId)?'Siguiendo':'Seguir',toggle('siguiendo',p.autorId),{'aria-pressed':String(estado.siguiendo.includes(p.autorId)),class:'social-accion social-seguir'}):null);
  }
  function editor(ctx){
    const p=editId?(cloudPosts.find(x=>x.id===editId&&x.propio)||estado.posts.find(x=>x.id===editId)):null;
    if(!ctx.perfil.activo)return card(h('h2',{},'Crear publicación'),nota('Completá tu perfil personal y registrá una mascota real para publicar.'),h('a',{class:'btn',href:'#persona'},'Completar mi perfil'),btn('Cancelar',()=>{compositorAbierto=false;editId=null;location.hash='social';}));
    // La recuperación automática conserva el id y la audiencia original.
    ctx={...ctx,mascotas:ctx.mascotas.filter(m=>!m.demo)};
    if(!ctx.mascotas.length)return card(h('h2',{},'Crear publicación'),nota('Para publicar, primero registrá una mascota.'),h('a',{class:'btn',href:'#mascota'},'Ir a Mis mascotas'),btn('Cancelar',()=>{compositorAbierto=false;editId=null;location.hash='social';}));
    // La mascota única se asigna automáticamente; con varias se muestra un selector obligatorio.
    const seleccion=ctx.mascotas.find(m=>m.id===(p?.mascotaId||obtenerMascotaSeleccionadaId()))?.id||ctx.mascotas[0].id;
    const mascotas=ctx.mascotas.length>1?h('select',{name:'mascota',required:true},ctx.mascotas.map(m=>option(m.id,seleccion,m.nombre))):h('input',{type:'hidden',name:'mascota',value:seleccion});
    const campoMascota=ctx.mascotas.length>1?label('Publicar como',mascotas):mascotas;
    let files=[],subidos=[],subidosPara=null;const nuevoPostId=nuevoId();
    const adjuntos=h('div',{class:'social-adjuntos',hidden:true});
    const previewUrls=new Set();
    function limpiarPreview(){for(const u of previewUrls){URL.revokeObjectURL(u);urls.delete(u);}previewUrls.clear();}
    function mostrarAdjuntos(){
      limpiarPreview();adjuntos.hidden=!files.length;
      adjuntos.replaceChildren(...files.map(file=>{
        const u=URL.createObjectURL(file);urls.add(u);previewUrls.add(u);
        const preview=file.type.startsWith('image/')?h('img',{src:u,alt:'Foto seleccionada'}):h('video',{src:u,controls:true,playsinline:true,preload:'metadata'});
        return h('div',{class:'social-adjunto'},preview,h('span',{},file.name),btn(file.type.startsWith('video/')?'✨ Editar video':'✨ Editar foto',intentar(async()=>{const {editarMedio}=await import('./editor-multimedia.js?v=30.1.7-animados');const nuevo=await editarMedio(file,{permitirFotoAnimada:files.length===1&&!p});if(!nuevo||!adjuntos.isConnected||!files.includes(file))return;const siguiente=files.map(x=>x===file?nuevo:x);detectarFormato(siguiente);files=siguiente;mostrarAdjuntos();})),btn('Quitar',()=>{files=files.filter(x=>x!==file);mostrarAdjuntos();}));
      }));
    }
    // Dos entradas nativas de cámara y una de galería. El navegador decide qué interfaz abrir.
    const aceptar='image/jpeg,image/png,image/webp,image/gif,image/avif,video/mp4,video/webm,video/ogg,video/quicktime';
    const galeria=h('input',{type:'file',accept:aceptar,multiple:true,hidden:true});
    const camara=h('input',{type:'file',accept:'image/*',capture:'environment',hidden:true});
    const grabar=h('input',{type:'file',accept:'video/*',capture:'environment',hidden:true});
    const menu=h('div',{class:'social-camara-menu',hidden:true});
    const boton=btn(iconoCamara(),()=>{menu.hidden=!menu.hidden;boton.setAttribute('aria-expanded',String(!menu.hidden));},{class:'social-camara','aria-label':'Añadir fotos o videos','aria-expanded':'false',title:'Añadir fotos o videos'});
    function elegir(input){menu.hidden=true;boton.setAttribute('aria-expanded','false');input.click();}
    menu.append(btn('Galería',()=>elegir(galeria)),btn('Tomar foto',()=>elegir(camara)),btn('Grabar video',()=>elegir(grabar)));
    for(const input of [galeria,camara,grabar])input.addEventListener('change',()=>{
      const seleccionados=[...input.files];input.value='';if(!seleccionados.length)return;
      try{detectarFormato(seleccionados);files=seleccionados;mostrarAdjuntos();}catch(e){alert(e.message);}
    });
    // La elección del formulario es independiente del valor predeterminado de la cuenta.
    const inicial=p?(audienciaValida(p.audiencia)?p.audiencia:p.visibilidad==='Comunidad'?'publico':'solo_yo'):audienciaPredeterminada();
    const selectorVisibilidad=h('select',{name:'audiencia',required:true},opcionesAudiencia.map(([v,t])=>option(v,inicial,t)));
    const campoVisibilidad=label('Visibilidad de esta publicación',selectorVisibilidad);
    const musica=selectorMusica(p?.musica||null);
    const textoInput=h('textarea',{name:'texto',rows:3,maxlength:2000,'aria-label':'Texto de la publicación'},p?.texto||'');
    const f=h('form',{class:'social-editor',onsubmit:intentar(async e=>{
      e.preventDefault();const form=e.currentTarget,b=form.querySelector('button[type=submit]');if(b.disabled)return;
      b.disabled=true;const nuevos=[];let persistido=false;
      try{
        const d=new FormData(form),body=texto(d.get('texto')),seleccionados=[...files];
        let t=p?.formato||detectarFormato(seleccionados);
        const seleccionMusical=musica.valor();if(seleccionMusical&&t==='Texto')throw Error('La música acompaña fotos o videos.');
        if(seleccionMusical&&!await musicaDisponible())throw Error('La música todavía no está habilitada en el servidor. Quitá la selección para publicar sin música.');
        if(t==='Texto'&&!body)throw Error('Escribí algo o adjuntá una foto o un video.');
        const m=fuentes().mascotas.find(x=>x.id===d.get('mascota'));if(!m)throw Error('Seleccioná una mascota registrada.');
        if(!p&&t==='Video')t=await revisarVideo(seleccionados[0]);
        if(!p){if(subidosPara!==files){subidos=[];subidosPara=files;}for(let i=subidos.length;i<seleccionados.length;i++){const file=seleccionados[i],blob=t==='Fotos'?await prepararFoto(file):file;const id=nuevoId();subidos.push(await subirMediaPublicacion(nuevoPostId,id,blob));}nuevos.push(...subidos);}
        const audiencia=d.get('audiencia');if(!audienciaValida(audiencia))throw Error('Seleccioná una visibilidad válida.');
        const post={id:p?.postId||p?.id||nuevoPostId,autorId:'local',propio:true,mascotaId:m.id,formato:t,texto:body,media:p?.media||nuevos,fecha:p?.fecha||new Date().toISOString(),
          audiencia,visibilidad:audiencia==='solo_yo'?'Privada':'Comunidad',comentarios:preferenciasComunidad().comentarios};
        if(!p||p.remote){await guardarPublicacionNube(post);if(seleccionMusical||p?.musica){try{await guardarMusica(post.id,seleccionMusical);}catch(e){alert('La publicación quedó guardada, pero no se pudo guardar su música. Podés volver a intentarlo desde sus opciones. '+e.message);}}}else{cambiar('posts',cargarComunidad().posts.map(x=>x.id===p.id?post:x));}persistido=true;detenerMusica();editId=null;compositorAbierto=false;filtro={seguidos:'Todos',tipo:'Todos'};q='';location.hash=audiencia==='solo_yo'||!preferenciasComunidad().mostrar?'mascota/'+encodeURIComponent(m.id):'social';
      }catch(err){// No borrar adjuntos de nube ante una respuesta de guardado ambigua.
        throw err;}finally{b.disabled=false;}
    })},h('div',{class:'social-compositor'},textoInput,p?null:boton),p?null:menu,galeria,camara,grabar,p?null:nota('Añadí una foto o video y tocá Editar para usar filtros, stickers y emojis.'),adjuntos,
      p&&p.media.length?nota('Podés editar el texto y las opciones. Los archivos adjuntos se conservan.'):null,
      musica.elemento,campoMascota,campoVisibilidad,
      fila(h('button',{type:'submit',class:'btn'},p?'Guardar cambios':'Publicar'),btn('Cancelar',()=>{editId=null;compositorAbierto=false;location.hash='social';})));
    return card(h('h2',{},p?'Editar publicación':'Crear publicación'),f);
  }
  function reportar(p){return intentar(()=>{const motivo=prompt('Motivo de la denuncia (no incluyas información privada):');if(!motivo?.trim())return;cambiar('denuncias',[...estado.denuncias,{id:nuevoId(),post:p.id,motivo:texto(motivo,500),fecha:new Date().toISOString()}]);alert('Denuncia guardada localmente. Aún no se envía a moderación.');});}
  function quitar(p){return intentar(async()=>{if(!confirm(p.propio?'¿Eliminar esta publicación y sus archivos?':'¿Retirar esta publicación de Mimos para todos los usuarios?'))return;if(!p.propio){if(!esAdmin()||!p.remote)throw Error('Sin permiso para moderar');await moderarPublicacion(p);}else await borrarPublicacionNube(p);cloudPosts=cloudPosts.filter(x=>x.id!==p.id);estado=cargarComunidad();guardar({...estado,posts:estado.posts.filter(x=>x.id!==p.id),comentarios:estado.comentarios.filter(x=>x.post!==p.id),likes:estado.likes.filter(x=>x!==p.id),guardados:estado.guardados.filter(x=>x!==p.id)});actualizarLocal(p.id,false,true);if(!p.remote)await Promise.allSettled(p.media.map(x=>borrarArchivo(x.id)));});}
  function comentarios(p,ctx){
    const items=estado.comentarios.filter(x=>x.post===p.id);
    const editar=c=>intentar(()=>{const nuevo=prompt('Editar comentario',c.texto);if(nuevo===null)return;const t=texto(nuevo,500);if(!t)return;cambiar('comentarios',cargarComunidad().comentarios.map(x=>x.id===c.id?{...x,texto:t,editado:new Date().toISOString()}:x));actualizarLocal(p.id,true);});
    const eliminar=c=>intentar(()=>{if(!confirm('¿Eliminar este comentario?'))return;cambiar('comentarios',cargarComunidad().comentarios.filter(x=>x.id!==c.id));actualizarLocal(p.id,true);});
    const denunciar=c=>intentar(()=>{const motivo=prompt('Motivo de la denuncia (no incluyas información privada):');if(!motivo?.trim())return;cambiar('denuncias',[...cargarComunidad().denuncias,{id:nuevoId(),post:p.id,comentario:c.id,motivo:texto(motivo,500),fecha:new Date().toISOString()}]);alert('Denuncia guardada localmente. Aún no se envía a moderación.');});
    return h('div',{class:'social-comentarios'},items.map(c=>h('div',{class:'social-comentario'},h('div',{class:'social-comentario-cab'},h('strong',{},ctx.nombre),h('details',{class:'social-comentario-menu'},h('summary',{'aria-label':'Opciones del comentario',title:'Opciones del comentario'},'⋮'),h('div',{class:'social-comentario-opciones'},btn('Editar',editar(c)),btn('Eliminar',eliminar(c)),btn('Denunciar',denunciar(c))))),nota(fecha(c.fecha)+(c.editado?' · Editado':'')),h('p',{},c.texto))),(p.propio&&!preferenciasComunidad().comentarios)||p.comentarios===false?nota('Comentarios desactivados.'):h('form',{class:'social-comentar',onsubmit:intentar(e=>{e.preventDefault();const t=texto(new FormData(e.currentTarget).get('comentario'),500);if(!t)return;cambiar('comentarios',[...cargarComunidad().comentarios,{id:nuevoId(),post:p.id,texto:t,fecha:new Date().toISOString()}]);e.currentTarget.reset();actualizarLocal(p.id,true);})},h('input',{name:'comentario',placeholder:'Escribí un comentario…','aria-label':'Comentario',maxlength:500,required:true}),h('button',{type:'submit',class:'btn'},'Enviar')));
  }
  function publicacion(p,ctx){
    const acciones=()=>{if(p.comunitario)return h('div',{class:'social-interacciones'},h('a',{href:'#perritos/'+encodeURIComponent(p.perritoSlug),class:'chip'},'Ver ficha comunitaria'),nota('Interacciones comunitarias disponibles en una próxima versión.'));const liked=estado.likes.includes(p.id),saved=estado.guardados.includes(p.id),count=estado.comentarios.filter(x=>x.post===p.id).length;return h('div',{class:'social-interacciones'},h('button',{type:'button',class:'me-gusta','aria-pressed':String(liked),onclick:toggle('likes',p.id),'aria-label':'Dar o quitar huellita'},huella(p.avatarPet?.tipo||p.avatarPet?.especie||'perro'),String((p.baseLikes||0)+(liked?1:0))),btn(`Comentarios (${count})`,()=>{comentando=comentando===p.id?null:p.id;actualizarLocal();},{'aria-expanded':String(comentando===p.id)}),btn(saved?'★':'☆',toggle('guardados',p.id),{class:'social-accion social-favorito','aria-label':saved?'Quitar de favoritos':'Añadir a favoritos',title:saved?'Quitar de favoritos':'Añadir a favoritos','aria-pressed':String(saved)}),p.propio?menuPublicacionPropia(p,()=>{const y=window.scrollY;render();requestAnimationFrame(()=>window.scrollTo(0,y));}):h('details',{class:'social-menu'},h('summary',{'aria-label':'Más opciones'},'⋮'),fila(p.remote&&esAdmin()?btn('Eliminar como administrador',quitar(p)):null,btn('Ocultar',toggle('ocultos',p.id)),btn('Denunciar',reportar(p)))));};
    const articulo=card(autor(p),controlMusica(p.musica),p.media.length?h('div',{class:p.formato==='Fotos'&&p.media.length>1?'social-fotos':'social-contenido'},p.media.map(m=>medio(m,p.formato==='Reel'))):null,p.texto?.trim()?h('p',{class:p.media.length?'social-texto social-pie':'social-texto'},p.texto):null,p.origen==='galeria'?h('a',{href:'#mascota'},'Gestionar desde Mi mascota'):null,acciones(),comentando===p.id?comentarios(p,ctx):null);
    articulo.actualizar=(forzarComentario=false)=>{
      articulo.querySelector('.social-interacciones')?.replaceWith(acciones());
      const seguir=articulo.querySelector('.social-seguir');
      if(seguir){const activo=estado.siguiendo.includes(p.autorId);seguir.textContent=activo?'Siguiendo':'Seguir';seguir.setAttribute('aria-pressed',String(activo));}
      const anterior=articulo.querySelector('.social-comentarios');
      if(comentando===p.id){if(!anterior)articulo.append(comentarios(p,ctx));else if(forzarComentario){const borrador=anterior.querySelector('input[name=comentario]')?.value;const nuevo=comentarios(p,ctx);const input=nuevo.querySelector('input[name=comentario]');if(input&&borrador)input.value=borrador;anterior.replaceWith(nuevo);}}else anterior?.remove();
    };
    return articulo;
  }
  // Buscador de perfiles, independiente del filtro local de publicaciones.
  function publicar(){
    try{estado=cargarComunidad();fallo='';}catch(e){return card(nota(e.message));}
    return h('section',{class:'social-feed social-publicar'},h('h1',{},editId?'Editar publicación':'Nueva publicación'),editor(fuentes()));
  }
  function nuevaPublicacion(){editId=null;compositorAbierto=false;}
  function vista(){
    try{estado=cargarComunidad();fallo='';}catch(e){fallo=e.message;}
    if(fallo)return card(h('h1',{class:'social-mimos-titulo','aria-label':'Mimos'},h('span',{class:'mimo-logo',role:'img','aria-label':'Mimos'})),nota('No se pudieron leer tus datos: '+fallo));
    fotosPublicas.clear();
    const ctx=fuentes();

    const area=h('div',{class:'social-feed'},globalThis.MimoAnimales.indicador(nota('Consultando publicaciones…')));
    let items=[],listo=false,avisoFeed=null;const tarjetas=new Map();
    const restaurar=btn('Restaurar publicaciones ocultas',intentar(()=>{cambiar('ocultos',[]);actualizarLocal();}));restaurar.hidden=!estado.ocultos.length;
    function pintarLocal(id,forzar=false,eliminado=false){
      if(!area.isConnected||!listo)return;
      if(eliminado)items=items.filter(p=>p.id!==id);
      restaurar.hidden=!estado.ocultos.length;
      const visibles=filtrarFeed(items,estado,filtro,q),ids=new Set(visibles.map(p=>p.id));
      for(const [k,nodo] of tarjetas)if(!ids.has(k)){nodo.remove();tarjetas.delete(k);}
      area.querySelector('[data-feed-vacio]')?.remove();
      let cursor=avisoFeed ? avisoFeed.nextSibling : area.firstChild;
      for(const p of visibles){let nodo=tarjetas.get(p.id);if(!nodo){nodo=publicacion(p,ctx);tarjetas.set(p.id,nodo);}else nodo.actualizar(forzar&&id===p.id);if(nodo!==cursor)area.insertBefore(nodo,cursor);cursor=nodo.nextSibling;}
      if(!visibles.length){const vacio=card(nota(ambito==='local'?'Todavía no hay publicaciones de tu ciudad con estos filtros.':'No hay publicaciones para mostrar con estos filtros.'));vacio.dataset.feedVacio='1';area.append(vacio);}
    }
    actualizarLocal=pintarLocal;
    fuentePublicaciones({feed:true,ambito}).then(async r=>{
      if(!area.isConnected)return;estado=cargarComunidad();
      cloudPosts=r.propias.filter(p=>p.remote);
      const perritos=await leerFeedPerritos({ambito,ubicacion:ctx.perfil.ubicacion}).catch(err=>{console.warn('No se pudieron recuperar publicaciones comunitarias:',err.message);return [];});
      if(!area.isConnected)return;
      items=[...r.posts.map(p=>({...p,avatarPet:p.propio?ctx.mascotas.find(m=>m.id===p.mascotaId):null})),...perritos,...(ambito==='global'?ctx.externos:[])];
      area.replaceChildren();if(r.error){avisoFeed=nota('No se completó la recuperación automática: '+r.error);area.append(avisoFeed);}listo=true;pintarLocal();
    }).catch(e=>{if(area.isConnected)area.replaceChildren(nota('No se pudo consultar: '+e.message));});
    const panel=h('div',{class:'social-filtro-panel',id:'social-filtro-panel',hidden:!filtrosAbiertos});
    const abrir=h('button',{type:'button',class:'social-filtrar','aria-controls':'social-filtro-panel','aria-expanded':String(filtrosAbiertos),onclick:()=>{
      filtrosAbiertos=!filtrosAbiertos;panel.hidden=!filtrosAbiertos;abrir.setAttribute('aria-expanded',String(filtrosAbiertos));
    }},'Filtrar');
    const iconoFiltro=document.createElementNS('http://www.w3.org/2000/svg','svg');
    for(const [k,v] of Object.entries({viewBox:'0 0 24 24',width:'18',height:'18',fill:'none',stroke:'currentColor','stroke-width':'1.8','stroke-linecap':'round','stroke-linejoin':'round','aria-hidden':'true',focusable:'false'}))iconoFiltro.setAttribute(k,v);
    const trazoFiltro=document.createElementNS('http://www.w3.org/2000/svg','path');
    trazoFiltro.setAttribute('d','M3 5h18M6 12h12M10 19h4');
    iconoFiltro.append(trazoFiltro);abrir.prepend(iconoFiltro);
    function grupo(nombre,opciones,actual,aplicar){
      const botones=opciones.map(([valor,titulo])=>h('button',{type:'button',class:'social-filtro-opcion','aria-pressed':String(valor===actual()),onclick:()=>{
        if(valor===actual())return;
        aplicar(valor);
        botones.forEach((boton,i)=>boton.setAttribute('aria-pressed',String(opciones[i][0]===actual())));
      }},titulo));
      return h('div',{class:'social-filtro-grupo',role:'group','aria-label':nombre},...botones);
    }
    const recargar=valor=>{ambito=valor;comentando=null;filtrosAbiertos=true;render();};
    const refiltrar=(clave,valor)=>{filtro={...filtro,[clave]:valor};comentando=null;pintarLocal();};
    panel.append(
      grupo('Ubicación',[['local','Local'],['global','Global']],()=>ambito,recargar),
      grupo('Cuentas',[['Todos','Todos'],['Seguidos','Seguidos']],()=>filtro.seguidos,v=>refiltrar('seguidos',v)),
      grupo('Tipo de publicación',tiposFeed.map(t=>[t,t]),()=>filtro.tipo,v=>refiltrar('tipo',v)));
    const controles=h('div',{class:'social-filtro-desplegable'},abrir,panel);
    controles.addEventListener('keydown',e=>{if(e.key==='Escape'&&filtrosAbiertos){e.preventDefault();filtrosAbiertos=false;panel.hidden=true;abrir.setAttribute('aria-expanded','false');abrir.focus();}});
    function iconoBarra(trazos){
      const svg=document.createElementNS('http://www.w3.org/2000/svg','svg');
      for(const [k,v] of Object.entries({viewBox:'0 0 24 24',width:'24',height:'24',fill:'none',stroke:'currentColor','stroke-width':'1.85','stroke-linecap':'round','stroke-linejoin':'round','aria-hidden':'true',focusable:'false'}))svg.setAttribute(k,v);
      for(const d of trazos){const path=document.createElementNS('http://www.w3.org/2000/svg','path');path.setAttribute('d',d);svg.append(path);}return svg;
    }
    const barra=h('div',{class:'mimo-comunidad-cabecera mimo-comunidad-barra',role:'toolbar','aria-label':'Acciones de Comunidad'},
      h('a',{href:'#publicar/nueva',class:'mimo-comunidad-publicar','aria-label':'Crear publicación'},iconoBarra(['M12 4v16M4 12h16']),h('span',{},'Publicar')),
      h('a',{href:'./social-v13.html?vista=buscar',class:'mimo-comunidad-icono','aria-label':'Buscar personas y mascotas',title:'Buscar'},iconoBarra(['M20 20l-5-5M17 10a7 7 0 1 1-14 0 7 7 0 0 1 14 0'])),
      h('a',{href:'./social-v13.html?vista=mensajes',class:'mimo-comunidad-icono','aria-label':'Mensajes',title:'Mensajes'},iconoBarra(['M20 11.5a8 8 0 0 1-8 8 8 8 0 0 1-3.5-.8L4 20l1.3-4.5A8 8 0 1 1 20 11.5Z','M8 11h8M8 14h5'])),controles);
    const scroll=h('div',{class:'mimo-comunidad-publicaciones',role:'region','aria-label':'Publicaciones',tabindex:'0'},restaurar,area);
    const seccion=h('section',{class:'social-feed social-comunidad','aria-label':'Comunidad'},barra,scroll);
    // El feed es su propio contenedor de scroll. No escuchar window.scrollY.
    let ultimo=Math.max(0,scroll.scrollTop),ignorarHasta=0,acumulado=0;
    function mostrar(visible){
      const oculto=seccion.classList.contains('mimo-barra-oculta');
      if(visible===!oculto)return;
      seccion.classList.toggle('mimo-barra-oculta',!visible);
      if(visible){barra.removeAttribute('inert');barra.removeAttribute('aria-hidden');}
      else{barra.setAttribute('inert','');barra.setAttribute('aria-hidden','true');}
      ignorarHasta=performance.now()+140;acumulado=0;
    }
    scroll.addEventListener('scroll',()=>{
      const y=Math.max(0,scroll.scrollTop),delta=y-ultimo;ultimo=y;
      if(y<=6){mostrar(true);return;}
      if(filtrosAbiertos||barra.contains(document.activeElement)){mostrar(true);return;}
      if(performance.now()<ignorarHasta)return;
      if(delta===0)return;
      if(acumulado&&Math.sign(acumulado)!==Math.sign(delta))acumulado=0;
      acumulado+=delta;
      if(acumulado>=12&&y>32)mostrar(false);
      else if(acumulado<=-5)mostrar(true);
    },{passive:true});
    // Una rueda o gesto hacia arriba puede volver a mostrar la barra incluso al
    // final de una lista corta; no se necesita regresar al inicio.
    scroll.addEventListener('wheel',e=>{if(e.deltaY<0)mostrar(true);},{passive:true});
    let dedo=null;
    scroll.addEventListener('touchstart',e=>{dedo=e.touches.length===1?e.touches[0].clientY:null;},{passive:true});
    scroll.addEventListener('touchmove',e=>{
      if(dedo===null||e.touches.length!==1)return;
      const y=e.touches[0].clientY;if(y-dedo>8){mostrar(true);dedo=y;}
      else if(y<dedo-8)dedo=y;
    },{passive:true});
    scroll.addEventListener('touchend',()=>{dedo=null;},{passive:true});
    scroll.addEventListener('touchcancel',()=>{dedo=null;},{passive:true});
    scroll.addEventListener('keydown',e=>{if(['ArrowUp','PageUp','Home'].includes(e.key))mostrar(true);});
    return seccion;
  }
  return {vista,publicar,nuevaPublicacion,limpiar};
}
