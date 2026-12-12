import { paseoComercial } from './catalogos.js?v=30.1-fachada7';
import {miEstablecimiento,revisionServicios,directorioServicios,turneroDirecto} from './profesionales-v301.js?v=30.1.5-editores';
import {vistaAvisos} from './avisos-centro.js?v=80';
import {directorioVeterinario} from './veterinarios.js?v=80';
import {aparienciaVista} from './apariencia.js?v=89';
import {configuracionVista} from './configuracion.js?v=30.1.4-huellitas';
// Mimo · router, estado y vistas
import { h, limpiar, numero, leer, guardar } from './seguridad.js?v=15'
import { PRODUCTOS } from './datos.js'
import { crearVistaMascotas, limpiarMedios } from './perfiles.js?v=99'
import { crearVistaGuardias } from './guardias.js?v=58'
import { crearAyuda } from './ayuda.js?v=54'
import { crearVistasRescate } from './rescate-vistas.js?v=30.1.4-huellitas'
import { crearBiblioteca } from './biblioteca.js?v=15'
import { crearComunidad } from './comunidad.js?v=30.1.4-huellitas'
import { vistaInicio, vistaPaseos } from './inicio.js?v=80'

import { centroCiudad } from './ubicacion.js?v=32'
import { crearPersona, mascotasReales, perfilVisible } from './usuario.js?v=80'
import { accesoRuta, crearAdmin } from './admin.js?v=30.1.4-huellitas'
import { esAdmin, verificar, salir } from './sesion.js?v=30.1.4-huellitas'
import { crearEspeciales } from './perfiles-especiales.js?v=99'

import { misTurnosVista,turneroPerfil } from './turnos.js?v=80'
import {vistaPerritosComunitarios,limpiarPerritosComunitarios} from './perritos-comunitarios.js?v=30.1.4-huellitas'
import {turneroServicios} from './turneros-servicios.js?v=80'

import { limpiarMediosSociales } from './mascota-social.js?v=80'

/* ───────── Estado ───────── */
const estado = {
  productos: [...PRODUCTOS, ...leer('productos', [])],
  filtroMapa: 'Todos', marca: 'Todas',
}
const pesos = new Intl.NumberFormat('es-AR', { style: 'currency', currency: 'ARS', maximumFractionDigits: 0 })

const perfiles = crearVistaMascotas(render)
const vistaGuardias = crearVistaGuardias(render)
const ayuda = crearAyuda(render)
const rescates = crearVistasRescate()
const biblioteca = crearBiblioteca(render)
const comunidad = crearComunidad(render)
const persona = crearPersona(render)
const admin = crearAdmin(render)
const especiales = crearEspeciales(render)
const agregar = (clave, item) => { guardar(clave, [...leer(clave, []), item].slice(-50)); estado.productos.push(item); render() }

/* ───────── Piezas reutilizables ───────── */
const campo = (nombre, ph, extra = {}) => h('input', { name: nombre, placeholder: ph, maxlength: 60, required: true, 'aria-label': ph, ...extra })
const formulario = (alEnviar, ...hijos) => h('form', { onsubmit: (e) => { e.preventDefault(); alEnviar(Object.fromEntries(new FormData(e.target))) } }, ...hijos, h('button', { class: 'btn' }, 'Guardar'))
const chips = (lista, actual, alElegir) => h('div', { class: 'fila' }, lista.map((x) => h('button', { class: 'chip', 'aria-pressed': x === actual, onclick: () => alElegir(x) }, x)))

/* ───────── Vistas ───────── */
const centro=(titulo,descripcion,items)=>h('section',{class:'mimo-pila'},h('h1',{},titulo),h('p',{class:'suave'},descripcion),h('div',{class:'mimo-centro-grid'},items.map(([ruta,nombre,detalle])=>h('a',{href:ruta},h('strong',{},nombre),h('small',{},detalle)))));
const vistas = {
  proteccion:()=>centro('Protección animal','Conocé y ayudá a los animales de tu comunidad.',[
    ['#perdidos','Perdidos y encontrados','Búsquedas y hallazgos'],['#ayuda','Rescates','Animales que necesitan ayuda'],['#adopciones','Adopciones','Avisos de búsqueda de hogar responsable'],['#perritos','Huellitas del barrio','Mascotas comunitarias'],['#rescatistas','Protectoras y rescatistas','Organizaciones y voluntariado'],['./social-v13.html?vista=eventos','Eventos y campañas','Jornadas abiertas y actividades'],['#rescate/mapa','Avistamientos','Mapa de búsquedas']]),
  avisos:vistaAvisos,
  inicio: vistaInicio,
  paseos: vistaPaseos,
  social: comunidad.vista,
  publicar: comunidad.publicar,
  configuracion: configuracionVista,
  apariencia: aparienciaVista,

  mapa: () => h('section', {},
    h('h1', {}, 'Mapa'),
    h('p', { class: 'suave', id:'mapa-zona',role:'status' }, 'Centrando el mapa en tu ciudad…'),
    h('div',{class:'fila'},h('a',{href:'#mapa',class:'chip','aria-current':'page'},'Veterinarias'),h('a',{href:'#rescate/mapa',class:'chip'},'Avistamientos'),h('a',{href:'#perritos',class:'chip'},'Mascotas comunitarias')),
    h('div', { id: 'mapa', role: 'application', 'aria-label': 'Mapa de lugares para mascotas' }),h('div',{id:'mapa-direcciones'})),

  mascota: perfiles.vista,
  turnos: misTurnosVista,
  perritos: vistaPerritosComunitarios,
  'turnero-demo-paseador':()=>h('section',{class:'mimo-pila'},h('a',{href:'#turnos',class:'chip'},'← Todos los turnos'),turneroServicios('paseador')),
  'turnero-demo-peluqueria':()=>h('section',{class:'mimo-pila'},h('a',{href:'#turnos',class:'chip'},'← Todos los turnos'),turneroServicios('peluqueria')),

  urgencias: () => h('section', {class:'mimo-pila'}, h('a',{class:'chip especial-enlace',href:'#profesionales'},'Directorio de profesionales'), vistaGuardias()),
  profesionales: directorioServicios,
  'profesionales-veterinarios': especiales.veterinarios,
  'mi-establecimiento': miEstablecimiento,
  'revision-servicios': revisionServicios,
  'turnero-veterinaria':()=>turneroDirecto('veterinaria'),
  'turnero-peluqueria':()=>turneroDirecto('peluqueria'),
  'turnero-paseador':()=>turneroDirecto('paseador'),
  'turnero-adiestramiento':()=>turneroDirecto('adiestramiento'),
  'turnero-guarderia':()=>turneroDirecto('guarderia'),
  'turnero-traslado':()=>turneroDirecto('traslado'),
  'turnero-demo-veterinaria':()=>h('section',{class:'mimo-pila'},h('a',{href:'#turnero-veterinaria',class:'chip'},'← Volver a veterinarias'),turneroPerfil('demo','veterinaria')),
  rescatistas: especiales.rescatistas,
  admin,

  catalogo: () => paseoComercial(estado.productos),
  tienda: () => paseoComercial(estado.productos),

  perdidos: () => rescates.vista('perdidos'),
  'perdidos-local': ayuda.perdidos,
  fauna: ayuda.fauna,
  ayuda: () => rescates.vista('ayuda'),
  adopciones: () => rescates.vista('adopciones'),
  'ayuda-local': ayuda.rescates,
  rescate: () => rescates.vista('rescate'),
  persona: persona.vista,
  biblioteca,

}

/* ───────── Mapa (Leaflet) ───────── */
let mapa
const iniciarMapa = async () => {
  mapa?.remove()
  const el=document.getElementById('mapa'), aviso=document.getElementById('mapa-zona'), zona=perfilVisible().ubicacion;
  if(!globalThis.L){aviso.textContent='Mapa no disponible.';return;}
  const actual=mapa=L.map(el).setView([0,0],2);
  L.tileLayer('https://tile.openstreetmap.org/{z}/{x}/{y}.png',{maxZoom:19,attribution:'© OpenStreetMap · Datos de ciudad: GeoNames vía Open-Meteo'}).addTo(actual);
  let movido=false;actual.on('dragstart zoomstart',()=>{movido=true;});
  if(!zona){aviso.textContent='Completá tu ciudad en Mi perfil para centrar el mapa.';return;}
  try{
    const c=await centroCiudad(zona);if(mapa!==actual||!el.isConnected)return;
    if(!c){aviso.textContent='No encontramos tu ciudad. Revisá el país, provincia y ciudad en Mi perfil.';return;}
    if(!movido)actual.setView(c,13);
    aviso.textContent=zona.ciudad+' · '+zona.provincia+' · '+zona.nombrePais;
    const normal=x=>String(x||'').normalize('NFD').replace(/[\u0300-\u036f]/g,'').toLowerCase();
    if(['Todos','Veterinaria'].includes(estado.filtroMapa)){
      try{const fichas=await directorioVeterinario();if(mapa!==actual||!el.isConnected)return;
        const clinicas=fichas.map(x=>x.clinica?.datos).filter(d=>d&&d.lat!==''&&d.lng!==''&&d.lat!=null&&d.lng!=null&&Number.isFinite(Number(d.lat))&&Number.isFinite(Number(d.lng))&&Math.abs(Number(d.lat))<=90&&Math.abs(Number(d.lng))<=180&&d.pais===zona.pais&&normal(d.provincia)===normal(zona.provincia)&&normal(d.localidad)===normal(zona.ciudad));
        for(const d of clinicas)L.marker([Number(d.lat),Number(d.lng)]).addTo(actual).bindPopup(h('div',{},h('strong',{},d.nombre),h('p',{},d.direccion),h('a',{href:'#profesionales'},'Directorio veterinario')));
        if(!clinicas.length)aviso.textContent+=' · Sin clínicas aprobadas con coordenadas en esta ciudad.';
        const nuevos=fichas.filter(x=>x.registroNuevo&&x.estado==='verificado').flatMap(x=>(x.consultorios||[]).filter(c=>normal(c.ciudad)===normal(zona.ciudad)&&normal(c.provincia)===normal(zona.provincia)).map(c=>({nombre:c.nombre,calle:c.calle,ciudad:c.ciudad,provincia:c.provincia})));
        const dir=document.getElementById('mapa-direcciones');if(dir&&nuevos.length)dir.replaceChildren(h('h2',{},'Direcciones de consultorios verificados'),h('p',{class:'suave'},'Sin coordenadas confirmadas: consultá la dirección pública.'),...nuevos.map(c=>h('article',{class:'tarjeta'},h('strong',{},c.nombre),h('p',{},[c.calle,c.ciudad,c.provincia].join(', ')),h('a',{href:'https://www.openstreetmap.org/search?query='+encodeURIComponent([c.calle,c.ciudad,c.provincia,zona.nombrePais].join(', ')),target:'_blank',rel:'noopener noreferrer'},'Buscar dirección en el mapa'))));
      }catch(e){if(mapa===actual&&el.isConnected)aviso.textContent+=' · No se pudo consultar el directorio verificado.';}
    }
  }catch(e){if(mapa===actual&&el.isConnected)aviso.textContent='No se pudo localizar tu ciudad. Revisá la conexión o desplazá el mapa manualmente.';}
}

/* ───────── Router ───────── */
let ultimaRuta=null;
function render() {
  limpiarMedios()
  limpiarMediosSociales()
  ayuda.limpiar()
  rescates.limpiar()
  comunidad.limpiar()
  limpiarPerritosComunitarios()
  persona.limpiar()
  const fragmento=location.hash.slice(1),[solicitada,detalle]=fragmento.split('/');
  let ruta = ['agregar-mascota','eliminar-mascota'].includes(solicitada)?'mascota':Object.hasOwn(vistas,solicitada)?solicitada:'inicio';
  if(fragmento!==ultimaRuta){if(ruta==='mascota'){let id=null;try{id=detalle?decodeURIComponent(detalle):null;}catch{}perfiles.prepararRuta(solicitada==='agregar-mascota'?'agregar':solicitada==='eliminar-mascota'?'eliminar':'perfil',id);}if(ruta!=='publicar'||detalle!=='editar')comunidad.nuevaPublicacion();ultimaRuta=fragmento;}
  // El rol proviene de Supabase; RLS protege las operaciones del directorio.
  const administrador = esAdmin()
  let tieneMascota = false
  try { tieneMascota = mascotasReales().length > 0 } catch {}
  const permitido = accesoRuta(ruta,tieneMascota,administrador)
  const enlaceAdmin = document.getElementById('nav-admin')
  if (enlaceAdmin) enlaceAdmin.hidden = !administrador
  mapa?.remove(); mapa = undefined
  const contenido = permitido ? vistas[ruta]() : h('section',{class:'mimo-pila'},
    h('h1',{},ruta==='admin'?'Acceso no autorizado':'Completá tu registro'),h('p',{class:'pronto'},ruta==='admin'?'Esta sección requiere un permiso administrativo.':'Para acceder a esta sección, primero registrá una mascota propia. Los ejemplos no cuentan.'),
    h('div',{class:'fila'},h('a',{class:'btn',href:'#mascota'},'Registrar mascota'),h('a',{class:'chip',href:'#persona'},'Mi perfil')))
  document.body.classList.toggle('mimo-comunidad-activa',permitido&&ruta==='social'&&contenido.classList.contains('social-comunidad'))
  document.getElementById('vista').replaceChildren(contenido)
  window.dispatchEvent(new Event('mimo-navegacion'))
  if (permitido && ruta === 'mapa') iniciarMapa()
}

document.getElementById('cerrar-sesion').addEventListener('click',()=>salir().catch(e=>alert(e.message)))
addEventListener('hashchange', async () => { try{await verificar();}catch(e){console.warn('No se pudo actualizar el permiso.',e.message);}render();document.getElementById('vista')?.scrollTo(0,0);scrollTo(0,0) })
render()
