const test=require('node:test');
const assert=require('node:assert/strict');
const fs=require('node:fs');
const path=require('node:path');
const code=fs.readFileSync(path.join(__dirname,'..','perritos-comunitarios.js'),'utf8');
function auth(sb){const start=code.indexOf('async function verificarModeracionComunitaria()');const end=code.indexOf('function vistaModeracionComunitaria',start);return new Function('sb','resultado',code.slice(start,end)+';return verificarModeracionComunitaria;')(sb,async p=>{const r=await p;if(r.error)throw r.error;return r.data;});}
function mock(rol,user={id:'test-user'}){return {auth:{getUser:async()=>({data:{user}})},from(name){assert.equal(name,'permisos');return {select(column){assert.equal(column,'rol');return {eq(key,value){assert.equal(key,'usuario_id');assert.equal(value,user.id);return {maybeSingle:async()=>({data:rol?{rol}:null})};}};}};}};}
test('Consulta rol vigente para la cuenta autenticada',async()=>{assert.equal(await auth(mock('superadministrador'))(),'superadministrador');assert.equal(await auth(mock('administrador'))(),'administrador');assert.equal(await auth(mock(null))(),null);assert.equal(await auth(mock(null,null))(),null);});
test('No habilita moderación cuando falla Supabase',async()=>{const sb=mock('superadministrador');sb.auth.getUser=async()=>({error:new Error('offline')});await assert.rejects(auth(sb)(),/offline/);});
test('La ruta de moderación no depende de la carga del directorio ni de esAdmin en memoria',()=>{assert.match(code,/if\(slug\(\)==='moderacion'\)\{destino\.replaceChildren\(vistaModeracionComunitaria/);assert.match(code,/if\(!\['administrador','superadministrador'\]\.includes\(rol\)\)/);assert.doesNotMatch(code,/esAdmin\(\)\?moderacion/);});
