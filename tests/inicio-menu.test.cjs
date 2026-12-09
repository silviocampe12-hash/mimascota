'use strict';
// Pruebas de navegación sin dependencias externas.
// Ejecutar desde la raíz: node --test tests/inicio-menu.test.cjs
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { readFileSync } = require('node:fs');
const { join } = require('node:path');
const raiz = join(__dirname, '..');
const leer = nombre => readFileSync(join(raiz, nombre), 'utf8');
const fechaLocal = (d = new Date()) =>
  [d.getFullYear(), String(d.getMonth() + 1).padStart(2, '0'), String(d.getDate()).padStart(2, '0')].join('-');
const elemento = (tag, props = {}, ...children) => ({ tag, props, children: children.flat() });
const aTexto = arbol => JSON.stringify(arbol);

function pantallas(pets) {
  const codigo = leer('inicio.js').replace(/^import .*;?\s*$/gm, '').replace(/^export /gm, '');
  const factory = new Function('h','cargarMascotas','fechaLocal','obtenerMascotaSeleccionadaId','miniaturaMascota',
    codigo + '\nreturn {vistaInicio,vistaPaseos};');
  return factory(elemento, () => pets, fechaLocal, () => null, (m) => elemento('span',{class:'mimo-miniatura-mascota'},m.nombre));
}
function navHtml(pathname) {
  let html='';
  const nav={set innerHTML(value){html=value;throw Error('captured-markup')}};
  const render=new Function('document','location','globalThis',leer('menu-unificado.js'));
  assert.throws(()=>render({querySelector:()=>nav},{pathname},{MimoAnimales:{duo:()=>''}}),/captured-markup/);
  return html;
}
test('Inicio vacío ofrece registrar mascota sin elementos ficticios', () => {
  const v=aTexto(pantallas([]).vistaInicio());
  assert.match(v,/Agregar mascota/);
  assert.doesNotMatch(v,/logros/i);
});
test('Inicio usa paseos, agenda y salud registrados, sin premios', () => {
  const hoy=fechaLocal();
  const pets=[{id:'coco',nombre:'Coco',especie:'perro',peso:14,
    actividades:[{tipo:'Paseo',fecha:hoy,duracion:30}],
    agenda:[{tipo:'Consulta',titulo:'Control veterinario',fecha:hoy}],
    salud:{vacunas:[{nombre:'Antirrábica',proximaDosis:hoy}]}}];
  const pant=pantallas(pets),inicio=aTexto(pant.vistaInicio()),paseos=aTexto(pant.vistaPaseos());
  assert.match(inicio,/30 minutos/);
  assert.match(inicio,/Control veterinario/);
  assert.match(inicio,/Antirrábica/);
  assert.match(inicio,/seccion=Salud#mascota/);
  assert.match(paseos,/seccion=Actividad#mascota/);
  assert.doesNotMatch(inicio,/logros/i);
});
test('Los tres documentos comparten una navegación de siete accesos', () => {
  for(const p of ['/mimascota/','/mimascota/social-v13.html','/mimascota/invitaciones.html']){
    const html=navHtml(p), pie=html.match(/<div class="mimo-bottom">([\s\S]*?)<\/div>/)?.[1];
    assert.ok(pie, 'barra ausente en '+p);
    assert.equal([...pie.matchAll(/<(?:a|button)\b/g)].length,7);
    const panels=[...html.matchAll(/data-panel="([^"]+)"/g)].map(m=>m[1]);
    const triggers=[...html.matchAll(/data-menu="([^"]+)"/g)].map(m=>m[1]);
    assert.ok(triggers.every(x=>panels.includes(x)), 'panel sin destino en '+p);
    assert.match(pie,/data-nav="inicio"/);
    assert.match(pie,/data-nav="turnos"/);
    assert.match(pie,/mimo-urgencias/);
  }
  assert.match(leer('menu-v14.css'),/grid-template-columns:repeat\(7,minmax\(0,1fr\)\)/);
});
test('HTML carga el mismo menú y la misma paleta', () => {
  for(const p of ['index.html','social-v13.html','invitaciones.html']){
    const c=leer(p);
    assert.match(c,/menu-unificado\.js\?v=87/);
    assert.match(c,/menu-v14\.css\?v=32/);
    assert.match(c,/paletas\.css\?v=88/);
  }
});

test('Catálogos reemplaza Publicar abajo; acciones de Comunidad arriba',()=>{
 for(const p of ['/mimascota/','/mimascota/social-v13.html','/mimascota/invitaciones.html']){
  const pie=navHtml(p).split('<div class="mimo-bottom">')[1];
  assert.match(pie,/data-nav="catalogos"/);
  assert.match(pie,/#catalogo"/);
  assert.doesNotMatch(pie,/data-nav="publicar"|mimo-publicar-inferior/);
  assert.equal([...pie.matchAll(/<(?:a|button)\b/g)].length,7);
 }
 const c=leer('comunidad.js');
 assert.match(c,/mimo-comunidad-barra/);
 assert.match(c,/mimo-comunidad-publicar/);
 assert.match(c,/aria-label':'Mensajes'/);
 assert.doesNotMatch(c,/🐾 Huellitas del barrio/);
 assert.match(leer('paletas.css'),/grid-template-rows:auto minmax\(0,1fr\)/);
 assert.match(c,/class:'mimo-comunidad-publicaciones'/);
});
test('El mapa de avistamientos tiene un ícono distinto del mapa general', () => {
 const js=leer('menu-unificado.js');
 assert.match(js,/sightings:/);
 assert.match(js,/\["Mapa comunitario de avistamientos","sightings"\]/);
 assert.match(js,/\["Mapa","map"\]/);
 assert.match(leer('rescate-vistas.js'),/📍 Mapa de avistamientos/);
});
test('Las mascotas usan miniaturas compartidas en Inicio, Paseos y submenú', () => {
 assert.match(leer('inicio.js'),/miniaturaMascota\(m\)/);
 assert.match(leer('menu-mascotas.js'),/miniaturaMascota\(m\)/);
 assert.match(leer('perfiles.js'),/miniaturaMascota\(m\)/);
 const c=leer('foto-mascota.js');
 assert.match(c,/rpcPerfiles\('mi_mascota'/);
 assert.match(c,/if\(foto\)\{mostrarFoto\(foto\);return;\}/);
 assert.match(c,/m\.fotoPrincipalId/);
});
test('La foto de perfil prevalece sobre el avatar y la copia privada', async () => {
 const source=leer('foto-mascota.js').replace(/^import .*;?\s*$/gm,'').replace(/^export /gm,'');
 const h=(tag,props={},...children)=>({
  tag,props,children:children.flat(),isConnected:true,
  replaceChildren(...n){this.children=n;}
 });
 let privadas=0;
 const factory=new Function('h','avatar','leerArchivo','rpcPerfiles','window','Event','URL',
   source+'\nreturn miniaturaMascota;');
 const fn=factory(h,()=>h('div',{class:'avatar'},'avatar'),async()=>{privadas++;return null;},
  async()=>({foto:'data:image/jpeg;base64,QUJD'}),{dispatchEvent:()=>{}},function(){},{});
 const box=fn({id:'coco',nombre:'Coco',especie:'perro',fotoPrincipalId:'foto-privada'});
 assert.equal(box.children[0].tag,'div');
 await Promise.resolve();await Promise.resolve();await Promise.resolve();
 assert.equal(box.children[0].tag,'img');
 assert.match(box.children[0].props.src,/^data:image\/jpeg;base64,/);
 assert.equal(privadas,0);
});

test('Si falta foto recortada, intenta la foto privada de la misma mascota', async () => {
 const source=leer('foto-mascota.js').replace(/^import .*;?\s*$/gm,'').replace(/^export /gm,'');
 const h=(tag,props={},...children)=>({
  tag,props,children:children.flat(),isConnected:true,
  replaceChildren(...n){this.children=n;},
  addEventListener(){}
 });
 let privadas=0;
 const factory=new Function('h','avatar','leerArchivo','rpcPerfiles','window','Event','URL',
   source+'\nreturn miniaturaMascota;');
 const fn=factory(h,()=>h('div',{class:'avatar'},'avatar'),
  async()=>{privadas++;return {type:'image/jpeg'};},async()=>({foto:null}),
  {dispatchEvent:()=>{}},function(){},
  {createObjectURL:()=> 'blob:foto-privada',revokeObjectURL(){}});
 const box=fn({id:'sin-recorte',nombre:'Toby',especie:'perro',fotoPrincipalId:'foto-original'});
 await Promise.resolve();await Promise.resolve();await Promise.resolve();
 await Promise.resolve();await Promise.resolve();
 assert.equal(privadas,1);
 assert.equal(box.children[0].tag,'img');
 assert.equal(box.children[0].props.src,'blob:foto-privada');
});

test('Las publicaciones propias muestran la miniatura sin cambiar la privacidad de terceros', () => {
 const codigo=leer('comunidad.js');
 assert.match(codigo,/p\.propio&&pet\?miniaturaMascota\(pet\)/);
 assert.match(codigo,/if\(!\(p\.propio&&pet\)\)cargarFoto\(p,img\)/);
});

test('El menú superior tiene exactamente tres grupos sin Inicio duplicado', () => {
 const nombres=['Comunidad y contactos','Ayuda y rescate','Mi cuenta'];
 for(const pagina of ['/mimascota/','/mimascota/social-v13.html','/mimascota/invitaciones.html']){
  const html=navHtml(pagina);
  const panel=html.match(/<section class="mimo-panel" data-panel="perfil" id="menu-perfil" hidden>([\s\S]*?)<\/section>/)?.[1];
  assert.ok(panel,'Falta el menú superior en '+pagina);
  const grupos=[...panel.matchAll(/<div class="mimo-menu-seccion" role="group" aria-labelledby="([^"]+)">([\s\S]*?)<\/div>/g)];
  assert.equal(grupos.length,3);
  for(let i=0;i<grupos.length;i++){
   assert.match(grupos[i][2],new RegExp('<h3 class="mimo-menu-grupo" id="'+grupos[i][1]+'">'+nombres[i]+'<\\/h3>'));
  }
  assert.doesNotMatch(panel,/<a[^>]*>Inicio<\/a>/);
  const enlaces=[...panel.matchAll(/<a href="([^"]+)"[^>]*>([^<]+)<\/a>/g)].map(m=>({href:m[1],nombre:m[2]}));
  assert.equal(enlaces.length,7);
  const buscados=[
   ['Buscar personas y mascotas','./social-v13.html?vista=buscar'],
   ['Mensajes','./social-v13.html?vista=mensajes'],
   ['Protección animal',pagina.endsWith('/')?'#proteccion':'./#proteccion'],
   ['Gestión profesional e institucional','./invitaciones.html'],
   ['Mi perfil',pagina.endsWith('/')?'#persona':'./#persona'],
   ['Configuración',pagina.endsWith('/')?'#configuracion':'./#configuracion'],
   ['Administración',pagina.endsWith('/')?'#admin':'./#admin']
  ];
  for(const [nombre,href] of buscados)assert.ok(enlaces.some(e=>e.nombre===nombre&&e.href===href),nombre+' sin ruta correcta en '+pagina);
  assert.match(panel,/<a href="[^"]+" id="nav-admin" hidden>Administración<\/a>/);
  assert.match(panel,/Cerrar sesión<\/button>/);
 }
});
test('Los títulos agrupados usan la paleta activa y mantienen contraste', () => {
 const estilos=leer('paletas.css');
 assert.match(estilos,/nav\.mimo-nav #menu-perfil \.mimo-menu-seccion \+ \.mimo-menu-seccion/);
 assert.match(estilos,/nav\.mimo-nav #menu-perfil \.mimo-menu-grupo/);
 assert.match(estilos,/color:var\(--mimo-muted\)/);
});

test('El ingreso nuevo abre Inicio incluso si antes estaba en otra pantalla', () => {
 const source=leer('sesion.js');
 assert.match(source,/if\(modo==='login'\)[^\n]*await entrar\(\{nuevoIngreso:true\}\)/);
 assert.match(source,/if\(modo==='registro'\)[^\n]*if\(x\.session\)await entrar\(\{nuevoIngreso:true\}\)/);
 assert.match(source,/if\(nuevoIngreso\)fijarPantallaInicio\(\)/);
 assert.match(source,/history\.replaceState\(history\.state,'',location\.pathname\+location\.search\+'#inicio'\)/);
 assert.match(leer('aplicacion.js'),/Object\.hasOwn\(vistas,solicitada\)\?solicitada:'inicio'/);
});
test('Al salir normalmente prepara Inicio sin resetear la navegación en segundo plano', () => {
 const source=leer('sesion.js').replace(/^import .*;?\s*$/gm,'').replace(/^export /gm,'');
 const listeners={}, current={pathname:'/mimascota/',search:'',hash:'#paseos'};
 let cambios=0,ultimaUrl=null;
 const hist={state:{dato:'guardado'},replaceState(state,title,url){
  cambios++;ultimaUrl=url;current.hash=url.slice(url.indexOf('#'));
  assert.equal(state,hist.state);
 }};
 const factory=new Function('window','location','history',
  source+'\nreturn {fijarPantallaInicio, activar:()=>{arrancado=true}, recuperar:()=>{recovery=true}};');
 const app=factory({addEventListener:(name,cb)=>{listeners[name]=cb;}},current,hist);
 assert.ok(typeof listeners.pagehide==='function');
 assert.ok(!listeners.visibilitychange,'No debe resetearse por cambiar de app momentáneamente');
 listeners.pagehide();
 assert.equal(current.hash,'#paseos','Antes de entrar no debe cambiarse la ruta');
 app.fijarPantallaInicio();
 assert.equal(ultimaUrl,'/mimascota/#inicio');
 assert.equal(current.hash,'#inicio');
 assert.equal(cambios,1);
 app.activar();
 listeners.pagehide();
 assert.equal(cambios,1,'Inicio no genera entradas de historial innecesarias');
 current.hash='#mascota';
 listeners.pagehide();
 assert.equal(current.hash,'#inicio');
 assert.equal(cambios,2);
 current.hash='#social';
 app.recuperar();
 listeners.pagehide();
 assert.equal(current.hash,'#social','La recuperación de contraseña no modifica la ruta');
});
test('La versión de desarrollo se muestra en Configuración', () => {
 assert.match(leer('version.js'),/MIMOS_VERSION = 'v30\.0-dev'/);
 assert.match(leer('configuracion.js'),/MIMOS_VERSION/);
 assert.match(leer('configuracion.js'),/version\.js\?v=80/);
 assert.match(leer('index.html'),/app\.js\?v=88/);
});

test('Mis mascotas: alta compacta, perfiles primero y Huellitas Comunitarias después',()=>{
 for(const pagina of ['/mimascota/','/mimascota/social-v13.html','/mimascota/invitaciones.html']){
  const panel=navHtml(pagina).match(/<section class="mimo-panel" data-panel="mascotas" id="menu-mascotas" hidden>([\s\S]*?)<\/section>/)[1];
  const prefijo=pagina.endsWith('/')?'#':'./#';
  assert.ok(panel.includes('class="mimo-mascotas-agregar" href="'+prefijo+'agregar-mascota" aria-label="Agregar mascota"'));
  assert.doesNotMatch(panel,/>Agregar mascota<\/a>/);
  assert.ok(panel.indexOf('mimo-menu-mascotas-lista')<panel.indexOf('Huellitas Comunitarias'));
  assert.ok(panel.includes('href="'+prefijo+'perritos">Huellitas Comunitarias'));
 }
 assert.doesNotMatch(leer('menu-mascotas.js'),/Tus perfiles/);
});
