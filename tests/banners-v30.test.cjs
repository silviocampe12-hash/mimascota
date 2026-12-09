'use strict';
const {test}=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path');
const leer=p=>fs.readFileSync(path.join(__dirname,'..',p),'utf8');
test('Conserva los tres anuncios y la rotación sincronizada de 60 segundos',()=>{
 const js=leer('menu-unificado.js'),css=leer('empresas_amigas/rotacion.css');
 const banner=js.slice(js.indexOf('<div class="mimo-banner">'),js.indexOf('<div class="mimo-actions">'));
 assert.match(banner,/Constructora X/);assert.match(banner,/Huella Verde/);assert.match(banner,/Dulces Sueños/);
 assert.match(banner,/banner_dulces_suenos\.png/);assert.match(banner,/MimoAnimales\.duo/);
 assert.match(css,/mimo-anuncio-tres-empresas 60s linear infinite/);
 assert.match(css,/mimo-anuncio-dos\{animation-delay:20s\}/);assert.match(css,/mimo-anuncio-tres\{animation-delay:40s\}/);
 assert.doesNotMatch(css,/mimo-anuncio-dulce-suenos\{animation:none/);
 const top=js.slice(js.indexOf('<div class="mimo-actions">'),js.indexOf('<section class="mimo-panel" data-panel="perfil"'));
 assert.doesNotMatch(top,/mimo-tema-rapido|mimo-aviso-rapido/);
});
