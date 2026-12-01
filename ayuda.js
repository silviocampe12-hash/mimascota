import {sb,resultado} from './supabase.js?v=11';
import {perfilVisible} from './usuario.js?v=24';
import { almacen } from './almacenamiento.js?v=15';
// Mimo: avisos, rescates y perfil personal. Prototipo local sin permisos reales.
import { h } from './seguridad.js?v=15';
import { cargarMascotas, nuevoId, fechaLocal } from './mascotas.js?v=15';
import { validarArchivo, guardarArchivo, leerArchivo, borrarArchivo } from './multimedia.js?v=15';
const opcionesAyuda = ['Adopción','Hogar provisorio','Apadrinamiento','Insumos','Traslado'];
const key = 'mimo_ayuda_v1';
const card = (...c) => h('article',{class:'tarjeta'},...c);
const pila = (...c) => h('section',{class:'mimo-pila'},...c);
const fila = (...c) => h('div',{class:'fila'},...c);
const nota = t => h('p',{class:'suave'},t);
const btn = (t,fn,clase='chip') => h('button',{type:'button',class:clase,onclick:fn},t);
const campo = (n,t,v='',type='text',req=false) => h('label',{class:'mimo-campo'},t,h('input',{name:n,value:v,type,required:req,maxlength:160,accept:type==='file'?'image/jpeg,image/png,image/webp,image/gif,image/avif':null}));
const texto = (n,t,v='') => h('label',{class:'mimo-campo'},t,h('textarea',{name:n,rows:3,maxlength:1000},v));
const select = (n,t,opts,v) => h('label',{class:'mimo-campo'},t,h('select',{name:n},opts.map(x=>h('option',{value:x,selected:x===v},x))));
const checks = (n,opts,actual=[]) => h('fieldset',{},h('legend',{},n==='roles'?'Cómo participás':'Formas de ayudar'),opts.map(x=>h('label',{class:'fila'},h('input',{name:n,type:'checkbox',value:x,checked:actual.includes(x)}),x)));
const limpiar = (v,n=160) => String(v??'').trim().slice(0,n);
const tel = v => /^\+[1-9]\d{7,14}$/.test(v)?v:'';
const demoAvisos = [{id:'demo-perdido',tipo:'Perdida',nombre:'Luna',especie:'Gato',zona:'Barrio de ejemplo',fecha:fechaLocal(),detalle:'Pelaje claro. Aviso ficticio.',estado:'Abierto',demo:true},{id:'demo-encontrado',tipo:'Encontrada',nombre:'Sin identificar',especie:'Perro',zona:'Plaza de ejemplo',fecha:fechaLocal(),detalle:'Collar azul. Aviso ficticio.',estado:'Abierto',demo:true}];
const demoRescates = [{id:'demo-rescate',nombre:'Benito',especie:'Perro',zona:'Localidad de ejemplo',detalle:'Animal ficticio en recuperación.',ayudas:['Adopción','Hogar provisorio','Apadrinamiento'],necesidad:'Alimento y controles',estado:'Activo',demo:true}];
export function leerAyuda() {
  const raw=almacen.getItem(key);
  if(raw===null) {
    const anterior=JSON.parse(almacen.getItem('perdidos')||'[]');
    const avisos=Array.isArray(anterior)?anterior.map(x=>({id:nuevoId(),tipo:'Perdida',nombre:limpiar(x.nombre)||'Sin identificar',especie:limpiar(x.tipo),zona:limpiar(x.zona),fecha:limpiar(x.fecha),detalle:'Aviso importado: revisá los datos y autorizá el contacto de nuevo.',estado:'Abierto',social:false,contacto:''})):[];
    const inicial={avisos,rescates:[],persona:{nombre:'',roles:[],publicos:[]},denuncias:[],intereses:[]};
    almacen.setItem(key,JSON.stringify(inicial));return inicial;
  }
  const d=JSON.parse(raw);
  if(!d||!['avisos','rescates','denuncias','intereses'].every(k=>Array.isArray(d[k]))||!d.persona) throw Error('Datos locales inválidos.');
  return d;
}
export const filtrar = (items,q) => items.filter(x=>[x.nombre,x.especie,x.zona,x.detalle,...(x.ayudas||[])].join(' ').toLocaleLowerCase('es').includes(q.toLocaleLowerCase('es')));
export function crearAyuda(render) {
  let data,fallo='',tabAviso='Todos',tabRescate='Todas',qAviso='',qRescate='',editAviso=null,editRescate=null,borradorRescate=null;
  try { data=leerAyuda(); } catch(e) { fallo=e.message; }
  const save = next => { almacen.setItem(key,JSON.stringify(next)); data=next; };
  const cambiar = (k,v) => save({...data,[k]:v});
  const upsert = (k,x) => cambiar(k,data[k].some(a=>a.id===x.id)?data[k].map(a=>a.id===x.id?x:a):[...data[k],x]);
  const intentar = fn => async (...args)=>{try{await fn(...args);}catch(e){alert(e.message);}};
  const error = () => pila(h('h1',{},'No disponible'),nota('No se modificaron tus datos: '+fallo));
  const form = (campos,fn,t='Guardar') => h('form',{class:'mimo-form',onsubmit:intentar(async e=>{e.preventDefault();const f=e.currentTarget,b=f.querySelector('button[type=submit]');b.disabled=true;try{await fn(new FormData(f));}finally{b.disabled=false;}})},...campos,h('button',{type:'submit',class:'btn'},t));
  const buscador = (q,fn) => h('form',{onsubmit:e=>{e.preventDefault();fn(e.currentTarget.elements.q.value);render();}},campo('q','Buscar',q),h('button',{class:'btn',type:'submit'},'Buscar'));
  const tabs = (opts,v,fn) => fila(...opts.map(x=>h('button',{type:'button',class:'chip','aria-pressed':String(x===v),onclick:()=>{fn(x);render();}},x)));
  const urls = new Set();
  function foto(id) {
    if(!id) return null;
    const box=h('div',{class:'mimo-medio'},globalThis.MimoAnimales.indicador(nota('Cargando imagen…')));
    leerArchivo(id).then(b=>{if(!box.isConnected)return;if(!b){box.replaceChildren(nota('Imagen no disponible'));return;}const u=URL.createObjectURL(b);urls.add(u);box.replaceChildren(h('img',{src:u,alt:'Imagen del aviso'}));}).catch(()=>box.replaceChildren(nota('Imagen no disponible')));
    return box;
  }
  async function guardarFoto(file,anterior) {
    if(!file?.size) return anterior||null;
    validarArchivo(file,true);
    if(!['image/jpeg','image/png','image/webp','image/gif','image/avif'].includes(file.type)) throw Error('Elegí una imagen compatible.');
    // Reexportar como JPEG elimina metadatos de ubicación de la foto original.
    const bitmap=await createImageBitmap(file); const c=document.createElement('canvas');
    const escala=Math.min(1,1600/Math.max(bitmap.width,bitmap.height));
    c.width=Math.max(1,Math.round(bitmap.width*escala));c.height=Math.max(1,Math.round(bitmap.height*escala));
    c.getContext('2d').drawImage(bitmap,0,0,c.width,c.height);bitmap.close();
    const blob=await new Promise(resolve=>c.toBlob(resolve,'image/jpeg',.85));
    if(!blob) throw Error('No se pudo procesar la foto.');
    const id=nuevoId();await guardarArchivo(id,blob);return id;
  }
  async function guardarConFoto(k,x,file,anterior) {
    x.fotoId=await guardarFoto(file,anterior?.fotoId);
    try {upsert(k,x);} catch(e){if(x.fotoId&&x.fotoId!==anterior?.fotoId)await borrarArchivo(x.fotoId);throw e;}
    if(anterior?.fotoId&&x.fotoId!==anterior.fotoId) await borrarArchivo(anterior.fotoId).catch(console.error);
  }
  const contacto = x => !x.demo&&tel(x.contacto)&&x.estado!=='Cerrado'&&x.estado!=='Finalizado'?fila(h('a',{class:'btn',href:'tel:'+x.contacto},'Llamar'),h('a',{class:'btn',href:'https://wa.me/'+x.contacto.slice(1),target:'_blank',rel:'noopener noreferrer'},'WhatsApp')):null;
  function denunciar(x,k) {
    const motivo=prompt('Motivo de la denuncia (se guarda solo en este navegador):');
    if(!motivo?.trim())return;
    cambiar('denuncias',[...data.denuncias,{id:nuevoId(),objeto:x.id,modulo:k,motivo:limpiar(motivo,500),fecha:new Date().toISOString()}]);
    alert('Denuncia local registrada. Todavía no se envía a moderadores.');
  }
  function eliminar(k,x) {
    return intentar(async()=>{if(!confirm('¿Eliminar este registro local?'))return;cambiar(k,data[k].filter(a=>a.id!==x.id));render();if(x.fotoId)await borrarArchivo(x.fotoId);});
  }
  const caracteristicas=[['raza','Raza'],['pelo','Tipo de pelo'],['color','Color'],['sexo','Sexo'],['tamano','Tamaño'],['etapa','Edad / etapa']];
  function valoresMascota(m){
    let edad='';if(m.nacimiento){const t=Date.parse(m.nacimiento);if(Number.isFinite(t)&&t<=Date.now())edad=String(Math.max(0,Math.floor((Date.now()-t)/31557600000)))+' años';}
    else if(m.edadAproximada!==''&&m.edadAproximada!=null)edad=String(m.edadAproximada)+' años aprox.';
    return {nombre:m.nombre||'',especie:m.especie||'',raza:m.raza||'',pelo:m.pelo||m.pelaje||'',color:m.color||'',sexo:m.sexo||'',tamano:m.tamano||'',etapa:edad};
  }
  function editorAviso() {
    const a=data.avisos.find(x=>x.id===editAviso)||{};
    let mascotas=[];try{mascotas=cargarMascotas().filter(m=>!m.demo);}catch{}
    const selector=h('select',{name:'mascotaOrigen'},h('option',{value:'',selected:!a.mascotaOrigen},'Ingresar manualmente'),...mascotas.map(m=>h('option',{value:m.id,selected:m.id===a.mascotaOrigen},m.nombre)));
    const etapaManual=select('etapa','Etapa',['','Cachorro','Adulto','Senior','Desconocida'],a.etapa);
    const etapaPerfil=campo('edadPerfil','Edad del perfil',a.mascotaOrigen?a.etapa:'');
    etapaPerfil.querySelector('input').readOnly=true;
    const f=form([
      h('label',{class:'mimo-campo'},'Mascota',selector),select('tipo','Tipo',['Perdida','Encontrada'],a.tipo),campo('nombre','Nombre (si se conoce)',a.nombre),campo('especie','Especie',a.especie,'text',true),
      ...caracteristicas.filter(([n])=>n!=='etapa').map(([n,t])=>campo(n,t,a[n])),
      etapaManual,etapaPerfil,campo('zona','Última zona conocida / localidad (sin domicilio privado)',a.zona,'text',true),campo('fecha','Fecha del hecho',a.fecha||fechaLocal(),'date',true),texto('detalle','Señas particulares y descripción pública',a.detalle),campo('contacto','Teléfono autorizado para llamada y WhatsApp (+54...)',a.contacto,'tel'),campo('foto','Foto pública opcional','','file'),h('label',{},h('input',{type:'checkbox',name:'consentimiento',required:true}),' Confirmo que autorizo estos datos para el aviso y no incluyo información privada de terceros.')],async f=>{
      const d=Object.fromEntries(f),c=limpiar(d.contacto);if(c&&!tel(c))throw Error('Usá un número internacional válido con +.');
      if(!limpiar(d.especie)||!limpiar(d.zona)||!d.fecha||d.fecha>fechaLocal())throw Error('Completá especie, zona y fecha válida.');
      const x={id:a.id||nuevoId(),tipo:d.tipo,mascotaOrigen:d.mascotaOrigen,nombre:limpiar(d.nombre)||'Sin identificar',especie:limpiar(d.especie),zona:limpiar(d.zona),fecha:d.fecha,detalle:limpiar(d.detalle,1000),contacto:c,social:a.social===true,estado:a.estado||'Abierto'};
      for(const [n] of caracteristicas)x[n]=limpiar(n==='etapa'&&d.mascotaOrigen?d.edadPerfil:d[n]);
      await guardarConFoto('avisos',x,d.foto,a);editAviso=null;location.hash='perdidos';render();
    },'Guardar aviso');
    f.classList.add('mimo-form-vertical');
    function modo(m,rellenar){
      etapaManual.hidden=!!m;etapaManual.querySelector('select').disabled=!!m;
      etapaPerfil.hidden=!m;etapaPerfil.querySelector('input').disabled=!m;
      if(rellenar){const v=m?valoresMascota(m):{};for(const n of ['nombre','especie','raza','pelo','color','sexo','tamano'])f.elements[n].value=v[n]||'';f.elements.etapa.value='';f.elements.edadPerfil.value=v.etapa||'';f.elements.detalle.value='';f.elements.foto.value='';}
    }
    selector.addEventListener('change',()=>modo(mascotas.find(m=>m.id===selector.value),true));
    modo(mascotas.find(m=>m.id===selector.value),false);
    return card(h('h2',{},editAviso?'Editar aviso':'Crear aviso'),f,h('a',{class:'chip',href:'#perdidos',onclick:()=>{editAviso=null;}},'Cancelar'));
  }
  async function cartel(a) {
    const c=document.createElement('canvas');c.width=1000;c.height=1200;const ctx=c.getContext('2d');
    ctx.fillStyle='#fff';ctx.fillRect(0,0,c.width,c.height);ctx.fillStyle='#1E1546';ctx.fillRect(0,0,1000,140);ctx.fillStyle='#fff';ctx.font='bold 52px sans-serif';ctx.textAlign='center';ctx.fillText(a.tipo.toUpperCase()+' · MIMO',500,85);
    let y=190;ctx.fillStyle='#1E1546';ctx.font='bold 44px sans-serif';ctx.fillText(a.nombre,500,y,900);y+=35;
    if(a.fotoId){const blob=await leerArchivo(a.fotoId);if(blob){const b=await createImageBitmap(blob);const s=Math.min(900/b.width,540/b.height);ctx.drawImage(b,(1000-b.width*s)/2,y,b.width*s,b.height*s);y+=b.height*s+45;b.close();}}
    ctx.font='32px sans-serif';const lineas=[a.especie,...caracteristicas.map(([n,t])=>a[n]?t+': '+a[n]:'').filter(Boolean),a.zona,a.fecha,a.contacto?'Contacto: '+a.contacto:'Sin contacto público',a.detalle];
    for(const t of lineas){let l='';for(const w of String(t).split(/\s+/)){if(ctx.measureText(l+' '+w).width>900&&l){if(y>1140)break;ctx.fillText(l,500,y,900);y+=42;l=w;}else l+=(l?' ':'')+w;}if(y>1140)break;ctx.fillText(l,500,y,900);y+=42;}
    const blob=await new Promise(r=>c.toBlob(r,'image/png'));if(!blob)throw Error('No se pudo crear el cartel.');const u=URL.createObjectURL(blob);h('a',{href:u,download:'mimo-aviso.png'}).click();setTimeout(()=>URL.revokeObjectURL(u),60000);
  }
  function avisoCard(a,social=false) {
    return card(h('h3',{},`${a.tipo}: ${a.nombre}`),nota(a.demo?'Ejemplo ficticio':`Aviso local no verificado · ${a.estado}`),foto(a.fotoId),h('p',{},`${a.especie} · ${a.zona} · ${a.fecha}`),...caracteristicas.filter(([n])=>a[n]).map(([n,t])=>h('p',{},h('strong',{},t+': '),a[n])),h('p',{},a.detalle),!a.demo&&a.zona?h('a',{href:'https://www.openstreetmap.org/search?query='+encodeURIComponent(a.zona),target:'_blank',rel:'noopener noreferrer'},'Buscar zona en el mapa'):null,contacto(a),!a.demo&&!social?fila(btn(a.estado==='Cerrado'?'Reabrir':'Cerrar búsqueda',intentar(()=>{upsert('avisos',{...a,estado:a.estado==='Cerrado'?'Abierto':'Cerrado'});render();})),btn('Editar',()=>{editAviso=a.id;location.hash='perdidos/crear';render();}),a.estado==='Abierto'?btn('Descargar cartel',intentar(()=>cartel(a))):null,a.tipo==='Encontrada'?btn('Preparar caso de rescate',()=>{if(!confirm('¿Tenés autorización o responsabilidad sobre este animal para preparar un caso de rescate? No se cierra el aviso de búsqueda.'))return;borradorRescate={nombre:a.nombre,especie:a.especie,zona:a.zona,detalle:a.detalle,ayudas:[]};editRescate=null;location.hash='ayuda';render();}):null,btn('Eliminar',eliminar('avisos',a))):null,h('details',{class:'mimo-post-opciones'},h('summary',{'aria-label':'Opciones del aviso'},'⋮'),h('div',{class:'mimo-post-opciones-lista'},btn('Denunciar',intentar(()=>denunciar(a,'avisos'))))),h('button',{type:'button',class:'chip','aria-disabled':'true',title:'Próximamente'},'Tengo información'));
  }
  function fauna(){
    const zona=perfilVisible().ubicacion;
    const lista=h('div',{class:'mimo-pila'},globalThis.MimoAnimales.indicador(nota('Consultando alertas…')));
    const rpc=(accion,datos={})=>resultado(sb.rpc('mimo_fauna_v1',{accion,datos}));
    const rpc2=(accion,datos={})=>resultado(sb.rpc('mimo_fauna_v2',{accion,datos}));
    const falta=e=>e.code==='PGRST202'||/could not find the function.*mimo_fauna_v2|function .*mimo_fauna_v2.*does not exist/i.test(e.message);
    async function consultar(){try{let items;try{items=await rpc2('listar');}catch(e){if(!falta(e))throw e;items=await rpc('listar');}if(!lista.isConnected)return;lista.replaceChildren(...(items.length?items.map(a=>card(h('h3',{},a.especie),nota(a.lugar+' · '+new Date(a.creado).toLocaleString('es-AR')),a.foto&&/^data:image\/jpeg;base64,[A-Za-z0-9+/]+={0,2}$/.test(a.foto)?h('img',{src:a.foto,alt:'Foto de referencia del animal',class:'mimo-fauna-foto'}):null,h('p',{},a.detalle),...['caracteristicas','consejos','hacer','evitar'].filter(k=>a[k]).map(k=>h('p',{},h('strong',{},({caracteristicas:'Características',consejos:'Consejos',hacer:'Qué hacer',evitar:'Qué evitar'})[k]+': '),a[k])),a.propio?btn('Cerrar alerta',intentar(async()=>{await rpc('cerrar',{id:a.id});await consultar();})):null)):[nota('No hay alertas activas de fauna en tu ciudad.')]));}catch(e){if(lista.isConnected)lista.replaceChildren(nota(e.message));}}
    async function fotoReferencia(file){
      if(!file?.size)return '';validarArchivo(file,true);if(!file.type.startsWith('image/'))throw Error('Elegí una imagen.');
      const b=await createImageBitmap(file);try{const c=document.createElement('canvas'),r=Math.min(1,480/Math.max(b.width,b.height));c.width=Math.max(1,Math.round(b.width*r));c.height=Math.max(1,Math.round(b.height*r));const x=c.getContext('2d');x.fillStyle='#fff';x.fillRect(0,0,c.width,c.height);x.drawImage(b,0,0,c.width,c.height);const v=c.toDataURL('image/jpeg',.7);if(v.length>180000)throw Error('Elegí una imagen más simple.');return v;}finally{b.close();}
    }
    const formulario=zona?card(h('h2',{},'Crear alerta local'),form([campo('especie','Animal observado (o desconocido)','','text',true),campo('lugar','Zona pública aproximada, sin domicilio particular','','text',true),texto('detalle','Qué sucede (sin datos personales ni coordenadas exactas)'),texto('caracteristicas','Características visibles'),campo('foto','Foto de referencia (opcional)','','file'),nota('Usá una foto tomada a distancia segura o una imagen de referencia. No te acerques para fotografiar al animal.'),h('p',{class:'suave'},'Las recomendaciones comunitarias no reemplazan las instrucciones de las autoridades.'),texto('consejos','Consejos adicionales (opcional)'),texto('hacer','Qué hacer (opcional)'),texto('evitar','Qué no hacer (opcional)'),h('label',{},h('input',{type:'checkbox',required:true}),'Confirmo que es una observación real y no incluye datos privados.')],async f=>{
      const d=Object.fromEntries(f),foto=await fotoReferencia(d.foto),datos={especie:d.especie,lugar:d.lugar,detalle:d.detalle,caracteristicas:d.caracteristicas,consejos:d.consejos,hacer:d.hacer,evitar:d.evitar,foto};
      try{await rpc2('crear',datos);}catch(e){if(!falta(e))throw e;if(foto)throw Error('La publicación de fotos de fauna necesita activar la nueva migración de Supabase. Podés publicar sin foto por ahora.');const detalle=[d.detalle,...[['Características',d.caracteristicas],['Consejos',d.consejos],['Qué hacer',d.hacer],['Qué no hacer',d.evitar]].filter(([,v])=>v?.trim()).map(([t,v])=>t+': '+v)].join('\n');if(detalle.length>1000)throw Error('Hasta activar la migración, el texto combinado admite 1000 caracteres.');await rpc('crear',{especie:d.especie,lugar:d.lugar,detalle});}
      alert('Alerta publicada en tu ciudad.');render();
    },'Publicar alerta')):card(nota('Completá tu ubicación en Mi perfil.'),h('a',{class:'chip',href:'#persona'},'Mi perfil'));
    formulario.querySelector('form')?.classList.add('mimo-form-vertical');
    if(zona)consultar();else lista.replaceChildren(nota('Sin ciudad registrada.'));
    return pila(h('h1',{},'Alerta por fauna silvestre'),nota(zona?zona.ciudad+' · '+zona.provincia:''),nota('No te acerques ni intentes capturar al animal. Si hay riesgo inmediato, contactá a la autoridad local competente. Esta alerta comunitaria no avisa automáticamente a servicios de emergencia.'),formulario,h('h2',{},'Alertas recientes'),lista);
  }
  function perdidos() {
    if(location.hash==='#perdidos/crear')return fallo?error():pila(editorAviso());
    editAviso=null;
    if(fallo)return error();const items=filtrar([...data.avisos,...demoAvisos],qAviso).filter(a=>tabAviso==='Todos'||a.tipo===tabAviso||a.estado===tabAviso);
    return pila(h('h1',{},'Perdidos y encontrados'),nota('Demostración local. No difunde avisos a otros usuarios. No publiques domicilios particulares.'),h('a',{class:'btn',href:'#perdidos/crear',onclick:()=>{editAviso=null;}},'＋ Crear aviso de mascota perdida o encontrada'),tabs(['Todos','Perdida','Encontrada','Cerrado'],tabAviso,x=>tabAviso=x),buscador(qAviso,x=>qAviso=x),h('div',{class:'grilla'},items.length?items.map(a=>avisoCard(a)):nota('Sin resultados.')));
  }
  function editorRescate() {
    const a=data.rescates.find(x=>x.id===editRescate)||borradorRescate||{};
    return card(h('h2',{},editRescate?'Editar caso':'Registrar caso de rescate'),nota('Formulario de prueba. La identidad del rescatista aún no se verifica.'),form([campo('nombre','Nombre',a.nombre,'text',true),campo('especie','Especie',a.especie,'text',true),campo('zona','Localidad',a.zona,'text',true),texto('detalle','Descripción y requisitos',a.detalle),checks('ayudas',opcionesAyuda,a.ayudas),texto('necesidad','Necesidades concretas de ayuda',a.necesidad),campo('contacto','Contacto autorizado (+54...)',a.contacto,'tel'),campo('foto','Foto pública opcional','','file'),h('label',{},h('input',{type:'checkbox',required:true}),' Confirmo que estos datos pueden mostrarse en el aviso.')],async f=>{
      const d=Object.fromEntries(f),c=limpiar(d.contacto),ayudas=f.getAll('ayudas').filter(x=>opcionesAyuda.includes(x));
      if(!limpiar(d.nombre)||!limpiar(d.especie)||!limpiar(d.zona)||!ayudas.length)throw Error('Completá los datos y elegí una forma de ayuda.');if(c&&!tel(c))throw Error('Número internacional inválido.');
      await guardarConFoto('rescates',{id:a.id||nuevoId(),nombre:limpiar(d.nombre),especie:limpiar(d.especie),zona:limpiar(d.zona),detalle:limpiar(d.detalle,1000),necesidad:limpiar(d.necesidad,1000),contacto:c,ayudas,estado:a.estado||'Activo'},d.foto,a);editRescate=null;borradorRescate=null;render();
    },'Guardar caso'),editRescate||borradorRescate?btn('Cancelar',()=>{editRescate=null;borradorRescate=null;render();}):null);
  }
  function interes(a,tipo) {
    if(data.intereses.some(x=>x.caso===a.id&&x.tipo===tipo)){alert('Ya registraste este interés local.');return;}
    cambiar('intereses',[...data.intereses,{id:nuevoId(),caso:a.id,nombre:a.nombre,tipo,fecha:fechaLocal()}]);alert('Interés registrado localmente. No se envió una solicitud ni se realizó ningún pago.');render();
  }
  function rescateCard(a) {
    return card(h('h3',{},a.nombre),nota(a.demo?'Ejemplo ficticio':`Caso local no verificado · ${a.estado}`),foto(a.fotoId),h('p',{},`${a.especie} · ${a.zona}`),h('p',{},a.detalle),h('p',{},'Necesidades: '+a.necesidad),h('p',{},a.ayudas.join(' · ')),a.estado==='Activo'?fila(...a.ayudas.map(t=>btn('Me interesa: '+t,intentar(()=>interes(a,t))))):null,contacto(a),!a.demo?fila(btn('Editar',()=>{editRescate=a.id;render();}),btn(a.estado==='Activo'?'Finalizar':'Reabrir',intentar(()=>{upsert('rescates',{...a,estado:a.estado==='Activo'?'Finalizado':'Activo'});render();})),btn('Eliminar',eliminar('rescates',a))):null,btn('Denunciar',intentar(()=>denunciar(a,'rescates'))));
  }
  function rescates() {
    if(fallo)return error();const items=filtrar([...data.rescates,...demoRescates],qRescate).filter(a=>tabRescate==='Todas'||a.ayudas.includes(tabRescate));
    return pila(h('h1',{},'Adopción y ayuda'),nota('Prototipo: no procesa dinero, solicitudes reales ni verifica rescatistas.'),tabs(['Todas',...opcionesAyuda],tabRescate,x=>tabRescate=x),buscador(qRescate,x=>qRescate=x),h('div',{class:'grilla'},items.length?items.map(rescateCard):nota('Sin resultados.')),card(h('h2',{},'Mis intereses'),data.intereses.length?data.intereses.map(x=>fila(h('p',{},`${x.nombre} · ${x.tipo}`),btn('Retirar',intentar(()=>{cambiar('intereses',data.intereses.filter(i=>i.id!==x.id));render();})) )):nota('Todavía no registraste intereses.')),editorRescate());
  }
  return {perdidos,rescates,fauna,social:()=>fallo?[]:data.avisos.filter(a=>a.social&&a.estado==='Abierto').map(a=>avisoCard(a,true)),limpiar:()=>{for(const u of urls)URL.revokeObjectURL(u);urls.clear();}};
}
