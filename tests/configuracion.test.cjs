'use strict';
const {test}=require('node:test'),assert=require('node:assert/strict');
const {readFileSync}=require('node:fs'),{join}=require('node:path');
const leer=f=>readFileSync(join(__dirname,'..',f),'utf8');

function probarVista(){
 const js=leer('configuracion.js').replace(/^import .*;?\s*$/gm,'').replace(/^export /gm,'');
 const h=(tag,props={},...children)=>({tag,props,children:children.flat()});
 const mod=new Function('h','sb','resultado','REDIRECT_URL','cuentaActual','audienciaPredeterminada',
  'guardarAudienciaPredeterminada','opcionesAudiencia','cargarPreferenciasComunidad',
  'leerPreferenciasAvisos','guardarPreferenciasAvisos','MIMOS_VERSION','MIMOS_FECHA',
  'MIMOS_ESTADO','localStorage',
  js+'\nreturn {configuracionVista}');
 const app=mod(h,null,()=>{},'https://example.org/',()=>null,()=> 'publico',
  ()=>{},[['publico','Público']],()=>{},
  ()=>({agenda:true,paseos:true,salud:true,turnos:true}),()=>{},
  'v30.0-dev','2026-12-07','Desarrollo', {getItem:()=>null});
 return JSON.stringify(app.configuracionVista());
}
test('Configuración presenta seis secciones reales plegables',()=>{
 const ui=probarVista();
 for(const nombre of ['Cuenta y seguridad','Privacidad','Notificaciones','Apariencia y accesibilidad','Mis datos','Ayuda y acerca de MIMOS'])
  assert.ok(ui.includes(nombre),nombre);
 assert.equal((ui.match(/"tag":"details"/g)||[]).length,6);
 assert.match(ui,/v30\.0-dev/);
 assert.match(ui,/Cambiar contraseña/);
 assert.match(ui,/Descargar mis datos personales y mascotas/);
 assert.match(ui,/no está habilitada/);
});

test('Auth usa métodos estándar de Supabase sin exponer secretos',()=>{
 const js=leer('configuracion.js');
 assert.match(js,/sb\.auth\.updateUser\(\{email:nuevo,options:/);
 assert.match(js,/sb\.auth\.updateUser\(\{password\}\)/);
 assert.match(js,/sb\.auth\.signOut\(\{scope:'others'\}\)/);
 assert.match(js,/if\(password!==confirmacion\)/);
 assert.doesNotMatch(js,/service_role|auth\.admin\./i);
});

test('La privacidad respeta los RPC existentes y la cuenta vigente',()=>{
 const js=leer('configuracion.js');
 for(const palabra of ["'mimo_v13'","'mimo_v16'","'mimo_preferencias_publicaciones'","'guardar_privacidad'","'guardar_perfil'"])
  assert.ok(js.includes(palabra),palabra);
 assert.match(js,/cuentaActual\(\)\?\.id!==id/);
 assert.match(js,/guardarAudienciaPredeterminada\(audiencia\)/);
 assert.match(js,/perfil\.nombre,modo,leidos:/);
});

test('Las preferencias de avisos son diferentes para cada cuenta y toleran datos dañados',()=>{
 const storage=new Map(),events=[];
 const localStorage={getItem:k=>storage.get(k)??null,setItem:(k,v)=>storage.set(k,v)};
 const evento=function(tipo,opts){this.type=tipo;this.detail=opts.detail;};
 const js=leer('preferencias-avisos.js').replace(/^export /gm,'');
 const m=new Function('localStorage','window','CustomEvent',
  js+'\nreturn {leerPreferenciasAvisos,guardarPreferenciasAvisos}')(localStorage,{dispatchEvent:e=>events.push(e)},evento);
 const a='12345678-1234-1234-1234-123456789abc',b='12345678-1234-1234-1234-123456789abd';
 assert.equal(m.leerPreferenciasAvisos(a).turnos,true);
 m.guardarPreferenciasAvisos(a,{agenda:false,turnos:false,paseos:true,salud:true});
 assert.equal(m.leerPreferenciasAvisos(a).turnos,false);
 assert.equal(m.leerPreferenciasAvisos(b).turnos,true);
 assert.equal(events.length,1);
 storage.set('mimo:preferencias-avisos:v1:'+a,'{roto');
 assert.equal(m.leerPreferenciasAvisos(a).agenda,true);
 assert.throws(()=>m.guardarPreferenciasAvisos('mala',{}));
});

test('Avisos internos respetan cada categoría y reaccionan a cambios',()=>{
 const mascota=leer('avisos-mascotas.js'),turnos=leer('turnos.js');
 assert.match(mascota,/leerPreferenciasAvisos\(u\)/);
 assert.match(mascota,/a\.tipo==='Salud'\?prefs\.salud:a\.tipo==='Paseo'\?prefs\.paseos:prefs\.agenda/);
 assert.match(mascota,/mimo-preferencias-avisos/);
 assert.match(turnos,/const preferencias=leerPreferenciasAvisos\(id\);if\(!preferencias\.turnos/);
 assert.match(turnos,/mimo-preferencias-avisos/);
 assert.match(leer('configuracion.js'),/push con la aplicación cerrada/);
});

test('La exportación solo consulta registros privados acotados a la cuenta',()=>{
 const js=leer('configuracion.js');
 assert.match(js,/sb\.from\('mimo_cuenta_datos'\)/);
 assert.match(js,/\.eq\('propietario',usuario\.id\)/);
 assert.match(js,/\.in\('clave',\['mimo_persona_v1','mimo_mascotas'\]\)/);
 assert.match(js,/mimos-exportacion-parcial-v1/);
 assert.match(js,/No incluye medios originales/);
 assert.doesNotMatch(js,/\.delete\(\)|auth\.admin\.deleteUser/);
});

test('Accesibilidad se aplica en las tres páginas y el router usa la nueva Configuración',()=>{
 const js=leer('paletas.js'),css=leer('paletas.css');
 assert.match(js,/mimo_texto_v1/);
 assert.match(js,/mimo_movimiento_v1/);
 assert.match(js,/mimo-accesibilidad-cambiar/);
 assert.match(css,/data-mimo-texto="grande"/);
 assert.match(css,/data-mimo-movimiento="reducido"/);
 assert.match(leer('aplicacion.js'),/import \{configuracionVista\} from '\.\/configuracion\.js\?v=80'/);
 for(const p of ['index.html','social-v13.html','invitaciones.html']){
  const h=leer(p);
  assert.match(h,/paletas\.css\?v=80/);
  assert.match(h,/paletas\.js\?v=40/);
  assert.match(h,/turnos-avisos\.js\?v=80/);
  assert.match(h,/avisos-mascotas-inicio\.js\?v=80/);
 }
});

test('El horario silencioso respeta cruces de medianoche y no silencia sin permiso',()=>{
 const js=leer('preferencias-avisos.js').replace(/^export /gm,'');
 const m=new Function('localStorage','window','CustomEvent',js+
  '\nreturn {horarioSilencioso}')(null,null,null);
 const prefs={silencio:true,desde:'22:00',hasta:'08:00'};
 assert.equal(m.horarioSilencioso(prefs,new Date(2026,11,4,23,0)),true);
 assert.equal(m.horarioSilencioso(prefs,new Date(2026,11,4,7,59)),true);
 assert.equal(m.horarioSilencioso(prefs,new Date(2026,11,4,8,0)),false);
 assert.equal(m.horarioSilencioso(prefs,new Date(2026,11,4,12,0)),false);
 assert.equal(m.horarioSilencioso({...prefs,silencio:false},new Date(2026,11,4,23,0)),false);
 assert.equal(m.horarioSilencioso({...prefs,desde:'10:00',hasta:'14:00'},new Date(2026,11,4,12,0)),true);
 assert.equal(m.horarioSilencioso({...prefs,desde:'00:00',hasta:'00:00'},new Date(2026,11,4,12,0)),false);
 assert.match(leer('avisos-mascotas.js'),/horarioSilencioso\(prefs\)/);
 assert.match(leer('turnos.js'),/horarioSilencioso\(preferencias\)/);
});
test('Mis datos y soporte muestran acciones concretas, no eliminación ficticia',()=>{
 const js=leer('configuracion.js');
 assert.match(js,/navigator\.storage\?\.estimate/);
 assert.match(js,/mimo_cuenta_datos/);
 assert.match(js,/issues\/new/);
 assert.match(js,/eliminación definitiva de cuenta y datos asociados todavía no está habilitada/i);
 assert.match(js,/silencio:data\.has\('silencio'\)/);
 assert.match(js,/name:'desde',type:'time'/);
});
