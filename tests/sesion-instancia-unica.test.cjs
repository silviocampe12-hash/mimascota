const test=require('node:test');
const assert=require('node:assert/strict');
const fs=require('node:fs');
const path=require('node:path');
const root=path.join(__dirname,'..');
test('Todos los módulos que importan sesión comparten la misma instancia',()=>{
 const entry=fs.readFileSync(path.join(root,'app.js'),'utf8');
 const canonical=entry.match(/from\s+['"](\.\/sesion\.js[^'"]*)['"]/)[1];
 const imports=[];
 for(const file of fs.readdirSync(root).filter(f=>f.endsWith('.js'))){
  const code=fs.readFileSync(path.join(root,file),'utf8');
  for(const m of code.matchAll(/from\s+['"](\.\/sesion\.js[^'"]*)['"]/g)){
   imports.push(file);
   assert.equal(m[1],canonical,file+' debe compartir la sesión inicializada');
  }
 }
 assert.ok(imports.includes('perritos-comunitarios.js'));
 assert.ok(imports.includes('profesionales-v301.js'));
});
test('Comunidad y la aplicación comparten la instancia de Huellitas',()=>{
 const a=fs.readFileSync(path.join(root,'aplicacion.js'),'utf8');
 const b=fs.readFileSync(path.join(root,'comunidad.js'),'utf8');
 const ref=s=>s.match(/from\s+['"](\.\/perritos-comunitarios\.js[^'"]*)['"]/)[1];
 assert.equal(ref(a),ref(b));
});
