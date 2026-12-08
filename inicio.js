// Pantalla de Inicio y acceso a Paseos.
// Solo lee los registros privados ya disponibles en la cuenta: no guarda ni publica datos.
import { h } from './seguridad.js?v=15';
import { cargarMascotas, fechaLocal, obtenerMascotaSeleccionadaId } from './mascotas.js?v=55';
import { miniaturaMascota } from './foto-mascota.js?v=48';

const nodo = (etiqueta, clase, ...hijos) => h(etiqueta, clase ? {class:clase} : {}, ...hijos);
const texto = (valor) => String(valor ?? '').trim();
const enlazar = (href, icono, titulo, detalle) =>
  h('a',{class:'inicio-atajo',href},
    h('span',{class:'inicio-atajo-icono','aria-hidden':'true'},icono),
    nodo('span','inicio-atajo-cuerpo',h('strong',{},titulo),h('small',{},detalle)),
    h('span',{class:'inicio-atajo-flecha','aria-hidden':'true'},'›'));

function leerMascotas() {
  try { return {mascotas:cargarMascotas(),error:null}; }
  catch (error) { return {mascotas:[],error:error.message||'No se pudieron cargar los datos'}; }
}
function ficha(m,seccion='Fotos') {
  return './?mascota='+encodeURIComponent(m.id)+'&seccion='+encodeURIComponent(seccion)+'#mascota';
}
const diaValido = valor => /^\d{4}-\d{2}-\d{2}$/.test(valor||'');
function actividadesSemana(mascotas) {
  const ahora=new Date(), comienzo=new Date(ahora);
  comienzo.setDate(ahora.getDate()-6);
  const desde=fechaLocal(comienzo),hasta=fechaLocal(ahora);
  return mascotas.flatMap(m=>(Array.isArray(m.actividades)?m.actividades:[]))
    .filter(a=>diaValido(a.fecha)&&a.fecha>=desde&&a.fecha<=hasta);
}
function proximos(mascotas) {
  const hoy=fechaLocal(),registros=[];
  for (const m of mascotas) {
    for (const a of m.agenda||[]) {
      if(a.completado||['cancelado','rechazado','vencido'].includes(a.turnoEstado)||!diaValido(a.fecha)||a.fecha<hoy)continue;
      registros.push({fecha:a.fecha,hora:a.hora||'',titulo:texto(a.titulo)||texto(a.tipo)||'Actividad',mascota:m.nombre,seccion:'Agenda',id:m.id});
    }
    for (const [categoria,filas] of Object.entries(m.salud||{})) {
      for(const r of Array.isArray(filas)?filas:[]) {
        if(!diaValido(r.proximaDosis)||r.proximaDosis<hoy)continue;
        registros.push({fecha:r.proximaDosis,hora:'',titulo:texto(r.nombre)||'Próximo control ('+categoria+')',mascota:m.nombre,seccion:'Salud',id:m.id});
      }
    }
  }
  return registros.sort((a,b)=>(a.fecha+a.hora).localeCompare(b.fecha+b.hora)).slice(0,4);
}
function cabecera(titulo,descripcion) {
  return nodo('header','inicio-cabecera',h('span',{class:'inicio-kicker'},'MIMOS · Cuidado diario'),
    h('h1',{},titulo),h('p',{class:'inicio-descripcion'},descripcion));
}
function vacio(error) {
  return h('section',{class:'inicio-pagina'},
    cabecera('Bienvenido a MIMOS 🐾','El lugar para organizar el cuidado de tus mascotas.'),
    nodo('article','inicio-bienvenida',
      h('span',{class:'inicio-bienvenida-dibujo','aria-hidden':'true'},'🐶 🐱'),
      h('h2',{},error?'No pudimos consultar tus mascotas':'¡Empecemos por tu primera mascota!'),
      h('p',{},error||'Registrá una mascota para ver acá sus paseos, próximos cuidados y recordatorios.'),
      enlazar('#agregar-mascota','🐾','Agregar mascota','Registro guiado con ilustraciones')),
    nodo('section','inicio-enlaces',h('h2',{},'También podés'),
      enlazar('#social','💬','Ver Comunidad','Publicaciones de otras mascotas'),
      enlazar('#profesionales','🩺','Buscar veterinarias','Directorio de profesionales'),
      enlazar('#turnos','📅','Turnos','Veterinaria, paseadores y peluquería'),
      enlazar('#proteccion','🐾','Protección animal','Conocé y ayudá a los animales de tu ciudad')));
}
export function vistaInicio() {
  const {mascotas,error}=leerMascotas();
  if(!mascotas.length)return vacio(error);
  const seleccionada=mascotas.find(m=>m.id===obtenerMascotaSeleccionadaId())||mascotas[0];
  const actividad=actividadesSemana(mascotas),paseos=actividad.filter(a=>a.tipo==='Paseo'),mostrarPaseos=paseos.length>0||mascotas.some(m=>/perro/i.test(m.especie||''));
  const minutos=paseos.reduce((n,a)=>n+(Number.isFinite(Number(a.duracion))?Math.max(0,Number(a.duracion)):0),0);
  const pendientes=proximos(mascotas);
  const resumen=nodo('div','inicio-resumen',
    mostrarPaseos?nodo('article','inicio-resumen-card',h('span',{class:'inicio-resumen-icono','aria-hidden':'true'},'🐕'),
      h('span',{class:'inicio-resumen-valor'},String(paseos.length)),h('span',{},'Paseos esta semana'),
      h('small',{},Math.round(minutos)+' minutos registrados')):null,
    nodo('article','inicio-resumen-card',h('span',{class:'inicio-resumen-icono','aria-hidden':'true'},'📅'),
      h('span',{class:'inicio-resumen-valor'},pendientes.length?'Próximos':'Sin citas'),
      h('span',{},'Agenda y salud'),
      h('small',{},pendientes.length?pendientes[0].fecha+' · '+pendientes[0].mascota:'No hay próximos cuidados registrados')));
  const agenda=nodo('section','inicio-bloque',
    nodo('div','inicio-titulo-fila',h('h2',{},'Lo próximo'),h('a',{href:ficha(seleccionada,'Agenda')},'Ver agenda')),
    ...(pendientes.length?pendientes.map(p=>
      h('a',{class:'inicio-pendiente',href:'./?mascota='+encodeURIComponent(p.id)+'&seccion='+encodeURIComponent(p.seccion)+'#mascota'},
        h('span',{class:'inicio-pendiente-fecha'},p.fecha),
        nodo('span','inicio-pendiente-info',h('strong',{},p.titulo),h('small',{},p.mascota)),
        h('span',{'aria-hidden':'true'},'›'))):
      [h('p',{class:'inicio-nota'},'No hay próximas fechas registradas. Podés cargarlas en Salud o Agenda.')]));
  return h('section',{class:'inicio-pagina'},
    cabecera((new Date().getHours()<12?'Buen día':new Date().getHours()<20?'Buenas tardes':'Buenas noches')+' 👋','Este es el resumen de tus mascotas, basado en los datos que registraste.'),
    nodo('section','inicio-bloque',h('h2',{},mascotas.length===1?'Tu mascota':'Tus mascotas'),
      nodo('div','inicio-mascotas',...mascotas.map(m=>
        h('a',{class:'inicio-mascota',href:ficha(m)},
          miniaturaMascota(m),
          nodo('span','inicio-mascota-datos',h('strong',{},m.nombre),
            h('small',{},[m.especie,m.peso!==''?m.peso+' kg':null].filter(Boolean).join(' · '))),
          h('span',{'aria-hidden':'true'},'›'))))),
    nodo('section','inicio-bloque',h('h2',{},'Resumen semanal'),resumen,
      h('p',{class:'inicio-nota'},'Solo se cuentan las actividades que guardaste. No se estiman paseos ni se generan avisos ficticios.')),
    agenda,
    nodo('section','inicio-bloque',
      h('h2',{},'Accesos rápidos'),
      nodo('div','inicio-atajos',
        enlazar('#agregar-mascota','🐾','Agregar mascota','Crear otro perfil'),
        enlazar(ficha(seleccionada,'Actividad'),'🐾','Actividad y paseos','Registrar actividad de tu mascota'),
        enlazar(ficha(seleccionada,'Salud'),'🩺','Salud','Vacunas y controles'),
        enlazar(ficha(seleccionada,'Agenda'),'📅','Mi agenda','Turnos y recordatorios'))),
    nodo('section','inicio-bloque',h('h2',{},'Explorar más'),
      nodo('div','inicio-atajos',
        enlazar('#publicar/nueva','📷','Publicar','Compartir en Comunidad'),
        enlazar('#turnos','📅','Turnos','Reservas e historial'),
        enlazar('#proteccion','🐾','Protección animal','Rescates y mascotas comunitarias'),
        enlazar('./social-v13.html?vista=mensajes','💬','Mensajes','Ver conversaciones'))));
}
export function vistaPaseos() {
  const {mascotas,error}=leerMascotas();
  if(!mascotas.length)return vacio(error);
  const resumen=actividadesSemana(mascotas).filter(a=>a.tipo==='Paseo');
  return h('section',{class:'inicio-pagina'},
    cabecera('Paseos 🐕','Elegí una mascota para registrar un paseo, programarlo o consultar su actividad.'),
    nodo('section','inicio-bloque',h('h2',{},'Reservar un paseador'),h('p',{class:'inicio-nota'},'Turnero abierto para probar con socios. Las reservas son simuladas y se registran en la agenda de tu mascota.'),enlazar('#turnero-paseador','📅','Probar turnero','Horarios, cupos y solicitudes')),
    nodo('section','inicio-bloque',
      h('h2',{},'Tus mascotas'),
      nodo('div','inicio-atajos',...mascotas.map(m=>
        enlazar(ficha(m,'Actividad'),miniaturaMascota(m),m.nombre,'Registrar, programar e historial')))),
    nodo('section','inicio-bloque',
      h('h2',{},'Últimos 7 días'),
      h('p',{},resumen.length?resumen.length+' paseos registrados en total.':'No hay paseos registrados durante los últimos 7 días.'),
      h('p',{class:'inicio-nota'},'Los paseos se guardan dentro de Actividad de cada mascota. Los avisos programados solo aparecen al usar MIMOS.')));
}
