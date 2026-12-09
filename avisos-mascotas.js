// Avisos personales, calculados a partir de la agenda privada de cada mascota.
import {h} from './seguridad.js?v=15';
import {sb,resultado} from './supabase.js?v=11';
import {leerPreferenciasAvisos,horarioSilencioso} from './preferencias-avisos.js?v=2';
const zona='America/Argentina/Cordoba',min=60000;
const diaFmt=new Intl.DateTimeFormat('sv-SE',{timeZone:zona,year:'numeric',month:'2-digit',day:'2-digit'});
const horaFmt=new Intl.DateTimeFormat('es-AR',{timeZone:zona,hour:'2-digit',minute:'2-digit',hourCycle:'h23'});
const dias=['domingo','lunes','martes','miercoles','jueves','viernes','sabado'];
const lista=x=>Array.isArray(x)?x:[];
const texto=x=>String(x??'').trim();
const normal=x=>texto(x).normalize('NFD').replace(/[\u0300-\u036f]/g,'').toLowerCase();
function fechaHora(d,hora){if(!/^\d{4}-\d{2}-\d{2}$/.test(d)||!/^([01]\d|2[0-3]):[0-5]\d$/.test(hora))return NaN;const t=Date.parse(d+'T'+hora+':00-03:00');return Number.isFinite(t)&&diaFmt.format(new Date(t))===d?t:NaN;}
export function calcularAvisos(mascotas,ahora=Date.now()){
 const salida=[],hoy=diaFmt.format(new Date(ahora)),ayer=diaFmt.format(new Date(ahora-86400000)),manana=diaFmt.format(new Date(ahora+86400000));
 function agregar(m,id,d,hora,titulo,tipo,programado=true){
  if(!id||!m.id||!titulo)return;
  const inicio=fechaHora(d,hora||'09:00');if(!Number.isFinite(inicio))return;
  for(const [clase,momento] of (programado&&hora?[['previo',inicio-30*min],['inicio',inicio]]:[['dia',inicio]])){
   if(momento>ahora||momento<ahora-86400000)continue;
   const clave=[m.id,tipo,id,d,hora||'09:00',clase].map(v=>encodeURIComponent(String(v)).replace(/[!'()*]/g,c=>'%'+c.charCodeAt(0).toString(16))).join('|');if(clave.length>240)continue;
   salida.push({clave,mascota:m.nombre||'Mascota',mascotaId:m.id,titulo,tipo,inicio,momento,clase});
  }
 }
 for(const m of lista(mascotas)){
  if(!m||m.demo)continue;
  for(const r of lista(m.agenda)){
   if(r.completado||r.notificar===false||['cancelado','rechazado','vencido','atendido','completado'].includes(r.turnoEstado)||(r.turnoId&&!r.turnoDemo))continue;
   agregar(m,r.id,texto(r.fecha),texto(r.hora),texto(r.titulo||r.tipo),r.tipo==='Paseo'?'Paseo':'Agenda');
  }
  for(const [k,rs] of Object.entries(m.salud||{}))for(const r of lista(rs))if(r.proximaDosis&&r.notificar!==false)agregar(m,r.id,texto(r.proximaDosis),'',texto(r.nombre||r.motivo||k),'Salud',false);
  for(const [i,r] of lista(m.rutinaPaseos).entries()){
   if(r.notificar===false)continue;
   const dia=normal(r.dia);for(const d of [ayer,hoy,manana]){
    const dow=dias[new Date(d+'T12:00:00Z').getUTCDay()];if(dia!==dow&&dia!==dow.slice(0,3)&&dia!=='todos los dias'&&dia!=='todos'&&dia!=='diario')continue;
    agregar(m,r.id||'rutina-'+i,d,texto(r.hora),'Paseo programado'+(r.min?' · '+r.min+' min':''),'Paseo');
   }
  }
 }
 return [...new Map(salida.map(a=>[a.clave,a])).values()].sort((a,b)=>b.momento-a.momento);
}
const tabla=()=>sb.from('mimo_avisos_mascota_leidos');
export function iniciarAvisosMascotas(){
 if(!sb)return;
 const box=h('aside',{class:'mascota-aviso-global',hidden:true,'aria-live':'polite','aria-label':'Avisos de agenda y paseos'});document.body.append(box);
 let revision=0,ocupado=false,mostrado='',cuenta='';
 async function actualizar(){
  if(ocupado||document.hidden)return;ocupado=true;const v=revision;
  try{
   const {session}=await resultado(sb.auth.getSession());if(v!==revision)return;
   const u=session?.user?.id;if(!u){box.hidden=true;box.replaceChildren();mostrado='';return;}cuenta=u;
   const f=await resultado(sb.from('mimo_cuenta_datos').select('contenido').eq('propietario',u).eq('clave','mimo_mascotas').maybeSingle());if(v!==revision)return;
   const prefs=leerPreferenciasAvisos(u);
   if(horarioSilencioso(prefs)){box.hidden=true;box.replaceChildren();mostrado='';return;}
   const avisos=calcularAvisos(f?.contenido).filter(a=>a.tipo==='Salud'?prefs.salud:a.tipo==='Paseo'?prefs.paseos:prefs.agenda);
   const keys=avisos.map(a=>a.clave);
   const leidos=new Set();
   for(let i=0;i<keys.length;i+=30){const rs=await resultado(tabla().select('clave').eq('usuario_id',u).in('clave',keys.slice(i,i+30)));for(const r of rs)leidos.add(r.clave);}
   if(v!==revision)return;const pendientes=avisos.filter(a=>!leidos.has(a.clave));const a=pendientes[0];
   if(!a){box.hidden=true;box.replaceChildren();mostrado='';return;}
   if(mostrado===a.clave&&!box.hidden)return;
   mostrado=a.clave;
   const msg=h('p',{class:'mascota-social-nota',role:'status'}),btn=h('button',{type:'button',class:'turnos-boton',onclick:async e=>{
    const b=e.currentTarget;b.disabled=true;
    try{if(v!==revision||cuenta!==u)return;const r=await tabla().insert({usuario_id:u,clave:a.clave});if(r.error&&r.error.code!=='23505')throw Error(r.error.message);box.hidden=true;mostrado='';actualizar();}
    catch(err){msg.textContent=err.message;}finally{b.disabled=false;}
   }},'Marcar leído');
   box.replaceChildren(h('strong',{},a.tipo+' · '+(a.clase==='previo'?(a.inicio>Date.now()?'Faltan '+Math.ceil((a.inicio-Date.now())/min)+' min':'Aviso previo'):a.clase==='inicio'?'Hora programada':'Recordatorio del día')),h('p',{},a.mascota+' · '+a.titulo+' · '+horaFmt.format(new Date(a.inicio))),h('div',{class:'turnos-fila'},h('a',{class:'turnos-boton',href:'./?mascota='+encodeURIComponent(a.mascotaId)+'&seccion=Agenda#mascota'},'Ver agenda'),btn),msg);box.hidden=false;
  }catch(e){if(v===revision){box.hidden=true;box.replaceChildren();mostrado='';}}finally{ocupado=false;}
 }
 sb.auth.onAuthStateChange(event=>{revision++;box.hidden=true;box.replaceChildren();mostrado='';cuenta='';if(event!=='SIGNED_OUT')setTimeout(actualizar,0);});
 const timer=setInterval(actualizar,30000);
 window.addEventListener('mimo-agenda-cambio',actualizar);
 window.addEventListener('mimo-preferencias-avisos',()=>{revision++;box.hidden=true;box.replaceChildren();mostrado='';setTimeout(actualizar,0);});document.addEventListener('visibilitychange',()=>{if(!document.hidden)actualizar();});window.addEventListener('pagehide',()=>clearInterval(timer));actualizar();
}
