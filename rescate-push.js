// MIMOS · Push por búsqueda concreta. No solicitar permisos automáticamente.
// Los avisos internos funcionan aunque Push no esté configurado o esté denegado.
import {sb,resultado} from './supabase.js?v=11';
const rpc=(accion,datos={})=>resultado(sb.rpc('mimo_rescates_push_v1',{accion,datos}));
const decode=s=>{
  const b64=s.replace(/-/g,'+').replace(/_/g,'/');
  const raw=atob(b64.padEnd(Math.ceil(b64.length/4)*4,'='));
  return Uint8Array.from(raw,c=>c.charCodeAt(0));
};
export const estadoPushRescate=()=>({
 compatible:typeof window!=='undefined'&&'Notification' in window&&'serviceWorker' in navigator&&'PushManager' in window,
 permiso:typeof Notification==='undefined'?'incompatible':Notification.permission
});
export async function configurarPushRescate(){
 if(!estadoPushRescate().compatible)throw Error('Este navegador no permite notificaciones push.');
 // El permiso debe pedirse durante el gesto del usuario; una consulta previa
 // a Supabase puede perder la activación que exigen Android y Safari.
 if(Notification.permission==='denied')throw Error('Bloqueaste las notificaciones. Podés seguir la búsqueda con avisos internos.');
 if(Notification.permission!=='granted'){
   const permiso=await Notification.requestPermission();
   if(permiso!=='granted')throw Error('No autorizaste notificaciones. Los avisos internos permanecen disponibles.');
 }
 const datos=await rpc('clave');
 if(!datos?.habilitado||!datos?.clave)throw Error('El envío push todavía no está habilitado en MIMOS; podés recibir alertas internas.');
 const reg=await navigator.serviceWorker.register('./rescate-sw.js',{scope:'./'});
 await navigator.serviceWorker.ready;
 let subscription=await reg.pushManager.getSubscription();
 if(!subscription)subscription=await reg.pushManager.subscribe({
   userVisibleOnly:true,applicationServerKey:decode(datos.clave)
 });
 const obj=subscription.toJSON();
 if(!obj.endpoint||!obj.keys?.p256dh||!obj.keys?.auth)throw Error('El navegador no creó una suscripción válida.');
 try{
   await rpc('suscribir',{endpoint:obj.endpoint,p256dh:obj.keys.p256dh,auth:obj.keys.auth});
 }catch(e){
   // El navegador puede quedar suscripto aun cuando falla el registro del servidor.
   // Evitamos declarar opt-in exitoso si Supabase no confirmó el alta.
   throw Error('No se pudo registrar el dispositivo para recibir push: '+e.message);
 }
 return {activado:true};
}
export async function desactivarPushRescate(){
 if(!estadoPushRescate().compatible)return {activado:false};
 const reg=await navigator.serviceWorker.getRegistration('./');
 const sub=await reg?.pushManager?.getSubscription();
 if(sub?.endpoint){
   await rpc('desuscribir',{endpoint:sub.endpoint});
   await sub.unsubscribe();
 }
 return {activado:false};
}
