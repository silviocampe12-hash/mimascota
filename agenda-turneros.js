// Registro seguro de turnos en la agenda privada de una mascota.
// Los turnos de prueba se marcan explícitamente y nunca se presentan como atención real.
import {cargarMascotas,guardarMascotas} from './mascotas.js?v=80';

function reflejar(mascotas,t,{soloVinculados=false}={}){
 const id='mimo-turno-'+t.id,ligadas=mascotas.filter(m=>(m.agenda||[]).some(a=>a.id===id||a.turnoId===t.id));
 const porNombre=mascotas.filter(m=>m.nombre.toLowerCase()===String(t.mascotaNombre||'').toLowerCase());
 const mascota=ligadas.length===1?ligadas[0]:ligadas.length>1?null:soloVinculados?null:(t.mascotaId?mascotas.find(m=>m.id===t.mascotaId):porNombre.length===1?porNombre[0]:null);
 if(!mascota)return null;
 const tipo=({paseador:'Paseo',peluqueria:'Peluquería',adiestramiento:'Adiestramiento',guarderia:'Guardería',traslado:'Traslado'})[t.tipo]||'Consulta';
 const estado=({pendiente:'Pendiente de aprobación',confirmado:'Confirmado',reservado:'Confirmado',rechazado:'Rechazado',cancelado:'Cancelado',vencido:'Vencido',completado:'Completado',atendido:'Completado'})[t.estado]||'Pendiente';
 const titulo=(t.demo?'[DEMO] ':'')+tipo+': '+t.servicio+' · '+estado;
 const reg={id,tipo,titulo,fecha:t.fecha,hora:t.hora,lugar:t.demo?'Turnero de demostración MIMOS':(t.lugar||'Servicio profesional'),notas:'Estado: '+estado+'. '+(t.demo?'No corresponde a un turno profesional real.':'Reserva en MIMOS.'),completado:['atendido','completado'].includes(t.estado),notificar:!['cancelado','rechazado','vencido','atendido','completado'].includes(t.estado),turnoId:t.id,turnoTipo:t.tipo,turnoEstado:t.estado,turnoDemo:!!t.demo};
 const actual=mascota.agenda||[],anterior=actual.find(a=>a.id===id||a.turnoId===t.id);
 if(anterior&&Object.entries(reg).every(([k,v])=>anterior[k]===v))return mascotas;
 const agenda=anterior?actual.map(a=>a===anterior?{...a,...reg}:a):[...actual,reg];
 return mascotas.map(m=>m.id===mascota.id?{...m,agenda}:m);
}
async function persistir(siguiente){await guardarMascotas(siguiente);window.dispatchEvent(new Event('mimo-agenda-cambio'));window.dispatchEvent(new Event('mimo-mascotas-cambio'));}
export async function reflejarTurnoAgenda(t){
 const mascotas=cargarMascotas(),siguiente=reflejar(mascotas,t);
 if(!siguiente)throw Error('No se encontró una mascota inequívoca en tu cuenta. La reserva permanece registrada.');
 if(siguiente!==mascotas)await persistir(siguiente);
 return true;
}
// Actualizar todos los registros vinculados en una sola escritura; no adivinar mascotas de turnos históricos.
export async function reconciliarTurnosAgenda(turnos){
 const original=cargarMascotas();let actual=original;
 for(const t of turnos)actual=reflejar(actual,t,{soloVinculados:true})||actual;
 if(actual!==original)await persistir(actual);
 return actual!==original;
}

export function enlaceAgendaMascota(mascotaId){
 return './?mascota='+encodeURIComponent(mascotaId)+'&seccion=Agenda#mascota';
}
