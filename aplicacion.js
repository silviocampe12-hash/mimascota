import {directorioVeterinario} from './veterinarios.js?v=59';
import {aparienciaVista} from './apariencia.js?v=42';
import {configuracionVista} from './configuracion.js?v=3';
// Mimo · router, estado y vistas
import { h, limpiar, numero, leer, guardar } from './seguridad.js?v=15'
import { VETS, PRODUCTOS } from './datos.js'
import { crearVistaMascotas, limpiarMedios } from './perfiles.js?v=58'
import { crearVistaGuardias } from './guardias.js?v=58'
import { crearAyuda } from './ayuda.js?v=54'
import { crearVistasRescate } from './rescate-vistas.js?v=7'
import { crearBiblioteca } from './biblioteca.js?v=15'
import { crearComunidad } from './comunidad.js?v=58'
import { vistaInicio, vistaPaseos } from './inicio.js?v=5'

import { centroCiudad } from './ubicacion.js?v=32'
import { crearPersona, mascotasReales, perfilVisible } from './usuario.js?v=24'
import { accesoRuta, crearAdmin } from './admin.js?v=61'
import { esAdmin, verificar, salir } from './sesion.js?v=63'
import { crearEspeciales } from './perfiles-especiales.js?v=60'

import { misTurnosVista } from './turnos.js?v=56'
import {vistaPerritosComunitarios,limpiarPerritosComunitarios} from './perritos-comunitarios.js?v=3'
import {turneroServicios} from './turneros-servicios.js?v=1'

import { limpiarMediosSociales } from './mascota-social.js?v=53'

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
    ['#perdidos','Perdidos y encontrados','Búsquedas y hallazgos'],['#ayuda','Rescates','Animales que necesitan ayuda'],['#perritos','Huellitas del barrio','Mascotas comunitarias'],['#rescatistas','Protectoras y rescatistas','Organizaciones y voluntariado'],['./social-v13.html?vista=eventos','Eventos y campañas','Jornadas abiertas y actividades'],['#rescate/mapa','Avistamientos','Mapa de búsquedas']]),
  avisos:()=>centro('Notificaciones','Consultá tus avisos por categoría.',[
    ['#turnos','Turnos','Reservas y avisos'],['#inicio','Cuidados','Agenda y salud'],['#rescate/notificaciones','Protección animal','Novedades de casos'],['./social-v13.html?vista=mensajes','Mensajes','Conversaciones']]),
  inicio: vistaInicio,
  paseos: vistaPaseos,
  social: comunidad.vista,
  publicar: comunidad.publicar,
  configuracion: configuracionVista,
  apariencia: aparienciaVista,

  mapa: () => h('section', {},
    h('h1', {}, 'Mapa'),
    h('p', { class: 'suave', id:'mapa-zona',role:'status' }, 'Centrando el mapa en tu ciudad…'),
    chips(['Todos', 'Veterinaria', 'Tienda', 'Peluquería', 'Parque'], estado.filtroMapa, (f) => { estado.filtroMapa = f; render() }),
    h('div', { id: 'mapa', role: 'application', 'aria-label': 'Mapa de lugares para mascotas' })),

  mascota: perfiles.vista,
  turnos: misTurnosVista,
  perritos: vistaPerritosComunitarios,
  'turnero-paseador':()=>h('section',{class:'mimo-pila'},h('a',{href:'#turnos',class:'chip'},'← Todos los turnos'),turneroServicios('paseador')),
  'turnero-peluqueria':()=>h('section',{class:'mimo-pila'},h('a',{href:'#turnos',class:'chip'},'← Todos los turnos'),turneroServicios('peluqueria')),

  urgencias: () => h('section', {class:'mimo-pila'}, h('a',{class:'chip especial-enlace',href:'#profesionales'},'Directorio de profesionales'), vistaGuardias()),
  profesionales: especiales.veterinarios,
  rescatistas: especiales.rescatistas,
  admin,

  catalogo: () => {
    const marcas = [...new Set(estado.productos.map((p) => p.marca))]
    const lista = estado.productos.filter((p) => estado.marca === 'Todas' || p.marca === estado.marca)
    return h('section', {},
      h('h1', {}, 'Catálogo'),
      chips(['Todas', ...marcas], estado.marca, (x) => { estado.marca = x; render() }),
      h('div', { class: 'grilla', style: { marginTop: '1.2rem' } }, lista.map((p) => h('article', { class: 'tarjeta' }, h('p', { class: 'suave' }, p.marca), h('h3', {}, p.nombre), h('p', {}, pesos.format(p.precio))))),
      h('h2', { style: { marginTop: '2rem' } }, 'Sumar producto'),
      formulario((d) => agregar('productos', { marca: limpiar(d.marca, 30), nombre: limpiar(d.nombre, 50), precio: numero(d.precio, 0, 9999999) }),
        campo('marca', 'Marca'), campo('nombre', 'Producto'), campo('precio', 'Precio', { type: 'number', min: 0 })))
  },

  tienda: () => h('section', {},
    h('h1', {}, 'Tienda'),
    h('p', { class: 'pronto' }, 'Estamos armando la tienda. Por ahora podés mirar qué va a tener.'),
    h('div', { class: 'grilla' }, estado.productos.slice(0, 6).map((p) => h('article', { class: 'tarjeta' }, h('h3', {}, p.nombre), h('p', {}, pesos.format(p.precio)), h('button', { class: 'btn', disabled: true }, 'Disponible pronto'))))),

  perdidos: () => rescates.vista('perdidos'),
  'perdidos-local': ayuda.perdidos,
  fauna: ayuda.fauna,
  ayuda: () => rescates.vista('ayuda'),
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
    // Los puntos ficticios solo pertenecen a Córdoba capital; nunca se trasladan.
    const normal=x=>String(x||'').normalize('NFD').replace(/[\u0300-\u036f]/g,'').toLowerCase();
    if(zona.pais==='AR'&&normal(zona.provincia)==='cordoba'&&normal(zona.ciudad)==='cordoba'){
      aviso.textContent+=' · Los puntos son ejemplos ficticios, no datos de emergencia.';
      VETS.filter(v=>estado.filtroMapa==='Todos'||v.tipo===estado.filtroMapa).forEach(v=>L.marker([v.lat,v.lng]).addTo(actual).bindPopup(h('div',{},h('strong',{},v.nombre),h('br'),v.tipo+' · Ejemplo ficticio')));
    }
    if(['Todos','Veterinaria'].includes(estado.filtroMapa)){
      try{const fichas=await directorioVeterinario();if(mapa!==actual||!el.isConnected)return;
        const clinicas=fichas.map(x=>x.clinica?.datos).filter(d=>d&&d.lat!==''&&d.lng!==''&&d.lat!=null&&d.lng!=null&&Number.isFinite(Number(d.lat))&&Number.isFinite(Number(d.lng))&&Math.abs(Number(d.lat))<=90&&Math.abs(Number(d.lng))<=180&&d.pais===zona.pais&&normal(d.provincia)===normal(zona.provincia)&&normal(d.localidad)===normal(zona.ciudad));
        for(const d of clinicas)L.marker([Number(d.lat),Number(d.lng)]).addTo(actual).bindPopup(h('div',{},h('strong',{},d.nombre),h('p',{},d.direccion),h('a',{href:'#profesionales'},'Directorio veterinario')));
        if(!clinicas.length)aviso.textContent+=' · Sin clínicas aprobadas con ubicación en esta ciudad.';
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
  document.getElementById('vista').replaceChildren(contenido)
  window.dispatchEvent(new Event('mimo-navegacion'))
  if (permitido && ruta === 'mapa') iniciarMapa()
}

document.getElementById('cerrar-sesion').addEventListener('click',()=>salir().catch(e=>alert(e.message)))
addEventListener('hashchange', async () => { try{await verificar();}catch(e){console.warn('No se pudo actualizar el permiso.',e.message);}render();scrollTo(0,0) })
render()
