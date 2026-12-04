// Preferencias de banners internos por dispositivo, separadas por cuenta verificada.
// No controla push del sistema operativo; no contiene datos sensibles.
const defaults=Object.freeze({agenda:true,paseos:true,salud:true,turnos:true,silencio:false,desde:'22:00',hasta:'08:00'});
const esHora=v=>typeof v==='string'&&/^([01]\\d|2[0-3]):[0-5]\\d$/.test(v);
const esId=id=>/^[0-9a-f-]{36}$/i.test(String(id||''));
const clave=id=>'mimo:preferencias-avisos:v1:'+id;
export function leerPreferenciasAvisos(id){
 if(!esId(id))return {...defaults};
 try{
  const data=JSON.parse(localStorage.getItem(clave(id))||'{}');
  if(!data||typeof data!=='object'||Array.isArray(data))return {...defaults};
  return {...Object.fromEntries(['agenda','paseos','salud','turnos'].map(k=>[k,data[k]!==false])),silencio:data.silencio===true,desde:esHora(data.desde)?data.desde:defaults.desde,hasta:esHora(data.hasta)?data.hasta:defaults.hasta};
 }catch{return {...defaults};}
}
export function guardarPreferenciasAvisos(id,valores){
 if(!esId(id))throw Error('No se pudo identificar la cuenta.');
 const datos={...Object.fromEntries(['agenda','paseos','salud','turnos'].map(k=>[k,valores?.[k]!==false])),silencio:valores?.silencio===true,desde:esHora(valores?.desde)?valores.desde:defaults.desde,hasta:esHora(valores?.hasta)?valores.hasta:defaults.hasta};
 try{localStorage.setItem(clave(id),JSON.stringify(datos));}
 catch{throw Error('No se pudieron guardar las preferencias en este dispositivo.');}
 window.dispatchEvent(new CustomEvent('mimo-preferencias-avisos',{detail:{usuario:id}}));
 return datos;
}

/** Horario de silencio de banners (hora local del dispositivo; admite cruces de medianoche). */
export function horarioSilencioso(prefs,ahora=new Date()){
 if(!prefs?.silencio)return false;
 const {desde,hasta}=prefs;
 if(!esHora(desde)||!esHora(hasta)||desde===hasta)return false;
 const minutos=v=>Number(v.slice(0,2))*60+Number(v.slice(3,5));
 const inicio=minutos(desde),fin=minutos(hasta),actual=ahora.getHours()*60+ahora.getMinutes();
 return inicio<fin ? actual>=inicio&&actual<fin : actual>=inicio||actual<fin;
}
