// Centro de avisos: reutiliza las autorizaciones y los registros de lectura existentes.
import {h} from './seguridad.js?v=15';
import {sb,resultado} from './supabase.js?v=11';
import {calcularAvisos} from './avisos-mascotas.js?v=30';
import {misNotificacionesRescates,marcarNotificacionRescate} from './rescate-api.js?v=2';
const arr=x=>Array.isArray(x)?x:[];
const turnos=(accion,datos={})=>resultado(sb.rpc('mimo_turnos_extra',{accion,datos}));
const chats=()=>resultado(sb.rpc('mimo_v13',{accion:'chats',datos:{}}));
const tabla=()=>sb.from('mimo_avisos_mascota_leidos');
const card=(...c)=>h('article',{class:'tarjeta'},...c);
const nota=t=>h('p',{class:'suave'},t);
const btn=(t,fn,props={})=>h('button',{type:'button',class:'chip',onclick:fn,...props},t);
async function cuidados(uid){
 const row=await resultado(sb.from('mimo_cuenta_datos').select('contenido').eq('propietario',uid).eq('clave','mimo_mascotas').maybeSingle());
 const avisos=calcularAvisos(row?.contenido),leidos=new Set();
 for(let i=0;i<avisos.length;i+=30){const rs=await resultado(tabla().select('clave').eq('usuario_id',uid).in('clave',avisos.slice(i,i+30).map(x=>x.clave)));for(const r of rs)leidos.add(r.clave);}
 return avisos.map(a=>({cat:'Cuidados',titulo:a.titulo,detalle:a.mascota+' · '+a.tipo,fecha:a.momento,leido:leidos.has(a.clave),href:'./?mascota='+encodeURIComponent(a.mascotaId)+'&seccion='+(a.tipo==='Salud'?'Salud':'Agenda')+'#mascota',leer:async()=>{const r=await tabla().insert({usuario_id:uid,clave:a.clave});if(r.error&&r.error.code!=='23505')throw Error(r.error.message);window.dispatchEvent(new Event('mimo-agenda-cambio'));}}));
}
export function vistaAvisos(){
 const root=h('section',{class:'mimo-pila'}),lista=h('div',{class:'mimo-pila'}),status=h('p',{role:'status',class:'suave'});let filtro='Todas',soloNuevos=true,datos=[],errores=[],revision=0;
 const categorias=['Todas','Cuidados','Turnos','Protección animal','Mensajes'];
 const tabs=h('div',{class:'fila',role:'group','aria-label':'Categorías de avisos'},...categorias.map(c=>btn(c,()=>{filtro=c;pintar();},{'aria-pressed':String(c===filtro)})));
 const toggle=btn('Ver historial',()=>{soloNuevos=!soloNuevos;pintar();});
 function pintar(){
  [...tabs.children].forEach(b=>b.setAttribute('aria-pressed',String(b.textContent===filtro)));toggle.textContent=soloNuevos?'Ver historial':'Solo nuevos';
  const xs=datos.filter(x=>(filtro==='Todas'||x.cat===filtro)&&(!soloNuevos||!x.leido)).sort((a,b)=>(b.fecha||0)-(a.fecha||0));
  lista.replaceChildren(...errores.filter(x=>filtro==='Todas'||filtro===x.cat).map(x=>nota(x.cat+': no se pudo consultar. '+x.error)),...(xs.length?xs.map(x=>card(h('strong',{},x.cat+' · '+x.titulo),nota(x.detalle),x.fecha?nota(new Date(x.fecha).toLocaleString('es-AR')):null,h('div',{class:'fila'},h('a',{href:x.href,class:'chip'},'Abrir'),x.leer&&!x.leido?btn('Marcar leído',async e=>{const b=e.currentTarget;b.disabled=true;try{await x.leer();x.leido=true;pintar();}catch(err){status.textContent=err.message;b.disabled=false;}}):x.leido?nota('Leído'):null))):[nota('No hay avisos para este filtro.')]));
  status.textContent=datos.filter(x=>!x.leido).length+' avisos sin leer';
 }
 async function cargar(){
  const n=++revision;status.textContent='Consultando avisos…';
  try{const {session}=await resultado(sb.auth.getSession());if(n!==revision)return;const uid=session?.user?.id;if(!uid)throw Error('Iniciá sesión.');
   const r=await Promise.allSettled([cuidados(uid),turnos('avisos').then(rows=>arr(rows).map(a=>({cat:'Turnos',titulo:({reserva:'Turno reservado',recordatorio:'Recordatorio de turno',inicio:'Hora del turno'})[a.clase]||'Aviso de turno',detalle:[a.mascota,a.servicio,a.nombre].filter(Boolean).join(' · '),fecha:Date.parse(a.inicio)||0,leido:!!a.leido_en,href:'#turnos',leer:async()=>{await turnos('leer_aviso',{id:a.id,clase:a.clase});window.dispatchEvent(new Event('mimo-turnos-cambio'));}}))),misNotificacionesRescates().then(rows=>arr(rows).map(a=>({cat:'Protección animal',titulo:a.tipo==='avistamiento'?'Nuevo avistamiento sin verificar':a.tipo==='colaboracion'?'Invitación a colaborar':'Novedades',detalle:a.contenido,fecha:Date.parse(a.creado_en)||0,leido:!!a.leido_en,href:'#rescate/caso/'+encodeURIComponent(a.caso_id),leer:()=>marcarNotificacionRescate(a.id)}))),chats().then(rows=>arr(rows).filter(a=>a.estado==='aceptado'&&Number(a.pendientes)>0||a.estado==='solicitud'&&a.iniciador!==uid).map(a=>({cat:'Mensajes',titulo:a.nombre||'Conversación',detalle:a.estado==='solicitud'?'Solicitud pendiente':Number(a.pendientes)+' mensaje(s) sin leer',fecha:0,leido:false,href:'./social-v13.html?vista=mensajes'})))]);
   if(n!==revision||!root.isConnected)return;datos=[];errores=[];r.forEach((x,i)=>{if(x.status==='fulfilled')datos.push(...x.value);else errores.push({cat:categorias[i+1],error:x.reason?.message||'Error'});});pintar();
  }catch(e){if(n===revision)status.textContent=e.message;}
 }
 root.append(h('h1',{},'Notificaciones'),nota('Turnos, cuidados, rescates y conversaciones en un solo lugar.'),tabs,h('div',{class:'fila'},toggle,btn('Actualizar',cargar)),status,lista);cargar();return root;
}
