'use strict';
const {test}=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path');
const c=fs.readFileSync(path.join(__dirname,'..','musica.js'),'utf8').replace(/^import .*$/gm,'').replace(/^export /gm,'');
const api=new Function('window','document',c+'\nreturn {PISTAS,normalizarMusica,sintetizar};')({addEventListener(){}},{addEventListener(){}});
test('Catálogo original y cuatro pistas CC0 con ids únicos',()=>{assert.equal(api.PISTAS.length,10);assert.equal(new Set(api.PISTAS.map(x=>x.id)).size,10);});
test('Valida fragmentos, volumen y pistas',()=>{assert.equal(api.normalizarMusica({pista:'inventada'}),null);assert.deepEqual(api.normalizarMusica({pista:'mimo-calma',inicio:100,duracion:99,volumen:120,original:-1}),{pista:'mimo-calma',inicio:30,duracion:30,volumen:100,original:0});});
test('Genera un WAV PCM de 10 segundos con longitud correcta',async()=>{const b=api.sintetizar({pista:'mimo-juntos',duracion:10});assert.equal(b.type,'audio/wav');assert.equal(b.size,44+16000*10*2);const v=new DataView(await b.arrayBuffer());assert.equal(v.getUint32(0),0x52494646);assert.equal(v.getUint32(24,true),16000);});

test('Pistas externas verificadas conservan fuente, artista y límites',()=>{const xs=api.PISTAS.filter(p=>p.audio);assert.equal(xs.length,4);for(const p of xs){assert.equal(p.licencia,'CC0 1.0');assert.equal(p.artista,'Monplaisir');assert.match(p.audio,/^https:\/\/upload\.wikimedia\.org\//);assert.equal(p.alternativas.length,2);assert.match(p.alternativas[1],/^https:\/\/files\.freemusicarchive\.org\//);assert.equal(api.normalizarMusica({pista:p.id,inicio:999,duracion:30}).inicio,p.segundos-30);}});
