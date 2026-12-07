import {h} from './seguridad.js?v=15';
import {sb,resultado,REDIRECT_URL} from './supabase.js?v=11';
import {PAISES} from './ubicacion.js?v=32';
import {descargarFicha} from './veterinarios-pdf.js?v=46';
import {panelTurnos} from './turnos.js?v=56';
import {panelVeterinarioGuiado,avatarVeterinarioCodigo} from './veterinarios-registro.js?v=6';
export const vetRpc=(accion,datos={})=>resultado(sb.rpc(['mi','aceptar','guardar','enviar','publico','revisar_estado'].includes(accion)?'mimo_vet_registro_v1':'mimo_vet_v1',{accion,datos}));
export const guardRpc=(accion,datos={})=>resultado(sb.rpc('mimo_vet_guardias_v1',{accion,datos}));
export const huellaInvitacion=async token=>{
 if(!/^[0-9a-f]{64}$/.test(token))throw Error('Invitación inválida');
 return Array.from(new Uint8Array(await crypto.subtle.digest('SHA-256',new TextEncoder().encode(token))),x=>x.toString(16).padStart(2,'0')).join('');
};
const nota=t=>h('p',{class:'suave'},t),card=(...xs)=>h('article',{class:'especial-card vet-card'},...xs),fila=(...xs)=>h('div',{class:'fila vet-fila'},...xs);
const estado=()=>h('p',{class:'suave',role:'status','aria-live':'polite'});
const text=(d,k)=>String(d?.[k]||'');
function btn(t,fn,msg,cls='chip'){return h('button',{type:'button',class:cls,onclick:async e=>{const b=e.currentTarget;if(b.disabled)return;b.disabled=true;try{if(msg)msg.textContent='';await fn();}catch(err){if(msg)msg.textContent=err.message;else alert(err.message);}finally{b.disabled=false;}}},t);}
const lab=(t,n,el,req=false)=>h('label',{class:'mimo-campo'},t+(req?' *':''),el);
function campo(d,k,t,opt={}){
 const {req=false,opciones,area=false,...attrs}=opt,v=text(d,k);
 const el=opciones?h('select',{name:k},h('option',{value:'',selected:!v},'Elegir…'),...opciones.map(x=>{const [value,nombre]=Array.isArray(x)?x:[x,x];return h('option',{value,selected:v===value},nombre);})):area?h('textarea',{name:k,rows:3,maxlength:1200,...attrs},v):h('input',{name:k,value:v,maxlength:1200,...attrs});
 if(req)el.dataset.obligatorio='true';return lab(t,k,el,req);
}
const paises=PAISES.map(x=>[x.codigo,x.nombre]);
const siNo=[['si','Sí'],['no','No']];
const fotoValida=v=>typeof v==='string'&&v.length<=180000&&/^data:image\/jpeg;base64,[A-Za-z0-9+/]+={0,2}$/.test(v);
async function fotoReducida(f){
 if(!['image/jpeg','image/png','image/webp','image/avif'].includes(f.type)||f.size>12*1024*1024)throw Error('Elegí JPG, PNG, WebP o AVIF de hasta 12 MB');
 const b=await createImageBitmap(f);try{for(const max of [640,480,320]){const c=document.createElement('canvas'),r=Math.min(1,max/Math.max(b.width,b.height));c.width=Math.max(1,Math.round(b.width*r));c.height=Math.max(1,Math.round(b.height*r));const ctx=c.getContext('2d');ctx.fillStyle='#fff';ctx.fillRect(0,0,c.width,c.height);ctx.drawImage(b,0,0,c.width,c.height);for(const q of [.78,.55,.35]){const s=c.toDataURL('image/jpeg',q);if(s.length<=100000)return s;}}throw Error('No se pudo comprimir la imagen');}finally{b.close();}
}
function fotoCampo(d,k,t){return h('div',{class:'vet-foto'},fotoValida(d[k])?h('img',{src:d[k],alt:t,loading:'lazy'}):null,lab(t,k,h('input',{type:'file',name:k,accept:'image/jpeg,image/png,image/webp,image/avif'})),h('label',{},h('input',{type:'checkbox',name:'quitar_'+k}),'Quitar imagen'));}
async function recoger(form,d){
 const next={...d};for(const [k,v] of new FormData(form)){if(k.startsWith('quitar_'))continue;if(typeof v==='string')next[k]=v.trim();else if(v.size)next[k]=await fotoReducida(v);}
 for(const k of ['foto','logo','trabajo1','trabajo2'])if(form.elements['quitar_'+k]?.checked&&!form.elements[k]?.files?.length)next[k]='';
 return next;
}
const personales=d=>[
 campo(d,'nombre','Nombre',{req:true,maxlength:100}),campo(d,'apellido','Apellido',{req:true,maxlength:100}),
 campo(d,'telefono','Teléfono de contacto privado',{req:true,type:'tel',maxlength:30}),campo(d,'telefono2','Segundo teléfono',{type:'tel',maxlength:30}),
 campo(d,'contacto','Información adicional de contacto',{area:true}),campo(d,'pais','País de residencia',{req:true,opciones:paises}),campo(d,'provincia','Provincia',{req:true,maxlength:100}),campo(d,'localidad','Localidad',{req:true,maxlength:100}),fotoCampo(d,'foto','Foto privada de perfil (opcional)')];
const profesionales=d=>[
 campo(d,'nombre','Nombre profesional visible',{req:true,maxlength:100}),campo(d,'matricula','Número de matrícula',{req:true,maxlength:80}),campo(d,'jurisdiccion','Jurisdicción de matrícula',{req:true,maxlength:80}),campo(d,'entidad','Colegio o entidad emisora',{req:true,maxlength:95}),
 campo(d,'pais','País donde ejerce',{req:true,opciones:paises}),campo(d,'provincia','Provincia donde ejerce',{req:true,maxlength:100}),campo(d,'localidad','Localidad donde ejerce',{req:true,maxlength:100}),campo(d,'especies','Especies atendidas',{req:true,maxlength:300}),campo(d,'atencion','Tipo de atención',{req:true,opciones:['Consultorio','Domicilio','Ambas']}),campo(d,'cobertura','Zona de cobertura (obligatoria si atiende a domicilio)',{maxlength:300}),
 campo(d,'telefono','Teléfono profesional público',{type:'tel',maxlength:30}),campo(d,'whatsapp','WhatsApp profesional público (código de país y número)',{type:'tel',maxlength:16}),nota('Indicá al menos uno de los dos contactos profesionales.'),
 campo(d,'servicios','Servicios profesionales',{req:true,area:true}),campo(d,'modalidad','Modalidad de atención',{req:true,opciones:['Turnos programados','Consulta previa','Ambas']}),
 campo(d,'especialidades','Especialidades',{maxlength:300}),campo(d,'titulos','Títulos y capacitaciones',{area:true}),campo(d,'experiencia','Años de experiencia',{type:'number',min:0,max:100}),campo(d,'descripcion','Descripción profesional',{area:true}),campo(d,'horarios','Horarios habituales'),campo(d,'redes','Redes sociales'),campo(d,'web','Sitio web',{type:'url'}),fotoCampo(d,'foto','Foto profesional autorizada para publicar')];
const clinicos=d=>[campo(d,'nombre','Nombre comercial'),campo(d,'direccion','Dirección del establecimiento'),campo(d,'pais','País',{opciones:paises}),campo(d,'provincia','Provincia'),campo(d,'localidad','Localidad'),campo(d,'lat','Latitud del establecimiento',{type:'number',step:'any',min:-90,max:90}),campo(d,'lng','Longitud del establecimiento',{type:'number',step:'any',min:-180,max:180}),nota('Las coordenadas deben corresponder al establecimiento, no a tu domicilio privado.'),campo(d,'telefono','Teléfono',{type:'tel'}),campo(d,'whatsapp','WhatsApp',{type:'tel'}),campo(d,'horarios','Horarios'),campo(d,'servicios','Servicios clínicos',{area:true}),campo(d,'urgencias','Atención de urgencias',{opciones:siNo}),fotoCampo(d,'logo','Logo o foto del establecimiento'),campo(d,'descripcion','Descripción',{area:true}),campo(d,'web','Sitio web',{type:'url'}),campo(d,'redes','Redes sociales')];
const esteticos=d=>[campo(d,'servicios','Servicios de estética',{area:true}),campo(d,'especies','Especies atendidas'),campo(d,'tamanos','Tamaños admitidos'),campo(d,'horarios','Horarios'),campo(d,'contacto','Contacto específico'),campo(d,'responsable','Profesional responsable (nombre autorizado)'),campo(d,'tarifas','Tarifas orientativas (opcional)'),fotoCampo(d,'trabajo1','Foto de trabajo 1'),fotoCampo(d,'trabajo2','Foto de trabajo 2'),campo(d,'modalidad','Modalidad',{opciones:['Presencial','A domicilio','Ambas']})];
const titulos=['Datos personales','Datos profesionales veterinarios','Clínica (opcional)','Estética (opcional)','Visibilidad de perfiles','Revisión y confirmación'];
const bool=v=>v?'si':'no';
const dato=(t,v)=>v?h('p',{},h('strong',{},t+': '),String(v)):null;
function resumen(d){const p=d.profesional||{},a=d.personal||{};return h('div',{},dato('Titular',[a.nombre,a.apellido].filter(Boolean).join(' ')),dato('Nombre profesional',p.nombre),dato('Matrícula',p.matricula),dato('Entidad',p.entidad),dato('Jurisdicción',p.jurisdiccion),dato('Localidad',p.localidad),dato('Servicios',p.servicios),dato('Perfil público',bool(d.solicita)),dato('Clínica',d.tiene_clinica?d.clinica.nombre||'Borrador':'No'),dato('Estética',d.tiene_estetica?d.estetica.servicios||'Borrador':'No'),nota('La matrícula se considera declarada hasta la revisión administrativa. No se requiere comprar publicidad.'));}
export function panelVeterinario(inicial){return panelVeterinarioGuiado(inicial);}
function panelVeterinarioAnterior(inicial){
 const root=h('section',{class:'vet-pila'}),msg=estado();let d={...inicial},paso=0,editando=false;
 function show(){
  if(!editando){
   root.replaceChildren(...[card(h('h2',{},'Mi perfil veterinario'),dato('Estado',d.estado),resumen(d),d.estado==='aprobado'&&d.verificado_en?nota('Veterinario verificado administrativamente'):nota('Matrícula pendiente de comprobación o perfil no aprobado.'),fila(d.estado==='suspendido'?null:btn('Completar / editar perfil',()=>{if(d.estado==='aprobado'&&!confirm('Guardar modificaciones enviará nuevamente la ficha a revisión y pausará su publicación, las nuevas reservas públicas y guardias hasta la aprobación. Las reservas existentes se conservan. ¿Continuar?'))return;editando=true;paso=0;show();},msg,'btn'),['pendiente','aprobado','rechazado','suspendido'].includes(d.estado)?btn('Descargar ficha PDF',()=>descargarFicha(d),msg):null),msg),d.profesional?.pais==='AR'?card(h('h2',{},'Agenda veterinaria'),agendaDesplegable(d.id,'veterinaria')):null,d.tiene_estetica&&d.clinica?.pais==='AR'?card(h('h2',{},'Peluquería y estética'),h('a',{href:'#turnero-peluqueria',class:'chip'},'Ir al turnero independiente de peluquería (prueba)')):null,d.estado==='aprobado'?gestionGuardias(d):null].filter(Boolean));return;
  }
  const form=h('form',{class:'vet-form',onsubmit:e=>e.preventDefault()});
  let campos=[];
  if(paso===0)campos=[lab('Correo confirmado','correo',h('input',{readonly:true,type:'email',value:d.correo||''})),...personales(d.personal||{})];
  if(paso===1)campos=profesionales(d.profesional||{});
  if(paso===2||paso===3){
   const esClin=paso===2,k=esClin?'tiene_clinica':'tiene_estetica',key=esClin?'clinica':'estetica';
   const sel=campo({opcion:bool(d[k])},'opcion',esClin?'¿Tenés clínica o establecimiento veterinario?':'¿Ofrece peluquería o estética?',{opciones:siNo});
   const camposOpc=h('div',{class:'vet-form',hidden:!d[k]},...(esClin?clinicos(d[key]||{}):esteticos(d[key]||{})));
   sel.querySelector('select').addEventListener('change',e=>{camposOpc.hidden=e.target.value!=='si';});
   campos=[sel,camposOpc,nota('Podés continuar sin completar esta sección o guardarla como borrador.')];
  }
  if(paso===4)campos=[campo({solicita:bool(d.solicita)},'solicita','¿Querés publicar el perfil profesional?',{opciones:siNo}),d.tiene_clinica?campo({publicar_clinica:bool(d.publicar_clinica)},'publicar_clinica','¿Publicar clínica como ficha independiente?',{opciones:siNo}):null,d.tiene_estetica?campo({publicar_estetica:bool(d.publicar_estetica)},'publicar_estetica','¿Publicar estética como ficha independiente?',{opciones:siNo}):null,nota('Los datos privados no se muestran. Si publicás estética, se mostrará el nombre y la localidad de su establecimiento, aunque la ficha de clínica sea privada. La aprobación administrativa es independiente de publicidad comercial.')];
  if(paso===5)campos=[resumen(d),nota('Verificá los campos y enviá el formulario. La ficha quedará pendiente; se intentará descargar el PDF automáticamente y podrás descargarlo otra vez.')];
  form.append(...campos.filter(Boolean));
  async function guardar(enviar=false){
   // Los formularios son parciales; se conserva el resto del borrador del servidor.
   if(paso===0||paso===1){const k=paso===0?'personal':'profesional';d[k]=await recoger(form,d[k]||{});}
   if(paso===2||paso===3){const k=paso===2?'clinica':'estetica',flag=paso===2?'tiene_clinica':'tiene_estetica';const next=await recoger(form,d[k]||{});d[flag]=next.opcion==='si';delete next.opcion;d[k]=next;if(!d.tiene_clinica){d.tiene_estetica=false;d.publicar_clinica=false;d.publicar_estetica=false;}if(!d.tiene_estetica)d.publicar_estetica=false;}
   if(paso===4){const fd=new FormData(form);for(const k of ['solicita','publicar_clinica','publicar_estetica'])d[k]=fd.get(k)==='si';}
   const payload={id:d.id,personal:d.personal,profesional:d.profesional,clinica:d.clinica,estetica:d.estetica,tiene_clinica:d.tiene_clinica,tiene_estetica:d.tiene_estetica,solicita:d.solicita,publicar_clinica:d.publicar_clinica,publicar_estetica:d.publicar_estetica,enviar};
   d=await vetRpc('guardar',payload);msg.textContent=enviar?'Enviado a revisión.':'Borrador guardado.';
  }
  function avanzar(dir){let n=paso+dir;if(n===3&&!d.tiene_clinica)n+=dir;paso=Math.max(0,Math.min(5,n));show();}
  root.replaceChildren(card(h('p',{class:'vet-paso'},'Paso '+(paso+1)+' de 6'),h('progress',{value:paso+1,max:6,'aria-label':'Progreso del registro'}),h('h2',{},titulos[paso]),nota('* Campos requeridos para finalizar. Podés guardar aunque estén incompletos.'),form,fila(paso?btn('Anterior',async()=>{await guardar();avanzar(-1);},msg):null,btn('Guardar borrador y salir',async()=>{await guardar();editando=false;show();},msg),paso<5?btn('Continuar',async()=>{await guardar();avanzar(1);},msg,'btn'):btn('Enviar a revisión',async()=>{await guardar(true);editando=false;show();try{await descargarFicha(d);}catch(e){msg.textContent='Ficha enviada. Usá Descargar ficha PDF: '+e.message;}},msg,'btn')),msg));
 }
 editando=inicial.estado==='borrador'&&!inicial.profesional?.nombre;show();return root;
}
export function panelAdminVeterinario(){
 const root=h('section',{class:'vet-pila'},globalThis.MimoAnimales.indicador(nota('Consultando altas veterinarias…'))),msg=estado();
 async function cargar(){
  try{const d=await vetRpc('admin');const correo=h('input',{type:'email',required:true,maxlength:254,autocomplete:'off',placeholder:'correo@ejemplo.com'});const link=h('div',{});
   const invitar=h('form',{class:'vet-form',onsubmit:async e=>{e.preventDefault();const b=e.currentTarget.querySelector('button');b.disabled=true;try{
    const token=Array.from(crypto.getRandomValues(new Uint8Array(32)),v=>v.toString(16).padStart(2,'0')).join('');const r=await vetRpc('invitar',{correo:correo.value.trim().toLowerCase(),huella:await huellaInvitacion(token)});
    const url=new URL('invitaciones.html',REDIRECT_URL);url.hash='veterinario='+token;const input=h('input',{readonly:true,value:url.href,'aria-label':'Enlace privado de alta veterinaria'});
    link.replaceChildren(nota('Vence: '+new Date(r.vence_en).toLocaleString('es-AR')+'. Copiá el enlace ahora; no podrá recuperarse.'),input,btn('Copiar enlace',async()=>{try{await navigator.clipboard.writeText(input.value);msg.textContent='Enlace copiado.';}catch{input.select();msg.textContent='Copiá manualmente el enlace.';}},msg));msg.textContent='Invitación generada.';await listar();
   }catch(err){msg.textContent=err.message;}finally{b.disabled=false;}}},lab('Correo del veterinario','correo',correo,true),h('button',{type:'submit',class:'btn'},'Generar invitación'));
   const listado=h('div',{class:'vet-pila'});
   async function listar(info){const x=info||await vetRpc('admin');listado.replaceChildren(card(h('h3',{},'Invitaciones'),...x.invitaciones.map(i=>h('div',{class:'vet-review'},dato('Correo',i.correo),dato('Estado',i.estado),dato('Vence',new Date(i.vence_en).toLocaleString('es-AR')),i.estado==='Pendiente'?btn('Revocar',async()=>{if(confirm('¿Revocar esta invitación?')){await vetRpc('revocar',{id:i.id});await listar();}},msg):null))),card(h('h3',{},'Perfiles y matrículas'),...x.perfiles.map(p=>{
    const revisar=(entidad,actual)=>{const motivo=h('textarea',{rows:2,maxlength:1200,placeholder:'Motivo y fuente de la comprobación (sin documentos sensibles)'}),check=h('input',{type:'checkbox'});return h('div',{class:'vet-review'},h('strong',{},entidad+' · '+(actual||'borrador')),motivo,entidad==='profesional'?h('label',{},check,' Comprobé la matrícula en la entidad emisora'):null,fila(...['aprobado','rechazado','suspendido'].map(decision=>btn(decision==='aprobado'?'Aprobar':decision==='rechazado'?'Rechazar':'Suspender',async()=>{if(!motivo.value.trim())throw Error('Ingresá el motivo de la decisión');if(decision==='aprobado'&&entidad==='profesional'&&!check.checked)throw Error('Confirmá la comprobación de matrícula');await vetRpc('revisar',{id:p.id,entidad,decision,nota:motivo.value.trim(),matricula_comprobada:check.checked});await listar();},msg))));};
    return h('details',{class:'vet-review'},h('summary',{},(p.profesional?.nombre||p.correo)+' · '+p.estado),resumen(p),dato('Correo invitado',p.correo),p.titular?revisar('profesional',p.estado):nota('Todavía no aceptó la invitación.'),p.titular&&p.tiene_clinica?h('div',{},h('h4',{},'Datos de clínica'),...Object.entries(p.clinica||{}).filter(([k])=>k!=='logo').map(([k,v])=>dato(k,v)),revisar('clinica',p.estado_clinica)):null,p.titular&&p.tiene_estetica?h('div',{},h('h4',{},'Datos de estética'),...Object.entries(p.estetica||{}).filter(([k])=>!k.startsWith('trabajo')).map(([k,v])=>dato(k,v)),revisar('estetica',p.estado_estetica)):null);
   })),card(h('h3',{},'Registro administrativo'),...x.auditoria.map(a=>h('p',{},new Date(a.fecha).toLocaleString('es-AR')+' · '+a.accion+' · '+a.nota))));}
   await listar(d);root.replaceChildren(card(h('h2',{},'Invitar veterinario'),nota('Enlace privado de 48 horas, un único uso y vinculado al correo confirmado.'),invitar,link,msg),listado);
  }catch(e){root.replaceChildren(card(h('h2',{},'Alta veterinaria'),nota('No disponible: '+e.message),btn('Reintentar',cargar,msg)));}}
 cargar();return root;
}
export async function directorioVeterinario(){return vetRpc('publico');}
function publicImage(s,alt){return fotoValida(s)?h('img',{class:'vet-publica-foto',src:s,alt,loading:'lazy'}):null;}
function agendaDesplegable(id,tipo){const body=h('div',{}),details=h('details',{},h('summary',{},'Consultar turnos'),body);details.addEventListener('toggle',()=>{if(details.open&&!body.childElementCount)body.append(panelTurnos(id,tipo));});return details;}
export function tarjetaVeterinariaPublica(x,tipo){
  if(x.registroNuevo){
    if(tipo!=='profesional')return null;
    const contacts=x.contactos||{},inst=Array.isArray(x.consultorios)?x.consultorios:[];
    const src=x.foto_path?sb.storage.from('mimo-veterinarios-publico-v1').getPublicUrl(x.foto_path).data.publicUrl:'';
    const etiquetas={perros:'Perros',gatos:'Gatos',aves:'Aves',exoticos:'Animales exóticos',equinos:'Equinos',granja:'Animales de granja',otros:'Otros animales'};
    return card(h('h3',{},x.nombre||'Profesional veterinario'),
      nota(x.estado==='verificado'?'Matrícula verificada':'Matrícula pendiente de verificación · Profesional no verificado'),
      src?h('img',{class:'vet-publica-foto',src,alt:'Fotografía profesional de '+x.nombre,loading:'lazy'}):h('span',{class:'vet-guiado-icono','aria-hidden':'true'},avatarVeterinarioCodigo()),
      dato('Matrícula declarada',[x.matricula?.numero,x.matricula?.jurisdiccion].filter(Boolean).join(' · ')),
      dato('Animales atendidos',(x.animales||[]).map(k=>etiquetas[k]||k).join(', ')),
      dato('Servicios',(x.servicios||[]).join(', ')),
      dato('Modalidades',(x.modalidades||[]).join(', ')),
      ...inst.map(c=>h('div',{class:'vet-review'},h('h4',{},c.nombre),dato('Lugar',[c.calle,c.ciudad,c.provincia].filter(Boolean).join(', ')),
        dato('WhatsApp',c.contactos?.whatsapp),dato('Teléfono',c.contactos?.telefono))),
      dato('WhatsApp',contacts.whatsapp),dato('Teléfono',contacts.telefono),dato('Correo profesional',contacts.correoPublico),
      dato('Presentación',x.presentacion));
  }
 const d=tipo==='profesional'?x.profesional:tipo==='clinica'?x.clinica?.datos:x.estetica?.datos;if(!d)return null;
 const nombre=tipo==='profesional'?d.nombre:tipo==='clinica'?d.nombre:'Estética · '+(x.estetica?.establecimiento||x.clinica?.datos?.nombre||'Establecimiento veterinario');
 const omit=new Set(['foto','logo','trabajo1','trabajo2','nombre','lat','lng']);const campos=Object.entries(d).filter(([k,v])=>v&&!omit.has(k));const etiquetas={matricula:'Matrícula',jurisdiccion:'Jurisdicción',entidad:'Entidad emisora',pais:'País',provincia:'Provincia',localidad:'Localidad',especies:'Especies',atencion:'Atención',cobertura:'Cobertura',telefono:'Teléfono',whatsapp:'WhatsApp',servicios:'Servicios',modalidad:'Modalidad',especialidades:'Especialidades',titulos:'Títulos y capacitaciones',experiencia:'Años de experiencia',descripcion:'Descripción',horarios:'Horarios',redes:'Redes sociales',web:'Sitio web',direccion:'Dirección',urgencias:'Urgencias',tamanos:'Tamaños',contacto:'Contacto de estética',responsable:'Responsable de estética',tarifas:'Tarifas orientativas'};
 return card(h('h3',{},nombre),tipo==='profesional'?nota('Veterinario verificado administrativamente · '+new Date(x.verificado_en).toLocaleDateString('es-AR')):nota(tipo==='clinica'?'Clínica veterinaria aprobada':'Servicio de estética aprobado'),publicImage(d.foto||d.logo,nombre),...campos.map(([k,v])=>dato(etiquetas[k]||k,v)),publicImage(d.trabajo1,'Trabajo de estética'),publicImage(d.trabajo2,'Trabajo de estética'),tipo==='clinica'&&d.lat&&d.lng?h('a',{href:'https://www.openstreetmap.org/?mlat='+encodeURIComponent(d.lat)+'&mlon='+encodeURIComponent(d.lng),target:'_blank',rel:'noopener noreferrer',class:'chip'},'Ver ubicación del establecimiento'):null,tipo==='profesional'&&d.pais==='AR'?agendaDesplegable(x.id,'veterinaria'):tipo==='estetica'?h('a',{href:'#turnero-peluqueria',class:'chip'},'Ir al turnero independiente de peluquería (prueba)'):null);
}
const fechaLocal=(s,zone='America/Argentina/Cordoba')=>new Intl.DateTimeFormat('sv-SE',{timeZone:zone,year:'numeric',month:'2-digit',day:'2-digit',hour:'2-digit',minute:'2-digit',hourCycle:'h23'}).format(new Date(s)).replace(' ','T');
const fmt=(s,zone='America/Argentina/Cordoba')=>new Date(s).toLocaleString('es-AR',{timeZone:zone,dateStyle:'short',timeStyle:'short'});
function gestionGuardias(d){
 const root=card(h('h2',{},'Mis guardias')),msg=estado(),list=h('div',{}),editor=h('div',{});
 function editar(g={}){
  const data={...g,localidad:g.localidad||d.profesional?.localidad||'',inicio:g.inicio?fechaLocal(g.inicio,g.zona_horaria):'',fin:g.fin?fechaLocal(g.fin,g.zona_horaria):''};
  const form=h('form',{class:'vet-form',onsubmit:async e=>{e.preventDefault();const b=e.currentTarget.querySelector('button[type=submit]');b.disabled=true;try{const x=Object.fromEntries(new FormData(form));await guardRpc('guardar',{...x,id:g.id||'',zona_horaria:g.zona_horaria||'America/Argentina/Cordoba'});msg.textContent='Guardia guardada.';editar();await cargar();}catch(err){msg.textContent=err.message;}finally{b.disabled=false;}}},campo(data,'inicio','Inicio (Argentina)',{type:'datetime-local',required:true}),campo(data,'fin','Finalización (puede ser al día siguiente)',{type:'datetime-local',required:true}),campo(data,'localidad','Localidad',{required:true}),campo(data,'lugar','Lugar de atención',{required:true}),campo(data,'modalidad','Modalidad',{opciones:['Presencial','Telefónica','A domicilio']}),campo(data,'telefono','Teléfono exclusivo de guardia',{type:'tel'}),campo(data,'whatsapp','WhatsApp exclusivo de guardia',{type:'tel'}),h('button',{type:'submit',class:'btn'},g.id?'Guardar cambios':'Programar guardia'));
  editor.replaceChildren(...[form,g.id?btn('Cancelar edición',()=>editar(),msg):null].filter(Boolean));
 }
 async function cargar(){try{const gs=await guardRpc('mis');list.replaceChildren(...(gs.length?gs.map(g=>card(dato('Localidad y lugar',g.localidad+' · '+g.lugar),dato('Horario',fmt(g.inicio,g.zona_horaria)+' – '+fmt(g.fin,g.zona_horaria)),dato('Estado',g.estado),fila(btn('Editar',()=>editar(g),msg),...['cancelada','indisponible'].map(v=>btn(v==='cancelada'?'Cancelar guardia':'Marcar indisponible',async()=>{if(confirm('¿Confirmar cambio de disponibilidad?')){await guardRpc('estado',{id:g.id,estado:v});await cargar();}},msg))))):[nota('No hay guardias programadas.')]));}catch(e){msg.textContent=e.message;}}
 editar();cargar();root.append(editor,msg,list);return root;
}
export function guardiasPublicasVista(){
 const root=h('section',{class:'vet-pila'}),msg=estado(),list=h('div',{class:'vet-pila'}),local=h('input',{type:'search',placeholder:'Buscar por localidad','aria-label':'Localidad'}),filtro=h('select',{'aria-label':'Disponibilidad'},...['Todas','Vigentes','Próximas'].map(x=>h('option',{value:x},x)));let revision=0;
 async function cargar(){const r=++revision;try{const gs=await guardRpc('publico',{localidad:local.value.trim()});if(r!==revision)return;const xs=gs.filter(g=>filtro.value==='Todas'||(filtro.value==='Vigentes'?g.estado==='vigente':g.estado==='proxima'));list.replaceChildren(...(xs.length?xs.map(g=>card(h('h3',{},g.nombre),nota(g.estado==='vigente'?'En guardia ahora':'Próxima guardia'),dato('Localidad',g.localidad+' · '+g.provincia),dato('Lugar',g.lugar),dato('Modalidad',g.modalidad),dato('Horario',fmt(g.inicio,g.zona_horaria)+' – '+fmt(g.fin,g.zona_horaria)),dato('Disponibilidad confirmada',fmt(g.confirmada_en,g.zona_horaria)),g.estado==='vigente'&&g.telefono?h('a',{class:'btn sos',href:'tel:'+g.telefono.replace(/[^+0-9]/g,'')},'Llamar'):null,g.estado==='vigente'&&g.whatsapp?h('a',{class:'chip',href:'https://wa.me/'+g.whatsapp.replace(/\D/g,''),target:'_blank',rel:'noopener noreferrer'},'WhatsApp'):null)): [nota('No hay guardias autorizadas disponibles para esta búsqueda.')]));msg.textContent='';}catch(e){if(r===revision){list.replaceChildren();msg.textContent='No se pudieron consultar guardias verificadas: '+e.message;}}}
 root.append(h('p',{class:'pronto'},'Llamá antes de trasladarte. La guardia declarada no garantiza respuesta inmediata.'),fila(local,filtro,btn('Buscar',cargar,msg)),msg,list);filtro.addEventListener('change',cargar);cargar();const timer=setInterval(()=>{if(!root.isConnected){clearInterval(timer);return;}if(!document.hidden)cargar();},30000);return root;
}
