// v30.1 · Panel de establecimientos y directorio compartido.
import {h} from './seguridad.js?v=15';
import {cuentaActual,esAdmin} from './sesion.js?v=30.1.6-local';
import {cargarMascotas} from './mascotas.js?v=80';
import {reflejarTurnoAgenda} from './agenda-turneros.js?v=80';
import {fachadaVista,normalizarFachada,FACHADA_OPCIONES,FACHADA_MEDIDAS} from './catalogos.js?v=30.1-fachada7';
import {TIPOS,ICONOS,misEstablecimientos,directorio,solicitudes,revisar,solicitar,guardarFila,agenda,franjas,franjasTitular,reservas,fechaTurno,horaTurno,generarFranjas,urlFoto,subirFoto,quitarFoto} from './servicios-v301-api.js?v=30.1-kit1';
const nota=t=>h('p',{class:'v301-nota'},t);
const btn=(t,fn,cls='chip')=>h('button',{type:'button',class:cls,onclick:fn},t);
const link=(t,url,cls='chip')=>h('a',{href:url,class:cls},t);
const card=(...c)=>h('article',{class:'v301-card'},...c);
const fila=(...c)=>h('div',{class:'v301-fila'},...c);
const grid=(...c)=>h('div',{class:'v301-grid'},...c);
const estado=()=>h('p',{class:'v301-estado',role:'status','aria-live':'polite'});
const txt=(name,v='',attrs={})=>h('input',{name,value:v??'',maxlength:100,...attrs});
const campo=(t,c)=>h('label',{class:'v301-campo'},h('span',{},t),c);
const opt=(v,t,selected=false)=>h('option',{value:v,selected},t);
const select=(n,ops,v,attrs={})=>h('select',{name:n,...attrs},...ops.map(([k,t])=>opt(k,t,String(k)===String(v))));
const area=(name,v='')=>h('textarea',{name,rows:3,maxlength:500},v||'');
const check=(n,t,checked=false,v='1')=>h('label',{class:'v301-check'},h('input',{name:n,type:'checkbox',value:v,checked}),h('span',{},t));
const precio=v=>v==null?'Consultar precio':new Intl.NumberFormat('es-AR',{style:'currency',currency:'ARS'}).format(Number(v));
const tipo=t=>TIPOS[t]||t;
const fechaHoy=()=>fechaTurno(new Date());
const norma=v=>String(v||'').normalize('NFD').replace(/[\u0300-\u036f]/g,'').toLowerCase();
const demoUrl=t=>'#turnero-demo-'+t;
const reservaUrl=(t,id='')=>'#turnero-'+t+(id?'/'+id:'');
const page=(t,sub)=>h('section',{class:'v301-pagina mimo-pila'},h('header',{class:'v301-header'},h('h1',{},t),nota(sub)));
function form(t,fn,...c){
 const msg=estado(),submit=h('button',{type:'submit',class:'btn'},t);
 const f=h('form',{class:'v301-form',onsubmit:async e=>{e.preventDefault();if(submit.disabled)return;submit.disabled=true;msg.textContent='Guardando…';try{await fn(new FormData(f),f);msg.textContent='Guardado.';}catch(err){msg.textContent=err.message||'No se pudo completar.';}finally{submit.disabled=false;}}},...c,submit,msg);
 return f;
}
const action=(msg,fn)=>async e=>{const b=e.currentTarget;if(b.disabled)return;b.disabled=true;msg.textContent='Procesando…';try{await fn();msg.textContent='Listo.';}catch(err){msg.textContent=err.message||'No se pudo completar.';}finally{b.disabled=false;}};
function detalles(t,...c){return h('details',{class:'v301-card'},h('summary',{},t),...c);}
function opcionesTipos(existentes=[]){
 return h('fieldset',{class:'v301-tipos'},h('legend',{},'Servicios que querés habilitar'),...Object.entries(TIPOS).filter(([k])=>!existentes.includes(k)).map(([k,t])=>check('tipos',ICONOS[k]+' '+t,false,k)));
}
function datosEst(e={},registro=false){
 return [campo('Nombre comercial o profesional',txt('nombre',e.nombre,{required:true,minlength:2})),campo('Ciudad / localidad',txt('ciudad',e.ciudad,{required:true,minlength:2})),campo('Dirección comercial (opcional)',txt('direccion',e.direccion,{maxlength:180})),campo('Teléfono o WhatsApp comercial',txt('contacto',e.contacto)),campo('Presentación pública',area('descripcion',e.descripcion)),registro?opcionesTipos():null,nota('Solo datos destinados a la ficha pública. No cargues tu DNI, domicilio privado ni documentación sensible acá.')];
}
function extraerEst(d){return Object.fromEntries(['nombre','ciudad','direccion','contacto','descripcion'].map(k=>[k,String(d.get(k)||'').trim()]));}
function editorFachada(e,uid,recargar){
 const f=normalizarFachada(e.fachada,e.color),preview=h('div',{class:'paseo-comercial v301-preview'}),foto=h('input',{name:'logo',type:'file',accept:'image/jpeg,image/png,image/webp'});
 const campos=Object.fromEntries(Object.entries(FACHADA_OPCIONES).map(([k,ops])=>[k,select(k,ops,f[k])]));
 const textoCartel=txt('textoCartel',f.textoCartel,{maxlength:60,placeholder:e.nombre});
 const tonos={colorCartel:'#ff922e',colorToldo:'#ff922e',colorSecundario:'#fce2be',colorTexto:'#402b20',colorVidriera:'#ff922e',colorPuerta:'#ff922e',colorAccesorios:'#ff922e'};
 const coloresPersonalizados={},usarColor={};
 for(const [k,v] of Object.entries(tonos)){coloresPersonalizados[k]=h('input',{type:'color',name:k,value:f[k]||v});usarColor[k]=h('input',{type:'checkbox',checked:!!f[k]});coloresPersonalizados[k].disabled=!usarColor[k].checked;usarColor[k].addEventListener('change',()=>{coloresPersonalizados[k].disabled=!usarColor[k].checked;pintar();});coloresPersonalizados[k].addEventListener('input',pintar);}
 const colorCampo=(k,t)=>h('div',{class:'v301-color-campo'},campo(t,coloresPersonalizados[k]),h('label',{class:'v301-check'},usarColor[k],'Personalizar'));
 let logoPreview='',revisionFoto=0;
 foto.addEventListener('change',()=>{const n=++revisionFoto,file=foto.files?.[0];logoPreview='';if(file&&['image/jpeg','image/png','image/webp'].includes(file.type)&&file.size<=10000000){const reader=new FileReader();reader.onload=()=>{if(n===revisionFoto){logoPreview=String(reader.result);pintar();}};reader.readAsDataURL(file);}pintar();});
 const medidas={},controlesMedidas={};
 for(const [k,c] of Object.entries(FACHADA_MEDIDAS)){
  const el=h('input',{type:'range',name:k,min:c.min,max:c.max,step:c.paso,value:f[k]});
  const indicador=h('span',{class:'v301-medida-valor'},f[k]+c.unidad);
  medidas[k]=el;controlesMedidas[k]=h('div',{class:'v301-medida'},el,indicador);
  el.addEventListener('input',()=>{indicador.textContent=el.value+c.unidad;pintar();});
 }
 const apertura=h('input',{type:'checkbox',name:'abierto',checked:f.abierto});
 const quitar=h('input',{type:'checkbox',name:'sinlogo'});
 const luz=select('vistaLuz',[['auto','Según el tema de la app'],['dia','Día'],['noche','Noche']],'auto');
 const productos=e.ofertas.filter(p=>p.tipo==='comercio'&&p.visible);
 function valores(){return normalizarFachada({...Object.fromEntries(Object.entries(campos).map(([k,v])=>[k,v.value])),...Object.fromEntries(Object.entries(medidas).map(([k,v])=>[k,Number(v.value)])),textoCartel:textoCartel.value,...Object.fromEntries(Object.entries(coloresPersonalizados).map(([k,el])=>[k,usarColor[k].checked?el.value:''])),abierto:apertura.checked,logo:quitar.checked?'':f.logo});}
 function pintar(){preview.replaceChildren(fachadaVista({...e,fachada:valores(),productos},null,luz.value,quitar.checked?'':logoPreview));}
 textoCartel.addEventListener('input',pintar);
 [...Object.values(campos),apertura,quitar,luz].forEach(el=>el.addEventListener('change',pintar));
 const bloque=(titulo,...c)=>h('fieldset',{class:'v301-fachada-grupo'},h('legend',{},titulo),...c);
 const editor=form('Guardar fachada',async d=>{
  const siguiente=valores();let nueva='';
  try{const file=foto.files?.[0];if(file&&!quitar.checked){nueva=await subirFoto(file,uid,'logos');siguiente.logo=nueva;}
   await guardarFila('est',{fachada:{...(e.fachada||{}),...siguiente}},e.id);
  }catch(err){if(nueva)await quitarFoto(nueva,uid).catch(()=>{});throw err;}
  if(f.logo&&f.logo!==siguiente.logo)await quitarFoto(f.logo,uid).catch(()=>{});await recargar();
 },h('div',{class:'v301-fachada-preview'},h('h3',{},'Vista previa de tu local'),campo('Iluminación de la vista previa',luz),preview,nota('La iluminación de prueba no se guarda. El paseo usa el tema de cada visitante.')),
 bloque('Estilo general',campo('Biblioteca gráfica',campos.estilo),nota('Mimos naranja y crema usa exactamente las nuevas ilustraciones separadas. Podés cambiar colores sin modificar los originales. Las otras bibliotecas se mantienen como alternativas.'),campo('Color de fachada',campos.color),colorCampo('colorSecundario','Color secundario')),
 bloque('Cartel',campo('Diseño del cartel',campos.cartel),campo('Texto (vacío = nombre comercial)',textoCartel),campo('Tipografía',campos.fuente),colorCampo('colorCartel','Color del cartel'),colorCampo('colorTexto','Color del texto'),campo('Material del cartel',campos.materialCartel),campo('Ancho del cartel',controlesMedidas.anchoCartel),campo('Alto del cartel',controlesMedidas.altoCartel),campo('Logotipo (JPG, PNG o WebP)',foto),nota('Usá solamente el logo comercial. La foto se ajusta proporcionalmente, sin estirarse. La vista previa aparece al elegirla.'),h('label',{class:'v301-check'},quitar,'Quitar logotipo (también el seleccionado)')),
 bloque('Marquesina',campo('Diseño de marquesina',campos.toldo),colorCampo('colorToldo','Color de marquesina'),campo('Material de marquesina',campos.materialToldo),campo('Largo horizontal de marquesina',controlesMedidas.largoToldo),campo('Alto o caída de marquesina',controlesMedidas.altoToldo),nota('Al 100% el ancho ocupa todo el local. El alto se ajusta por separado.')),
 bloque('Vidrieras, puertas y accesorios',campo('Vidriera',campos.vidriera),campo('Marquesina de vidriera (opcional)',campos.vidrieraToldo),colorCampo('colorVidriera','Color de vidriera'),campo('Puerta',campos.puerta),campo('Marquesina de puerta (opcional)',campos.puertaToldo),colorCampo('colorPuerta','Color de puerta'),campo('Molduras',campos.marco),campo('Item de vidriera',campos.item),campo('Item adicional',campos.item2),campo('Decoración exterior principal',campos.decoracion),campo('Decoración exterior adicional',campos.decoracion2),nota('Las decoraciones se colocan en la vereda; los ítems se muestran dentro de la vidriera.'),colorCampo('colorAccesorios','Color de accesorios')),
 bloque('Fachada y apertura',campo('Material de pared',campos.materialPared),h('label',{class:'v301-check'},apertura,'Local abierto'),nota('En modo nocturno las vidrieras y la puerta se iluminan si el local está abierto. Si está cerrado, permanecen apagadas.')),
 btn('Restablecer diseño',()=>{const base=normalizarFachada({});for(const [k,el] of Object.entries(campos))el.value=base[k];textoCartel.value='';for(const [k,el] of Object.entries(usarColor)){el.checked=false;coloresPersonalizados[k].disabled=true;}for(const [k,el] of Object.entries(medidas)){el.value=base[k];el.dispatchEvent(new Event('input'));}pintar();})
 );
 editor.classList.add('v301-editor-fachada');
 const panelVista=editor.querySelector('.v301-fachada-preview');
 const groups=[...editor.querySelectorAll(':scope > .v301-fachada-grupo')];
 const reset=editor.querySelector(':scope > button[type=button]');
 const submit=editor.querySelector(':scope > button[type=submit]');
 const message=editor.querySelector(':scope > .v301-estado');
 const panelScroll=h('div',{class:'v301-fachada-scroll'},...groups,reset);
 const nav=h('div',{class:'v301-fachada-tabs',role:'group','aria-label':'Partes de la tienda'});
 const names=['Estilo','Cartel','Marquesina','Aberturas','Pared'];
 const tabs=groups.map((g,i)=>h('button',{type:'button',class:'chip','aria-pressed':String(i===0),onclick:()=>elegirGrupo(i)},names[i]||g.querySelector('legend')?.textContent||'Opciones'));
 nav.append(...tabs);
 function elegirGrupo(i){groups.forEach((g,j)=>{g.hidden=j!==i;tabs[j].setAttribute('aria-pressed',String(i===j));});panelScroll.scrollTop=0;}
 const herramientas=h('div',{class:'v301-fachada-herramientas'},nav,panelScroll);
 const workspace=h('div',{class:'v301-fachada-workspace'},panelVista,herramientas);
 const pie=h('div',{class:'v301-fachada-pie'},submit,message);
 editor.replaceChildren(workspace,pie);elegirGrupo(0);
 pintar();return editor;
}
function editorOferta(e,t,o,uid,recargar){
 const prod=t==='comercio',file=prod?h('input',{type:'file',name:'foto',accept:'image/jpeg,image/png,image/webp'}):null;
 return form(o?'Guardar cambios':prod?'Agregar producto':'Crear servicio',async d=>{
  const valor=d.get('precio'),st=d.get('stock');
  const datos={nombre:String(d.get('nombre')).trim(),descripcion:String(d.get('descripcion')||'').trim(),precio:valor==null||valor===''?null:Number(valor),visible:d.has('visible'),destacado:prod&&d.has('destacado'),categoria:prod?String(d.get('categoria')):'servicios',stock:prod&&st!==''&&st!=null?Number(st):null,duracion:prod?30:Number(d.get('duracion')),cupo:t==='paseador'?Number(d.get('cupo')):1,foto:o?.foto||''};
  let nueva='';
  try{if(prod&&file.files?.[0]){nueva=await subirFoto(file.files[0],uid,'productos');datos.foto=nueva;}
   if(prod&&d.has('quitarfoto')&&!nueva)datos.foto='';
   await guardarFila('oferta',o?datos:{...datos,establecimiento:e.id,tipo:t},o?.id);
  }catch(err){if(nueva)await quitarFoto(nueva,uid).catch(()=>{});throw err;}
  if(o?.foto&&o.foto!==datos.foto)await quitarFoto(o.foto,uid).catch(()=>{});
  await recargar();
 },campo(prod?'Nombre del producto':'Nombre del servicio',txt('nombre',o?.nombre,{required:true,minlength:2})),campo('Descripción',area('descripcion',o?.descripcion)),campo('Precio en pesos (opcional)',txt('precio',o?.precio,{type:'number',min:0,step:'.01'})),
 prod?campo('Categoría',select('categoria',[['alimentos','Alimentos'],['accesorios','Accesorios'],['higiene','Higiene'],['salud','Salud'],['otros','Otros']],o?.categoria||'otros')):campo('Duración en minutos',select('duracion',[15,30,45,60,90,120,180].map(n=>[n,n+' min']),o?.duracion||30)),
 prod?campo('Stock (opcional)',txt('stock',o?.stock,{type:'number',min:0,step:1})):t==='paseador'?campo('Cupo por paseo',select('cupo',[1,2,3,4,5,6].map(n=>[n,n===1?'Individual':n+' perros']),o?.cupo||1)):null,
 prod&&o?.foto?h('img',{class:'v301-foto',src:urlFoto(o.foto),alt:'Foto del producto'}):null,
 prod?campo('Fotografía del producto',file):null,prod?nota('La foto se comprime a 640 px y hasta 350 KB. Será pública por enlace.'):null,prod&&o?.foto?check('quitarfoto','Quitar foto'):null,prod?check('destacado','Mostrar en vidriera (hasta 3)',o?.destacado):null,check('visible','Visible cuando se apruebe el servicio',o?.visible!==false));
}
function crearDisponibilidad(e,t,recargar){
 const ops=e.ofertas.filter(o=>o.tipo===t&&o.visible);
 if(!ops.length)return nota('Creá primero un servicio visible para configurar los horarios.');
 const selector=select('oferta',ops.map(o=>[o.id,o.nombre]),ops[0].id);
 return form('Publicar horarios',async d=>{
  const o=ops.find(x=>x.id===d.get('oferta'));if(!o)throw Error('Elegí un servicio.');
  const fecha=String(d.get('fecha')),desde=String(d.get('desde')),hasta=String(d.get('hasta')),repite=Number(d.get('repite')||1);
  let total=0,horas=[];
  for(let i=0;i<repite;i++){const dt=new Date(fecha+'T12:00:00Z');dt.setUTCDate(dt.getUTCDate()+7*i);horas.push(...generarFranjas(dt.toISOString().slice(0,10),desde,hasta,o.duracion));}
  if(!horas.length)throw Error('No quedan horarios futuros en esa franja.');
  for(let i=0;i<horas.length;i+=96){const res=await agenda('publicar',{oferta:o.id,horas:horas.slice(i,i+96)});total+=res.creados;}
  alert('Horarios publicados: '+total+'. Se omitieron los que se superponen con otra agenda tuya.');await recargar();
 },campo('Servicio',selector),campo('Fecha',txt('fecha',fechaHoy(),{type:'date',required:true,min:fechaHoy()})),grid(campo('Desde',txt('desde','09:00',{type:'time',required:true})),campo('Hasta',txt('hasta','13:00',{type:'time',required:true}))),campo('Repetir este día durante',select('repite',[[1,'Una semana'],[2,'2 semanas'],[4,'4 semanas'],[8,'8 semanas']],1)),nota('Zona horaria Argentina. Publicá cada jornada de trabajo. Los turnos duran lo indicado en el servicio y las franjas superpuestas del mismo titular se omiten.'));
}
function agendaProfesional(e,uid,recargar){
 const body=h('div',{class:'v301-lista'},nota('Consultando agenda…')),msg=estado();
 async function cargar(){
  try{const [fs,rs]=await Promise.all([franjasTitular(e.id),reservas(uid,true)]);if(!body.isConnected)return;
   const rr=rs.filter(r=>r.franjaDatos?.establecimiento===e.id);
   const nombre=f=>e.ofertas.find(o=>o.id===f.oferta)?.nombre||tipo(f.tipo);
   body.replaceChildren(h('h3',{},'Solicitudes y reservas'),...(rr.length?rr.map(x=>{const f=x.franjaDatos,pend=x.estado==='pendiente',conf=x.estado==='confirmado',fut=Date.parse(f.inicio)>Date.now(),cambiar=s=>action(msg,async()=>{await agenda('estado',{id:x.id,estado:s});await cargar();});return card(h('strong',{},x.mascota_nombre+' · '+nombre(f)),nota(fechaTurno(f.inicio)+' · '+horaTurno(f.inicio)+' · '+x.estado),fila(pend&&fut?btn('Confirmar',cambiar('confirmado'),'btn'):null,pend&&fut?btn('Rechazar',cambiar('rechazado')):null,conf&&fut?btn('Cancelar',cambiar('cancelado')):null,conf&&!fut?btn('Marcar completado',cambiar('completado')):null));}):[nota('Todavía no hay solicitudes.')]),h('h3',{},'Horarios publicados'),...(fs.filter(f=>f.activa).length?fs.filter(f=>f.activa).map(f=>card(h('strong',{},fechaTurno(f.inicio)+' · '+horaTurno(f.inicio)),nota(nombre(f)+' · '+f.ocupados+'/'+f.cupo+' plazas'),!f.ocupados&&Date.parse(f.inicio)>Date.now()?btn('Bloquear',action(msg,async()=>{await agenda('bloquear',{franja:f.id});await cargar();})):null)):[nota('Todavía no publicaste horarios.')]));
  }catch(err){if(body.isConnected)body.replaceChildren(nota(err.message));}
 }
 Promise.resolve().then(cargar);return h('div',{class:'v301-lista'},btn('Actualizar agenda',cargar),msg,body);
}
function serviciosDe(e,uid,recargar){
 const tipos=e.habilitaciones.map(x=>x.tipo);
 return h('div',{class:'v301-lista'},h('h2',{},'Mis servicios'),...(e.habilitaciones.length?e.habilitaciones.map(hab=>{
  const t=hab.tipo,prods=e.ofertas.filter(x=>x.tipo===t);
  return card(fila(h('h3',{},ICONOS[t]+' '+tipo(t)),h('span',{class:'v301-badge','data-estado':hab.estado},hab.estado)),
    hab.estado!=='aprobado'?nota('Podés preparar el perfil y las ofertas. La publicación y las reservas necesitan aprobación.'):null,
    t==='veterinaria'?link('Registro y matrícula veterinaria','./invitaciones.html'):null,
    t==='comercio'?detalles('Diseñar mi local',editorFachada(e,uid,recargar)):null,
    detalles(t==='comercio'?'Productos y vidriera':'Mis servicios y tarifas',...prods.map(o=>detalles(o.nombre+' · '+precio(o.precio)+(o.visible?'':' · Oculto'),editorOferta(e,t,o,uid,recargar))),editorOferta(e,t,null,uid,recargar)),
    t!=='comercio'&&hab.estado==='aprobado'?detalles('Configurar turnero',crearDisponibilidad(e,t,recargar)):null);
 }):[nota('Todavía no solicitaste servicios.')]),Object.keys(TIPOS).some(t=>!tipos.includes(t))?detalles('Agregar servicio',form('Solicitar habilitación',async d=>{const ks=d.getAll('tipos');if(!ks.length)throw Error('Seleccioná al menos un servicio.');await solicitar(e.id,ks);await recargar();},opcionesTipos(tipos))):null,
 e.habilitaciones.some(x=>x.tipo!=='comercio')?detalles('Agenda general del establecimiento',agendaProfesional(e,uid,recargar)):null);
}
export function miEstablecimiento(){
 const root=page('Mis perfiles especiales','Una cuenta, varios servicios y establecimientos. Solicitá los permisos que necesites.'),body=h('div',{class:'v301-lista'},nota('Consultando perfiles…'));root.append(body);
 const uid=cuentaActual()?.id;let elegido=null;
 async function cargar(){try{
  if(!uid)throw Error('Iniciá sesión.');
  const es=await misEstablecimientos(uid);if(!body.isConnected)return;
  if(!es.some(e=>e.id===elegido))elegido=es[0]?.id||null;
  const crear=form('Crear establecimiento y enviar solicitud',async d=>{const ks=d.getAll('tipos');if(!ks.length)throw Error('Seleccioná al menos un servicio.');const e=await guardarFila('est',extraerEst(d));elegido=e.id;try{await solicitar(e.id,ks);}catch(err){await cargar();throw Error('El establecimiento se guardó. Volvé a solicitar los servicios: '+err.message);}await cargar();},...datosEst({},true));
  const e=es.find(x=>x.id===elegido);
  body.replaceChildren(es.length?campo('Establecimiento',select('establecimiento',es.map(x=>[x.id,x.nombre]),elegido,{onchange:ev=>{elegido=ev.target.value;cargar();}})):null,
    e?detalles('Datos del establecimiento',form('Guardar datos',async d=>{await guardarFila('est',extraerEst(d),e.id);await cargar();},...datosEst(e))):null,
    e?serviciosDe(e,uid,cargar):null,
    es.length?detalles('Crear otro establecimiento',crear):card(h('h2',{},'Registrá tu primer establecimiento'),crear),
    detalles('Vista previa de un comercio (ejemplo)',h('div',{class:'paseo-comercial v301-preview'},fachadaVista({nombre:'Mi tienda Mimos',ciudad:'Demostración privada',fachada:{cartel:'madera',toldo:'crema',color:'salvia'},productos:[{nombre:'Alimento'},{nombre:'Correa'},{nombre:'Cama'}]})),nota('Ejemplo visual. No se publica ni genera ventas.')),
    link('Volver al directorio','#profesionales'));
 }catch(err){if(body.isConnected)body.replaceChildren(nota(err.message),btn('Reintentar',cargar));}}
 Promise.resolve().then(cargar);return root;
}
export function revisionServicios(){
 const root=page('Solicitudes de perfiles especiales','Aprobación independiente de cada servicio. Revisá la identidad y los requisitos antes de publicar.'),body=h('div',{class:'v301-lista'},nota('Consultando solicitudes…')),msg=estado();root.append(link('Administración','#admin'),msg,body);
 if(!esAdmin()){body.replaceChildren(nota('Acceso restringido.'));return root;}
 async function cargar(){try{const hs=await solicitudes();if(!body.isConnected)return;body.replaceChildren(...(hs.length?hs.map(x=>{
  const cambiar=s=>action(msg,async()=>{if(!confirm('¿Confirmás cambiar '+tipo(x.tipo)+' a '+s+'?'))return;await revisar(x,s);await cargar();});
  return card(fila(h('h3',{},x.local?.nombre||'Establecimiento'),h('span',{class:'v301-badge','data-estado':x.estado},x.estado)),nota(tipo(x.tipo)+' · '+(x.local?.ciudad||'')),nota(x.local?.direccion||''),nota(x.local?.contacto||''),nota(x.local?.descripcion||''),x.tipo==='veterinaria'?nota('Requiere matrícula verificada en Gestión profesional. El servidor lo comprueba.'):null,fila(x.estado!=='aprobado'?btn('Aprobar',cambiar('aprobado'),'btn'):null,x.estado==='pendiente'?btn('Rechazar',cambiar('rechazado')):null,x.estado==='aprobado'?btn('Suspender',cambiar('suspendido')):null));}):[nota('No hay solicitudes todavía.')]));}catch(err){body.replaceChildren(nota(err.message),btn('Reintentar',cargar));}}
 Promise.resolve().then(cargar);return root;
}
export function directorioServicios(){
 const root=page('Profesionales y servicios','Encontrá establecimientos y prestadores por rubro y localidad.'),body=h('div',{class:'v301-lista'},nota('Consultando directorio…'));
 let xs=[],cat='',q='';
 const buscar=txt('buscar','',{type:'search',placeholder:'Nombre, localidad o servicio','aria-label':'Buscar profesionales',oninput:e=>{q=e.target.value;pintar();}});
 const cats=h('div',{class:'v301-categorias'},...[['','Todos'],...Object.entries(TIPOS)].map(([k,t])=>btn((ICONOS[k]||'⌕')+' '+t,e=>{cat=k;[...cats.children].forEach((b,i)=>b.setAttribute('aria-pressed',String(i===Object.keys(TIPOS).indexOf(k)+1)));pintar();})));
 function pintar(){const filtradas=xs.filter(e=>(!cat||e.servicios.includes(cat))&&norma([e.nombre,e.ciudad,e.descripcion,...e.ofertas.map(x=>x.nombre)].join(' ')).includes(norma(q)));
  body.replaceChildren(...(filtradas.length?filtradas.map(e=>card(fila(e.fachada?.logo&&urlFoto(e.fachada.logo)?h('img',{class:'v301-avatar',src:urlFoto(e.fachada.logo),alt:''}):h('span',{class:'v301-avatar'},e.nombre.slice(0,1)),h('div',{},h('h3',{},e.nombre),nota(e.ciudad))),h('div',{class:'v301-fila'},...e.servicios.map(t=>h('span',{class:'v301-badge'},ICONOS[t]+' '+tipo(t)))),nota(e.descripcion||''),detalles('Ver ficha',nota(e.direccion||'Sin dirección publicada'),nota(e.contacto?'Contacto: '+e.contacto:'Sin contacto publicado'),...e.ofertas.filter(o=>o.tipo!=='comercio').map(o=>nota(o.nombre+' · '+precio(o.precio))),fila(...e.servicios.map(t=>t==='comercio'?link('Ver catálogos','#catalogo'):link('Reservar '+tipo(t),reservaUrl(t,e.id),'btn')))),fila(...e.servicios.filter(t=>t!=='comercio').map(t=>link('Turnos de '+tipo(t),reservaUrl(t,e.id)))))):[nota('No hay establecimientos aprobados para estos filtros.')]));}
 root.append(link('Solicitar perfil especial','#mi-establecimiento','btn'),buscar,cats,body,link('Directorio veterinario anterior y perfiles existentes','#profesionales-veterinarios'),nota('Los perfiles nuevos solo aparecen después de aprobar cada servicio. El registro veterinario anterior se conserva.'));
 directorio().then(e=>{if(root.isConnected){xs=e;pintar();}}).catch(err=>{if(body.isConnected)body.replaceChildren(nota(err.message));});return root;
}
export function turneroDirecto(t){
 const root=page('Reservar · '+tipo(t),'Elegí un establecimiento, servicio, mascota, fecha y horario.'),cont=h('div',{class:'v301-lista'},nota('Consultando establecimientos…'));
 root.append(link('← Todos los turnos','#turnos'),cont);
 if(['veterinaria','peluqueria','paseador'].includes(t))root.append(detalles('Turnero de demostración',nota('Prueba privada del sistema anterior. No es una reserva real.'),link('Probar turnero',demoUrl(t),'btn')));
 let revision=0;
 directorio(t).then(es=>{
  if(!cont.isConnected)return;
  const pre=location.hash.split('/')[1],local=select('establecimiento',[['','Elegí '+tipo(t).toLowerCase()],...es.map(e=>[e.id,e.nombre+' · '+e.ciudad])],es.some(e=>e.id===pre)?pre:''),serv=select('servicio',[['','Elegí un servicio']],'');
  const pets=cargarMascotas(),mascota=select('mascota',[['','Elegí una mascota'],...pets.map(m=>[m.id,m.nombre])],'');
  const calendario=h('div',{class:'v301-lista'}),msg=estado();
  const ficha=h('div',{},nota('Seleccioná un establecimiento para empezar.'));
  function cambiarLocal(){const e=es.find(x=>x.id===local.value);serv.replaceChildren(opt('','Elegí un servicio'),...(e?.ofertas||[]).filter(o=>o.tipo===t&&o.visible).map(o=>opt(o.id,o.nombre+' · '+precio(o.precio))));ficha.replaceChildren(e?nota([e.direccion,e.contacto].filter(Boolean).join(' · ')):nota('Seleccioná un establecimiento.'));cargarHoras();}
  async function cargarHoras(){
   const g=++revision,e=es.find(x=>x.id===local.value),o=e?.ofertas.find(x=>x.id===serv.value);calendario.replaceChildren(nota(o?'Consultando disponibilidad…':'Seleccioná un servicio.'));
   if(!o)return;
   try{const horas=(await franjas(o.id)).filter(f=>f.ocupados<f.cupo);if(g!==revision||!root.isConnected)return;
    if(!horas.length){calendario.replaceChildren(nota('Este servicio no tiene horarios disponibles.'));return;}
    const dias=[...new Set(horas.map(f=>fechaTurno(f.inicio)))],dia=select('dia',dias.map(d=>[d,d.split('-').reverse().join('/')]),dias[0]),lista=h('div',{class:'v301-horas'}),resumen=h('div',{});let elegido=null;
    const enviar=btn('Solicitar turno',action(msg,async()=>{if(!elegido||!mascota.value)throw Error('Elegí mascota y horario.');const pet=pets.find(x=>x.id===mascota.value);if(!pet)throw Error('Elegí una mascota de tu cuenta.');const f=elegido;
      const res=await agenda('reservar',{franja:f.id,mascota:pet.id});
      try{await reflejarTurnoAgenda({id:res.id,tipo:t,mascotaId:pet.id,mascotaNombre:pet.nombre,servicio:o.nombre,fecha:fechaTurno(f.inicio),hora:horaTurno(f.inicio),estado:res.estado,demo:false,lugar:e.nombre});}catch(err){msg.textContent='Reserva guardada; agenda privada pendiente: '+err.message;}
      calendario.replaceChildren(card(h('h3',{},'Solicitud enviada'),nota('El prestador deberá confirmarla. Revisá Mis turnos.'),link('Ver mis turnos','#turnos','btn')));window.dispatchEvent(new Event('mimo-turnos-cambio'));
    }),'btn');enviar.disabled=true;
    function dibujar(){elegido=null;enviar.disabled=true;resumen.replaceChildren();lista.replaceChildren(...horas.filter(f=>fechaTurno(f.inicio)===dia.value).map(f=>btn(horaTurno(f.inicio)+(f.cupo>1?' · '+(f.cupo-f.ocupados)+' cupos':''),ev=>{elegido=f;[...lista.children].forEach(b=>b.setAttribute('aria-pressed','false'));ev.currentTarget.setAttribute('aria-pressed','true');resumen.replaceChildren(nota(e.nombre+' · '+o.nombre+' · '+fechaTurno(f.inicio)+' '+horaTurno(f.inicio)));enviar.disabled=false;},'chip')));}
    dia.addEventListener('change',dibujar);dibujar();
    calendario.replaceChildren(campo('Fecha',dia),h('h3',{},'Horarios disponibles'),lista,resumen,enviar);
   }catch(err){if(g===revision)calendario.replaceChildren(nota(err.message));}
  }
  local.addEventListener('change',cambiarLocal);serv.addEventListener('change',cargarHoras);
  cont.replaceChildren(card(campo(t==='paseador'?'Paseador':t==='veterinaria'?'Veterinaria / consultorio':'Establecimiento',local),ficha,campo('Mascota',mascota),!pets.length?link('Registrar mascota','#agregar-mascota'):null,campo('Servicio',serv),calendario,msg),!es.length?nota('Todavía no hay prestadores aprobados en esta categoría. Usá la demostración mientras configuramos los perfiles.'):null);
  cambiarLocal();
 }).catch(err=>{if(cont.isConnected)cont.replaceChildren(nota(err.message));});return root;
}
