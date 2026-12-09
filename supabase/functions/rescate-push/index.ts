// MIMOS · Despachador Web Push. Invocación exclusiva de pg_cron.
// La clave VAPID privada y el token de cron permanecen en Supabase Vault.
// No acepta notificaciones arbitrarias de la red ni datos privados de los casos.
import webpush from 'npm:web-push@3.6.7';
import {createClient} from 'npm:@supabase/supabase-js@2.89.0';

const url=Deno.env.get('SUPABASE_URL');
const key=Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
const client=url&&key?createClient(url,key,{auth:{persistSession:false,autoRefreshToken:false}}):null;
const rpc=async(accion,datos={})=>{
  if(!client)throw Error('Faltan credenciales de servidor.');
  const {data,error}=await client.rpc('mimo_rescates_push_worker_v1',{accion,datos});
  if(error)throw Error(error.message);
  return data;
};
function mismoToken(a,b){
  if(typeof a!=='string'||typeof b!=='string')return false;
  const x=new TextEncoder().encode(a),y=new TextEncoder().encode(b);
  if(x.length!==y.length||x.length===0)return false;
  let diff=0;
  for(let i=0;i<x.length;i++)diff|=x[i]^y[i];
  return diff===0;
}
Deno.serve(async(req)=>{
 if(req.method!=='POST')return new Response('Method Not Allowed',{status:405});
 try{
  const secrets=await rpc('secreto');
  if(!secrets?.cron_token||!mismoToken(req.headers.get('x-mimos-cron'),secrets.cron_token))
    return new Response('Unauthorized',{status:401});
  if(!secrets?.privada||!secrets?.publica)
    return new Response('Web Push no configurado',{status:503});
  webpush.setVapidDetails('https://silviocampe12-hash.github.io/mimascota/',
     secrets.publica,secrets.privada);
  const lote=await rpc('lote');
  const resumen={procesados:0,enviados:0,fallos:0};
  for(const tarea of lote||[]){
   resumen.procesados++;
   let estado='enviado';
   try{
     const suscripcion={endpoint:tarea.endpoint,keys:{p256dh:tarea.p256dh,auth:tarea.auth_key}};
     await webpush.sendNotification(suscripcion,JSON.stringify({
        caso_id:tarea.caso_id,tipo:tarea.tipo
     }),{TTL:3600,urgency:'normal'});
     resumen.enviados++;
   }catch(e){
     const status=Number(e?.statusCode||e?.status||0);
     estado=status===404||status===410?'expirado':'pendiente';
     resumen.fallos++;
     console.warn('Error en entrega push',status||'sin código');
   }
   try{await rpc('resultado',{id:tarea.id,estado});}
   catch(e){console.warn('No se pudo registrar entrega',e.message);}
  }
  return new Response(JSON.stringify(resumen),{
    status:200,headers:{'content-type':'application/json','cache-control':'no-store'}
  });
 }catch(e){
   console.error('Fallo de despachador push',e.message);
   return new Response(JSON.stringify({error:'No fue posible procesar el lote'}),
     {status:503,headers:{'content-type':'application/json'}});
 }
});
