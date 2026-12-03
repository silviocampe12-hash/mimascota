import {vetRpc,panelVeterinario} from './veterinarios.js?v=58';
import { sb, resultado, REDIRECT_URL } from './supabase.js?v=11';
import { h } from './seguridad.js?v=15';
import {panelGestion,misGrupos,rpcPerfiles} from './perfiles-v17.js?v=47';
const root=document.getElementById('contenido'),aviso=document.getElementById('aviso'),salir=document.getElementById('salir');
const fragmento=new URLSearchParams(location.hash.slice(1));
const soloFormularioProfesional=fragmento.has('registro-profesional-admin');
let tokenVet=fragmento.get('veterinario')||'', token=fragmento.get('invitacion')||'', tokenVoluntario=fragmento.get('voluntario')||'', registroAdminTemporal=soloFormularioProfesional, usuario=null, admin=false;
// Quitar el secreto del historial. No se guarda en localStorage ni se envía a otros servidores.
if(token||tokenVoluntario||tokenVet) history.replaceState(null,'',location.pathname+location.search);
const nota=t=>h('p',{class:'suave'},t);
const mensaje=(t,error=false)=>{aviso.textContent=t;aviso.className=error?'error':'';};
const rpc=(accion,datos={})=>resultado(sb.rpc('mimo_v12',{accion,datos}));
const field=(n,t,opts={})=>h('label',{},t,h('input',{name:n,required:true,...opts}));
const area=(n,t,v,max)=>h('label',{},t,h('textarea',{name:n,rows:3,maxlength:max},v||''));
const select=(n,t,items,required=true)=>h('label',{},t,h('select',{name:n,required},h('option',{value:''},'Elegir…'),items.map(([v,l])=>h('option',{value:v},l))));
const button=(label,fn,secondary=false)=>h('button',{type:'button',class:secondary?'secundario':'',onclick:async e=>{const b=e.currentTarget;b.disabled=true;try{await fn();}catch(err){mensaje(err.message,true);}finally{b.disabled=false;}}},label);
const form=(label,fn,...children)=>h('form',{onsubmit:async e=>{e.preventDefault();const f=e.currentTarget,b=f.querySelector('[type=submit]');b.disabled=true;try{await fn(Object.fromEntries(new FormData(f)),f);}catch(err){mensaje(err.message,true);}finally{b.disabled=false;}}},...children,h('button',{type:'submit'},label));
const section=(title,...children)=>h('section',{},h('h2',{},title),...children);
const generarToken=()=>Array.from(crypto.getRandomValues(new Uint8Array(32)),n=>n.toString(16).padStart(2,'0')).join('');
async function verificar(){const {session}=await resultado(sb.auth.getSession());usuario=null;admin=false;const enlaceAdmin=document.getElementById('nav-admin');if(enlaceAdmin)enlaceAdmin.hidden=true;if(!session)return;const {user}=await resultado(sb.auth.getUser());usuario=user;const p=await resultado(sb.from('permisos').select('rol').eq('usuario_id',user.id).maybeSingle());admin=['administrador','superadministrador'].includes(p?.rol);if(enlaceAdmin)enlaceAdmin.hidden=!admin;}
function acceso(registro=false){
 root.replaceChildren(section(registro?'Crear mi cuenta':'Iniciar sesión',(token||tokenVoluntario||tokenVet)?nota('Tenés una invitación. Ingresá con el correo al que fue dirigida. Si ya tenés cuenta en Mimo, usá tu contraseña habitual.'):nota('Acceso a los perfiles institucionales de Mimo.'),form(registro?'Crear cuenta':'Entrar',async d=>{
  if(registro){const r=await resultado(sb.auth.signUp({email:d.email.trim(),password:d.password,options:{emailRedirectTo:REDIRECT_URL}}));if(!r.session){mensaje('Revisá tu correo y confirmá la cuenta. Después volvé a abrir el enlace original de invitación. El envío general requiere un dominio verificado.');return;}}
  else await resultado(sb.auth.signInWithPassword({email:d.email.trim(),password:d.password}));
  await cargar();
 },field('email','Correo electrónico',{type:'email',maxlength:254,autocomplete:'email'}),field('password','Contraseña',{type:'password',maxlength:128,autocomplete:registro?'new-password':'current-password',...(registro?{minlength:8}:{})})),h('div',{class:'fila'},button(registro?'Ya tengo cuenta':'Crear cuenta',()=>acceso(!registro),true),h('a',{href:REDIRECT_URL},'Recuperar contraseña en Mimo'))));
}
function compartir(box,correo,perfil,valor,vence){
 const url=new URL('invitaciones.html',REDIRECT_URL);url.hash='invitacion='+valor;
 const enlace=url.href;
 const cuerpo=`Hola, desde Mimo te invitamos a administrar el perfil ${perfil}. Abrí este enlace e ingresá con el correo ${correo}. La invitación vence en 48 horas y solo se puede usar una vez. No compartas este enlace con otras personas.\n\n${enlace}`;
 const input=h('input',{readonly:true,value:enlace,'aria-label':'Enlace privado de invitación'});
 box.replaceChildren(h('h3',{},'Invitación generada'),nota('Vence: '+new Date(vence).toLocaleString('es-AR')+'. El enlace no se podrá recuperar desde el servidor: copialo o compartilo ahora.'),input,h('div',{class:'fila'},button('Copiar enlace',async()=>{try{await navigator.clipboard.writeText(enlace);mensaje('Enlace copiado.');}catch{input.select();mensaje('Seleccioná y copiá el enlace manualmente.');}},true),h('a',{class:'accion',href:'https://wa.me/?text='+encodeURIComponent(cuerpo),target:'_blank',rel:'noopener noreferrer'},'Compartir por WhatsApp'),h('a',{class:'accion secundario',href:'mailto:'+encodeURIComponent(correo).replace('%40','@')+'?subject='+encodeURIComponent('Invitación a Mimo')+'&body='+encodeURIComponent(cuerpo)},'Abrir correo para enviar')),nota('Mimo no envió el mensaje automáticamente. Confirmá el destinatario antes de enviarlo.'));
}
async function panelAdmin(){
 const d=await rpc('listar_admin');
 const compartido=h('div',{}),opciones=d.fichas.filter(p=>p.estado!=='Archivado'&&!p.alta_veterinaria_requerida).map(p=>[p.id,p.nombre+' · '+p.tipo+' · '+p.estado]);
 const nuevo=section('1. Crear ficha básica',nota('Las fichas institucionales se guardan como borrador. Para un nuevo veterinario usá Invitar veterinario.'),form('Guardar borrador',async datos=>{await rpc('crear_ficha',datos);await cargar();mensaje('Ficha creada. Seleccionala en el formulario de invitación.');},select('tipo','Tipo',[['rescatista','Rescatista / organización']]),field('nombre','Nombre visible',{maxlength:100}),select('organizacion','Organización (obligatoria para rescatistas)',[['Rescatista independiente','Rescatista independiente'],['Grupo de rescate','Grupo de rescate'],['Refugio','Refugio'],['Protectora','Protectora']],false),field('pais','País (código de dos letras)',{value:'AR',maxlength:2,pattern:'[A-Za-z]{2}'}),field('provincia','Provincia / región',{maxlength:100}),field('ciudad','Ciudad',{maxlength:100})));
 const invitar=section('2. Invitar responsable',nota('El correo se mantiene privado. Se genera un enlace único, válido durante 48 horas. Crear otro para el mismo correo y ficha revoca el anterior pendiente.'),opciones.length?form('Generar invitación',async datos=>{const t=generarToken();const correo=datos.correo.trim().toLowerCase();const x=await rpc('crear',{...datos,correo,token:t});compartir(compartido,correo,d.fichas.find(p=>p.id===datos.perfil_id)?.nombre||'de tu organización',t,x.vence_en);mensaje('Invitación creada. Elegí cómo compartirla.');},select('perfil_id','Ficha',opciones),field('correo','Correo del responsable',{type:'email',maxlength:254,autocomplete:'off'})):nota('Creá una ficha primero.'),compartido);
 const gestionar=section('3. Invitaciones y responsables',button('Actualizar listado',cargar,true),...(d.invitaciones.length?d.invitaciones.map(i=>h('article',{},h('h3',{},i.nombre),h('p',{class:'dato'},i.correo+' · '+i.estado),nota('Vence: '+new Date(i.vence_en).toLocaleString('es-AR')),i.estado==='Pendiente'?button('Revocar',async()=>{if(confirm('¿Revocar este enlace?')){await rpc('revocar',{id:i.id});await cargar();}},true):null)):[nota('Sin invitaciones.')]),h('h3',{},'Responsables vinculados'),...(d.responsables.length?d.responsables.map(r=>h('article',{},h('p',{class:'dato'},r.nombre+' · '+r.correo),button('Retirar acceso',async()=>{if(confirm('¿Retirar el acceso a esta ficha?')){await rpc('quitar',{perfil_id:r.perfil_id,usuario_id:r.usuario_id});await cargar();}},true))):[nota('Sin responsables vinculados.')]));
 const revisar=section('4. Propuestas de edición',...(d.propuestas.length?d.propuestas.map(s=>h('article',{},h('h3',{},s.nombre),h('p',{class:'dato'},'Zona: '+s.zona+'\nEspecies: '+s.especies+'\nDescripción: '+s.descripcion),h('div',{class:'fila'},...['Aprobada','Rechazada'].map(decision=>button(decision==='Aprobada'?'Aprobar cambios':'Rechazar',async()=>{if(confirm('¿Confirmar decisión?')){await rpc('revisar',{id:s.id,decision});await cargar();}},decision==='Rechazada'))))):[nota('No hay propuestas pendientes.')]));
 return [nuevo,invitar,gestionar,revisar];
}
async function misPerfiles(idVet=null){const perfiles=(await rpc('mis_perfiles')).filter(p=>p.id!==idVet);return section('Mis perfiles institucionales',nota('Podés proponer cambios de tu ficha. El equipo de Mimo debe aprobarlos. Esto no acredita identidad profesional.'),...(perfiles.length?perfiles.map(p=>h('article',{},h('h3',{},p.nombre),nota(p.estado),form('Enviar cambios a revisión',async d=>{await rpc('proponer',{perfil_id:p.id,...d});mensaje('Propuesta enviada. La ficha pública no cambió todavía.');},area('zona','Zona de actividad',p.zona,300),area('especies','Especies',p.especies,300),area('descripcion','Presentación',p.descripcion,1200)),panelGestion(p))):[nota('Todavía no administrás ninguna ficha. Solicitá una invitación al equipo de Mimo.') ]));}
async function cargar(){mensaje('Conectando…');try{if(!sb)throw Error('No se pudo conectar con Supabase.');await verificar();salir.hidden=!usuario;if(!usuario){acceso();mensaje('');return;}
 // Acceso temporal desde Administración. La RPC vuelve a verificar el permiso
 // directamente en Supabase: el fragmento no concede privilegios por sí solo.
 if(registroAdminTemporal){
   registroAdminTemporal=false;
   try{
     if(!admin)throw Error('Esta opción es exclusiva de Administración.');
     await resultado(sb.rpc('mimo_vet_admin_temporal_v1'));
   }catch(e){
     root.replaceChildren(section('Crear perfil profesional',nota(e.message),
       h('a',{href:'./index.html#admin',class:'accion'},'Volver a Administración')));
     mensaje(e.message,true);
     return;
   }
 }
 if(tokenVet){
  try{await vetRpc('aceptar',{token:tokenVet});tokenVet='';history.replaceState(null,'',location.pathname+location.search);}
  catch(e){root.replaceChildren(section('Invitación veterinaria',nota(e.message),nota('Cuenta actual: '+usuario.email),button('Cambiar de cuenta',async()=>{await resultado(sb.auth.signOut({scope:'local'}));await cargar();},true),button('Volver',()=>{tokenVet='';return cargar();},true)));mensaje('');return;}
 }
 if(tokenVoluntario){root.replaceChildren(section('Aceptar invitación de voluntariado',h('p',{},'Cuenta actual: '+usuario.email),nota('La invitación solo se puede aceptar desde el correo confirmado al que fue enviada. No otorga permisos de administrador.'),button('Aceptar y vincularme al grupo',async()=>{await rpcPerfiles('aceptar_voluntario',{token:tokenVoluntario});tokenVoluntario='';await cargar();mensaje('Vinculación confirmada.');}),button('Cambiar de cuenta',async()=>{await resultado(sb.auth.signOut({scope:'local'}));await cargar();},true)));mensaje('');return;}
 if(token){root.replaceChildren(section('Aceptar invitación',h('p',{},'Cuenta actual: '+usuario.email),nota('Solo podés aceptar una invitación enviada a tu correo confirmado.'),button('Aceptar y vincular perfil',async()=>{await rpc('aceptar',{token});token='';await cargar();mensaje('Perfil vinculado correctamente.');}),button('Cambiar de cuenta',async()=>{await resultado(sb.auth.signOut({scope:'local'}));await cargar();},true)));mensaje('');return;}
 let vet=null;try{vet=await vetRpc('mi');}catch(e){if(!/mimo_vet_registro_v1|schema cache/i.test(e.message))mensaje(e.message,true);}
  // Reutilizar el nombre de la cuenta Mimos solo en un borrador todavía vacío.
  if(vet&&!vet.datos?.personal?.nombre){
    try{
      const personal=await resultado(sb.from('mimo_cuenta_datos').select('contenido')
        .eq('propietario',usuario.id).eq('clave','mimo_persona_v1').maybeSingle());
      const p=personal?.contenido;
      if(p&&typeof p==='object'&&p.creado){
        vet.datos={...(vet.datos||{}),personal:{...(vet.datos?.personal||{}),
          nombre:String(p.nombre||'').slice(0,100),apellido:String(p.apellido||'').slice(0,100)}};
      }
    }catch(e){console.warn('No se pudo precompletar el nombre del perfil personal:',e.message);}
  }
 // Ruta exclusiva: este botón abre solo el formulario profesional.
 // No construimos los paneles de invitaciones, otros perfiles ni grupos.
 if(soloFormularioProfesional){
   if(!admin){
     root.replaceChildren(section('Acceso restringido',nota('Este formulario temporal es exclusivo de Administración.')));
     mensaje('Esta opción es exclusiva de Administración.',true);
     return;
   }
   if(!vet){
     root.replaceChildren(section('Crear perfil profesional',
       nota('No pudimos cargar el formulario veterinario.'),
       button('Reintentar',()=>{registroAdminTemporal=true;return cargar();},true)));
     mensaje('No se encontró el borrador profesional.',true);
     return;
   }
   root.replaceChildren(panelVeterinario(vet));
   mensaje('');
   return;
 }
 const partes=admin?await panelAdmin():[];const mis=await misPerfiles(vet?.id);const grupos=await misGrupos(cargar).catch(e=>section('Mis grupos',nota('No se pudo consultar: '+e.message)));root.replaceChildren(...[h('h1',{},admin?'Administración de invitaciones':'Administrá tu perfil institucional'),nota(usuario.email),vet?panelVeterinario(vet):null,...partes,mis,grupos].filter(Boolean));mensaje('');
 }catch(e){root.replaceChildren(h('p',{},'No se pudo cargar esta sección.'),button('Reintentar',cargar,true));mensaje(e.message,true);}}
salir.addEventListener('click',async()=>{try{await resultado(sb.auth.signOut({scope:'local'}));await cargar();}catch(e){mensaje(e.message,true);}});
cargar();
