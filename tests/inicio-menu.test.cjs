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
  const factory = new Function('h','cargarMascotas','fechaLocal','obtenerMascotaSeleccionadaId',
    codigo + '\nreturn {vistaInicio,vistaPaseos};');
  return factory(elemento, () => pets, fechaLocal, () => null);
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
test('Los tres documentos comparten una navegación de seis accesos', () => {
  for(const p of ['/mimascota/','/mimascota/social-v13.html','/mimascota/invitaciones.html']){
    const html=navHtml(p), pie=html.match(/<div class="mimo-bottom">([\s\S]*?)<\/div>/)?.[1];
    assert.ok(pie, 'barra ausente en '+p);
    assert.equal([...pie.matchAll(/<(?:a|button)\b/g)].length,6);
    const panels=[...html.matchAll(/data-panel="([^"]+)"/g)].map(m=>m[1]);
    const triggers=[...html.matchAll(/data-menu="([^"]+)"/g)].map(m=>m[1]);
    assert.ok(triggers.every(x=>panels.includes(x)), 'panel sin destino en '+p);
    assert.match(pie,/data-nav="inicio"/);
    assert.match(pie,/data-nav="paseos"/);
    assert.match(pie,/mimo-urgencias/);
  }
  assert.match(leer('menu-v14.css'),/grid-template-columns:repeat\(6,minmax\(0,1fr\)\)/);
});
test('HTML carga el mismo menú y la misma paleta', () => {
  for(const p of ['index.html','social-v13.html','invitaciones.html']){
    const c=leer(p);
    assert.match(c,/menu-unificado\.js\?v=50/);
    assert.match(c,/menu-v14\.css\?v=30/);
    assert.match(c,/paletas\.css\?v=54/);
  }
});
