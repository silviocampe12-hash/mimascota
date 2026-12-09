'use strict';
const {test}=require('node:test');
const assert=require('node:assert/strict');
const {readFileSync}=require('node:fs');
const {join}=require('node:path');
const leer=path=>readFileSync(join(__dirname,'..',path),'utf8');
const preparar=c=>c.replace(/^import[\s\S]*?from\s*['"][^'"]+['"];?\s*/gm,'').replace(/^export /gm,'');
function simular(){
 const code=preparar(leer('turneros-servicios.js'));
 return new Function('h','sb','resultado','cargarMascotas','fechaLocal','miniaturaMascota','reflejarTurnoAgenda','enlaceAgendaMascota',
  code+'\nreturn {defecto,libre,estadoVigente,pendiente,diaValido,horasDisponibles};')(
  ()=>{},null,null,()=>[],()=>'',()=>{},()=>{},()=>{});
}
test('Paseadores y peluquería tienen servicios y confirmación configurable',()=>{
 const v=simular().defecto();
 assert.equal(v.perfiles.paseador.servicios.length,3);
 assert.equal(v.perfiles.peluqueria.servicios.length,4);
 assert.equal(v.perfiles.paseador.servicios.find(s=>s.id==='grupal60').cupos,4);
 assert.equal(v.perfiles.peluqueria.servicios.find(s=>s.id==='completo').minutos,90);
 assert.ok(v.perfiles.paseador.servicios.every(s=>['manual','auto'].includes(s.modo)));
});
test('Horario grupal admite cupos y bloquea turnos superpuestos',()=>{
 const f=simular(),m={contenido:f.defecto()},date='2030-01-07';
 const grupal=m.contenido.perfiles.paseador.servicios.find(s=>s.id==='grupal60');
 const individual=m.contenido.perfiles.paseador.servicios[0];
 assert.ok(f.libre(m,'paseador',grupal,date,'10:00'));
 for(let i=0;i<4;i++){
  m.contenido.reservas.push({id:String(i),tipo:'paseador',servicioId:'grupal60',fecha:date,hora:'10:00',estado:'confirmado'});
  assert.equal(f.libre(m,'paseador',grupal,date,'10:00'),i<3);
 }
 assert.equal(f.libre(m,'paseador',individual,date,'10:15'),false);
 assert.ok(f.libre(m,'paseador',individual,date,'11:00'));
 assert.equal(f.libre(m,'paseador',individual,date,'20:00'),false);
});
test('Solicitudes caducadas liberan cupo sin convertirlo en reserva confirmada',()=>{
 const f=simular(),m={contenido:f.defecto()},date='2030-01-07',s=m.contenido.perfiles.paseador.servicios[0];
 m.contenido.reservas.push({id:'x',tipo:'paseador',servicioId:s.id,fecha:date,hora:'10:00',estado:'pendiente',vence:'2020-01-01T00:00:00.000Z'});
 assert.equal(f.estadoVigente(m.contenido.reservas[0]),'vencido');
 assert.equal(f.libre(m,'paseador',s,date,'10:00'),true);
});
test('Agenda refleja creación y cambio de estado con el mismo identificador',async()=>{
 let pets=[{id:'coco',nombre:'Coco',agenda:[]}],eventos=[];
 const code=preparar(leer('agenda-turneros.js'));
 const {reflejarTurnoAgenda}=new Function('cargarMascotas','guardarMascotas','window',code+'\nreturn {reflejarTurnoAgenda};')(
 ()=>pets,async next=>{pets=next;},{dispatchEvent:e=>eventos.push(e.type)});
 const base={id:'abc',tipo:'paseador',mascotaId:'coco',mascotaNombre:'Coco',fecha:'2030-01-07',hora:'10:00',servicio:'Paseo individual',estado:'pendiente',demo:true};
 await reflejarTurnoAgenda(base);
 assert.equal(pets[0].agenda.length,1);
 assert.match(pets[0].agenda[0].titulo,/Pendiente de aprobación/);
 await reflejarTurnoAgenda({...base,estado:'confirmado'});
 assert.equal(pets[0].agenda.length,1);
 assert.match(pets[0].agenda[0].titulo,/Confirmado/);
 await reflejarTurnoAgenda({...base,estado:'cancelado'});
 assert.equal(pets[0].agenda.length,1);
 assert.equal(pets[0].agenda[0].turnoEstado,'cancelado');
 assert.ok(eventos.includes('mimo-agenda-cambio'));
});
test('Turneros independientes no mezclan peluquería con consultas veterinarias',()=>{
 const vet=leer('turnos.js'),app=leer('aplicacion.js'),dirs=leer('veterinarios.js'),es=leer('perfiles-especiales.js');
 assert.match(vet,/turneroPerfil\(perfil='demo',tipoFijo='veterinaria'\)/);
 assert.match(app,/turnero-paseador/);
 assert.match(app,/turnero-peluqueria/);
 assert.doesNotMatch(dirs,/agendaDesplegable\(x\.id,tipo==='estetica'/);
 assert.match(es,/panelTurnos\('demo','veterinaria'\)/);
});
test('Acceso de prueba explica futuras autorizaciones y respeta datos privados',()=>{
 const ui=leer('turneros-servicios.js');
 assert.match(ui,/Más adelante se aplicarán los permisos/);
 assert.match(ui,/No permite ver ni modificar datos de otros usuarios/);
 assert.match(ui,/mimo_turneros_demo/);
 assert.match(ui,/reflejarTurnoAgenda/);
});
