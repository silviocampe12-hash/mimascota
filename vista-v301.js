/* Experimento reversible. Sin ?version=30.1, la v30 no cambia.
 * Preferencia de sesión: no se escribe en Supabase ni en preferencias de cuenta. */
(()=>{
 'use strict';
 const key='mimo_version_visual_prueba';
 const param=new URLSearchParams(location.search).get('version');
 let version='30';
 try{
   if(param==='30.1'||param==='30')sessionStorage.setItem(key,param);
   version=param==='30.1'||param==='30'?param:sessionStorage.getItem(key)||'30';
 }catch{version=param==='30.1'?'30.1':'30';}
 if(version!=='30.1')return;
 const nav=document.querySelector('nav.mimo-nav'),banner=nav?.querySelector('.mimo-top');
 if(!nav||!banner)return;
 document.documentElement.dataset.mimoVersion='30.1';
 const ns='http://www.w3.org/2000/svg';
 const shapes={
  local:'M12 22s-8-7-8-13a8 8 0 1 1 16 0c0 6-8 13-8 13ZM12 6a3 3 0 1 0 0 6 3 3 0 0 0 0-6Z',
  global:'M12 2a10 10 0 1 0 0 20 10 10 0 0 0 0-20ZM8 4l2 4-3 3H3m17-4-4 2-2 4 4 3 1 3M8 14l3 3v4',
  publicar:'M12 5v14M5 12h14',
  buscar:'M10 4a6 6 0 1 0 0 12 6 6 0 0 0 0-12Zm5 11 5 5',
  mensajes:'M4 4h16a2 2 0 0 1 2 2v10a2 2 0 0 1-2 2h-6l-5 5v-5H4a2 2 0 0 1-2-2V6a2 2 0 0 1 2-2Zm3 5h10M7 13h6',
  reels:'M8 5l12 7-12 7z',
  actualizar:'M3 11a9 9 0 0 1 16-5l2 3m0-6v6h-6M21 13a9 9 0 0 1-16 5l-2-3m0 6v-6h6',
  filtro:'M4 6h16M7 12h10M10 18h4'
 };
 function icono(id){const s=document.createElementNS(ns,'svg'),p=document.createElementNS(ns,'path');s.setAttribute('viewBox','0 0 24 24');s.setAttribute('aria-hidden','true');s.setAttribute('focusable','false');p.setAttribute('d',shapes[id]);s.append(p);return s;}
 const barra=document.createElement('div');barra.className='mimo-v301-acciones';barra.setAttribute('role','toolbar');barra.setAttribute('aria-label','Accesos rápidos de Mimos');
 const interior=document.createElement('div');interior.className='mimo-v301-acciones-interior';barra.append(interior);
 const local=location.pathname.endsWith('/')||location.pathname.endsWith('/index.html');
 const ruta=h=>local?'#'+h:'./index.html?version=30.1#'+h;
 const botones=new Map(),slot=document.createElement('div');slot.className='mimo-v301-filtro-slot';
 const pendingKey='mimo_v301_accion';let pending=null;
 try{pending=sessionStorage.getItem(pendingKey);sessionStorage.removeItem(pendingKey);}catch{}
 function button(id,label,href){const el=document.createElement(href?'a':'button');if(href)el.href=href;else el.type='button';el.className='mimo-v301-icono mimo-v301-'+id;el.title=label;el.setAttribute('aria-label',label);el.append(icono(id));botones.set(id,el);interior.append(el);return el;}
 button('local','Publicaciones de mi ciudad').addEventListener('click',()=>accion('local'));
 button('global','Publicaciones globales').addEventListener('click',()=>accion('global'));
 button('publicar','Crear publicación',ruta('publicar/nueva'));
 button('buscar','Buscar personas y mascotas','./social-v13.html?version=30.1&vista=buscar');
 button('mensajes','Mensajes','./social-v13.html?version=30.1&vista=mensajes');
 button('reels','Ver reels').addEventListener('click',()=>accion('reels'));
 button('actualizar','Actualizar Comunidad').addEventListener('click',()=>accion('actualizar'));
 const filtro=button('filtro','Filtros de publicaciones');filtro.addEventListener('click',()=>accion('filtro'));
 interior.append(slot);banner.after(barra);
 function medir(){if(nav.hidden)return;const r=barra.getBoundingClientRect();if(r.height>0)document.documentElement.style.setProperty('--mimo-v301-acciones-alto',Math.ceil(r.height)+'px');}
 if(typeof ResizeObserver==='function')new ResizeObserver(medir).observe(barra);
 window.addEventListener('resize',medir,{passive:true});window.addEventListener('load',medir);
 const grupo=(nombre,valor)=>[...slot.querySelectorAll('[role="group"]')].find(g=>g.getAttribute('aria-label')===nombre)?.querySelectorAll('button');
 function opcion(nombre,valor){return [...(grupo(nombre)||[])].find(b=>b.textContent.trim()===valor);}
 function actualizar(){for(const [id,label] of [['local','Local'],['global','Global'],['reels','Reels']]){const el=botones.get(id),activo=opcion(id==='reels'?'Tipo de publicación':'Ubicación',label)?.getAttribute('aria-pressed')==='true';el.setAttribute('aria-pressed',String(activo));}}
 function cerrarFiltro(){const b=slot.querySelector('.social-filtrar');if(b?.getAttribute('aria-expanded')==='true')b.click();}
 function ejecutar(id){
   if(id==='actualizar'){location.reload();return;}
   if(id==='filtro'){slot.querySelector('.social-filtrar')?.click();return;}
   const b=id==='reels'?opcion('Tipo de publicación','Reels'):opcion('Ubicación',id==='local'?'Local':'Global');
   if(!b)return;
   if(id==='reels'&&b.getAttribute('aria-pressed')==='true')opcion('Tipo de publicación','Todos')?.click();else b.click();
   cerrarFiltro();actualizar();
 }
 function sincronizar(){
   const feed=document.querySelector('#vista>.social-comunidad');
   const control=feed?.querySelector('.social-filtro-desplegable');
   if(control){
     slot.replaceChildren(control);
     const b=control.querySelector('.social-filtrar');b?.setAttribute('aria-label','Filtros de publicaciones');b?.setAttribute('title','Filtros de publicaciones');
     control.addEventListener('click',()=>queueMicrotask(actualizar));
   }else if(!feed)slot.replaceChildren();
   filtro.hidden=!!slot.firstElementChild;actualizar();medir();
   if(feed&&slot.firstElementChild&&pending){const id=pending;pending=null;ejecutar(id);}
 }
 function accion(id){
   if(document.querySelector('#vista>.social-comunidad')&&slot.firstElementChild){ejecutar(id);return;}
   // Si venimos desde otro módulo, no se pierden los filtros de la cuenta.
   // Solo se aplica la acción al montar el feed real.
   pending=id==='actualizar'?null:id;
   if(!local){try{if(pending)sessionStorage.setItem(pendingKey,pending);}catch{}}
   location.href=ruta('social');
 }
 window.addEventListener('mimo-navegacion',sincronizar);
 document.addEventListener('pointerdown',e=>{if(!slot.contains(e.target))cerrarFiltro();});
 document.addEventListener('keydown',e=>{if(e.key==='Escape')cerrarFiltro();});
 sincronizar();
})();
