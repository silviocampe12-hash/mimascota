import { h } from './seguridad.js?v=15';
const nota=t=>h('p',{class:'suave'},t);
const card=(...x)=>h('article',{class:'tarjeta apariencia-card'},...x);
export function aparienciaVista(){
 const modos=h('div',{class:'apariencia-modos'},...['claro','oscuro'].map((v,i)=>h('button',{type:'button',class:'chip','aria-pressed':String(document.documentElement.dataset.tema===v),onclick:e=>{window.dispatchEvent(new CustomEvent('mimo-tema-cambiar',{detail:v}));for(const b of modos.children)b.setAttribute('aria-pressed',String(b===e.currentTarget));}},['Claro','Oscuro'][i])));
 const estado=h('p',{class:'suave',role:'status'},'');
 const toggle=h('button',{type:'button',class:'chip',onclick:()=>{window.dispatchEvent(new CustomEvent('mimo-fondo-cambiar',{detail:document.documentElement.dataset.mimoFondo==='no'}));actualizar();}},'');
 function actualizar(){const activo=document.documentElement.dataset.mimoFondo!=='no';toggle.textContent=activo?'Desactivar fondo':'Activar fondo';toggle.setAttribute('aria-pressed',String(activo));estado.textContent=activo?'Fondo activo en todas las pantallas.':'Fondo desactivado.';}
 actualizar();
 return h('section',{class:'mimo-pila apariencia-pagina'},h('h2',{},'Apariencia'),card(h('h2',{},'Modo de pantalla'),modos),card(h('h2',{},'Fondo de Mimos'),nota('El fondo cambia automáticamente con el modo claro u oscuro. También podés activarlo o desactivarlo desde el menú, junto a las notificaciones.'),toggle,estado));
}
