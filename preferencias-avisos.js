// Preferencias de banners internos por dispositivo, separadas por cuenta verificada.
// No controla push del sistema operativo; no contiene datos sensibles.
const defaults=Object.freeze({agenda:true,paseos:true,salud:true,turnos:true});
const esId=id=>/^[0-9a-f-]{36}$/i.test(String(id||''));
const clave=id=>'mimo:preferencias-avisos:v1:'+id;
export function leerPreferenciasAvisos(id){
 if(!esId(id))return {...defaults};
 try{
  const data=JSON.parse(localStorage.getItem(clave(id))||'{}');
  if(!data||typeof data!=='object'||Array.isArray(data))return {...defaults};
  return Object.fromEntries(Object.keys(defaults).map(k=>[k,data[k]!==false]));
 }catch{return {...defaults};}
}
export function guardarPreferenciasAvisos(id,valores){
 if(!esId(id))throw Error('No se pudo identificar la cuenta.');
 const datos=Object.fromEntries(Object.keys(defaults).map(k=>[k,valores?.[k]!==false]));
 try{localStorage.setItem(clave(id),JSON.stringify(datos));}
 catch{throw Error('No se pudieron guardar las preferencias en este dispositivo.');}
 window.dispatchEvent(new CustomEvent('mimo-preferencias-avisos',{detail:{usuario:id}}));
 return datos;
}
