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
    assert.match(pie,/data-nav="paseos"/);
    assert.match(pie,/mimo-urgencias/);
  }
  assert.match(leer('menu-v14.css'),/grid-template-columns:repeat\(7,minmax\(0,1fr\)\)/);
});
test('HTML carga el mismo menú y la misma paleta', () => {
  for(const p of ['index.html','social-v13.html','invitaciones.html']){
    const c=leer(p);
    assert.match(c,/menu-unificado\.js\?v=53/);
    assert.match(c,/menu-v14\.css\?v=32/);
    assert.match(c,/paletas\.css\?v=57/);
  }
});

test('El botón + Publicar es el primer acceso inferior y no está en la cabecera', () => {
 for(const p of ['/mimascota/','/mimascota/social-v13.html','/mimascota/invitaciones.html']){
  const html=navHtml(p),pie=html.match(/<div class="mimo-bottom">([\s\S]*?)<\/div>/)?.[1];
  assert.ok(pie);
  assert.match(pie,/class="mimo-publicar-inferior"/);
  assert.ok(pie.trim().startsWith('<a class="mimo-publicar-inferior"'));
  assert.match(pie,/href="(?:\.\/)?#publicar\/nueva"/);
  assert.equal([...pie.matchAll(/<(?:a|button)\b/g)].length,7);
  const cabecera=html.split('<div class="mimo-bottom">')[0];
  assert.doesNotMatch(cabecera,/mimo-publicar-inferior|mimo-publicar-visible/);
 }
 assert.match(leer('paletas.css'),/grid-template-columns:repeat\(7,minmax\(0,1fr\)\)/);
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
  assert.equal(enlaces.length,9);
  const buscados=[
   ['Buscar personas y mascotas','./social-v13.html?vista=buscar'],
   ['Mensajes','./social-v13.html?vista=mensajes'],
   ['Adopción y ayuda',pagina.endsWith('/')?'#ayuda':'./#ayuda'],
   ['Rescatistas y protectoras',pagina.endsWith('/')?'#rescatistas':'./#rescatistas'],
   ['Perfiles institucionales','./invitaciones.html'],
   ['Mi perfil',pagina.endsWith('/')?'#persona':'./#persona'],
   ['Mis turnos',pagina.endsWith('/')?'#turnos':'./#turnos'],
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
