import {h} from './seguridad.js?v=15';
import {cargarMascotas} from './mascotas.js?v=80';
import {miniaturaMascota} from './foto-mascota.js?v=48';
import {nubeActiva} from './almacenamiento.js?v=15';
import {sb,resultado} from './supabase.js?v=11';
let revision=0;
async function cargar(){
 const n=++revision,el=document.getElementById('mimo-menu-mascotas-lista');if(!el)return;
 el.replaceChildren(globalThis.MimoAnimales.indicador(h('p',{class:'suave'},'Cargando mascotas…')));
 try{
  let lista;
  if(nubeActiva())lista=cargarMascotas();
  else{const {user}=await resultado(sb.auth.getUser());if(!user)throw Error('Iniciá sesión');const d=await resultado(sb.from('mimo_cuenta_datos').select('contenido').eq('propietario',user.id).eq('clave','mimo_mascotas').maybeSingle());lista=Array.isArray(d?.contenido)?d.contenido.filter(m=>m?.id&&!m.demo):[];}
  if(n!==revision)return;
  el.replaceChildren(h('h3',{},'Tus perfiles'),...(lista.length?lista.map(m=>h('a',{class:'mimo-panel-opcion mimo-menu-mascota',href:'./#mascota/'+encodeURIComponent(m.id)},miniaturaMascota(m),h('span',{class:'mimo-panel-texto'},m.nombre),h('span',{class:'mimo-panel-flecha','aria-hidden':'true'},'›'))):[h('p',{class:'suave'},'Todavía no tenés mascotas registradas.')]));
 }catch(e){if(n===revision)el.replaceChildren(h('p',{class:'suave'},'No se pudieron consultar las mascotas: '+e.message));}
}
window.addEventListener('mimo-menu-mascotas',cargar);
window.addEventListener('mimo-mascotas-cambio',()=>{if(!document.getElementById('menu-mascotas')?.hidden)cargar();});
