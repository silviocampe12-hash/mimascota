'use strict';
const {test}=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path');
const leer=p=>fs.readFileSync(path.join(__dirname,'..',p),'utf8');
test('Logo de chat sin fondo y al 20%; acceso a tema y avisos globales',()=>{assert.match(leer('paletas.css'),/#layout \.chat-watermark\{background-color:transparent;opacity:\.20/);const menu=leer('menu-unificado.js');assert.match(menu,/mimo-tema-rapido/);assert.match(menu,/route\('avisos'\)/);assert.match(menu,/data-nav="turnos"/);assert.doesNotMatch(menu,/data-nav="paseos"/);});
test('Agenda mantiene asociación por id, no duplica registros y no avisa cancelaciones',async()=>{
 let datos=[{id:'m1',nombre:'Luna',agenda:[]},{id:'m2',nombre:'Luna',agenda:[]}],escrituras=0;
 const c=leer('agenda-turneros.js').replace(/^import .*$/gm,'').replace(/^export /gm,'');
 const api=new Function('cargarMascotas','guardarMascotas','window','Event',c+'\nreturn {reflejarTurnoAgenda,reconciliarTurnosAgenda};')(()=>datos,async next=>{datos=next;escrituras++;},{dispatchEvent(){}},function(){});
 const t={id:'t1',mascotaId:'m1',mascotaNombre:'Luna',tipo:'veterinaria',servicio:'Control',fecha:'2026-12-10',hora:'10:00',estado:'reservado',demo:false};
 await api.reflejarTurnoAgenda(t);await api.reflejarTurnoAgenda(t);assert.equal(escrituras,1);assert.equal(datos[0].agenda.length,1);assert.equal(datos[1].agenda.length,0);
 await api.reconciliarTurnosAgenda([{...t,estado:'cancelado'}]);assert.equal(datos[0].agenda[0].notificar,false);assert.equal(datos[0].agenda[0].turnoEstado,'cancelado');
 await api.reconciliarTurnosAgenda([{...t,id:'sin-vinculo'}]);assert.equal(datos[0].agenda.length,1);
});
test('Protección animal, adopciones y avisos tienen rutas reales',()=>{const js=leer('aplicacion.js');assert.match(js,/avisos:vistaAvisos/);assert.match(js,/adopciones: \(\) => rescates\.vista\('adopciones'\)/);assert.match(js,/#perritos/);assert.match(leer('rescate-formulario.js'),/Adopción responsable/);});
