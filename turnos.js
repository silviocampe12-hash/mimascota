import {listarReservasNuevas,agenda as agenda301,TIPOS as TIPOS301} from './servicios-v301-api.js?v=30.1';
// Turneros de Mimos: agenda y avisos, sin acceso directo a las tablas privadas.
import {leerPreferenciasAvisos,horarioSilencioso} from './preferencias-avisos.js?v=2';
import {listarReservasServicios} from './turneros-servicios.js?v=80';
import {reflejarTurnoAgenda,reconciliarTurnosAgenda,enlaceAgendaMascota} from './agenda-turneros.js?v=80';
import {cargarMascotas} from './mascotas.js?v=80';
import { h } from './seguridad.js?v=15';
import { sb, resultado } from './supabase.js?v=11';
const zona='America/Argentina/Cordoba';
const rpc=(accion,datos={})=>resultado(sb.rpc('mimo_turnos',{accion,datos}));
const extra=(accion,datos={})=>resultado(sb.rpc('mimo_turnos_extra',{accion,datos}));
const servicios={peluqueria:['Baño','Corte','Baño y corte','Higiene y cepillado'],veterinaria:['Consulta general','Control','Vacunación','Chequeo preventivo']};
const etiquetas={peluqueria:'Peluquería',veterinaria:'Consulta veterinaria'};
const estados={reservado:'Reservado',cancelado:'Cancelado',atendido:'Atendido'};
const avisos={reserva:'Turno reservado',recordatorio:'Faltan 30 minutos',inicio:'Hora del turno'};
const dateFmt=new Intl.DateTimeFormat('sv-SE',{timeZone:zona,year:'numeric',month:'2-digit',day:'2-digit'});
const timeFmt=new Intl.DateTimeFormat('es-AR',{timeZone:zona,hour:'2-digit',minute:'2-digit',hourCycle:'h23'});
const fullFmt=new Intl.DateTimeFormat('es-AR',{timeZone:zona,dateStyle:'full',timeStyle:'short'});
const mesFmt=new Intl.DateTimeFormat('es-AR',{month:'long',year:'numeric',timeZone:'UTC'});
const hoy=()=>dateFmt.format(new Date());
const iso=d=>d.toISOString().slice(0,10);
const fechaUTC=s=>new Date(s+'T12:00:00Z');
const sumar=(s,n)=>{const d=fechaUTC(s);d.setUTCDate(d.getUTCDate()+n);return iso(d);};
const hora=h=>String(h).padStart(2,'0')+':00';
const cuando=t=>fullFmt.format(new Date(t));
const franja=t=>timeFmt.format(new Date(t.inicio))+'–'+timeFmt.format(new Date(t.fin));
const nota=t=>h('p',{class:'turnos-nota'},t);
const fila=(...c)=>h('div',{class:'turnos-fila'},...c);
const card=(...c)=>h('article',{class:'turnos-tarjeta'},...c);
const btn=(t,fn,cls='',props={})=>h('button',{type:'button',class:'turnos-boton '+cls,...props,onclick:fn},t);
const cambio=()=>window.dispatchEvent(new Event('mimo-turnos-cambio'));
const puedeCancelar=t=>t.estado==='reservado'&&Date.parse(t.inicio)>Date.now();
const label=(t,c)=>h('label',{class:'turnos-campo'},t,c);
const estadoVisual=s=>({reservado:'Confirmado',confirmado:'Confirmado',pendiente:'Pendiente',cancelado:'Cancelado',rechazado:'Rechazado',vencido:'Vencido',completado:'Completado',atendido:'Atendido'})[s]||s||'Sin confirmar';
const distintivo=s=>h('span',{class:'citas-estado','data-estado':s||'desconocido'},estadoVisual(s));
const tipoVisual=t=>({veterinaria:'Veterinaria',peluqueria:'Peluquería',paseador:'Paseadores'})[t]||TIPOS301[t]||t||'Turno';
const iconoTipo=t=>({veterinaria:'✚',peluqueria:'✂',paseador:'🐾'})[t]||'◷';
const fechaVisual=s=>h('div',{class:'citas-fecha'},h('strong',{},String(s||'').slice(8,10)||'—'),h('small',{},/^\d{4}-\d{2}-\d{2}$/.test(s||'')?new Intl.DateTimeFormat('es-AR',{month:'short',timeZone:'UTC'}).format(fechaUTC(s)).replace('.',''):''));
const portada=(titulo,sub)=>h('header',{class:'citas-hero'},h('div',{},h('span',{class:'citas-kicker'},'CUIDADOS Y BIENESTAR'),h('h2',{class:'citas-titulo'},titulo),h('p',{},sub)),h('img',{src:'./Imágenes/cuidados/calendario.svg',alt:'',decoding:'async'}));
const alertaTexto=a=>avisos[a.clase]||'Aviso de turno';
const elegirMascota=(nombre='')=>{const pets=cargarMascotas();return pets.length?h('select',{name:'mascota',required:true},...pets.map(p=>h('option',{value:p.id,selected:p.id===nombre||p.nombre===nombre},p.nombre))):h('select',{name:'mascota',required:true},h('option',{value:''},'Registrá primero una mascota'));};
const mascotaPorId=id=>cargarMascotas().find(m=>m.id===id);
function ejecutar(b,estado,fn){return async e=>{const x=e.currentTarget;if(x.disabled)return;x.disabled=true;estado.textContent='';try{await fn();}catch(err){estado.textContent=err.message||'No se pudo completar la operación';}finally{x.disabled=false;}};}
function calendario(fecha,mes,seleccionar,mover,gestor=false){
 const primero=new Date(Date.UTC(mes.getUTCFullYear(),mes.getUTCMonth(),1,12));
 const offset=(primero.getUTCDay()+6)%7;
 const total=new Date(Date.UTC(mes.getUTCFullYear(),mes.getUTCMonth()+1,0,12)).getUTCDate();
 const desde=gestor?sumar(hoy(),-90):hoy(),hasta=sumar(hoy(),90);
 const anterior=new Date(Date.UTC(mes.getUTCFullYear(),mes.getUTCMonth()-1,1,12));
 const siguiente=new Date(Date.UTC(mes.getUTCFullYear(),mes.getUTCMonth()+1,1,12));
 const mesActual=desde.slice(0,7),mesMax=hasta.slice(0,7);
 const c=h('div',{class:'turnos-calendario'},fila(btn('‹',()=>mover(anterior),'',{disabled:iso(anterior).slice(0,7)<mesActual,'aria-label':'Mes anterior'}),h('strong',{class:'turnos-mes'},mesFmt.format(mes)),btn('›',()=>mover(siguiente),'',{disabled:iso(siguiente).slice(0,7)>mesMax,'aria-label':'Mes siguiente'})));
 const g=h('div',{class:'turnos-dias'});
 for(const d of ['Lun','Mar','Mié','Jue','Vie','Sáb','Dom'])g.append(h('span',{class:'turnos-semana'},d));
 for(let i=0;i<offset;i++)g.append(h('span',{'aria-hidden':'true'}));
 for(let i=1;i<=total;i++){
  const s=iso(new Date(Date.UTC(mes.getUTCFullYear(),mes.getUTCMonth(),i,12)));
  g.append(btn(String(i),()=>seleccionar(s),s===fecha?'turnos-elegido':s===hoy()?'citas-hoy':'',{disabled:s<desde||s>hasta,'aria-pressed':s===fecha,'aria-label':s}));
 }
 c.append(g);return c;
}
export function turneroPerfil(perfil='demo',tipoFijo='veterinaria'){
 if(!document.querySelector('link[href*="turnos.css"]'))document.head.append(h('link',{rel:'stylesheet',href:'./turnos.css?v=23'}));
 const demo=perfil==='demo', root=h('section',{class:'turnos-modulo citas-ui citas-reservar'});
 let tipo=tipoFijo||'veterinaria', fecha=hoy(), mes=fechaUTC(fecha), duracion=1, seleccion=null, datos=null, version=0, nombreMascota='', servicio='', cargando=false;
 const msg=h('p',{class:'turnos-estado',role:'status','aria-live':'polite'}), cuerpo=h('div',{}), tabs=h('div',{class:'turnos-pestanas',role:'group','aria-label':'Tipo de agenda'});
 function parametros(){return {perfil,tipo,fecha};}
 function cabecera(){
  tabs.replaceChildren(...Object.keys(etiquetas).filter(k=>!tipoFijo||k===tipoFijo).map(k=>btn(etiquetas[k],()=>{if(tipo===k)return;tipo=k;duracion=1;seleccion=null;servicio='';datos=null;msg.textContent='';cargar();},tipo===k?'turnos-elegido':'',{'aria-pressed':tipo===k})));
 }
 async function cargar(silencioso=false){
  silencioso=silencioso===true;const g=++version;cabecera();cargando=true;
  if(!silencioso){datos=null;cuerpo.replaceChildren(globalThis.MimoAnimales.indicador(nota('Consultando disponibilidad…')));}
  try{const d=await rpc('listar',parametros());if(g!==version)return;const igual=silencioso&&JSON.stringify(datos)===JSON.stringify(d);datos=d;if(!silencioso||seleccion!==null&&!disponible(seleccion))seleccion=null;cargando=false;if(!igual)pintar();}
  catch(e){if(g===version){cargando=false;if(silencioso){msg.textContent='No se pudo actualizar la disponibilidad. Reintentando…';return;}cuerpo.replaceChildren(nota('No se pudo cargar la agenda: '+e.message),btn('Reintentar',()=>cargar()));}}
 }
 function disponible(hh,d=duracion){
  if(datos?.gestionada)return !!datos.activa&&(datos.slots||[]).includes(hh);
  if(!datos?.activa||hh<9||hh+d>20||Date.parse(fecha+'T'+hora(hh)+':00-03:00')<=Date.now())return false;
  return !(datos.ocupados||[]).some(o=>hh<o.hora+o.duracion&&hh+d>o.hora);
 }
 function pintarGestionada(){
  const d=datos,bloques=[],c=d.config||{},recargar=async(t,extraDatos={})=>{await rpc(t,{...parametros(),...extraDatos});await cargar();cambio();};
  const input=(name,type,value,attrs={})=>h('input',{name,type,value,...attrs});
  const tiempo=x=>String(x||'').slice(0,5);
  const local=s=>new Intl.DateTimeFormat('sv-SE',{timeZone:zona,year:'numeric',month:'2-digit',day:'2-digit',hour:'2-digit',minute:'2-digit',hourCycle:'h23'}).format(new Date(s)).replace(' ','T');
  function form(t,fn,...campos){return h('form',{class:'turnos-form',onsubmit:async e=>{e.preventDefault();const form=e.currentTarget,b=form.querySelector('button[type=submit]');if(b.disabled)return;b.disabled=true;try{await fn(new FormData(form));msg.textContent='Cambios guardados.';}catch(err){msg.textContent=err.message;}finally{b.disabled=false;}}},...campos,h('button',{type:'submit',class:'turnos-boton turnos-primario'},t));}
  if(d.gestor){
   const dias=h('fieldset',{},h('legend',{},'Días de atención'),...['Lun','Mar','Mié','Jue','Vie','Sáb','Dom'].map((x,i)=>label(x,h('input',{type:'checkbox',name:'dias',value:i+1,checked:(c.dias||[1,2,3,4,5]).includes(i+1)}))));
   bloques.push(card(h('h3',{},'Configuración profesional'),nota(d.activa?'Reservas públicas habilitadas.':d.habilitada?'Agenda preparada; la publicación requiere aprobación.':'Recepción de turnos desactivada.'),form('Guardar disponibilidad',fd=>recargar('configurar',{dias:fd.getAll('dias').map(Number),apertura:fd.get('apertura'),cierre:fd.get('cierre'),minutos:Number(fd.get('minutos')),servicios:[...new Set(String(fd.get('servicios')).split(/\n/).map(x=>x.trim()).filter(Boolean))]}),dias,label('Apertura',input('apertura','time',tiempo(c.apertura)||'09:00',{required:true})),label('Cierre',input('cierre','time',tiempo(c.cierre)||'20:00',{required:true})),label('Duración (minutos)',input('minutos','number',c.minutos||30,{required:true,min:15,max:240,step:15})),label('Servicios (uno por línea)',h('textarea',{name:'servicios',required:true,rows:4,maxlength:2400},(c.servicios||servicios[tipo]).join('\n')))),c.perfil?btn(d.habilitada?'Desactivar recepción':'Activar recepción',ejecutar(null,msg,()=>recargar('habilitar',{habilitada:!d.habilitada}))):null));
   bloques.push(card(h('h3',{},'Bloquear horarios'),form('Bloquear intervalo',fd=>recargar('bloquear',{inicio:fd.get('inicio'),fin:fd.get('fin')}),label('Desde (Argentina)',input('inicio','datetime-local','',{required:true})),label('Hasta (Argentina)',input('fin','datetime-local','',{required:true}))),...(d.bloqueos||[]).map(b=>fila(nota(cuando(b.inicio)+' – '+cuando(b.fin)),btn('Desbloquear',ejecutar(null,msg,()=>recargar('desbloquear',{id:b.id})))))));
  }
  bloques.push(calendario(fecha,mes,s=>{fecha=s;mes=fechaUTC(s);seleccion=null;cargar();},m=>{mes=m;pintar();},d.gestor));
  if(d.activa){
   bloques.push(card(h('h3',{},'Horarios disponibles'),nota('Duración: '+d.minutos+' minutos · horario argentino'),(d.slots||[]).length?h('div',{class:'turnos-horas'},...d.slots.map(s=>btn(timeFmt.format(new Date(s)),()=>{seleccion=s;pintar();},seleccion===s?'turnos-elegido':'',{'aria-pressed':seleccion===s}))):nota('No hay disponibilidad para esta fecha.')));
   if(seleccion!==null&&disponible(seleccion))bloques.push(card(h('h3',{},'Confirmar reserva'),nota(cuando(seleccion)),form('Reservar',async fd=>{const pet=mascotaPorId(fd.get('mascota'));if(!pet)throw Error('Registrá una mascota.');const serv=fd.get('servicio');const reserva=await rpc('reservar',{...parametros(),inicio:seleccion,mascota:pet.nombre,servicio:serv});try{await reflejarTurnoAgenda({id:reserva.id,mascotaId:pet.id,mascotaNombre:pet.nombre,tipo:'veterinaria',servicio:serv,fecha,hora:timeFmt.format(new Date(seleccion)),estado:'reservado',demo});}catch(e){msg.textContent='Turno registrado, pero no se pudo reflejar en la agenda: '+e.message;}await cargar();cambio();seleccion=null;nombreMascota='';servicio='';pintar();},label('Mascota',elegirMascota(nombreMascota)),label('Servicio',h('select',{name:'servicio',required:true,onchange:e=>servicio=e.currentTarget.value},...d.servicios.map(s=>h('option',{value:s,selected:s===servicio},s)))))));
  }else bloques.push(nota('No recibe reservas públicas en este momento.'));
  bloques.push(card(h('h3',{},d.gestor?'Reservas del día':'Mis reservas'),...(d.turnos||[]).map(t=>h('div',{class:'turnos-reserva'},fila(h('strong',{},franja(t)),distintivo(t.estado)),h('p',{},t.mascota+' · '+t.servicio),t.estado==='reservado'&&(d.gestor||puedeCancelar(t))?btn('Cancelar',ejecutar(null,msg,async()=>{if(confirm('¿Cancelar reserva?'))await recargar('cancelar',{id:t.id});}),'turnos-peligro'):null,d.gestor&&t.estado==='reservado'&&Date.parse(t.inicio)>Date.now()?form('Reprogramar',fd=>recargar('reprogramar',{id:t.id,inicio:fd.get('inicio')}),label('Nuevo horario',input('inicio','datetime-local',local(t.inicio),{required:true}))):null,d.gestor&&t.estado==='reservado'&&Date.parse(t.inicio)<=Date.now()?btn('Marcar atendido',ejecutar(null,msg,()=>recargar('atender',{id:t.id}))):null))));
  cuerpo.replaceChildren(...bloques);
 }
 function pintar(){
  if(!datos||cargando)return;
  const d=datos, bloques=[];
  if(d.gestionada){pintarGestionada();return;}
  if(d.puede_habilitar)bloques.push(card(h('strong',{},d.activa?'Agenda habilitada':'Agenda deshabilitada'),nota('El responsable decide si este servicio recibe reservas.'),btn(d.activa?'Deshabilitar nuevas reservas':'Habilitar agenda',ejecutar(null,msg,async()=>{if(!d.activa&&!confirm('¿Confirmás que el titular autorizó habilitar los turnos de este servicio?'))return;await rpc('habilitar',{perfil,tipo,habilitada:!d.activa});await cargar();msg.textContent='Configuración guardada.';}))));
  bloques.push(calendario(fecha,mes,s=>{fecha=s;mes=fechaUTC(s);seleccion=null;msg.textContent='';cargar();},m=>{mes=m;pintar();},d.gestor));
  if(d.activa){
   const dur=h('select',{'aria-label':'Duración del turno',onchange:e=>{duracion=Number(e.currentTarget.value);seleccion=null;pintar();}},[1,2,3,4].map(n=>h('option',{value:n,selected:n===duracion},n+' '+(n===1?'hora':'horas'))));
   const slots=h('div',{class:'turnos-horas',role:'group','aria-label':'Horarios disponibles'});
   for(let hh=9;hh<20;hh++){
    const libre=disponible(hh);const ocupado=(datos.ocupados||[]).some(o=>hh<o.hora+o.duracion&&hh+1>o.hora);const pasado=Date.parse(fecha+'T'+hora(hh)+':00-03:00')<=Date.now();
    const texto=libre?'Libre':ocupado?'Ocupado':pasado?'Pasado':'Sin bloque';const b=btn(hora(hh),()=>{seleccion=hh;pintar();},seleccion===hh?'turnos-elegido':'',{disabled:!libre,'aria-pressed':seleccion===hh,'aria-label':hora(hh),title:texto});b.append(h('small',{},texto));slots.append(b);
   }
   bloques.push(card(h('h3',{},'Elegí un horario'),nota('Horario de prueba: 09:00 a 20:00 · Argentina'),label('Duración',dur),slots,nota('Los horarios grises no están disponibles para la duración elegida.')));
   if(seleccion!==null&&disponible(seleccion)){
    const mascota=elegirMascota(nombreMascota);
    const opciones=h('select',{name:'servicio',required:true,onchange:e=>{servicio=e.currentTarget.value;}},servicios[tipo].map(s=>h('option',{value:s,selected:s===(servicio||servicios[tipo][0])},s)));
    const confirmar=h('form',{class:'turnos-form',onsubmit:async e=>{
      e.preventDefault();const f=e.currentTarget,b=f.querySelector('button[type=submit]');if(b.disabled)return;b.disabled=true;msg.textContent='Reservando…';
      try{const fd=new FormData(f),pet=mascotaPorId(fd.get('mascota'));if(!pet)throw Error('Registrá una mascota para reservar.');const hElegida=hora(seleccion),dia=fecha,serv=fd.get('servicio');const reserva=await rpc('reservar',{...parametros(),hora:seleccion,duracion,mascota:pet.nombre,servicio:serv});let advertencia='';try{await reflejarTurnoAgenda({id:reserva.id,mascotaId:pet.id,mascotaNombre:pet.nombre,tipo:'veterinaria',servicio:serv,fecha:dia,hora:hElegida,estado:'reservado',demo});}catch(e){advertencia=' Turno confirmado, pero no se agregó a la agenda privada: '+e.message;}nombreMascota='';servicio='';seleccion=null;await cargar();cambio();msg.textContent='Turno confirmado.'+(advertencia||' También figura en la agenda de '+pet.nombre+'.');}
      catch(err){msg.textContent=err.message;await cargar();}finally{b.disabled=false;}
    }},h('h3',{},'Confirmar turno'),h('strong',{},fecha+' · '+hora(seleccion)+' a '+hora(seleccion+duracion)),label('Mascota',mascota),label('Servicio',opciones),demo?nota('Reserva ficticia, únicamente para probar Mimos.'):nota('La reserva queda registrada en la agenda del profesional.'),h('button',{type:'submit',class:'turnos-boton turnos-primario'},'Confirmar reserva'));
    bloques.push(card(confirmar));
   }
  }else bloques.push(nota('Este servicio todavía no recibe reservas.'));
  const lista=d.turnos||[];
  bloques.push(card(h('h3',{},d.gestor?'Agenda del día · gestión':'Mis turnos del día'),nota(d.gestor?'Solo el responsable autorizado o administrador ve el listado completo.':'Los datos de otros clientes no son visibles.'),...(!lista.length?[nota('No hay turnos en esta fecha.')]:lista.map(t=>{
   const controles=[];
   if(t.estado==='reservado'&&(d.gestor||puedeCancelar(t)))controles.push(btn('Cancelar',ejecutar(null,msg,async()=>{if(!confirm('¿Cancelar este turno?'))return;await rpc('cancelar',{...parametros(),id:t.id});await cargar();cambio();msg.textContent='Turno cancelado.';}),'turnos-peligro'));
   if(d.gestor&&t.estado==='reservado'&&Date.parse(t.inicio)>Date.now()){
    const actual=Math.round((Date.parse(t.fin)-Date.parse(t.inicio))/3600000);
    const dd=h('select',{'aria-label':'Nueva duración'},[1,2,3,4].map(n=>h('option',{value:n,selected:n===actual},n+' h')));
    controles.push(fila(dd,btn('Guardar duración',ejecutar(null,msg,async()=>{await extra('duracion',{id:t.id,duracion:Number(dd.value)});await cargar();cambio();msg.textContent='Duración actualizada.';}))));
   }
   if(d.gestor&&t.estado==='reservado'&&Date.parse(t.inicio)<=Date.now())controles.push(btn('Marcar atendido',ejecutar(null,msg,async()=>{await rpc('atender',{...parametros(),id:t.id});await cargar();cambio();msg.textContent='Turno atendido.';})));
   return h('div',{class:'turnos-reserva'},fila(h('strong',{},franja(t)),distintivo(t.estado)),h('p',{},t.mascota+' · '+t.servicio),fila(...controles));
  }))));
  cuerpo.replaceChildren(...bloques);
 }
 root.append(portada('Elegí tu turno','Un momento para cuidar a tu mascota.'),nota(demo?'Agenda de demostración · No corresponde a una atención real.':'Reservá un horario de atención. No es un servicio de urgencias.'),tabs,msg,cuerpo);
 cargar();const reloj=setInterval(()=>{if(!root.isConnected){clearInterval(reloj);return;}if(!document.hidden&&!cargando&&!root.querySelector('button[type=submit]:disabled')&&!root.contains(document.activeElement))cargar(true);},30000);return root;
}
export const panelTurnos=turneroPerfil;
export function misTurnosVista(){
 const root=h('section',{class:'turnos-modulo turnos-pagina citas-ui citas-centro'}),estado=h('p',{class:'turnos-estado',role:'status','aria-live':'polite'}),listado=h('div',{class:'citas-lista'},nota('Cargando…')),resumen=h('div',{class:'citas-resumen'}),destacado=h('div',{class:'citas-destacado'});
 let sec=0,registros=[],fallos=[],grupo='proximos',pet='',servicio='';
 const convert=t=>({id:t.id,tipo:t.tipo,mascotaNombre:t.mascota,servicio:t.servicio,fecha:dateFmt.format(new Date(t.inicio)),hora:timeFmt.format(new Date(t.inicio)),estado:t.estado,demo:t.perfil==='demo',lugar:t.nombre,raw:t});
 const filtroMascota=h('select',{'aria-label':'Mascota',onchange:e=>{pet=e.currentTarget.value;pintar();}},h('option',{value:''},'Todas las mascotas'),...cargarMascotas().map(m=>h('option',{value:m.nombre},m.nombre)));
 const filtroServicio=h('select',{'aria-label':'Servicio',onchange:e=>{servicio=e.currentTarget.value;pintar();}},...Object.entries({'':'Todos los servicios',veterinaria:'Veterinaria',paseador:'Paseadores',peluqueria:'Peluquería',adiestramiento:'Adiestramiento',guarderia:'Guardería',traslado:'Traslados'}).map(([v,t])=>h('option',{value:v},t)));
 const filtros=[['proximos','Próximos'],['pendiente','Pendientes'],['historial','Historial'],['todos','Todos']];
 const tabs=h('div',{class:'citas-tabs',role:'group','aria-label':'Filtrar reservas'},...filtros.map(([v,t])=>btn(t,()=>{grupo=v;pintar();},'',{'aria-pressed':String(grupo===v)})));
 const cerrado=t=>['cancelado','rechazado','vencido','completado','atendido'].includes(t.estado)||t.fecha<hoy();
 function pintar(){
  [...tabs.children].forEach((b,i)=>b.setAttribute('aria-pressed',String(filtros[i][0]===grupo)));
  const xs=registros.filter(t=>(!pet||t.mascotaNombre===pet)&&(!servicio||t.tipo===servicio)&&(grupo==='todos'||grupo==='pendiente'&&t.estado==='pendiente'&&!cerrado(t)||grupo==='historial'&&cerrado(t)||grupo==='proximos'&&!cerrado(t))).sort((a,b)=>grupo==='historial'?(b.fecha+b.hora).localeCompare(a.fecha+a.hora):(a.fecha+a.hora).localeCompare(b.fecha+b.hora));
  const pertinentes=registros.filter(t=>(!pet||t.mascotaNombre===pet)&&(!servicio||t.tipo===servicio));
  const proximos=pertinentes.filter(t=>!cerrado(t)).sort((a,b)=>(a.fecha+a.hora).localeCompare(b.fecha+b.hora)),pendientes=proximos.filter(t=>t.estado==='pendiente');
  resumen.replaceChildren(...[['proximos',proximos.length,'Próximos','◷'],['pendiente',pendientes.length,'Pendientes','…'],['historial',pertinentes.filter(cerrado).length,'Historial','✓']].map(([v,n,t,i])=>h('button',{type:'button',class:'citas-stat','aria-pressed':String(grupo===v),onclick:()=>{grupo=v;pintar();}},h('span',{class:'citas-stat-icon','aria-hidden':'true'},i),h('strong',{},String(n)),h('small',{},t))));
  const proximo=proximos[0];
  destacado.replaceChildren(proximo?h('section',{class:'citas-proxima'},h('div',{class:'citas-proxima-cab'},h('span',{class:'citas-kicker'},'PRÓXIMO TURNO'),distintivo(proximo.estado)),h('div',{class:'citas-proxima-datos'},fechaVisual(proximo.fecha),h('div',{},h('h3',{},proximo.servicio||tipoVisual(proximo.tipo)),h('p',{},[proximo.mascotaNombre,proximo.hora,proximo.lugar].filter(Boolean).join(' · ')),proximo.demo?h('small',{class:'citas-demo'},'Simulación · no es una reserva real'):null)),h('button',{type:'button',class:'citas-link',onclick:()=>{grupo='proximos';pintar();listado.scrollIntoView({block:'start'});}},'Ver próximas reservas →')):h('section',{class:'citas-proxima citas-proxima-vacia'},h('span',{class:'citas-kicker'},'TU PRÓXIMO TURNO'),h('h3',{},'Un buen momento para cuidarlos'),nota(fallos.length?'No se pudieron consultar todas las reservas.':'No hay reservas próximas para los filtros seleccionados. Elegí un servicio para comenzar.')));
  listado.replaceChildren(...fallos.map(nota),...(xs.length?xs.map(t=>{
   const raw=t.raw,mascota=cargarMascotas().find(m=>m.id===t.mascotaId||(m.agenda||[]).some(a=>a.turnoId===t.id));
   const reparar=!mascota&&(raw||t.v301)?btn('Vincular agenda',ejecutar(null,estado,async()=>{await reflejarTurnoAgenda(t);estado.textContent='Agenda sincronizada.';pintar();})):null;
   return h('article',{class:'citas-evento','data-tipo':t.tipo},fechaVisual(t.fecha),h('div',{class:'citas-evento-cuerpo'},h('div',{class:'citas-evento-cab'},h('span',{class:'citas-tipo'},iconoTipo(t.tipo)+' '+tipoVisual(t.tipo)),distintivo(t.estado)),h('h3',{},t.servicio||tipoVisual(t.tipo)),h('p',{class:'citas-meta'},[t.hora,t.mascotaNombre,t.lugar].filter(Boolean).join(' · ')),t.demo?h('small',{class:'citas-demo'},'Simulación · no es una reserva real'):null,h('div',{class:'citas-acciones'},mascota?h('a',{href:enlaceAgendaMascota(mascota.id),class:'citas-link'},'Ver agenda →'):null,reparar,raw&&puedeCancelar(raw)?btn('Cancelar',ejecutar(null,estado,async()=>{if(!confirm('¿Cancelar esta reserva?'))return;await rpc('cancelar',{perfil:raw.perfil,tipo:raw.tipo,fecha:t.fecha,id:t.id});await cargar();cambio();}),'turnos-peligro'):null,t.v301&&['pendiente','confirmado'].includes(t.estado)&&Date.parse(t.inicio)>Date.now()?btn('Cancelar',ejecutar(null,estado,async()=>{if(!confirm('¿Cancelar esta reserva?'))return;await agenda301('estado',{id:t.id,estado:'cancelado'});await cargar();cambio();}),'turnos-peligro'):null,!raw&&!t.v301?h('a',{href:t.tipo==='paseador'?'#turnero-demo-paseador':'#turnero-demo-peluqueria',class:'citas-link'},'Gestionar prueba →'):null)));
  }):[h('div',{class:'citas-vacio'},h('span',{'aria-hidden':'true'},'◷'),h('h3',{},'Sin reservas en esta vista'),nota('Podés cambiar los filtros o elegir un servicio.'))]));

 }
 async function cargar(){
  const g=++sec;estado.textContent='Consultando reservas…';
  const [real,demo,nuevos]=await Promise.allSettled([extra('mis_turnos'),listarReservasServicios(),listarReservasNuevas()]);if(g!==sec||!root.isConnected)return;
  registros=[];fallos=[];if(real.status==='fulfilled')registros.push(...(real.value||[]).map(convert));else fallos.push('Turnos veterinarios: '+real.reason?.message);if(demo.status==='fulfilled')registros.push(...demo.value);else fallos.push('Turneros de prueba: '+demo.reason?.message);if(nuevos.status==='fulfilled')registros.push(...nuevos.value);else fallos.push('Nuevas reservas: '+nuevos.reason?.message);
  try{await reconciliarTurnosAgenda(registros);estado.textContent='';}catch(e){estado.textContent='Las reservas se conservan. No se pudo sincronizar la agenda: '+e.message;}
  if(g===sec&&root.isConnected)pintar();
 }
 const serviciosVisual=h('div',{class:'citas-servicios'},...[['#turnero-veterinaria','Veterinaria','Consultas y controles','veterinaria'],['#turnero-peluqueria','Peluquería','Baño y corte','peluqueria'],['#turnero-paseador','Paseadores','Individual o grupal','paseador']].map(([href,t,d,k])=>h('a',{href,class:'citas-servicio','data-tipo':k},h('span',{class:'citas-servicio-icon','aria-hidden':'true'},iconoTipo(k)),h('strong',{},t),h('small',{},d),h('span',{class:'citas-servicio-flecha','aria-hidden':'true'},'↗'))));
 root.append(portada('Turnos','Todo el cuidado de tus mascotas, en un solo lugar.'),resumen,destacado,h('section',{class:'citas-bloque'},h('h2',{},'Reservá un servicio'),serviciosVisual),h('section',{class:'citas-bloque'},h('div',{class:'citas-section-head'},h('h2',{},'Mis reservas'),btn('Actualizar',cargar,'citas-secundario')),tabs,h('div',{class:'citas-filtros'},filtroMascota,filtroServicio),h('a',{href:'#avisos',class:'citas-link'},'Ver notificaciones →'),estado,listado));
 Promise.resolve().then(cargar);return root;
}

export function iniciarAvisosTurnos(){
 const box=h('aside',{class:'turnos-aviso-global',hidden:true,'aria-live':'polite','aria-label':'Notificaciones de turnos'});
 document.body.append(box);
 let revision=0,ocupado=false,visible=null,ocultarTimer=null,cuenta=null;
 const vistos=new Set();
 function ocultar(){clearTimeout(ocultarTimer);ocultarTimer=null;visible=null;box.hidden=true;box.replaceChildren();}
 async function aceptar(a,clave,g){
  if(g!==revision||visible!==clave)return;
  vistos.add(clave);ocultar();
  try{await extra('leer_aviso',{id:a.id,clase:a.clase});}catch(e){console.warn('No se pudo marcar el aviso como leído',e.message);}
 }
 async function actualizar(){
  if(ocupado||document.hidden||!sb||visible)return;ocupado=true;const g=revision;
  try{
   const s=await resultado(sb.auth.getSession());if(g!==revision)return;
   const id=s?.session?.user?.id;if(!id){ocultar();return;}const preferencias=leerPreferenciasAvisos(id);if(!preferencias.turnos||horarioSilencioso(preferencias)){ocultar();return;}if(cuenta!==id){vistos.clear();cuenta=id;}
   const ns=await extra('avisos');if(g!==revision)return;
   const claveDe=a=>String(a.id)+':'+a.clase;
   const a=ns.find(n=>!n.leido_en&&!vistos.has(claveDe(n)));if(!a)return;
   const clave=claveDe(a);visible=clave;
   box.replaceChildren(h('strong',{},alertaTexto(a)),h('p',{},a.mascota+' · '+a.servicio+' · '+cuando(a.inicio)),fila(h('a',{href:'./#turnos',class:'turnos-boton',onclick:()=>{aceptar(a,clave,g);}},'Mis turnos'),btn('Aceptar',()=>aceptar(a,clave,g))));box.hidden=false;
   ocultarTimer=setTimeout(()=>{vistos.add(clave);ocultar();},6000);
  }catch(e){if(g===revision)ocultar();}finally{ocupado=false;}
 }
 if(!sb)return;
 sb.auth.onAuthStateChange((event,session)=>{if(event==='SIGNED_OUT'||session?.user?.id!==cuenta){revision++;ocultar();vistos.clear();cuenta=session?.user?.id||null;}if(event!=='SIGNED_OUT')setTimeout(actualizar,0);});
 const timer=setInterval(actualizar,30000);
 window.addEventListener('mimo-turnos-cambio',actualizar);
 window.addEventListener('mimo-preferencias-avisos',()=>{revision++;ocultar();setTimeout(actualizar,0);});
 document.addEventListener('visibilitychange',()=>{if(!document.hidden)actualizar();});
 window.addEventListener('pagehide',()=>{clearInterval(timer);clearTimeout(ocultarTimer);});
 actualizar();
}
