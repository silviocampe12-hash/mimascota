// Catálogo de pistas originales y selección curada de FMA con licencia CC0 por pista.
// Las pistas externas se reproducen desde sus archivos públicos; no se aceptan URLs arbitrarias.
import {h} from './seguridad.js?v=15';
import {sb,resultado} from './supabase.js?v=11';
import {almacen} from './almacenamiento.js?v=15';
export const PISTAS=Object.freeze([
 {id:'mimo-alegria',nombre:'Un día feliz',estilo:'Alegre',bpm:112,notas:[72,76,79,76,74,77,81,77,72,76,79,84,81,79,76,74],bajos:[48,50,48,55]},
 {id:'mimo-juntos',nombre:'Juntos siempre',estilo:'Emotiva',bpm:76,notas:[64,67,71,67,65,69,72,69,64,67,71,74,72,69,67,64],bajos:[48,53,45,55]},
 {id:'mimo-aventura',nombre:'Pequeñas aventuras',estilo:'Aventura',bpm:124,notas:[67,69,72,74,76,74,72,69,65,69,72,77,76,74,72,69],bajos:[48,53,50,55]},
 {id:'mimo-calma',nombre:'Huellas en el corazón',estilo:'Relajante',bpm:60,notas:[60,64,67,71,65,69,72,76,64,67,71,74,62,65,69,72],bajos:[48,53,52,50]},
 {id:'mimo-celebra',nombre:'Colitas de fiesta',estilo:'Celebraciones',bpm:132,notas:[72,72,76,79,74,77,81,77,76,79,84,79,77,76,74,72],bajos:[48,50,52,55]},
 {id:'mimo-recuerdo',nombre:'Siempre cerca',estilo:'Recuerdos',bpm:68,notas:[69,72,76,72,67,71,74,71,65,69,72,69,64,67,71,67],bajos:[45,43,41,40]}
,
 {"id":"fma-free-to-use-1","nombre":"Free To Use 1","estilo":"Folk","segundos":192,"artista":"Monplaisir","licencia":"CC0 1.0","fuente":"https://freemusicarchive.org/music/Monplaisir/Free_To_Use/Monplaisir_-_Free_To_Use_-_01_Free_To_Use_1/","audio":"https://files.freemusicarchive.org/storage-freemusicarchive-org/music/Music_for_Video/Monplaisir/Free_To_Use/Monplaisir_-_01_-_Free_To_Use_1.mp3"},
 {"id":"fma-no-need-to","nombre":"No need to","estilo":"Folk","segundos":121,"artista":"Monplaisir","licencia":"CC0 1.0","fuente":"https://freemusicarchive.org/music/Monplaisir/Fifty_seconds_of_rain/Monplaisir_-_Fifty_seconds_of_rain_-_01_No_need_to/","audio":"https://files.freemusicarchive.org/storage-freemusicarchive-org/music/Music_for_Video/Monplaisir/Fifty_seconds_of_rain/Monplaisir_-_01_-_No_need_to.mp3"},
 {"id":"fma-close-to-you","nombre":"Close to you","estilo":"Folk","segundos":136,"artista":"Monplaisir","licencia":"CC0 1.0","fuente":"https://freemusicarchive.org/music/Monplaisir/Fifty_seconds_of_rain/Monplaisir_-_Fifty_seconds_of_rain_-_02_Close_to_you/","audio":"https://files.freemusicarchive.org/storage-freemusicarchive-org/music/Music_for_Video/Monplaisir/Fifty_seconds_of_rain/Monplaisir_-_02_-_Close_to_you.mp3"},
 {"id":"fma-level-2","nombre":"Level 2","estilo":"Rock","segundos":54,"artista":"Monplaisir","licencia":"CC0 1.0","fuente":"https://freemusicarchive.org/music/Monplaisir/Ride_Out_OST/Monplaisir_-_Ride_Out_OST_-_02_Level_2/","audio":"https://files.freemusicarchive.org/storage-freemusicarchive-org/music/WFMU/Monplaisir/Ride_Out_OST/Monplaisir_-_02_-_Level_2.mp3"}
]);
const pista=id=>PISTAS.find(x=>x.id===id);
const duracionPista=id=>pista(id)?.segundos||60;
const autor=p=>p.artista||'Mimos';
const num=(n,d,min,max)=>Number.isFinite(Number(n))?Math.max(min,Math.min(max,Math.round(Number(n)))):d;
export function normalizarMusica(x){
 if(!x||!pista(x.pista))return null;
 const duracion=num(x.duracion,30,10,30);
 return {pista:x.pista,duracion,inicio:num(x.inicio,0,0,duracionPista(x.pista)-duracion),volumen:num(x.volumen,80,0,100),original:num(x.original,50,0,100)};
}
const rpc=(accion,datos={})=>resultado(sb.rpc('mimo_musica_publicaciones_v1',{accion,datos}));
let disponibilidad=null;
export async function musicaDisponible(){
 if(disponibilidad===null)disponibilidad=rpc('listar',{publicaciones:[]}).then(()=>true).catch(e=>{console.warn('Música todavía no habilitada:',e.message);return false;});
 return disponibilidad;
}
export async function leerMusicas(items){
 const m=new Map();if(!items.length||!await musicaDisponible())return m;
 try{for(let i=0;i<items.length;i+=100){const rows=await rpc('listar',{publicaciones:items.slice(i,i+100).map(p=>({propietario:p.propietario,id:p.id}))});for(const r of rows||[]){const x=normalizarMusica(r);if(x)m.set(r.propietario+':'+r.id,x);}}}catch(e){console.warn('No se pudieron consultar las pistas:',e.message);}
 return m;
}
export async function guardarMusica(id,x){
 if(!await musicaDisponible())throw Error('La música compartida requiere habilitar el módulo en el servidor.');
 const seleccion=normalizarMusica(x);if(x&&!seleccion)throw Error('Pista no válida.');
 return rpc('guardar',{id,musica:seleccion});
}
// WAV PCM mono generado de forma determinista. Todas las melodías son originales del piloto.
export function sintetizar(x){
 const s=normalizarMusica(x);if(!s)throw Error('Pista desconocida');
 const p=pista(s.pista);if(p.audio)throw Error('La pista externa no es sintetizable');const rate=16000,n=rate*s.duracion,ab=new ArrayBuffer(44+n*2),v=new DataView(ab);
 const txt=(offset,t)=>{for(let i=0;i<t.length;i++)v.setUint8(offset+i,t.charCodeAt(i));};
 txt(0,'RIFF');v.setUint32(4,36+n*2,true);txt(8,'WAVE');txt(12,'fmt ');v.setUint32(16,16,true);v.setUint16(20,1,true);v.setUint16(22,1,true);v.setUint32(24,rate,true);v.setUint32(28,rate*2,true);v.setUint16(32,2,true);v.setUint16(34,16,true);txt(36,'data');v.setUint32(40,n*2,true);
 const hz=k=>440*Math.pow(2,(k-69)/12),beat=60/p.bpm,step=beat/2,tau=2*Math.PI;
 const melodias=p.notas.map(hz),bajos=p.bajos.map(hz);
 for(let i=0;i<n;i++){
  const local=i/rate,t=s.inicio+local,j=Math.floor(t/step),a=t-j*step,b=Math.floor(t/(beat*2)),z=t-b*beat*2;
  const env=Math.min(1,a/.018)*Math.exp(-a/(step*.48)),envB=Math.min(1,z/.035)*Math.exp(-z/(beat*1.3));
  const mel=melodias[j%melodias.length],bas=bajos[b%bajos.length];
  const fade=Math.min(1,local/.08,(s.duracion-local)/.25);
  const y=(.31*(Math.sin(tau*mel*a)+.23*Math.sin(tau*2*mel*a))*env+.18*Math.sin(tau*bas*z)*envB+.045*Math.sin(tau*bas*2*z)*envB)*fade;
  v.setInt16(44+i*2,Math.round(Math.max(-1,Math.min(1,y))*32767),true);
 }
 return new Blob([ab],{type:'audio/wav'});
}
let activo=null;
export function detenerMusica(){if(activo)activo.stop();}
function reproducir(x,ancla,boton,{video=null,preview=false}={}){
 detenerMusica();const s=normalizarMusica(x);if(!s)return;
 const track=pista(s.pista),externa=!!track.audio,u=externa?track.audio:URL.createObjectURL(sintetizar(s)),audio=new Audio(u),vol=video?.volume,muted=video?.muted;
 audio.preload='metadata';
 let timer=null,io=null,detenido=false;
 const stop=()=>{if(detenido)return;detenido=true;audio.pause();audio.removeAttribute('src');if(!externa)URL.revokeObjectURL(u);clearInterval(timer);io?.disconnect();if(video){video.removeEventListener('pause',stop);video.removeEventListener('ended',stop);video.volume=vol;video.muted=muted;}if(activo?.stop===stop)activo=null;boton.textContent=preview?'▶ Escuchar fragmento':'♫ Escuchar';boton.setAttribute('aria-pressed','false');};
 activo={stop,ancla};audio.volume=s.volumen/100;
 audio.addEventListener('ended',stop,{once:true});audio.addEventListener('error',()=>{stop();if(externa)alert('No se pudo reproducir la pista externa. Probá otra canción.');},{once:true});
 if(externa){audio.addEventListener('loadedmetadata',()=>{if(detenido)return;if(s.inicio+s.duracion>audio.duration+.25){stop();return;}audio.currentTime=s.inicio;},{once:true});audio.addEventListener('timeupdate',()=>{if(audio.currentTime>=s.inicio+s.duracion)stop();});try{audio.currentTime=s.inicio;}catch{}}
 if(video){video.volume=s.original/100;video.muted=s.original===0;video.addEventListener('pause',stop);video.addEventListener('ended',stop);video.play().catch(stop);}
 boton.textContent='■ Detener';boton.setAttribute('aria-pressed','true');
 audio.play().catch(()=>{stop();if(externa)alert('No se pudo iniciar la pista externa.');});
 timer=setInterval(()=>{if(!ancla.isConnected||document.hidden)stop();},300);
 if(typeof IntersectionObserver==='function'){io=new IntersectionObserver(es=>{if(es.some(e=>!e.isIntersecting))stop();});io.observe(ancla);}
}
window.addEventListener('hashchange',detenerMusica);
window.addEventListener('pagehide',detenerMusica);
document.addEventListener('visibilitychange',()=>{if(document.hidden)detenerMusica();});
const btn=(t,fn,extra={})=>h('button',{type:'button',class:'chip',onclick:fn,...extra},t);
const favoritas=()=>{try{return JSON.parse(almacen.getItem('mimo_musica_favoritas')||'[]');}catch{return [];}};
export function selectorMusica(inicial=null){
 let valor=normalizarMusica(inicial),filtro='Todas',query='',favoritos=new Set(favoritas());
 const root=h('details',{class:'mimo-musica-selector'}),summary=h('summary',{},'♫ Añadir música');
 const lista=h('div',{class:'mimo-musica-lista'}),ajustes=h('div',{class:'mimo-musica-ajustes'}),estado=h('p',{class:'suave',role:'status'},'Consultando disponibilidad…');
 musicaDisponible().then(ok=>{estado.textContent=ok?'Biblioteca de Mimos y Free Music Archive · CC0.':'Podés escuchar el catálogo de prueba. Guardar música en publicaciones requiere activar el servidor de música.';});
 function pintarLista(){
  lista.replaceChildren(...PISTAS.filter(p=>(filtro==='Todas'||filtro==='Favoritas'&&favoritos.has(p.id)||p.estilo===filtro)&&[p.nombre,p.estilo,autor(p)].join(' ').toLowerCase().includes(query.toLowerCase())).map(p=>h('div',{class:'mimo-musica-pista'},btn('♫ '+p.nombre,()=>{detenerMusica();valor=normalizarMusica({pista:p.id,duracion:30,inicio:0,volumen:80,original:50});pintar();},{'aria-pressed':String(valor?.pista===p.id)}),h('small',{},p.estilo+' · '+autor(p)+(p.licencia?' · '+p.licencia:'')),btn(favoritos.has(p.id)?'★':'☆',()=>{favoritos.has(p.id)?favoritos.delete(p.id):favoritos.add(p.id);try{almacen.setItem('mimo_musica_favoritas',JSON.stringify([...favoritos]));}catch{}pintarLista();},{'aria-label':'Favorita: '+p.nombre,'aria-pressed':String(favoritos.has(p.id))}))));
  if(!lista.childElementCount)lista.append(h('p',{class:'suave'},'No hay pistas con estos filtros.'));
 }
 function pintar(){
  summary.textContent=valor?'♫ '+pista(valor.pista).nombre:'♫ Añadir música';
  pintarLista();ajustes.replaceChildren();if(!valor)return;
  const rango=(nombre,k,min,max)=>{const v=h('output',{},String(valor[k])),i=h('input',{type:'range',min,max,step:1,value:valor[k],'aria-label':nombre,oninput:e=>{detenerMusica();valor=normalizarMusica({...valor,[k]:Number(e.currentTarget.value)});v.textContent=String(valor[k]);if(k==='duracion')pintar();}});return h('label',{class:'mimo-musica-rango'},h('span',{},nombre,' · ',v),i);};
  const preview=btn('▶ Escuchar fragmento',()=>{if(activo?.ancla===root)detenerMusica();else reproducir(valor,root,preview,{preview:true});},{'aria-pressed':'false'});
  const track=pista(valor.pista);ajustes.append(h('strong',{},track.nombre+' · '+autor(track)),track.fuente?h('a',{href:track.fuente,target:'_blank',rel:'noopener noreferrer'},'Origen y licencia CC0 ↗'):null,rango('Inicio (segundos)','inicio',0,duracionPista(valor.pista)-valor.duracion),rango('Duración (segundos)','duracion',10,30),rango('Volumen música (%)','volumen',0,100),rango('Sonido original del video (%)','original',0,100),preview,btn('Quitar música',()=>{detenerMusica();valor=null;pintar();}));
 }
 const buscar=h('input',{type:'search',placeholder:'Buscar canción, artista o estilo',maxlength:80,'aria-label':'Buscar música',oninput:e=>{query=e.currentTarget.value;pintarLista();}});
 const filtros=h('select',{'aria-label':'Categoría musical',onchange:e=>{filtro=e.currentTarget.value;pintarLista();}},...['Todas','Favoritas',...new Set(PISTAS.map(p=>p.estilo))].map(x=>h('option',{value:x},x)));
 const biblioteca=h('p',{class:'suave'},'Catálogo seleccionado de Free Music Archive · CC0. ',h('a',{href:'./music/',target:'_blank',rel:'noopener noreferrer'},'Ver origen y licencias ↗'));
 root.append(summary,estado,biblioteca,buscar,filtros,lista,ajustes);pintar();return {elemento:root,valor:()=>valor};
}
export function controlMusica(x){
 const s=normalizarMusica(x);if(!s)return null;
 const root=h('div',{class:'mimo-musica-control'},h('span',{},'♫ '+pista(s.pista).nombre+' · '+autor(pista(s.pista))));
 const b=btn('♫ Escuchar',()=>{if(activo?.ancla===root)detenerMusica();else{const video=root.closest('article,dialog')?.querySelector('video')||null;reproducir(s,root,b,{video});}},{'aria-pressed':'false'});root.append(b);return root;
}
