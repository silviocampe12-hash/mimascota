import { h } from './seguridad.js?v=15';
import { esAdmin, rolActual, cuentaActual, verificar, salir } from './sesion.js?v=30.1.4-huellitas';
export function accesoRuta(ruta,tieneMascota,admin=esAdmin()){
 if(ruta==='admin')return admin;
 // Las secciones comunes no requieren una mascota ni un permiso administrativo.
 return true;
}
// Organización visual del panel; las rutas y sus controles de acceso no cambian.
const grupos=[
 {titulo:'Revisión y moderación',descripcion:'Solicitudes, denuncias y propuestas para revisar.',icono:'revision',items:[
  ['#revision-servicios','Solicitudes de servicios','Revisar habilitaciones de establecimientos y profesionales.'],
  ['#rescate/moderacion','Denuncias de rescates','Revisar reportes y casos ocultos.'],
  ['#perritos/moderacion','Mascotas comunitarias','Revisar propuestas de perfiles comunitarios.'],
  ['#social','Publicaciones de Comunidad','Abrir Comunidad para gestionar publicaciones.']
 ]},
 {titulo:'Profesionales y establecimientos',descripcion:'Perfiles, matrículas y gestión institucional.',icono:'profesionales',items:[
  ['./invitaciones.html','Invitaciones y matrículas','Invitar veterinarios y revisar matrículas.'],
  ['#profesionales-veterinarios','Veterinarios','Gestionar el directorio veterinario.'],
  ['#mi-establecimiento','Mis establecimientos','Gestionar los establecimientos de tu cuenta.']
 ]},
 {titulo:'Protección animal',descripcion:'Rescatistas y búsqueda comunitaria.',icono:'proteccion',items:[
  ['#rescatistas','Rescatistas','Gestionar perfiles de rescatistas.'],
  ['#rescate/mapa','Mapa de avistamientos','Consultar el mapa comunitario.']
 ]},
 {titulo:'Herramientas de prueba',descripcion:'Accesos de prueba separados de la gestión habitual.',icono:'pruebas',items:[
  ['./invitaciones.html#registro-profesional-admin','Crear perfil profesional','Acceso temporal al formulario con tu cuenta administradora. No verifica matrículas.'],
  ['#turnero-veterinaria','Probar turnero veterinario','Abrir el turnero veterinario.']
 ]}
];
const simbolos={revision:'☷',profesionales:'✚',proteccion:'♡',pruebas:'⚙',cuenta:'●'};
const insignia=k=>h('span',{class:'admin-icono','aria-hidden':'true'},simbolos[k]);
const enlace=([ruta,titulo,detalle])=>h('button',{type:'button',class:'btn admin-opcion','data-admin-destino':ruta,onclick:()=>location.assign(ruta)},h('span',{class:'admin-opcion-texto'},h('strong',{},titulo),h('small',{},detalle)),h('span',{class:'admin-flecha','aria-hidden':'true'},'›'));
const grupo=g=>h('article',{class:'especial-card admin-grupo'},h('div',{class:'admin-grupo-cabecera'},insignia(g.icono),h('div',{},h('h2',{},g.titulo),h('p',{},g.descripcion))),h('div',{class:'admin-opciones'},...g.items.map(enlace)));
export function crearAdmin(render){return ()=>{
 const autorizado=esAdmin(),rol=rolActual(),etiqueta=rol==='superadministrador'?'Superadministrador':rol==='administrador'?'Administrador':rol||'Sin permiso administrativo';
 return h('section',{class:'mimo-pila especial-pagina admin-panel'},h('header',{class:'admin-cabecera'},h('h1',{},'Administración'),h('p',{},'Gestioná las funciones administrativas de Mimos desde un solo lugar.')),
 autorizado?h('div',{class:'admin-grid'},...grupos.map(grupo)):null,
 h('article',{class:'especial-card admin-grupo admin-cuenta'},h('div',{class:'admin-grupo-cabecera'},insignia('cuenta'),h('div',{},h('h2',{},'Cuenta y permisos'),h('p',{},cuentaActual()?.email||''))),h('div',{class:'admin-cuenta-info'},h('span',{class:'admin-rol'},etiqueta),h('p',{},'Permiso comprobado en Supabase. Los directorios tienen protección de servidor. Los demás módulos aún son prototipos locales.')),h('div',{class:'admin-cuenta-acciones'},h('button',{type:'button',class:'chip',onclick:async()=>{try{await verificar();render();}catch(e){alert(e.message);render();}}},'Actualizar permisos'),h('button',{type:'button',class:'chip',onclick:()=>salir().catch(e=>alert(e.message))},'Cerrar sesión'))));
};}
