// MIMOS · Búsquedas comunitarias. Puntos por localidad: NO posiciones exactas.
// No se construyen trayectorias entre reportes.
import {h} from './seguridad.js?v=15';
const centros=new Map();
function geocodificar(localidad){
 const key=String(localidad||'').trim().toLocaleLowerCase('es');
 if(!key)return Promise.resolve(null);
 if(centros.has(key))return centros.get(key);
 const solicitud=(async()=>{
  const u=new URL('https://geocoding-api.open-meteo.com/v1/search');
  u.search=new URLSearchParams({name:localidad,count:'5',language:'es',format:'json',countryCode:'AR'});
  const ctl=new AbortController();
  const id=setTimeout(()=>ctl.abort(),8000);
  try{
   const r=await fetch(u,{signal:ctl.signal,cache:'force-cache'});
   if(!r.ok)throw Error('No se pudo consultar la ubicación pública.');
   const d=await r.json(),x=d.results?.find(y=>y.country_code==='AR')||d.results?.[0];
   return x&&Number.isFinite(x.latitude)&&Number.isFinite(x.longitude)?[x.latitude,x.longitude]:null;
  }finally{clearTimeout(id);}
 })().catch(()=>null);
 centros.set(key,solicitud);
 return solicitud;
}
const fecha=x=>x?new Date(x).toLocaleString('es-AR',{dateStyle:'short',timeStyle:'short'}):'Sin fecha';
const revision={sin_verificar:'Sin verificar',confirmado:'Revisado por responsable',descartado:'Descartado'};
export function mapaAvistamientos(el,registros,abrir){
 if(!globalThis.L){el.replaceChildren(h('p',{class:'suave'},'Mapa no disponible; podés consultar la cronología más abajo.'));return()=>{};}
 let vivo=true,leaflet=null,markers=[];
 const iniciar=async()=>{
   if(!vivo||!el.isConnected)return;
   leaflet=globalThis.L.map(el,{scrollWheelZoom:false,zoomControl:true}).setView([-32.697,-62.106],10);
   globalThis.L.tileLayer('https://tile.openstreetmap.org/{z}/{x}/{y}.png',{
      maxZoom:18,attribution:'© OpenStreetMap | Los pines representan centros de localidades, NO lugares exactos'
   }).addTo(leaflet);
   const grupos=new Map();
   for(const [idx,s] of registros.entries()){
    const k=String(s.localidad_publica||'').trim().toLocaleLowerCase('es');
    if(!k)continue;
    if(!grupos.has(k))grupos.set(k,{localidad:s.localidad_publica,reportes:[]});
    grupos.get(k).reportes.push({...s,numero:idx+1});
   }
   for(const g of grupos.values()){
    const c=await geocodificar(g.localidad);
    if(!vivo||!leaflet)return;
    if(!c)continue;
    const marker=globalThis.L.marker(c,{title:g.reportes.length+' reportes en '+g.localidad});
    const panel=h('div',{class:'rescate-mapa-popup'},h('strong',{},g.localidad),
      h('p',{},'Centro de localidad, no lugar del avistamiento. '+g.reportes.length+' reporte(s).'),
      ...g.reportes.slice(0,7).map(s=>h('button',{type:'button',class:'rescate-link',onclick:()=>abrir(s.caso_id)},
       '#'+s.numero+' · '+s.especie+' · '+fecha(s.observado_en)+' · '+(revision[s.revision]||s.revision))));
    marker.addTo(leaflet).bindPopup(panel);markers.push(marker);
   }
   if(markers.length){
    const bounds=globalThis.L.featureGroup(markers).getBounds();
    if(bounds.isValid())leaflet.fitBounds(bounds.pad(.18),{maxZoom:12});
   }
   setTimeout(()=>{if(vivo&&leaflet)leaflet.invalidateSize();},100);
 };
 requestAnimationFrame(()=>{if(vivo&&el.isConnected)iniciar().catch(e=>{
  if(vivo)el.replaceChildren(h('p',{class:'suave'},'No se pudo mostrar el mapa: '+e.message));
 });});
 return()=>{vivo=false;try{leaflet?.remove()}catch{}leaflet=null;};
}
export const ordenarCronologia=items=>(Array.isArray(items)?items:[]).slice()
 .sort((a,b)=>new Date(a.observado_en)-new Date(b.observado_en)||new Date(a.informado_en)-new Date(b.informado_en));
