'use strict';
const {test}=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path');
const leer=p=>fs.readFileSync(path.join(__dirname,'..',p),'utf8');
const h=(tag,props={},...children)=>({tag,props,children:children.flat().filter(x=>x!=null&&x!==false),isConnected:true,replaceChildren(...c){this.children=c.flat().filter(x=>x!=null&&x!==false)},append(...c){this.children.push(...c.flat().filter(x=>x!=null&&x!==false))},setAttribute(k,v){this.props[k]=v},get textContent(){return this.children.map(x=>typeof x==='string'?x:x?.textContent||'').join('')},set textContent(x){this.children=[x]}});
const prep=s=>s.replace(/^import .*$/gm,'').replace(/^export /gm,'');
const buscar=(n,p)=>!n||typeof n!=='object'?[]:[...(p(n)?[n]:[]),...(n.children||[]).flatMap(c=>buscar(c,p))];
test('Turnos distingue reservas futuras, canceladas y simulaciones',async()=>{
 const real=[{id:'r1',perfil:'real',tipo:'veterinaria',mascota:'Luna',servicio:'Control anual',inicio:'2099-01-07T13:00:00Z',fin:'2099-01-07T13:30:00Z',estado:'reservado'},{id:'r2',perfil:'real',tipo:'veterinaria',mascota:'Luna',servicio:'Consulta cancelada',inicio:'2099-01-08T13:00:00Z',fin:'2099-01-08T13:30:00Z',estado:'cancelado'}];
 const demo=[{id:'d1',tipo:'paseador',mascotaNombre:'Luna',servicio:'Paseo grupal',fecha:'2099-01-09',hora:'10:00',estado:'pendiente',demo:true,mascotaId:'m1'}];
 const api=new Function('h','sb','resultado','listarReservasServicios','reconciliarTurnosAgenda','cargarMascotas','reflejarTurnoAgenda','enlaceAgendaMascota',prep(leer('turnos.js'))+'\nreturn misTurnosVista;')(h,{rpc:async()=>real},async x=>x,async()=>demo,async()=>{},()=>[{id:'m1',nombre:'Luna',agenda:[{turnoId:'r1'}]}],async()=>{},id=>'#mascota-'+id);
 const vista=api();for(let i=0;i<20;i++)await Promise.resolve();const j=JSON.stringify(vista);
 assert.match(j,/Control anual/);assert.match(j,/Paseo grupal/);assert.match(j,/PRÓXIMO TURNO/);assert.match(j,/Simulación/);assert.doesNotMatch(j,/Consulta cancelada/);
 buscar(vista,n=>n.tag==='button'&&n.textContent==='Historial')[0].props.onclick();
 assert.match(JSON.stringify(vista),/Consulta cancelada/);
});
test('Agenda semanal incluye recordatorios clínicos, y excluye cancelados de próximos',()=>{
 const s=leer('perfiles.js'),ini=s.indexOf('  let agendaFiltro='),fin=s.indexOf('  function programarPaseo',ini);
 const agenda=new Function('H','fechaLocal','clinica','boton','vacio','actualizar','render','formulario','agendaCampos','nuevoId',"let editId=null,tab='Agenda';"+s.slice(ini,fin)+'\nreturn agenda;')(h,()=>'2030-01-07',{vacunas:['Vacunas']},(t,fn)=>h('button',{onclick:fn},t),t=>h('p',{},t),async()=>{},()=>{},()=>h('form'),[],()=>'new');
 const p={id:'m1',nombre:'Luna',salud:{vacunas:[{id:'v1',nombre:'Antirrábica',proximaDosis:'2030-01-08'}]},agenda:[{id:'r1',titulo:'Control anual',fecha:'2030-01-07',hora:'10:00',tipo:'Consulta',turnoEstado:'reservado'},{id:'r2',titulo:'Cita anulada',fecha:'2030-01-08',turnoEstado:'cancelado'}],rutinaPaseos:[]};
 const j=JSON.stringify(agenda(p));assert.match(j,/Antirrábica/);assert.match(j,/Control anual/);assert.match(j,/citas-semana-dias/);assert.doesNotMatch(j,/Cita anulada/);
 assert.match(JSON.stringify(agenda({...p,agenda:[],salud:{}})),/Sin cuidados en esta vista/);
});
