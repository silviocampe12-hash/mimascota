// MIMOS · Perritos comunitarios: directorio por ciudad, fichas y mapa de zona aproximada.
// No expone ubicaciones precisas, domicilios ni datos privados de cuidadores.
import {h} from './seguridad.js?v=15';
import {sb,resultado} from './supabase.js?v=11';
import {perfilVisible} from './usuario.js?v=80';
import {centroCiudad} from './ubicacion.js?v=32';
import {esAdmin} from './sesion.js?v=30.1.4-huellitas';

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
// Ilustraciones editoriales: no representan el aspecto real de ningún perro.
const necesidadesDe=p=>Array.isArray(p.necesidades)?p.necesidades.filter(n=>typeof n==='string'&&n.trim()):[];
const figura=p=>{const n=[...String(p.slug||p.id||p.nombre||'')].reduce((s,c)=>s+c.charCodeAt(0),0);return ['terracota','salvia','arena'][n%3];};
const imagen=p=>h('img',{src:'./Imágenes/huellitas/'+figura(p)+'.svg',alt:'',loading:'lazy',decoding:'async'});
const enlaceFicha=p=>'#perritos/'+encodeURIComponent(p.slug);
const etiquetaDemo=p=>p.demo?h('span',{class:'huellitas-demo'},'Ejemplo ficticio'):null;
const icono=(nombre,extra={})=>h('span',{class:'huellitas-icono','aria-hidden':'true',...extra},nombre);
function miniPerro(p){
 const needs=necesidadesDe(p);
 return h('article',{class:'huellitas-perfil-card'},h('a',{class:'huellitas-tarjeta-enlace',href:enlaceFicha(p),'aria-label':'Conocer a '+p.nombre},
  h('div',{class:'huellitas-arte huellitas-'+figura(p)},imagen(p),etiquetaDemo(p),h('span',{class:'huellitas-ilustracion'},'Ilustración')),
  h('div',{class:'huellitas-card-body'},h('div',{class:'huellitas-card-encabezado'},h('h3',{},p.nombre),h('span',{class:'huellitas-flecha','aria-hidden':'true'},'↗')),
   h('p',{class:'huellitas-ubicacion'},icono('⌖'),p.barrio||p.ciudad||'Barrio sin registrar'),
   h('p',{class:'huellitas-mini-dato'},[p.edad_aprox,p.tamano].filter(Boolean).join(' · ')||'Mascota comunitaria'),
   needs.length?h('div',{class:'huellitas-necesidad'},icono('♡'),h('div',{},h('strong',{},needs[0]),needs.length>1?h('small',{},'+'+(needs.length-1)+' necesidad(es)'):null)):h('div',{class:'huellitas-sin-necesidad'},icono('♡'),'Sin necesidades registradas'),
   h('p',{class:'huellitas-historia-preview'},p.historia||'Su historia está por escribirse.'),h('span',{class:'huellitas-ver'},'Conocé su historia ',h('span',{'aria-hidden':'true'},'→')))));
}
function fichaPerro(p,posts,recargar){
 const ultimos=posts.filter(n=>n.perrito_id===p.id),needs=necesidadesDe(p);
 const fichaDato=(k,v)=>v&&String(v).trim()?h('div',{class:'huellitas-dato'},h('small',{},k),h('strong',{},String(v))):null;
 const seccion=(nombre,...c)=>h('section',{class:'huellitas-panel'},h('h2',{},nombre),...c);
 const identidad=h('div',{class:'huellitas-secciones'},
  seccion('Su historia',nota(p.historia||'Historia pendiente.'),p.apodos?dato('También conocido como',p.apodos):null,p.comportamiento?dato('Comportamiento conocido',p.comportamiento):null),
  seccion('Conocé a '+p.nombre,h('div',{class:'huellitas-datos'},fichaDato('Edad aproximada',p.edad_aprox),fichaDato('Sexo',p.sexo),fichaDato('Tamaño',p.tamano),fichaDato('Peso aproximado',p.peso_aprox),fichaDato('Pelaje',p.color))),
  seccion('Su barrio',h('div',{class:'huellitas-datos'},fichaDato('Ciudad',lugar(p)),fichaDato('Barrio',p.barrio),fichaDato('Zona habitual (aproximada)',p.zona_publica)),nota('Su comunidad de pertenencia no constituye propiedad legal. Por seguridad no se publica ubicación exacta ni domicilio de cuidadores.')));
 const fuentes=seccion('Fuentes y documentación',nota('Enlaces generales de bienestar animal. No constituyen certificados clínicos individuales.'),...(Array.isArray(p.fuentes)?p.fuentes:[]).map(f=>segura(f.url)?h('p',{},h('a',{href:f.url,target:'_blank',rel:'noopener noreferrer'},t(f.titulo,120))):null));
 const salud=h('div',{class:'huellitas-secciones'},seccion('Salud y bienestar',h('div',{class:'huellitas-datos'},fichaDato('Vacunación',p.vacunacion||'Sin confirmar'),fichaDato('Castración',p.castracion||'Sin confirmar')),dato('Información de salud',p.salud),nota('Los datos clínicos desconocidos no deben interpretarse como controles realizados.')),fuentes);
 const cuidados=h('div',{class:'huellitas-secciones'},seccion('Necesidades pendientes',needs.length?h('div',{class:'huellitas-lista-necesidades'},...needs.map(n=>h('div',{class:'huellitas-necesidad'},icono('♡'),h('strong',{},n)))):nota('Sin necesidades registradas.')),seccion('Cuidados organizados',nota(p.cuidados||'Todavía no se registraron cuidados.'),nota('Los cuidados requieren coordinación con la comunidad.')));
 const historia=seccion('Novedades en Comunidad',...(!ultimos.length?[nota('Todavía no hay publicaciones.')]:ultimos.map(n=>h('article',{class:'huellitas-linea-tiempo'},h('small',{},fecha(n.fecha)+(n.demo?' · Ejemplo ficticio':'')),h('h3',{},n.titulo),nota(n.texto)))),h('a',{href:'#social',class:'huellitas-ver'},'Ver Comunidad →'));
 const root=h('div',{class:'huellitas-ficha'},h('a',{href:'#perritos',class:'huellitas-volver'},'← Huellitas del barrio'),
  h('header',{class:'huellitas-ficha-hero'},h('div',{class:'huellitas-arte huellitas-'+figura(p)},imagen(p),etiquetaDemo(p),h('span',{class:'huellitas-ilustracion'},'Ilustración')),h('div',{class:'huellitas-ficha-nombre'},h('span',{class:'huellitas-kicker'},'MASCOTA COMUNITARIA'),h('h1',{class:'mimo-titulo-aviso'},p.nombre),h('p',{class:'huellitas-ubicacion'},icono('⌖'),[p.barrio,p.ciudad].filter(Boolean).join(' · ')),nota(p.comunidad||'Una huella de nuestra comunidad'),needs.length?h('span',{class:'huellitas-badge-ayuda'},'♡ '+needs.length+' necesidad(es) registrada(s)'):null)),
  );
 const contenido=h('div',{class:'huellitas-secciones'}),secciones=[['Historia',identidad],['Salud',salud],['Cuidados',cuidados],['Novedades',historia]];
 const tabs=h('div',{class:'huellitas-tabs',role:'group','aria-label':'Secciones del perfil'},...secciones.map(([nombre,nodo],i)=>h('button',{type:'button','aria-pressed':String(i===0),onclick:()=>{contenido.replaceChildren(nodo);for(const b of tabs.children)b.setAttribute('aria-pressed',String(b.textContent===nombre));}},nombre)));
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
// Autorización fresca para moderación: no depende de una variable de sesión en memoria.
async function verificarModeracionComunitaria(){
 const data=await resultado(sb.auth.getUser());
 if(!data?.user?.id)return null;
 const permiso=await resultado(sb.from('permisos').select('rol').eq('usuario_id',data.user.id).maybeSingle());
 return permiso?.rol||null;
}
function vistaModeracionComunitaria(vigente){
 const root=h('section',{class:'perritos-pila'});
 const back=h('a',{href:'#admin',class:'chip'},'← Administración');
 const status=nota('Comprobando permiso administrativo…');
 status.setAttribute('role','status');
 const area=h('div',{class:'perritos-pila'});
 root.append(back,nota('Moderación comunitaria · v30.1.4'),status,area);
 let revision=0;
 async function comprobar(){
  const n=++revision;
  status.textContent='Comprobando permiso administrativo…';
  area.replaceChildren();
  try{
   const rol=await verificarModeracionComunitaria();
   if(n!==revision||!vigente())return;
   if(!['administrador','superadministrador'].includes(rol)){
    status.textContent='Acceso no autorizado. Rol de la cuenta actual: '+(rol||'sin permiso administrativo')+'.';
    area.replaceChildren(btn('Reintentar',comprobar),h('a',{href:'#admin',class:'chip'},'Volver a Administración'));
    return;
   }
   status.textContent='Acceso verificado · '+(rol==='superadministrador'?'Superadministrador':'Administrador');
   area.replaceChildren(moderacion(()=>{}));
  }catch(e){
   if(n!==revision||!vigente())return;
   status.textContent='No se pudo verificar el permiso: '+(e?.message||'Error de conexión.');
   area.replaceChildren(btn('Reintentar',comprobar));
  }
 }
 comprobar();
 return root;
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
 const root=h('section',{class:'perritos-pagina huellitas-pagina mimo-pila'});
 const destino=h('div',{class:'perritos-pila'},nota('Consultando perritos comunitarios…'));root.append(destino);
 let vigente=true,perros=[],posts=[],ciudadActual='',vistaMapa=false,consulta='',barrio='Todos',necesitan=false;
 const perfil=perfilVisible().ubicacion;
 const inicial=perfil||DEMO;
 const slug=()=>{try{return decodeURIComponent(location.hash.split('/')[1]||'');}catch{return '';}};
 function dibujar(){
  if(!vigente||!destino.isConnected)return;
  destino.querySelectorAll('.perritos-mapa-contenedor').forEach(el=>{try{el.mimoMapa?.remove();}catch{}});
  const actual=slug();
  if(actual==='moderacion'){destino.replaceChildren(vistaModeracionComunitaria(()=>vigente&&destino.isConnected&&slug()==='moderacion'));return;}
  if(actual&&actual!=='proponer'){const p=perros.find(x=>x.slug===actual);destino.replaceChildren(p?fichaPerro(p,posts,cargar):card(titulo('h2','Perrito no encontrado'),h('a',{href:'#perritos'},'Volver al directorio')));return;}
  const zonas=new Map(perros.map(p=>[p.ciudad_clave,{pais:p.pais,provincia:p.provincia,ciudad:p.ciudad}]));
  if(perfil)zonas.set(claveCiudad(perfil),{pais:perfil.pais,provincia:perfil.provincia,ciudad:perfil.ciudad});
  zonas.set(claveCiudad(DEMO),DEMO);
  if(!ciudadActual)ciudadActual=claveCiudad(inicial);
  if(!zonas.has(ciudadActual))ciudadActual=claveCiudad(DEMO);
  const zona=zonas.get(ciudadActual),deCiudad=perros.filter(p=>p.ciudad_clave===ciudadActual);
  if(actual==='proponer'){destino.replaceChildren(h('a',{href:'#perritos',class:'huellitas-volver'},'← Huellitas del barrio'),formularioPropuesta(zona,()=>{}));return;}
  const barrios=['Todos',...new Set(deCiudad.map(x=>x.barrio).filter(Boolean))];
  if(!barrios.includes(barrio))barrio='Todos';
  const contarAyuda=deCiudad.filter(p=>necesidadesDe(p).length).length;
  const recientes=posts.filter(n=>deCiudad.some(p=>p.id===n.perrito_id)).slice(0,3);
  const selector=h('select',{'aria-label':'Elegir ciudad',onchange:e=>{ciudadActual=e.currentTarget.value;barrio='Todos';consulta='';dibujar();}},...[...zonas.entries()].sort((a,b)=>lugar(a[1]).localeCompare(lugar(b[1]),'es')).map(([id,z])=>h('option',{value:id,selected:id===ciudadActual},lugar(z))));
  const selectorBarrio=h('select',{'aria-label':'Filtrar barrio',onchange:e=>{barrio=e.currentTarget.value;dibujar();}},...barrios.map(x=>h('option',{value:x,selected:barrio===x},x==='Todos'?'Todos los barrios':x)));
  const buscar=h('input',{type:'search',value:consulta,maxlength:80,placeholder:'Buscá por nombre o barrio','aria-label':'Buscar perrito',oninput:e=>{consulta=e.currentTarget.value;pintarResultados();}});
  const encabezado=h('header',{class:'huellitas-hero'},h('div',{class:'huellitas-hero-copy'},h('span',{class:'huellitas-kicker'},'MASCOTAS COMUNITARIAS'),h('h1',{class:'mimo-titulo-aviso'},'Huellitas',h('span',{},'del barrio')),h('p',{},'Cada barrio tiene una historia de cuatro patas.'),h('div',{class:'huellitas-ciudad'},icono('⌖'),selector)),h('img',{class:'huellitas-hero-arte',src:'./Imágenes/huellitas/barrio.svg',alt:'',decoding:'async'}));
  const resumen=h('div',{class:'huellitas-resumen'},...[[deCiudad.length,'En el barrio','🐾'],[contarAyuda,'Necesitan ayuda','♡'],[recientes.length,'Novedades recientes','↗']].map(([n,t,i],j)=>h(j===2?'a':'button',j===2?{href:'#huellitas-novedades',class:'huellitas-stat',onclick:e=>{e.preventDefault();destino.querySelector('#huellitas-novedades')?.scrollIntoView({block:'start',behavior:'smooth'});}}:{type:'button',class:'huellitas-stat',onclick:()=>{vistaMapa=false;necesitan=j===1;barrio='Todos';consulta='';dibujar();}},h('span',{class:'huellitas-stat-icon','aria-hidden':'true'},i),h('strong',{},String(n)),h('small',{},t))));
  const area=h('div',{class:'huellitas-resultados'}),cuenta=h('span',{class:'huellitas-cuenta',role:'status'});
  const alternar=(mapa,nombre)=>h('button',{type:'button','aria-pressed':String(vistaMapa===mapa),onclick:()=>{vistaMapa=mapa;dibujar();}},nombre);
  const filtro=(valor,nombre)=>h('button',{type:'button',class:'huellitas-filtro','aria-pressed':String(necesitan===valor),onclick:()=>{necesitan=valor;dibujar();}},nombre);
  const explorar=h('section',{class:'huellitas-explorar'},h('div',{class:'huellitas-section-head'},h('div',{},h('h2',{},'Conocé a tus vecinos'),cuenta),h('div',{class:'huellitas-vista',role:'group','aria-label':'Modo de visualización'},alternar(false,'Fichas'),alternar(true,'Mapa'))),
   h('div',{class:'huellitas-buscador'},icono('⌕'),buscar),h('div',{class:'huellitas-filtros'},filtro(false,'Todos'),filtro(true,'♡ Necesitan ayuda'),selectorBarrio),area);
  function pintarResultados(){
   if(!vigente)return;
   area.querySelectorAll('.perritos-mapa-contenedor').forEach(el=>{try{el.mimoMapa?.remove();}catch{}});
   const encontrados=deCiudad.filter(p=>(!necesitan||necesidadesDe(p).length>0)&&(barrio==='Todos'||p.barrio===barrio)&&normalizarCiudad([p.nombre,p.historia,p.barrio].join(' ')).includes(normalizarCiudad(consulta)));
   cuenta.textContent=encontrados.length+' '+(encontrados.length===1?'perfil':'perfiles')+(deCiudad.some(p=>p.demo)?' · incluye ejemplos':'');
   if(vistaMapa){
    const caja=h('div',{class:'perritos-mapa-contenedor'},nota('Preparando mapa…'));
    area.replaceChildren(h('div',{class:'huellitas-panel'},h('h3',{},'Mapa comunitario · '+zona.ciudad),nota('Zona general de la ciudad, sin posiciones individuales ni datos de cuidadores.'),caja,h('div',{class:'huellitas-mapa-enlaces'},...encontrados.map(p=>h('a',{href:enlaceFicha(p),class:'huellitas-ver'},p.nombre+' · '+(p.barrio||zona.ciudad)+' →')))));
    const key=ciudadActual;requestAnimationFrame(()=>{if(vigente&&area.contains(caja))pintarMapa(caja,zona,encontrados.length,()=>vigente&&ciudadActual===key&&area.contains(caja));});
   }else if(encontrados.length)area.replaceChildren(h('div',{class:'huellitas-grid'},...encontrados.map(miniPerro)));
   else area.replaceChildren(h('div',{class:'huellitas-vacio'},h('img',{src:'./Imágenes/huellitas/arena.svg',alt:'',loading:'lazy'}),h('h3',{},deCiudad.length?'No encontramos coincidencias':'Todavía no hay huellitas registradas'),nota(deCiudad.length?'Probá con otro barrio o nombre.':'Podés proponer la primera mascota comunitaria de tu zona.'),deCiudad.length?h('button',{type:'button',class:'huellitas-filtro',onclick:()=>{consulta='';barrio='Todos';necesitan=false;dibujar();}},'Limpiar filtros'):h('a',{href:'#perritos/proponer',class:'huellitas-accion'},'Proponer una huellita')));
  }
  const novedadesZona=h('section',{class:'huellitas-novedades',id:'huellitas-novedades'},h('div',{class:'huellitas-section-head'},h('h2',{},'Historias que siguen'),h('a',{href:'#social',class:'huellitas-ver'},'Comunidad →')),recientes.length?h('div',{class:'huellitas-news-grid'},...recientes.map(n=>{const p=deCiudad.find(x=>x.id===n.perrito_id);return h('a',{class:'huellitas-news',href:enlaceFicha(p)},h('div',{class:'huellitas-news-avatar huellitas-'+figura(p)},imagen(p)),h('div',{},h('small',{},p.nombre+' · '+fecha(n.fecha)),h('strong',{},n.titulo),h('p',{},n.texto),n.demo||p.demo?h('small',{class:'huellitas-demo-inline'},'Ejemplo ficticio'):null),h('span',{'aria-hidden':'true'},'→'));})):nota('Las novedades del barrio aparecerán acá cuando se publiquen.'));
  const invitar=h('section',{class:'huellitas-invitar'},h('div',{},h('span',{class:'huellitas-kicker'},'ENTRE TODOS'),h('h2',{},'¿Conocés otra huellita?'),h('p',{},'Ayudanos a conocer su historia. Cada propuesta se revisa antes de publicarse.'),h('a',{href:'#perritos/proponer',class:'huellitas-accion'},'＋ Proponer una mascota')),h('img',{src:'./Imágenes/huellitas/salvia.svg',alt:'',loading:'lazy'}));
  const info=h('details',{class:'huellitas-info'},h('summary',{},'Cómo cuidamos a la comunidad'),nota('No publicamos ubicaciones exactas ni datos de cuidadores. Las propuestas se revisan para evitar duplicados y no confundir animales perdidos con animales sin propietario conocido.'),nota('Las ilustraciones no representan el aspecto real de las mascotas. Las fichas ficticias están identificadas. La gestión de cuidadores y el seguimiento en tiempo real aún no están disponibles.'),nota(perfil?'Ciudad sugerida según tu perfil público.':'Ciudad inicial de demostración; podés elegir otra.'));
  destino.replaceChildren(encabezado,resumen,explorar,novedadesZona,invitar,info);pintarResultados();

 }
 async function cargar(){
  try{const [d,n]=await Promise.all([leerPerrosComunitarios(),leerNovedadesComunitarias()]);if(!vigente)return;perros=d;posts=n;dibujar();}
  catch(err){if(vigente)destino.replaceChildren(card(titulo('h2','No se pudo abrir Huellitas del barrio'),nota(err.message),btn('Reintentar',cargar)));}
 }
 if(slug()==='moderacion'){destino.replaceChildren(vistaModeracionComunitaria(()=>vigente&&destino.isConnected&&slug()==='moderacion'));}else cargar();
 root.limpiar=()=>{vigente=false;destino.querySelectorAll('.perritos-mapa-contenedor').forEach(el=>{try{el.mimoMapa?.remove();}catch{}});};
 limpiarAnterior=root.limpiar;
 return root;
}
