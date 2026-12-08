// Registro seguro de turnos en la agenda privada de una mascota.
// Los turnos de prueba se marcan explícitamente y nunca se presentan como atención real.
import {cargarMascotas,guardarMascotas} from './mascotas.js?v=54';

export async function reflejarTurnoAgenda(t){
 const mascotas=cargarMascotas();
 const mascota=mascotas.find(m=>m.id===t.mascotaId) ||
  (mascotas.filter(m=>m.nombre.toLowerCase()===String(t.mascotaNombre||'').toLowerCase()).length===1
   ? mascotas.find(m=>m.nombre.toLowerCase()===String(t.mascotaNombre||'').toLowerCase()):null);
 if(!mascota)throw Error('No se encontró la mascota en tu cuenta. La reserva permanece registrada, pero no se agregó a su agenda.');
 const id='mimo-turno-'+t.id;
 const tipo=t.tipo==='paseador'?'Paseo':t.tipo==='peluqueria'?'Peluquería':'Consulta';
 const estado=({pendiente:'Pendiente de aprobación',confirmado:'Confirmado',reservado:'Confirmado',rechazado:'Rechazado',cancelado:'Cancelado',vencido:'Vencido',completado:'Completado',atendido:'Completado'})[t.estado]||'Pendiente';
 const titulo=(t.demo?'[DEMO] ':'')+tipo+': '+t.servicio+' · '+estado;
 const reg={id,tipo,titulo,fecha:t.fecha,hora:t.hora,lugar:t.demo?'Turnero de demostración MIMOS':(t.lugar||'Servicio profesional'),notas:'Estado: '+estado+'. '+(t.demo?'No corresponde a un turno profesional real.':'Reserva en MIMOS.'),completado:['atendido','completado'].includes(t.estado),notificar:!['cancelado','rechazado','vencido','atendido','completado'].includes(t.estado),turnoId:t.id,turnoTipo:t.tipo,turnoEstado:t.estado,turnoDemo:!!t.demo};
 const actual=mascota.agenda||[];
 const siguiente=mascotas.map(m=>m.id===mascota.id?{...m,agenda:actual.some(a=>a.id===id)?actual.map(a=>a.id===id?reg:a):[...actual,reg]}:m);
 await guardarMascotas(siguiente);
 window.dispatchEvent(new Event('mimo-agenda-cambio'));
 window.dispatchEvent(new Event('mimo-mascotas-cambio'));
 return true;
}

export function enlaceAgendaMascota(mascotaId){
 return './?mascota='+encodeURIComponent(mascotaId)+'&seccion=Agenda#mascota';
}
