// Turneros de peluquería y paseadores: piloto privado por cuenta.
// Los socios pueden probar ambos roles; NO son reservas compartidas con profesionales reales.
import {h} from './seguridad.js?v=15';
import {sb,resultado} from './supabase.js?v=11';
import {cargarMascotas,fechaLocal} from './mascotas.js?v=80';
import {miniaturaMascota} from './foto-mascota.js?v=48';
import {reflejarTurnoAgenda,enlaceAgendaMascota} from './agenda-turneros.js?v=80';

const TABLA='mimo_turneros_demo';
const TITULOS={paseador:'Paseadores',peluqueria:'Peluquería'};
const SERVICIOS={
 paseador:[
  {id:'individual30',nombre:'Paseo individual · 30 min',minutos:30,cupos:1,modo:'manual'},
  {id:'grupal60',nombre:'Paseo grupal · 60 min',minutos:60,cupos:4,modo:'manual'},
  {id:'individual60',nombre:'Paseo individual · 60 min',minutos:60,cupos:1,modo:'manual'}
 ],
 peluqueria:[
  {id:'bano',nombre:'Baño',minutos:45,cupos:1,modo:'manual'},
  {id:'corte',nombre:'Corte',minutos:60,cupos:1,modo:'manual'},
  {id:'completo',nombre:'Baño y corte',minutos:90,cupos:1,modo:'manual'},
  {id:'higiene',nombre:'Higiene y cepillado',minutos:45,cupos:1,modo:'manual'}
 ]
};
const ahora=()=>new Date();
const zona='America/Argentina/Cordoba';
const fechaZona=()=>new Intl.DateTimeFormat('sv-SE',{timeZone:zona,year:'numeric',month:'2-digit',day:'2-digit'}).format(new Date());
const horaZona=()=>new Intl.DateTimeFormat('es-AR',{timeZone:zona,hour:'2-digit',minute:'2-digit',hourCycle:'h23'}).format(new Date());
const diaSemana=fecha=>{const d=new Date(fecha+'T12:00:00Z').getUTCDay();return d===0?7:d;};
const minutos=h=>Number(h.slice(0,2))*60+Number(h.slice(3,5));
const hora=n=>String(Math.floor(n/60)).padStart(2,'0')+':'+String(n%60).padStart(2,'0');
const diaValido=s=>/^\d{4}-\d{2}-\d{2}$/.test(s)&&new Date(s+'T12:00:00Z').toISOString().slice(0,10)===s;
const instante=(f,h)=>Date.parse(f+'T'+h+':00-03:00');
const pendiente=r=>r.estado==='pendiente'&&(!r.vence||Date.parse(r.vence)>Date.now());
const estadoVigente=r=>r.estado==='pendiente'&&!pendiente(r)?'vencido':r.estado;
const ocupante=r=>['confirmado','pendiente'].includes(estadoVigente(r));
const nota=s=>h('p',{class:'suave'},s);
const card=(...hijos)=>h('article',{class:'especial-card turno-demo-card'},...hijos);
const fila=(...items)=>h('div',{class:'fila turno-demo-fila'},...items);
const boton=(texto,funcion,clase='chip',attrs={})=>h('button',{type:'button',class:clase,onclick:funcion,...attrs},texto);
const campo=(texto,el)=>h('label',{class:'mimo-campo'},texto,el);
const opciones=(items,actual)=>items.map(x=>h('option',{value:x.id,selected:x.id===actual},x.nombre));
const copia=v=>JSON.parse(JSON.stringify(v));
const defecto=()=>({v:1,perfiles:Object.fromEntries(Object.keys(TITULOS).map(t=>[t,{dias:[1,2,3,4,5,6],desde:'09:00',hasta:'19:00',servicios:copia(SERVICIOS[t])}])),reservas:[]});
async function usuario(){
 const x=await resultado(sb.auth.getUser());
 if(!x.user?.id)throw Error('Iniciá sesión para probar el turnero.');
 return x.user.id;
}
async function leer(){
 const uid=await usuario();
 const fila=await resultado(sb.from(TABLA).select('revision,contenido').eq('propietario',uid).maybeSingle());
 const contenido=fila?.contenido&&Array.isArray(fila.contenido.reservas)?fila.contenido:defecto();
 return {uid,revision:fila?Number(fila.revision):null,contenido};
}
async function guardar(modelo,contenido){
 let fila;
 if(modelo.revision===null){
  const res=await sb.from(TABLA).insert({propietario:modelo.uid,contenido}).select('revision').single();
  if(res.error?.code==='23505')throw Error('El turnero se modificó en otro dispositivo. Actualizá la pantalla.');
  if(res.error)throw Error(res.error.message);
  fila=res.data;
 }else{
  fila=await resultado(sb.from(TABLA).update({contenido,revision:modelo.revision+1,actualizado_en:new Date().toISOString()}).eq('propietario',modelo.uid).eq('revision',modelo.revision).select('revision').maybeSingle());
  if(!fila)throw Error('El turnero se modificó en otro dispositivo. Actualizá la pantalla para no sobrescribir cambios.');
 }
 modelo.revision=Number(fila.revision);modelo.contenido=contenido;
 window.dispatchEvent(new Event('mimo-turnos-cambio'));
}
function servicioDe(m,tipo,id){return (m.contenido.perfiles[tipo]?.servicios||[]).find(s=>s.id===id);}
function solapa(r,tipo,svc){return {id:r.id,mascotaId:r.mascotaId,mascotaNombre:r.mascotaNombre,servicio:svc.nombre,tipo,fecha:r.fecha,hora:r.hora,estado:estadoVigente(r),demo:true};}
function libre(m,tipo,servicio,fecha,h){
 const conf=m.contenido.perfiles[tipo],d=diaSemana(fecha),inicio=minutos(h),fin=inicio+servicio.minutos;
 if(!conf.dias.includes(d)||inicio<minutos(conf.desde)||fin>minutos(conf.hasta)||instante(fecha,h)<=Date.now())return false;
 const de=m.contenido.reservas.filter(r=>r.tipo===tipo&&r.fecha===fecha&&ocupante(r));
 for(const r of de){
  const otro=servicioDe(m,tipo,r.servicioId);
  if(!otro)continue;
  const ini=minutos(r.hora),fini=ini+otro.minutos;
  if(inicio>=fini||fin<=ini)continue;
  if(servicio.id!==r.servicioId||inicio!==ini||fin!==fini||servicio.cupos===1)return false;
 }
 return de.filter(r=>r.servicioId===servicio.id&&r.hora===h).length<servicio.cupos;
}
function horasDisponibles(m,tipo,servicio,fecha){
 if(!diaValido(fecha)||fecha<fechaZona())return [];
 const desde=minutos(m.contenido.perfiles[tipo].desde),hasta=minutos(m.contenido.perfiles[tipo].hasta),out=[];
 for(let x=desde;x+servicio.minutos<=hasta;x+=15){
  const h=hora(x);if(libre(m,tipo,servicio,fecha,h))out.push(h);
 }
 return out;
}
function ejecutar(msg,fn){
 return async e=>{
  const b=e.currentTarget;if(b.disabled)return;b.disabled=true;msg.textContent='Guardando…';
  try{const texto=await fn();msg.textContent=texto||'Guardado.';}
  catch(err){msg.textContent='No se pudo completar: '+(err.message||err);}
  finally{b.disabled=false;}
 };
}
export function turneroServicios(tipo='paseador'){
 if(!TITULOS[tipo])throw Error('Tipo de turnero inválido');
 const root=h('section',{class:'mimo-pila turnos-modulo turno-demo-pagina citas-ui citas-servicio-pagina'});
 const mensaje=h('p',{class:'turnos-estado',role:'status','aria-live':'polite'});
 const contenido=h('div',{},nota('Cargando agenda de prueba…'));
 let modelo=null,fecha=fechaZona(),seleccionServicio=SERVICIOS[tipo][0].id,seleccionHora='',mascotaElegida='',panel='reserva';
 const subtitulo=tipo==='paseador'?'Paseos individuales, grupales y cupos.':'Baños, cortes, duración y horarios.';
 function render(){
  if(!modelo)return;
  const cfg=modelo.contenido.perfiles[tipo],serv=servicioDe(modelo,tipo,seleccionServicio)||cfg.servicios[0];
  seleccionServicio=serv.id;
  let mascotas=[];try{mascotas=cargarMascotas()}catch(e){mensaje.textContent=e.message;}
  if(!mascotas.some(m=>m.id===mascotaElegida))mascotaElegida=mascotas[0]?.id||'';
  const horas=horasDisponibles(modelo,tipo,serv,fecha);
  if(!horas.includes(seleccionHora))seleccionHora=horas[0]||'';
  const reservas=modelo.contenido.reservas.filter(r=>r.tipo===tipo).sort((a,b)=>(a.fecha+a.hora).localeCompare(b.fecha+b.hora));
  const header=h('div',{class:'citas-bloque'},h('header',{class:'citas-hero'},h('div',{},h('span',{class:'citas-kicker'},'TURNERO DE PRUEBA'),h('h2',{class:'citas-titulo'},TITULOS[tipo]),h('p',{},subtitulo)),h('img',{src:'./Imágenes/cuidados/'+tipo+'.svg',alt:''})),h('p',{class:'citas-demo-aviso'},'PRUEBA ABIERTA: cualquier cuenta de MIMOS puede probar reservas y gestión de su propia agenda ficticia. Más adelante se aplicarán los permisos y la verificación de cada profesional. Ningún turno de esta pantalla reserva atención real.'));
  const tabs=h('div',{class:'citas-tabs',role:'group','aria-label':'Modo de prueba'},boton('Reservar',()=>{panel='reserva';render();},'chip',{'aria-pressed':String(panel==='reserva')}),boton('Agenda profesional',()=>{panel='gestion';render();},'chip',{'aria-pressed':String(panel==='gestion')}));
  const cuerpo=panel==='reserva'?vistaReserva(mascotas,serv,horas,reservas):vistaGestion(cfg,reservas);
  contenido.replaceChildren(header,tabs,cuerpo,card(h('h3',{},'Mis reservas de prueba'),...(!reservas.length?[nota('Todavía no hay solicitudes. Probalas sin crear citas reales.')]:reservas.map(r=>resumenReserva(r,true)))));
 }
 function resumenReserva(r,usuarioVista=false){
  const s=servicioDe(modelo,tipo,r.servicioId)||{nombre:'Servicio retirado'};
  const est=estadoVigente(r);
  const botones=[];
  if(usuarioVista&&['pendiente','confirmado'].includes(est))botones.push(boton('Cancelar',ejecutar(mensaje,()=>estadoReserva(r.id,'cancelado')),'chip'));
  if(!usuarioVista&&est==='pendiente')botones.push(boton('Confirmar',ejecutar(mensaje,()=>estadoReserva(r.id,'confirmado')),'btn'),boton('Rechazar',ejecutar(mensaje,()=>estadoReserva(r.id,'rechazado'))));
  if(!usuarioVista&&est==='confirmado')botones.push(boton('Marcar completado',ejecutar(mensaje,()=>estadoReserva(r.id,'completado'))));
  return h('article',{class:'citas-evento','data-tipo':tipo},h('div',{class:'citas-fecha'},h('strong',{},r.fecha.slice(8,10)),h('small',{},new Intl.DateTimeFormat('es-AR',{month:'short',timeZone:'UTC'}).format(new Date(r.fecha+'T12:00:00Z')).replace('.',''))),h('div',{class:'citas-evento-cuerpo'},h('div',{class:'citas-evento-cab'},h('span',{class:'citas-tipo'},'PRUEBA'),h('span',{class:'citas-estado','data-estado':est},({confirmado:'Confirmado',pendiente:'Pendiente',cancelado:'Cancelado',rechazado:'Rechazado',vencido:'Vencido',completado:'Completado'})[est]||est)),h('h3',{},s.nombre),nota(r.hora+' · '+r.mascotaNombre),usuarioVista?h('a',{href:enlaceAgendaMascota(r.mascotaId),class:'citas-link'},'Ver agenda →'):null,fila(...botones)));
 }
 function vistaReserva(mascotas,s,horas,reservas){
  if(!mascotas.length)return card(h('h3',{},'Primero registrá tu mascota'),nota('Para que la reserva aparezca en la agenda privada, elegí una mascota real de tu cuenta.'),h('a',{href:'#mascota',class:'btn'},'Ir a Mis mascotas'));
  const elegida=mascotas.find(m=>m.id===mascotaElegida);
  const prev=elegida?h('div',{class:'turno-demo-mascota'},miniaturaMascota(elegida),h('span',{},elegida.nombre)):null;
  return card(h('h2',{},'Elegí un turno'),prev,
   campo('Mascota',h('select',{onchange:e=>{mascotaElegida=e.currentTarget.value;render();},'aria-label':'Mascota'},...opciones(mascotas,mascotaElegida))),
   h('h3',{},'Elegí el servicio'),h('div',{class:'citas-opciones',role:'group','aria-label':'Servicio'},...modelo.contenido.perfiles[tipo].servicios.map(x=>h('button',{type:'button',class:'citas-opcion','aria-pressed':String(x.id===seleccionServicio),onclick:()=>{seleccionServicio=x.id;render();}},h('strong',{},x.nombre),h('small',{},x.minutos+' min · '+x.cupos+' cupo(s)')))),
   nota('Duración: '+s.minutos+' min · Cupos: '+s.cupos+' · Confirmación '+(s.modo==='auto'?'automática':'manual')),
   campo('Fecha',h('input',{type:'date',value:fecha,min:fechaZona(),onchange:e=>{fecha=e.currentTarget.value;render();}})),
   h('h3',{},'Horarios disponibles'),horas.length?h('div',{class:'turnos-horas citas-horarios',role:'group','aria-label':'Hora disponible'},...horas.map(hh=>h('button',{type:'button',class:'turnos-boton','aria-pressed':String(hh===seleccionHora),onclick:e=>{seleccionHora=hh;for(const b of e.currentTarget.parentElement.children)b.setAttribute('aria-pressed',String(b.textContent===hh));}},hh))):nota('Sin disponibilidad para esta fecha.'),
   nota(s.modo==='manual'?'La solicitud de prueba retendrá provisoriamente un cupo durante 12 horas.':'La reserva se confirma de inmediato, solo dentro de esta simulación.'),
   boton(s.modo==='auto'?'Simular reserva confirmada':'Enviar solicitud de prueba',ejecutar(mensaje,()=>reservar(s)), 'btn',{disabled:!seleccionHora||!mascotaElegida}));
 }
 function vistaGestion(cfg,reservas){
  const pendientes=reservas.filter(r=>estadoVigente(r)==='pendiente');
  const tabla=card(h('h2',{},'Solicitudes pendientes · '+pendientes.length),...(!pendientes.length?[nota('No hay solicitudes pendientes.')]:pendientes.map(r=>resumenReserva(r,false))));
  const horario=card(h('h3',{},'Días y horarios de atención'),
    h('form',{class:'turnos-form',onsubmit:async e=>{
      e.preventDefault();const f=e.currentTarget,fd=new FormData(f),b=f.querySelector('button[type=submit]');
      await ejecutar(mensaje,async()=>{
       const dias=fd.getAll('dias').map(Number),desde=String(fd.get('desde')),hasta=String(fd.get('hasta'));
       if(!dias.length||!dias.every(d=>d>=1&&d<=7)||!/^([01]\d|2[0-3]):[0-5]\d$/.test(desde)||!/^([01]\d|2[0-3]):[0-5]\d$/.test(hasta)||minutos(hasta)<=minutos(desde)||minutos(hasta)-minutos(desde)>840)throw Error('Elegí días y un horario válido.');
       const next=copia(modelo.contenido);Object.assign(next.perfiles[tipo],{dias,desde,hasta});
       await guardar(modelo,next);render();return 'Días y horarios de prueba actualizados.';
      })({currentTarget:b});
    }},
    h('fieldset',{},h('legend',{},'Días de atención'),...['Lun','Mar','Mié','Jue','Vie','Sáb','Dom'].map((dia,i)=>campo(dia,h('input',{type:'checkbox',name:'dias',value:i+1,checked:cfg.dias.includes(i+1)})))),
    campo('Desde',h('input',{type:'time',name:'desde',value:cfg.desde,required:true})),
    campo('Hasta',h('input',{type:'time',name:'hasta',value:cfg.hasta,required:true})),
    h('button',{type:'submit',class:'btn'},'Guardar disponibilidad')));
  const forms=cfg.servicios.map(serv=>card(h('h3',{},serv.nombre),h('form',{class:'turnos-form',onsubmit:e=>{
   e.preventDefault();const fd=new FormData(e.currentTarget),data={
     modo:String(fd.get('modo')),minutos:Number(fd.get('minutos')),cupos:Number(fd.get('cupos'))};
   const button=e.currentTarget.querySelector('button[type=submit]');
   ejecutar(mensaje,async()=>{if(!['auto','manual'].includes(data.modo)||data.minutos<15||data.minutos>240||data.minutos%15||data.cupos<1||data.cupos>12)throw Error('Revisá duración, cupos y confirmación.');
    const next=copia(modelo.contenido);const s=next.perfiles[tipo].servicios.find(x=>x.id===serv.id);Object.assign(s,data);await guardar(modelo,next);render();return 'Configuración guardada en tu cuenta de prueba.';} )({currentTarget:button});
  }},
  campo('Confirmación',h('select',{name:'modo'},h('option',{value:'manual',selected:serv.modo==='manual'},'Aprobación manual'),h('option',{value:'auto',selected:serv.modo==='auto'},'Automática'))),
  campo('Duración (minutos)',h('input',{name:'minutos',type:'number',min:15,max:240,step:15,value:serv.minutos,required:true})),
  campo('Cupos simultáneos',h('input',{name:'cupos',type:'number',min:1,max:12,step:1,value:serv.cupos,required:true})),
  h('button',{type:'submit',class:'btn'},'Guardar servicio'))));
  return h('div',{class:'mimo-pila'},tabla,card(h('h2',{},'Agenda del profesional · simulación'),nota('Esta vista es de prueba y solo administra los turnos asociados a tu propia cuenta. No permite ver ni modificar datos de otros usuarios.'),...reservas.filter(r=>estadoVigente(r)==='confirmado').map(r=>resumenReserva(r,false))),horario,...forms);
 }
 async function reservar(s){
  if(!diaValido(fecha)||fecha<fechaZona()||!seleccionHora||!libre(modelo,tipo,s,fecha,seleccionHora))throw Error('Ese horario ya no está disponible.');
  const mascota=cargarMascotas().find(m=>m.id===mascotaElegida);
  if(!mascota)throw Error('La mascota ya no está en tu cuenta.');
  const desde=instante(fecha,seleccionHora),hasta=desde+s.minutos*60000;
  if(modelo.contenido.reservas.some(r=>r.mascotaId===mascota.id&&ocupante(r)&&instante(r.fecha,r.hora)<hasta&&instante(r.fecha,r.hora)+((servicioDe(modelo,r.tipo,r.servicioId)?.minutos||60)*60000)>desde))throw Error('Tu mascota ya tiene un turno de prueba superpuesto.');
  const id=crypto.randomUUID(),r={id,tipo,servicioId:s.id,mascotaId:mascota.id,mascotaNombre:mascota.nombre,fecha,hora:seleccionHora,estado:s.modo==='auto'?'confirmado':'pendiente',creado:new Date().toISOString(),vence:s.modo==='manual'?new Date(Date.now()+12*3600000).toISOString():null};
  const next=copia(modelo.contenido);next.reservas.push(r);
  if(next.reservas.length>200)throw Error('Llegaste al límite de 200 reservas de prueba en tu cuenta.');
  await guardar(modelo,next);
  try{await reflejarTurnoAgenda(solapa(r,tipo,s));}
  catch(e){render();throw Error('La solicitud de prueba quedó guardada, pero no se pudo reflejar en la agenda: '+e.message);}
  render();
  return s.modo==='auto'?'Reserva de prueba confirmada y añadida a la agenda de '+mascota.nombre+'.':'Solicitud de prueba pendiente y añadida a la agenda de '+mascota.nombre+'.';
 }
 async function estadoReserva(id,estado){
  const r=modelo.contenido.reservas.find(r=>r.id===id&&r.tipo===tipo);
  if(!r)throw Error('Reserva inexistente');
  const actual=estadoVigente(r);
  if(!(['pendiente','confirmado'].includes(actual))||(estado==='confirmado'&&actual!=='pendiente')||(estado==='rechazado'&&actual!=='pendiente')||(estado==='completado'&&actual!=='confirmado'))throw Error('La reserva ya cambió de estado.');
  const next=copia(modelo.contenido),item=next.reservas.find(x=>x.id===id);item.estado=estado;
  await guardar(modelo,next);
  const s=servicioDe(modelo,tipo,item.servicioId)||{nombre:'Servicio'};
  try{await reflejarTurnoAgenda(solapa(item,tipo,s));}
  catch(e){render();throw Error('Se actualizó la reserva de prueba, pero no su agenda: '+e.message);}
  render();return 'Estado actualizado también en la agenda privada de '+item.mascotaNombre+'.';
 }
 async function cargar(){
  contenido.replaceChildren(nota('Consultando la agenda de prueba…'));
  try{
   modelo=await leer();
   if(!modelo.contenido.perfiles[tipo].dias.includes(diaSemana(fecha))){for(let n=1;n<=7;n++){const f=new Date(fecha+'T12:00:00Z');f.setUTCDate(f.getUTCDate()+n);const candidate=f.toISOString().slice(0,10);if(modelo.contenido.perfiles[tipo].dias.includes(diaSemana(candidate))){fecha=candidate;break;}}}
   const next=copia(modelo.contenido);let cambios=false;
   for(const r of next.reservas){if(r.estado==='pendiente'&&!pendiente(r)){r.estado='vencido';cambios=true;}}
   if(cambios){await guardar(modelo,next);for(const r of next.reservas.filter(r=>r.estado==='vencido')){try{await reflejarTurnoAgenda(solapa(r,r.tipo,servicioDe(modelo,r.tipo,r.servicioId)||{nombre:'Servicio'}));}catch{}}}
   render();
  }catch(e){contenido.replaceChildren(card(nota('No se pudo abrir el turno de prueba: '+e.message),boton('Reintentar',cargar,'btn')));}
 }
 root.append(contenido,mensaje);cargar();return root;
}
export function misReservasServiciosVista(){
 const root=h('section',{class:'mimo-pila'}),cont=h('div',{},nota('Cargando turnos de prueba…'));
 root.append(h('h2',{},'Paseadores y peluquerías · turnos de prueba'),nota('Los estados se reflejan en la agenda privada de cada mascota. No corresponden a reservas en comercios reales.'),fila(h('a',{href:'#turnero-paseador',class:'chip'},'Paseadores'),h('a',{href:'#turnero-peluqueria',class:'chip'},'Peluquerías')),cont);
 leer().then(m=>{
  const r=m.contenido.reservas.slice().sort((a,b)=>(a.fecha+a.hora).localeCompare(b.fecha+b.hora));
  cont.replaceChildren(...(r.length?r.map(t=>card(h('strong',{},t.mascotaNombre+' · '+(TITULOS[t.tipo]||t.tipo)),nota(t.fecha+' · '+t.hora+' · '+estadoVigente(t)),h('a',{href:enlaceAgendaMascota(t.mascotaId),class:'chip'},'Ver agenda'))):[nota('Todavía no hay reservas de prueba.')]));
 }).catch(e=>cont.replaceChildren(nota('No se pudieron cargar: '+e.message)));
 return root;
}

export async function listarReservasServicios(){const m=await leer();return m.contenido.reservas.map(r=>solapa(r,r.tipo,servicioDe(m,r.tipo,r.servicioId)||{nombre:'Servicio'}));}
