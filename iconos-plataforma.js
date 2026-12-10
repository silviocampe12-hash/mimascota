// Utilizar las imágenes originales de iconos-plataforma; conservar SVG de respaldo.
(()=>{
'use strict';
const archivos={inicio:'INICIOS.jpg',mascotas:'MASCOTAS.jpg',turnos:'TURNOS.jpg',comunidad:'COMUNIDAD.jpg',catalogos:'CATALOGOS.jpg',bolsa:'CATALOGOS 2.jpg',explorar:'1_EXPLORAR.png',global:'GLOBAL.jpg',local:'LOCAL.jpg',alertas:'ALERTAS.jpg',menu:'Menu.jpg',notificacion:'NOTIFICACION.jpg',publicar:'PUBLICAR.jpg',buscar:'BUSCAR.jpg',chat:'CHAT.jpg',agregar:'AGREGAR PERFIL.jpg',eliminar:'ELIMINAR.jpg',camara:'CAMARA.jpg',ayuda:'AYUDA.jpg',favoritos:'FAVORITOS.jpg',actualizar:'ACTUALIZAR.jpg',reels:'REELS.jpg',carrito:'CARRITO.jpg',ticket:'TICKET.jpg'};
const base=new URL('./Im%C3%A1genes/iconos-plataforma/',document.baseURI),cache=new Map(),vistos=new WeakSet();
function canvas(w,h){const c=document.createElement('canvas');c.width=w;c.height=h;return c;}
// Dilatar únicamente la máscara alfa, con borde antialias de ~0,55 px a 27 px.
// No se dibuja un marco rectangular ni se usa sombra o desenfoque.
function mascaraContorno(p,w,h,radio=2.6){
 const salida=new Uint8ClampedArray(w*h*4), offsets=[];
 const limite=Math.ceil(radio+.5);
 for(let dy=-limite;dy<=limite;dy++)for(let dx=-limite;dx<=limite;dx++){
  const peso=Math.max(0,Math.min(1,radio+.5-Math.hypot(dx,dy)));
  if(peso>0)offsets.push([dx,dy,peso]);
 }
 for(let y=0;y<h;y++)for(let x=0;x<w;x++){
  let a=0;
  for(const [dx,dy,peso] of offsets){const xx=x+dx,yy=y+dy;if(xx>=0&&xx<w&&yy>=0&&yy<h)a=Math.max(a,p[(yy*w+xx)*4+3]*peso);}
  salida[(y*w+x)*4+3]=Math.round(a);
 }
 return salida;
}
function contornear(original){
 const w=original.width,h=original.height,src=original.getContext('2d').getImageData(0,0,w,h),out=canvas(w,h),ctx=out.getContext('2d');
 const negro=ctx.createImageData(w,h);negro.data.set(mascaraContorno(src.data,w,h));
 ctx.putImageData(negro,0,0);ctx.drawImage(original,0,0);return out;
}
function recortar(im,key){
 const s=Math.min(1,512/Math.max(im.naturalWidth,im.naturalHeight)),w=Math.max(1,Math.round(im.naturalWidth*s)),h=Math.max(1,Math.round(im.naturalHeight*s));
 const c=canvas(w,h),ctx=c.getContext('2d',{willReadFrequently:true});
 ctx.drawImage(im,0,0,w,h);const d=ctx.getImageData(0,0,w,h),p=d.data;
 const sat=i=>Math.max(p[i],p[i+1],p[i+2])-Math.min(p[i],p[i+1],p[i+2]);
 let x0=w,y0=h,x1=-1,y1=-1;
 for(let y=0;y<h;y++)for(let x=0;x<w;x++){let i=(y*w+x)*4;if(p[i+3]>20&&sat(i)>45&&Math.min(p[i],p[i+1],p[i+2])<210){x0=Math.min(x0,x);x1=Math.max(x1,x);y0=Math.min(y0,y);y1=Math.max(y1,y);}}
 if(x1<x0)throw Error('Icono sin figura');
 // SOS: quitar solo el blanco exterior para mantener las letras y el aro.
 const exterior=new Uint8Array(w*h);
 if(key==='alertas'){
  const q=new Int32Array(w*h);let a=0,b=0;
  const add=n=>{if(!exterior[n]&&sat(n*4)<38&&Math.min(p[n*4],p[n*4+1],p[n*4+2])>185){exterior[n]=1;q[b++]=n;}};
  for(let x=0;x<w;x++){add(x);add((h-1)*w+x);}for(let y=0;y<h;y++){add(y*w);add(y*w+w-1);}
  while(a<b){const n=q[a++],x=n%w;if(x)add(n-1);if(x<w-1)add(n+1);if(n>=w)add(n-w);if(n<w*(h-1))add(n+w);}
 }
 for(let i=0;i<p.length;i+=4){
  if(key==='alertas'){if(exterior[i/4])p[i+3]=0;}
  else{const a=Math.max(0,Math.min(1,(sat(i)-12)/100));p[i+3]=Math.round(p[i+3]*a);if(a>0&&a<1)for(let k=0;k<3;k++)p[i+k]=Math.max(0,Math.min(255,Math.round((p[i+k]-255*(1-a))/a)));}
 }
 ctx.putImageData(d,0,0);
 x0=Math.max(0,x0-3);y0=Math.max(0,y0-3);x1=Math.min(w-1,x1+3);y1=Math.min(h-1,y1+3);
 const sw=x1-x0+1,sh=y1-y0+1,k=118/Math.max(sw,sh),dw=sw*k,dh=sh*k,out=canvas(128,128);
 out.getContext('2d').drawImage(c,x0,y0,sw,sh,(128-dw)/2,(128-dh)/2,dw,dh);return contornear(out);
}
function cargar(key){if(!cache.has(key))cache.set(key,new Promise((resolve,reject)=>{const im=new Image();im.onload=()=>{try{resolve(recortar(im,key));}catch(e){reject(e);}};im.onerror=reject;im.src=new URL(encodeURIComponent(archivos[key]),base).href+'?v=100';}));return cache.get(key);}
function colocar(el,key,selector=':scope > svg',agregar=false){
 if(!el||!archivos[key]||vistos.has(el))return;
 const anterior=el.querySelector(selector);if(!anterior&&!agregar)return;vistos.add(el);
 cargar(key).then(bitmap=>{if(!el.isConnected){vistos.delete(el);return;}const c=canvas(128,128);c.className='mimo-icono-plataforma';c.dataset.icono=key;c.setAttribute('aria-hidden','true');c.getContext('2d').drawImage(bitmap,0,0);
 if(anterior&&anterior.parentNode===el)anterior.replaceWith(c);else if(agregar&&!el.querySelector('.mimo-icono-plataforma')){el.prepend(c);el.classList.add('mimo-icono-con-texto');}
 }).catch(()=>{/* Conservar la interfaz original ante fallos de carga. */});
}
const reglas=[
 ['nav.mimo-nav .mimo-bottom [data-nav="inicio"]','inicio'],['nav.mimo-nav .mimo-bottom [data-menu="mascotas"]','mascotas'],['nav.mimo-nav .mimo-bottom [data-nav="turnos"]','turnos'],['nav.mimo-nav .mimo-bottom [data-nav="comunidad"]','comunidad'],['nav.mimo-nav .mimo-bottom [data-nav="catalogos"]','catalogos'],['nav.mimo-nav .mimo-bottom [data-menu="explorar"]','explorar'],['nav.mimo-nav .mimo-bottom .mimo-urgencias','alertas',':scope > .mimo-sos-marca'],['nav.mimo-nav .mimo-hamburguesa','menu'],['nav.mimo-nav .mimo-aviso-rapido','notificacion'],['nav.mimo-nav .mimo-mascotas-agregar','agregar'],
 ['nav.mimo-nav #menu-perfil .mimo-panel-titulo-icono','menu'],['nav.mimo-nav #menu-mascotas .mimo-panel-titulo-icono','mascotas'],['nav.mimo-nav #menu-explorar .mimo-panel-titulo-icono','explorar'],['nav.mimo-nav #menu-urgencias .mimo-panel-titulo-icono','alertas'],
 ['#vista .mimo-comunidad-publicar','publicar'],['#vista .mimo-comunidad-icono[aria-label="Buscar personas y mascotas"]','buscar'],['#vista .mimo-comunidad-icono[aria-label="Mensajes"]','chat'],['#vista .social-camara','camara']
];
const paneles={'Buscar personas y mascotas':'buscar','Mensajes':'chat','Agregar mascota':'agregar','Eliminar mascota':'eliminar','Mis mascotas':'mascotas','Mis turnos':'turnos','Eventos':'turnos','Catálogo':'catalogos','Tienda':'bolsa','Protección animal':'ayuda','Adopción y ayuda':'ayuda','Mapa':'local','Mapa comunitario de avistamientos':'local','Huellitas Comunitarias':'mascotas','Huellitas del barrio':'mascotas','Crear publicación':'publicar'};
const acciones={'Local':'local','Global':'global','Reels':'reels','Favoritos':'favoritos','Actualizar':'actualizar','Agregar perfil':'agregar','Agregar mascota':'agregar','Eliminar mascota':'eliminar','Carrito':'carrito','Ver carrito':'carrito','Agregar al carrito':'carrito','Ticket':'ticket','Ver ticket':'ticket','Ayuda':'ayuda','Buscar':'buscar'};
function aplicar(){
 for(const [sel,key,ant] of reglas)document.querySelectorAll(sel).forEach(el=>colocar(el,key,ant));
 document.querySelectorAll('nav.mimo-nav .mimo-panel-opcion').forEach(el=>{const key=paneles[el.querySelector('.mimo-panel-texto')?.textContent.trim()];if(key)colocar(el.querySelector('.mimo-panel-icono'),key);});
 document.querySelectorAll('#vista button,#vista a,#contenido button,#root button').forEach(el=>{if(el.closest('nav,.mimo-publicidad')||el.querySelector('img,canvas,svg'))return;const key=acciones[el.textContent.trim()];if(key)colocar(el,key,':scope > svg',true);});
}
let pendiente=false;function programar(){if(pendiente)return;pendiente=true;requestAnimationFrame(()=>{pendiente=false;aplicar();});}
aplicar();new MutationObserver(programar).observe(document.body,{childList:true,subtree:true});
})();
