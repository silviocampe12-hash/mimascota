'use strict';
// Identidad única MIMOS: recursos reales y metadatos instalables.
const {test}=require('node:test');
const assert=require('node:assert/strict');
const fs=require('node:fs');
const {join}=require('node:path');
const root=join(__dirname,'..');
const leer=p=>fs.readFileSync(join(root,p),'utf8');
test('Los archivos del logotipo e isotipo existen y tienen el color institucional',()=>{
 const logo=leer('Imágenes/identidad/mimos-logotipo.svg'),huella=leer('Imágenes/identidad/mimos-huella.svg');
 assert.match(logo,/fill="#db6500"/);
 assert.match(huella,/fill="#db6500"/);
 assert.match(logo,/viewBox/);
 assert.match(huella,/viewBox/);
 assert.equal(fs.existsSync(join(root,'Imágenes/logo.png')),false,'No debe quedar el antiguo logo');
});
test('Íconos de instalación son PNG válidos de 192 y 512 píxeles',()=>{
 for(const n of [192,512]){
  const buf=fs.readFileSync(join(root,'Imágenes/identidad/mimos-icon-'+n+'.png'));
  assert.equal(buf.subarray(0,8).toString('hex'),'89504e470d0a1a0a');
  assert.equal(buf.readUInt32BE(16),n);
  assert.equal(buf.readUInt32BE(20),n);
 }
});
test('El manifiesto PWA referencia la huella y fija marca naranja',()=>{
 const m=JSON.parse(leer('manifest.webmanifest'));
 assert.equal(m.theme_color,'#db6500');
 assert.equal(m.short_name,'MIMOS');
 assert.equal(m.display,'standalone');
 for(const n of [192,512])assert.ok(m.icons.some(i=>i.src.endsWith('mimos-icon-'+n+'.png')&&i.sizes===n+'x'+n));
 for(const p of ['index.html','social-v13.html','invitaciones.html']){
  const html=leer(p);
  assert.match(html,/manifest\.webmanifest/);
  assert.match(html,/mimos-huella\.svg/);
  assert.match(html,/theme-color.*#db6500/);
 }
});
test('Apariencia solo muestra modos claro y oscuro, no nueve paletas',()=>{
 const html=leer('apariencia.js'),css=leer('paletas.css'),js=leer('paletas.js');
 assert.match(html,/\['claro','oscuro'\]/);
 assert.doesNotMatch(html,/opciones\.map|apariencia-paletas|Según dispositivo/);
 assert.doesNotMatch(css,/\[data-paleta="salvia"\]|\[data-paleta="mandarina"\]/);
 assert.match(css,/--mimo-primary:#db6500/);
 assert.match(css,/data-tema="oscuro"/);
 assert.match(js,/mimo_texto_v1/);
 assert.match(js,/mimo_movimiento_v1/);
 assert.doesNotMatch(js,/mimo-paleta-cambiar/);
});
test('La huellita oficial es el símbolo predeterminado de Me gusta',()=>{
 const js=leer('mascotas.js'),social=leer('comunidad.js'),css=leer('paletas.css');
 assert.match(js,/img\.src='\.\/Imágenes\/identidad\/mimos-huella\.svg'/);
 assert.match(js,/img\.className='huella'/);
 assert.match(social,/huella\(p\.avatarPet/);
 assert.match(css,/mimos-logotipo\.svg/);
 assert.doesNotMatch(css,/img\/logo\.png/);
});
