'use strict';
// Pruebas del módulo de perritos comunitarios. Sin acceso a datos reales.
const {test}=require('node:test');
const assert=require('node:assert/strict');
const {readFileSync}=require('node:fs');
const {join}=require('node:path');
const read=f=>readFileSync(join(__dirname,'..',f),'utf8');
function modulo(perros=[],novedades=[]){
 const codigo=read('perritos-comunitarios.js').replace(/^import[\s\S]*?from\s*['"][^'"]+['"];?\s*/gm,'').replace(/^export /gm,'');
 const sb={from:tabla=>({
   select:()=>({
    eq:()=>({
     order:()=>tabla==='mimo_perritos_comunitarios'?perros:[],
     limit:()=>novedades
    })
   })
 })};
 // La forma de la consulta de novedades es .select().eq().order().limit().
 sb.from=tabla=>{
   const data=tabla==='mimo_perritos_comunitarios'?perros:novedades;
   const q={select:()=>q,eq:()=>q,order:()=>q,limit:()=>data};
   if(tabla==='mimo_perritos_comunitarios')q.order=()=>data;
   return q;
 };
 const f=new Function('h','sb','resultado','perfilVisible','centroCiudad','esAdmin',
  codigo+'\nreturn {normalizarCiudad,claveCiudad,leerPerrosComunitarios,leerNovedadesComunitarias,leerFeedPerritos};');
 return f(()=>{},sb,x=>Promise.resolve(x),()=>({ubicacion:null}),async()=>null,()=>false);
}
const demo=[
{id:'id-toto',slug:'demo-toto-marcos-juarez',nombre:'Toto',ciudad_clave:'ar|cordoba|marcos juarez',demo:true,estado:'publicado'},
{id:'id-pepa',slug:'demo-pepa-marcos-juarez',nombre:'Pepa',ciudad_clave:'ar|cordoba|marcos juarez',demo:true,estado:'publicado'},
{id:'id-otro',slug:'demo-otro-villa-maria',nombre:'Otro',ciudad_clave:'ar|cordoba|villa maria',demo:true,estado:'publicado'}
];
const noticias=[
{id:'n1',perrito_id:'id-toto',titulo:'Toto al sol',texto:'Historia de prueba',fecha:'2026-12-07T09:00:00Z',demo:true},
{id:'n2',perrito_id:'id-pepa',titulo:'Pepa',texto:'Presentación',fecha:'2026-12-07T11:00:00Z',demo:true},
{id:'n3',perrito_id:'id-otro',titulo:'Otro',texto:'Historia',fecha:'2026-12-07T12:00:00Z',demo:true}
];
test('Ciudad se filtra normalizada y conserva caracteres del nombre original',()=>{
 const m=modulo();assert.equal(m.claveCiudad({pais:'AR',provincia:'Córdoba',ciudad:'Marcos Juárez'}),'ar|cordoba|marcos juarez');
 assert.equal(m.normalizarCiudad('  MARCOS   JUÁREZ '),'marcos juarez');
});
test('Feed general contiene publicaciones comunitarias enlazadas, sin fingir propiedad',async()=>{
 const p=await modulo(demo,noticias).leerFeedPerritos({ambito:'global'});
 assert.equal(p.length,3);assert.equal(p.filter(x=>x.demo).length,3);
 assert.ok(p.every(x=>x.comunitario===true&&!x.propio&&x.audiencia==='publico'));
 assert.equal(p[0].perritoSlug,'demo-toto-marcos-juarez');
});
test('Feed local no mezcla localidades y sin perfil de ubicación no inventa ciudad',async()=>{
 const m=modulo(demo,noticias);
 const p=await m.leerFeedPerritos({ambito:'local',ubicacion:{pais:'AR',provincia:'Córdoba',ciudad:'Marcos Juárez'}});
 assert.equal(p.length,2);
 assert.equal((await m.leerFeedPerritos({ambito:'local'})).length,0);
});
test('La ficha tiene fuentes, necesidades y aviso de ubicaciones no exactas',()=>{
 const c=read('perritos-comunitarios.js');
 assert.match(c,/Fuentes y documentación/);
 assert.match(c,/Necesidades pendientes/);
 assert.match(c,/no se publica ubicación exacta/);
 assert.match(c,/estado:'pendiente'/);
});
test('Novedades comunitarias se proyectan en Comunidad y se separan de comentarios locales',()=>{
 const c=read('comunidad.js');
 assert.match(c,/leerFeedPerritos/);
 assert.match(c,/p\.comunitario/);
 assert.match(c,/Interacciones comunitarias disponibles en una próxima versión/);
 assert.match(c,/perritoSlug/);
});
