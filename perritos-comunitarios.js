// MIMOS · Perritos comunitarios: directorio por ciudad, fichas y mapa de zona aproximada.
// No expone ubicaciones precisas, domicilios ni datos privados de cuidadores.
import {h} from './seguridad.js?v=15';
import {sb,resultado} from './supabase.js?v=11';
import {perfilVisible} from './usuario.js?v=24';
import {centroCiudad} from './ubicacion.js?v=32';
import {esAdmin} from './sesion.js?v=63';

const tabla='mimo_perritos_comunitarios',novedades='mimo_perritos_novedades',propuestas='mimo_perritos_propuestas';
const DEMO={pais:'AR',provincia:'Córdoba',ciudad:'Marcos Juárez'};
const t=(s,max=2000)=>String(s??'').trim().slice(0,max);
export const normalizarCiudad=s=>t(s,100).normalize('NFD').replace(/[\u0300-\u036f]/g,'').toLowerCase().replace(/\s+/g,' ').trim();
export const claveCiudad=p=>[t(p.pais||'AR',2).toLowerCase(),normalizarCiudad(p.provincia),normalizarCiudad(p.ciudad)].join('|');
const lugar=p=>[p.ciudad,p.provincia].filter(Boolean).join(', ');
const card=(...x)=>h('article',{class:'perritos-card'},...x);
const nota=x=>h('p',{class:'perritos-nota'},x);
const fila=(...x)=>h('div',{class:'perritos-fila'},...x);
const btn=(label,click,attrs={})=>h('button',{type:'button',class:'chip',onclick:click,...attrs},label);
const titulo=(tag,texto)=>h(tag,{},texto);
const label=(texto,campo)=>h('label',{class:'mimo-campo'},texto,campo);
const segura=href=>/^https:\/\/[a-z0-9.-]+(?:\/|$)/i.test(String(href||''))?href:null;
const fecha=x=>new Date(x).toLocaleDateString('es-AR',{day:'2-digit',month:'short',year:'numeric'});
export async function leerPerrosComunitarios(){
 const data=await resultado(sb.from(tabla).select('id,slug,nombre,apodos,pais,provincia,ciudad,ciudad_clave,barrio,zona_publica,edad_aprox,sexo,tamano,peso_aprox,color,castracion,vacunacion,salud,comportamiento,historia,cuidados,necesidades,comunidad,fuentes,estado,demo,actualizado_en').eq('estado','publicado').order('nombre'));
 return Array.isArray(data)?data:[];
}
export async function leerNovedadesComunitarias(){
 const data=await resultado(sb.from(novedades).select('id,perrito_id,titulo,texto,fecha,demo').eq('estado','publicado').order('fecha',{ascending:false}).limit(100));
 return Array.isArray(data)?data:[];
}
export async function leerFeedPerritos({ambito='global',ubicacion=null}={}){
 const [perros,posts]=await Promise.all([leerPerrosComunitarios(),leerNovedadesComunitarias()]);
 const index=new Map(perros.map(p=>[p.id,p]));
 const key=ubicacion?claveCiudad(ubicacion):'';
 return posts.map(p=>{
  const perro=index.get(p.perrito_id);
  if(!perro||ambito==='local'&&(!key||perro.ciudad_clave!==key))return null;
  return {id:'perrito-comunitario:'+p.id,autor:perro.nombre,autorId:'perrito-comunitario:'+perro.id,mascota:perro.nombre,mascotaId:perro.id,comunitario:true,perritoSlug:perro.slug,avatarPet:{tipo:'perro'},formato:'Texto',texto:p.titulo+' — '+p.texto,fecha:p.fecha,media:[],audiencia:'publico',visibilidad:'Comunidad',demo:perro.demo||p.demo,propio:false,remote:false,origen:'comunitarios',ciudadClave:perro.ciudad_clave};
 }).filter(Boolean);
}
const dato=(etiqueta,valor)=>valor&&String(valor).trim()?h('p',{},h('strong',{},etiqueta+': '),String(valor)):null;
function miniPerro(p){
 return h('article',{class:'perritos-card perritos-tarjeta'},h('div',{class:'perritos-portada'},h('img',{src:'./icons/loading/perro.svg',alt:'Ilustración de perro',loading:'lazy'}),p.demo?h('span',{class:'perritos-etiqueta'},'Ejemplo ficticio'):null),h('div',{class:'perritos-tarjeta-cuerpo'},titulo('h3',p.nombre),nota([p.barrio,lugar(p)].filter(Boolean).join(' · ')),h('p',{class:'perritos-resumen'},p.historia||'Historia pendiente'),(p.necesidades||[]).length?h('div',{class:'perritos-fila'},...(p.necesidades||[]).map(n=>h('span',{class:'perritos-etiqueta'},n))):null,h('a',{href:'#perritos/'+encodeURIComponent(p.slug),class:'btn'},'Conocer su historia')));
}
function fichaPerro(p,posts,recargar){
 const ultimos=posts.filter(n=>n.perrito_id===p.id);
 const identidad=card(fila(h('span',{class:'perritos-avatar grande','aria-hidden':'true'},'🐶'),h('div',{},titulo('h1',p.nombre),nota(p.comunidad||[p.ciudad,p.barrio].join(' · ')),p.demo?h('span',{class:'perritos-etiqueta'},'Historia ficticia de demostración'):null)),
  p.apodos?dato('También conocido como',p.apodos):null,
  titulo('h2','Identidad'),dato('Edad aproximada',p.edad_aprox),dato('Sexo',p.sexo),dato('Tamaño',p.tamano),dato('Peso aproximado',p.peso_aprox),dato('Pelaje',p.color),
  titulo('h2','Barrio y zona pública'),dato('Ciudad',lugar(p)),dato('Barrio',p.barrio),dato('Zona habitual (aproximada)',p.zona_publica),
  nota('Su comunidad de pertenencia no constituye propiedad legal. Por seguridad no se publica ubicación exacta ni domicilio de cuidadores.'),
  titulo('h2','Historia y comportamiento'),nota(p.historia||'Historia pendiente.'),dato('Comportamiento conocido',p.comportamiento),
  );
 const salud=card(titulo('h2','Salud y bienestar'),dato('Vacunación',p.vacunacion),dato('Castración',p.castracion),dato('Información de salud',p.salud),
  nota('Los datos clínicos desconocidos no deben interpretarse como controles realizados.'));
 const cuidados=card(titulo('h2','Cuidados organizados'),nota(p.cuidados||'Todavía no se registraron cuidados.'),dato('Necesidades pendientes',(p.necesidades||[]).join(', ')||'Sin necesidades registradas'),
  nota('Los cuidados requieren coordinación con la comunidad.'));
 const fuentes=card(titulo('h2','Fuentes y documentación'),nota('Enlaces generales de bienestar animal. No constituyen certificados clínicos individuales.'),...(Array.isArray(p.fuentes)?p.fuentes:[]).map(f=>segura(f.url)?h('p',{},h('a',{href:f.url,target:'_blank',rel:'noopener noreferrer'},t(f.titulo,120))):null));
 const historia=card(titulo('h2','Novedades en Comunidad'),...(!ultimos.length?[nota('Todavía no hay publicaciones.')]:ultimos.map(n=>h('div',{class:'perritos-novedad'},h('strong',{},n.titulo),nota(fecha(n.fecha)+(n.demo?' · Ejemplo ficticio':'')),nota(n.texto)))),h('a',{href:'#social',class:'chip'},'Ver Comunidad'));
 const root=h('div',{class:'perritos-pila'},h('a',{href:'#perritos',class:'chip'},'← Huellitas del barrio'),h('h1',{},p.nombre));
 const contenido=h('div',{class:'perritos-pila'}),secciones=[['Historia',identidad],['Salud',salud],['Cuidados',cuidados],['Novedades',historia]];
 const tabs=h('div',{class:'perritos-fila',role:'group','aria-label':'Secciones del perfil'},...secciones.map(([nombre,nodo],i)=>btn(nombre,()=>{contenido.replaceChildren(nodo,...(nombre==='Salud'?[fuentes]:[]));for(const b of tabs.children)b.setAttribute('aria-pressed',String(b.textContent===nombre));},{'aria-pressed':String(i===0)})));
 contenido.append(identidad);root.append(tabs,contenido);
 if(esAdmin()){
  const f=h('form',{class:'perritos-form',onsubmit:async e=>{
   e.preventDefault();const form=e.currentTarget,b=form.querySelector('button[type=submit]');b.disabled=true;
   try{const fd=new FormData(form),titulo=t(fd.get('titulo'),160),texto=t(fd.get('texto'),2000);if(titulo.length<2||texto.length<2)throw Error('Completá título y novedad.');
    await resultado(sb.from(novedades).insert({perrito_id:p.id,titulo,texto,estado:'publicado',demo:p.demo}));form.reset();location.hash='#perritos/'+encodeURIComponent(p.slug);window.dispatchEvent(new Event('mimo-perritos-actualizados'));recargar();
   }catch(err){alert('No se pudo publicar: '+err.message);}finally{b.disabled=false;}
  }},label('Título',h('input',{name:'titulo',maxlength:160,required:true})),label('Novedad',h('textarea',{name:'texto',maxlength:2000,rows:3,required:true})),h('button',{type:'submit',class:'btn'},'Publicar novedad'));
  root.append(card(titulo('h2','Publicar novedad (administración)'),f));
 }
 return root;
}
function formularioPropuesta(zona,actualizar){
 const root=card(titulo('h2','Proponer un perrito comunitario'),nota('Cualquier usuario registrado puede enviar una propuesta. No se publica sin revisión y no garantiza que el perro carezca de dueño.'),nota('No incluyas direcciones de particulares, teléfonos, datos personales ni ubicaciones exactas.'));
 const input=(name,type,val='',attrs={})=>h('input',{name,type,value:val,required:true,maxlength:100,...attrs});
 const mensaje=h('p',{role:'status',class:'perritos-nota'});
 const form=h('form',{class:'perritos-form',onsubmit:async e=>{
  e.preventDefault();const el=e.currentTarget,b=el.querySelector('button[type=submit]');b.disabled=true;mensaje.textContent='Enviando…';
  try{
   const fd=new FormData(el),u=await resultado(sb.auth.getUser());if(!u.user?.id)throw Error('Iniciá sesión.');
   const nombre=t(fd.get('nombre'),80),provincia=t(fd.get('provincia'),100),ciudad=t(fd.get('ciudad'),100),barrio=t(fd.get('barrio'),100),descripcion=t(fd.get('descripcion'),1000);
   if(nombre.length<2||provincia.length<2||ciudad.length<2||descripcion.length<20)throw Error('Completá la propuesta y una descripción de al menos 20 caracteres.');
   await resultado(sb.from(propuestas).insert({usuario_id:u.user.id,nombre,pais:'AR',provincia,ciudad,ciudad_clave:claveCiudad({pais:'AR',provincia,ciudad}),barrio,descripcion,estado:'pendiente'}));
   mensaje.textContent='Propuesta guardada para revisión. Aún no está publicada.';el.reset();
   actualizar();
  }catch(err){mensaje.textContent='No se pudo enviar: '+err.message;}finally{b.disabled=false;}
 }},label('Nombre del perro',input('nombre','text')),label('Provincia',input('provincia','text',zona.provincia)),label('Ciudad',input('ciudad','text',zona.ciudad)),label('Barrio (opcional)',input('barrio','text','',{required:false})),label('Historia breve y por qué se considera comunitario',h('textarea',{name:'descripcion',rows:4,minlength:20,maxlength:1000,required:true})),h('button',{type:'submit',class:'btn'},'Enviar propuesta'));
 root.append(form,mensaje);return root;
}
function moderacion(onDone){
 const root=card(titulo('h2','Propuestas pendientes · administración'),nota('Verificá duplicados y posible propietario antes de aprobar. La revisión de campo no puede automatizarse.'));
 const list=h('div',{},nota('Cargando propuestas…'));root.append(list);
 async function cargar(){
  try{
   const props=await resultado(sb.from(propuestas).select('id,nombre,pais,provincia,ciudad,ciudad_clave,barrio,descripcion,usuario_id,fecha').eq('estado','pendiente').order('fecha',{ascending:false}).limit(100));
   list.replaceChildren(...(props.length?props.map(p=>card(titulo('h3',p.nombre),dato('Ciudad',lugar(p)),dato('Barrio',p.barrio),nota(p.descripcion),fila(
    btn('Aprobar (publicar)',async e=>{const b=e.currentTarget;b.disabled=true;try{
     const dog={slug:'propuesta-'+p.id,nombre:p.nombre,pais:p.pais,provincia:p.provincia,ciudad:p.ciudad,ciudad_clave:p.ciudad_clave,barrio:p.barrio,zona_publica:'Barrio indicado, sin localización exacta',historia:p.descripcion,comunidad:[p.ciudad,p.barrio].filter(Boolean).join(' · '),creado_por:p.usuario_id,estado:'publicado'};
     await resultado(sb.from(tabla).upsert(dog,{onConflict:'slug',ignoreDuplicates:true}));
     await resultado(sb.from(propuestas).update({estado:'aprobada'}).eq('id',p.id).eq('estado','pendiente'));
     await cargar();onDone();
    }catch(err){alert('No se pudo aprobar: '+err.message);}finally{b.disabled=false;}},{}),
    btn('Descartar',async e=>{const b=e.currentTarget;b.disabled=true;try{await resultado(sb.from(propuestas).update({estado:'descartada'}).eq('id',p.id).eq('estado','pendiente'));await cargar();}catch(err){alert(err.message);}finally{b.disabled=false;}})
   ))):[nota('No hay propuestas pendientes.')]));
  }catch(err){list.replaceChildren(nota('No se pudo cargar moderación: '+err.message));}
 }cargar();return root;
}
async function pintarMapa(nodo,zona,cantidad,activo){
 nodo.replaceChildren(nota('Buscando centro de la ciudad…'));
 try{
  const coords=await centroCiudad(zona);if(!activo()||!nodo.isConnected)return;
  if(!coords||!globalThis.L){nodo.replaceChildren(nota('El mapa no está disponible para esta ciudad. Podés usar el listado por barrio.'));return;}
  nodo.replaceChildren();const div=h('div',{class:'perritos-mapa','aria-label':'Mapa general de la ciudad, sin ubicaciones exactas de perros'});nodo.append(div);
  const mapa=globalThis.L.map(div,{scrollWheelZoom:false}).setView(coords,12);
  globalThis.L.tileLayer('https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png',{maxZoom:18,attribution:'© OpenStreetMap'}).addTo(mapa);
  const circulo=globalThis.L.circle(coords,{radius:2200,color:'#57777c',fillOpacity:.09,weight:2}).addTo(mapa);
  circulo.bindPopup('Zona orientativa de '+zona.ciudad+' · '+cantidad+' perfiles registrados. No señala dónde se encuentra ningún perro.');
  nodo.mimoMapa=mapa;
  setTimeout(()=>{if(nodo.isConnected)mapa.invalidateSize();},50);
 }catch(err){if(activo())nodo.replaceChildren(nota('No se pudo cargar el mapa: '+err.message));}
}
let limpiarAnterior=()=>{};
export function limpiarPerritosComunitarios(){limpiarAnterior();limpiarAnterior=()=>{};}
export function vistaPerritosComunitarios(){
 const root=h('section',{class:'perritos-pagina mimo-pila'});
 const destino=h('div',{class:'perritos-pila'},nota('Consultando perritos comunitarios…'));root.append(destino);
 let vigente=true,perros=[],posts=[],ciudadActual='',vistaMapa=false,consulta='',barrio='Todos',necesitan=false;
 const perfil=perfilVisible().ubicacion;
 const inicial=perfil||DEMO;
 const slug=()=>{try{return decodeURIComponent(location.hash.split('/')[1]||'');}catch{return '';}};
 function dibujar(){
  if(!vigente||!destino.isConnected)return;
  destino.querySelectorAll('.perritos-mapa-contenedor').forEach(el=>{try{el.mimoMapa?.remove();}catch{}});
  const actual=slug();
  if(actual==='moderacion'){destino.replaceChildren(h('a',{href:'#admin',class:'chip'},'← Administración'),esAdmin()?moderacion(()=>cargar()):nota('Acceso no autorizado.'));return;}
  if(actual&&actual!=='proponer'){const p=perros.find(x=>x.slug===actual);destino.replaceChildren(p?fichaPerro(p,posts,cargar):card(titulo('h2','Perrito no encontrado'),h('a',{href:'#perritos'},'Volver al directorio')));return;}
  const zonas=new Map(perros.map(p=>[p.ciudad_clave,{pais:p.pais,provincia:p.provincia,ciudad:p.ciudad}]));
  if(perfil)zonas.set(claveCiudad(perfil),{pais:perfil.pais,provincia:perfil.provincia,ciudad:perfil.ciudad});
  zonas.set(claveCiudad(DEMO),DEMO);
  if(!ciudadActual)ciudadActual=claveCiudad(inicial);
  if(!zonas.has(ciudadActual))ciudadActual=claveCiudad(DEMO);
  const zona=zonas.get(ciudadActual),deCiudad=perros.filter(p=>p.ciudad_clave===ciudadActual);
  if(actual==='proponer'){destino.replaceChildren(h('a',{href:'#perritos',class:'chip'},'← Huellitas del barrio'),formularioPropuesta(zona,()=>{}));return;}
  const barrios=['Todos',...new Set(deCiudad.map(x=>x.barrio).filter(Boolean))];
  if(!barrios.includes(barrio))barrio='Todos';
  const encontrados=deCiudad.filter(p=>(!necesitan||(p.necesidades||[]).length>0)&&(barrio==='Todos'||p.barrio===barrio)&&normalizarCiudad([p.nombre,p.historia,p.barrio].join(' ')).includes(normalizarCiudad(consulta)));
  const selector=h('select',{value:ciudadActual,'aria-label':'Elegir ciudad',onchange:e=>{ciudadActual=e.currentTarget.value;barrio='Todos';dibujar();}},...[...zonas.entries()].sort((a,b)=>lugar(a[1]).localeCompare(lugar(b[1]),'es')).map(([id,z])=>h('option',{value:id,selected:id===ciudadActual},lugar(z))));
  const selectorBarrio=h('select',{'aria-label':'Filtrar barrio',onchange:e=>{barrio=e.currentTarget.value;dibujar();}},...barrios.map(x=>h('option',{value:x,selected:barrio===x},x)));
  const buscar=h('input',{type:'search',value:consulta,maxlength:80,placeholder:'Buscar un perrito…','aria-label':'Buscar perrito',oninput:e=>{consulta=e.currentTarget.value;const pos=e.currentTarget.selectionStart;dibujar();const siguiente=destino.querySelector('input[type=search]');siguiente?.focus();if(pos!=null)siguiente?.setSelectionRange(pos,pos);}});
  const encabezado=h('header',{class:'perritos-hero'},h('span',{class:'perritos-kicker'},'MASCOTAS COMUNITARIAS'),titulo('h1','🐾 Huellitas del barrio'),nota('Conocé a los animales que cuida tu comunidad.'),nota('📍 '+lugar(zona)),h('a',{href:'#perritos/proponer',class:'chip'},'＋ Proponer una mascota comunitaria'));
  const filtros=card(titulo('h2','Perritos de tu ciudad'),nota(perfil?'Ciudad sugerida según tu perfil público. Podés cambiarla.':'Ciudad de ejemplo. Elegí otra si está disponible.'),label('Ciudad',selector),label('Barrio',selectorBarrio),label('Buscar',buscar),fila(btn('Todos',()=>{necesitan=false;dibujar();},{'aria-pressed':String(!necesitan)}),btn('Necesitan ayuda',()=>{necesitan=true;dibujar();},{'aria-pressed':String(necesitan)})),fila(btn('Listado',()=>{vistaMapa=false;dibujar();},{'aria-pressed':String(!vistaMapa)}),btn('Mapa aproximado',()=>{vistaMapa=true;dibujar();},{'aria-pressed':String(vistaMapa)})));
  let contenido;
  if(vistaMapa){
   const caja=h('div',{class:'perritos-mapa-contenedor'},nota('Preparando mapa…'));
   contenido=card(titulo('h2','Mapa comunitario · '+zona.ciudad),nota('Solo se representa el área general de la ciudad. No se muestran posiciones individuales ni de futuros collares GPS.'),caja,...encontrados.map(p=>h('p',{},h('a',{href:'#perritos/'+encodeURIComponent(p.slug)},p.nombre), ' · '+p.barrio)));
   const key=ciudadActual;requestAnimationFrame(()=>{if(vigente&&destino.contains(caja))pintarMapa(caja,zona,deCiudad.length,()=>vigente&&ciudadActual===key);});
  }else contenido=h('div',{class:'perritos-cuadricula'},...(encontrados.length?encontrados.map(miniPerro):[card(nota('No hay perritos publicados para estos filtros.'),nota('Podés proponer un nuevo registro para revisión.'))]));
  const info=card(titulo('h2','Cómo participar'),nota('Podés proponer un perro comunitario, pero la publicación requiere revisión para evitar duplicados y no confundir animales perdidos con animales sin propietario conocido.'),nota('Más adelante habrá gestión de cuidadores y dispositivos GPS autorizados. El seguimiento en tiempo real no está disponible en esta versión.'));
  destino.replaceChildren(encabezado,filtros,contenido,h('details',{},h('summary',{},'Cómo participar y criterios de seguridad'),info,nota('Los ejemplos ficticios se identifican en cada ficha.')));
 }
 async function cargar(){
  try{const [d,n]=await Promise.all([leerPerrosComunitarios(),leerNovedadesComunitarias()]);if(!vigente)return;perros=d;posts=n;dibujar();}
  catch(err){if(vigente)destino.replaceChildren(card(titulo('h2','No se pudo abrir Perritos comunitarios'),nota(err.message),btn('Reintentar',cargar)));}
 }
 cargar();
 root.limpiar=()=>{vigente=false;destino.querySelectorAll('.perritos-mapa-contenedor').forEach(el=>{try{el.mimoMapa?.remove();}catch{}});};
 limpiarAnterior=root.limpiar;
 return root;
}
