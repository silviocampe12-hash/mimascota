import {sb,resultado} from './supabase.js?v=11';
export const T={est:'mimo_establecimientos_v301',hab:'mimo_habilitaciones_v301',oferta:'mimo_ofertas_v301',franja:'mimo_franjas_v301',reserva:'mimo_reservas_v301'};
export const TIPOS={veterinaria:'Veterinaria',peluqueria:'Peluquería',paseador:'Paseadores',comercio:'Tienda',adiestramiento:'Adiestramiento',guarderia:'Guardería',traslado:'Traslados'};
export const ICONOS={veterinaria:'✚',peluqueria:'✂',paseador:'🐾',comercio:'▣',adiestramiento:'★',guarderia:'⌂',traslado:'↗'};
export const consulta=(t,c='*')=>sb.from(T[t]).select(c);
export const guardarFila=(t,d,id)=>resultado(id?sb.from(T[t]).update(d).eq('id',id).select().single():sb.from(T[t]).insert(d).select().single());
export const agenda=(accion,datos)=>resultado(sb.rpc('mimo_agenda_v301',{accion,datos}));
const uniq=xs=>[...new Set(xs)];
const porIds=async(t,ids)=>ids.length?await resultado(consulta(t).in('id',uniq(ids))):[];
export async function directorio(tipo){
 let q=consulta('hab','establecimiento,tipo,estado').eq('estado','aprobado').limit(150);if(tipo)q=q.eq('tipo',tipo);
 const hs=await resultado(q),ids=uniq(hs.map(x=>x.establecimiento));if(!ids.length)return [];
 const [es,os]=await Promise.all([porIds('est',ids),resultado(consulta('oferta').in('establecimiento',ids).eq('visible',true).limit(600))]);
 return es.map(e=>({...e,servicios:hs.filter(x=>x.establecimiento===e.id).map(x=>x.tipo),ofertas:os.filter(o=>o.establecimiento===e.id&&hs.some(x=>x.establecimiento===e.id&&x.tipo===o.tipo))}));
}
export async function misEstablecimientos(uid){
 const es=await resultado(consulta('est').eq('titular',uid).order('creado_en').limit(100));if(!es.length)return [];
 const ids=es.map(x=>x.id),[hs,os]=await Promise.all([resultado(consulta('hab').in('establecimiento',ids)),resultado(consulta('oferta').in('establecimiento',ids).order('creado_en').limit(1000))]);
 return es.map(e=>({...e,habilitaciones:hs.filter(x=>x.establecimiento===e.id),ofertas:os.filter(x=>x.establecimiento===e.id)}));
}
export const solicitar=(establecimiento,tipos)=>tipos.length?resultado(sb.from(T.hab).insert(tipos.map(tipo=>({establecimiento,tipo}))).select()):Promise.resolve([]);
export async function solicitudes(){const hs=await resultado(consulta('hab').order('creado_en',{ascending:false}).limit(150)),es=await porIds('est',hs.map(x=>x.establecimiento));return hs.map(x=>({...x,local:es.find(e=>e.id===x.establecimiento)}));}
export const revisar=(h,estado)=>resultado(sb.from(T.hab).update({estado}).eq('establecimiento',h.establecimiento).eq('tipo',h.tipo).select().single());
export const franjas=oferta=>resultado(consulta('franja').eq('oferta',oferta).eq('activa',true).gt('inicio',new Date().toISOString()).order('inicio').limit(400));
export const franjasTitular=id=>resultado(consulta('franja').eq('establecimiento',id).gt('fin',new Date().toISOString()).order('inicio').limit(400));
const fmtFecha=new Intl.DateTimeFormat('sv-SE',{timeZone:'America/Argentina/Cordoba',year:'numeric',month:'2-digit',day:'2-digit'});
const fmtHora=new Intl.DateTimeFormat('es-AR',{timeZone:'America/Argentina/Cordoba',hour:'2-digit',minute:'2-digit',hourCycle:'h23'});
export const fechaTurno=s=>fmtFecha.format(new Date(s));
export const horaTurno=s=>fmtHora.format(new Date(s));
export function generarFranjas(fecha,desde,hasta,duracion){
 if(!/^\d{4}-\d{2}-\d{2}$/.test(fecha)||!/^\d{2}:\d{2}$/.test(desde)||!/^\d{2}:\d{2}$/.test(hasta))throw Error('Completá fecha y horarios válidos.');
 const ini=Date.parse(fecha+'T'+desde+':00-03:00'),fin=Date.parse(fecha+'T'+hasta+':00-03:00'),paso=Number(duracion)*60000;
 if(!Number.isFinite(ini)||!Number.isFinite(fin)||paso<900000||paso>10800000||ini>=fin)throw Error('Revisá la franja y la duración.');
 const horas=[];for(let t=ini;t+paso<=fin&&horas.length<96;t+=paso)if(t>Date.now())horas.push(new Date(t).toISOString());return horas;
}
export async function reservas(uid,gestor=false){
 const rs=await resultado(consulta('reserva').eq(gestor?'titular':'cliente',uid).order('creado_en',{ascending:false}).limit(300));if(!rs.length)return [];
 const fs=await porIds('franja',rs.map(x=>x.franja)),[es,os]=await Promise.all([porIds('est',fs.map(x=>x.establecimiento)),porIds('oferta',fs.map(x=>x.oferta))]);
 return rs.map(x=>{const f=fs.find(z=>z.id===x.franja),o=os.find(z=>z.id===f?.oferta),e=es.find(z=>z.id===f?.establecimiento);return {...x,franjaDatos:f,ofertaDatos:o,establecimientoDatos:e};});
}
export async function listarReservasNuevas(){
 const {user}=await resultado(sb.auth.getUser());if(!user)return [];
 return (await reservas(user.id)).filter(x=>x.franjaDatos).map(x=>({id:x.id,tipo:x.franjaDatos.tipo,mascotaId:x.mascota_id,mascotaNombre:x.mascota_nombre,servicio:x.ofertaDatos?.nombre||TIPOS[x.franjaDatos.tipo],fecha:fechaTurno(x.franjaDatos.inicio),hora:horaTurno(x.franjaDatos.inicio),estado:x.estado,demo:false,lugar:x.establecimientoDatos?.nombre||'Establecimiento',v301:true,inicio:x.franjaDatos.inicio}));
}
const BUCKET='mimo-comercios-v301';
export function urlFoto(path){return typeof path==='string'&&/^[0-9a-f-]{36}\/(?:logos|productos)\/[0-9a-f-]{36}\.jpg$/i.test(path)?sb.storage.from(BUCKET).getPublicUrl(path).data.publicUrl:'';}
export async function subirFoto(file,uid,tipo){
 if(!file||!['image/jpeg','image/png','image/webp'].includes(file.type)||file.size>10000000)throw Error('Elegí una imagen JPG, PNG o WebP de hasta 10 MB.');
 const url=URL.createObjectURL(file);let blob;
 try{const im=new Image();im.src=url;await im.decode();
  const max=tipo==='logos'?1440:1800,original=Math.max(im.naturalWidth,im.naturalHeight);
  if(!original)throw Error('No se pudo leer la imagen.');
  const c=document.createElement('canvas'),ctx=c.getContext('2d');
  for(const limite of [max,1200,960,720,540]){
   const factor=Math.min(1,limite/original);c.width=Math.max(1,Math.round(im.naturalWidth*factor));c.height=Math.max(1,Math.round(im.naturalHeight*factor));
   ctx.imageSmoothingEnabled=true;ctx.imageSmoothingQuality='high';ctx.fillStyle='#fff';ctx.fillRect(0,0,c.width,c.height);ctx.drawImage(im,0,0,c.width,c.height);
   for(const q of [.94,.86,.78,.68]){blob=await new Promise(resolve=>c.toBlob(resolve,'image/jpeg',q));if(blob&&blob.size<=350000)break;}
   if(blob&&blob.size<=350000)break;
  }
 }finally{URL.revokeObjectURL(url);}
 if(!blob||blob.size>350000)throw Error('No se pudo optimizar la imagen.');
 const path=uid+'/'+tipo+'/'+crypto.randomUUID()+'.jpg';await resultado(sb.storage.from(BUCKET).upload(path,blob,{contentType:'image/jpeg',cacheControl:'3600',upsert:false}));return path;
}
export async function quitarFoto(path,uid){if(urlFoto(path)&&path.startsWith(uid+'/'))await resultado(sb.storage.from(BUCKET).remove([path]));}
