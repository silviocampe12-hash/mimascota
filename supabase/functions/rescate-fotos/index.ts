// MIMOS · Saneado JPEG en el servidor.
// Una foto saneada NO se publica automáticamente: requiere consentimiento y revisión humana.
import jpeg from 'npm:jpeg-js@0.4.4';
import {createClient} from 'npm:@supabase/supabase-js@2.89.0';
const url=Deno.env.get('SUPABASE_URL'),key=Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
const db=url&&key?createClient(url,key,{auth:{persistSession:false,autoRefreshToken:false}}):null;
const validarUUID=x=>typeof x==='string'&&/^[a-f0-9]{8}-[a-f0-9]{4}-[1-8][a-f0-9]{3}-[89ab][a-f0-9]{3}-[a-f0-9]{12}$/i.test(x);
const rpc=async(name,args)=>{
 const r=await db.rpc(name,args);
 if(r.error)throw Error(r.error.message);
 return r.data;
};
const compara=(a,b)=>{
 if(!a||!b||a.length!==b.length)return false;
 let n=0;for(let i=0;i<a.length;i++)n|=a.charCodeAt(i)^b.charCodeAt(i);
 return n===0;
};
function decodificar(datos){
 const x=jpeg.decode(datos,{useTArray:true,formatAsRGBA:true,maxResolutionInMP:8,maxMemoryUsageInMB:60,tolerantDecoding:false});
 if(!x||x.width<1||x.height<1||x.width*x.height>8000000)throw Error('Imagen inválida o demasiado grande.');
 return x;
}
function escalar(im,limite){
 if(Math.max(im.width,im.height)<=limite)return im;
 const factor=limite/Math.max(im.width,im.height);
 const w=Math.max(1,Math.floor(im.width*factor)),h=Math.max(1,Math.floor(im.height*factor));
 const out=new Uint8Array(w*h*4);
 for(let y=0;y<h;y++)for(let x=0;x<w;x++){
   const xx=Math.min(im.width-1,Math.floor(x/factor)),yy=Math.min(im.height-1,Math.floor(y/factor));
   const source=(yy*im.width+xx)*4,target=(y*w+x)*4;
   out.set(im.data.subarray(source,source+4),target);
 }
 return {width:w,height:h,data:out};
}
function sanear(bytes){
 const im=decodificar(bytes);
 for(const max of [1400,1150,920,720]){
   const r=escalar(im,max);
   for(const calidad of [80,65,50,37]){
     const out=jpeg.encode(r,calidad).data;
     if(out.length>0&&out.length<=500000){
       const verificado=decodificar(out);
       if(verificado.width!==r.width||verificado.height!==r.height)throw Error('La imagen saneada no es íntegra.');
       return new Uint8Array(out);
     }
   }
 }
 throw Error('No se pudo reducir la fotografía sin perder integridad.');
}
const respuesta=(obj,status=200)=>new Response(JSON.stringify(obj),
 {status,headers:{'content-type':'application/json','cache-control':'no-store'}});
const SAMPLE='/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDAAgGBgcGBQgHBwcJCQgKDBQNDAsLDBkSEw8UHRofHh0aHBwgJC4nICIsIxwcKDcpLDAxNDQ0Hyc5PTgyPC4zNDL/2wBDAQkJCQwLDBgNDRgyIRwhMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjL/wAARCAACAAIDASIAAhEBAxEB/8QAHwAAAQUBAQEBAQEAAAAAAAAAAAECAwQFBgcICQoL/8QAtRAAAgEDAwIEAwUFBAQAAAF9AQIDAAQRBRIhMUEGE1FhByJxFDKBkaEII0KxwRVS0fAkM2JyggkKFhcYGRolJicoKSo0NTY3ODk6Q0RFRkdISUpTVFVWV1hZWmNkZWZnaGlqc3R1dnd4eXqDhIWGh4iJipKTlJWWl5iZmqKjpKWmp6ipqrKztLW2t7i5usLDxMXGx8jJytLT1NXW19jZ2uHi4+Tl5ufo6erx8vP09fb3+Pn6/8QAHwEAAwEBAQEBAQEBAQAAAAAAAAECAwQFBgcICQoL/8QAtREAAgECBAQDBAcFBAQAAQJ3AAECAxEEBSExBhJBUQdhcRMiMoEIFEKRobHBCSMzUvAVYnLRChYkNOEl8RcYGRomJygpKjU2Nzg5OkNERUZHSElKU1RVVldYWVpjZGVmZ2hpanN0dXZ3eHl6goOEhYaHiImKkpOUlZaXmJmaoqOkpaanqKmqsrO0tba3uLm6wsPExcbHyMnK0tPU1dbX2Nna4uPk5ebn6Onq8vP09fb3+Pn6/9oADAMBAAIRAxEAPwCaiiivnz60/9k=';
Deno.serve(async(req)=>{
 if(req.method!=='POST')return new Response('Method Not Allowed',{status:405});
 if(!db)return respuesta({error:'Servicio no configurado'},503);
 let body={};try{body=await req.json()}catch{return respuesta({error:'Datos inválidos'},400)}
 try{
   // Comprobación de ejecución sin datos reales, protegida por token de cron en Vault.
   if(body.modo==='autoprueba'){
     const secret=await rpc('mimo_rescates_push_worker_v1',{accion:'secreto',datos:{}});
     if(!compara(req.headers.get('x-mimos-cron'),secret?.cron_token))return respuesta({error:'Acceso denegado'},401);
     try{
       const raw=Uint8Array.from(atob(SAMPLE),c=>c.charCodeAt(0));
       const output=sanear(raw);
       return respuesta({saneador:'operativo',entrada:raw.length,salida:output.length,formato:'image/jpeg'});
     }catch(error){
       return respuesta({error:'Autoprueba JPEG: '+error.message},422);
     }
   }
   const bearer=req.headers.get('authorization')||'';
   if(!bearer.startsWith('Bearer '))return respuesta({error:'Cuenta requerida'},401);
   const token=bearer.slice(7),auth=await db.auth.getUser(token),user=auth.data?.user;
   if(auth.error||!user?.id||!user.email_confirmed_at)
      return respuesta({error:'Sesión no autorizada'},401);
   const {caso_id,medio_id}=body;
   if(!validarUUID(caso_id)||!validarUUID(medio_id))return respuesta({error:'Identificador inválido'},400);
   const permiso=await rpc('mimo_rescates_foto_sanear_v1',{
     accion:'consultar',p_caso:caso_id,p_medio:medio_id,p_usuario:user.id
   });
   if(permiso.saneada)return respuesta({saneada:true,publicada:false});
   const descargado=await db.storage.from('mimo-rescates-v1').download(permiso.ruta);
   if(descargado.error||!descargado.data)throw Error('Archivo privado no disponible.');
   if(descargado.data.size>500000)throw Error('Archivo excede el límite de 500 KB.');
   const bytes=new Uint8Array(await descargado.data.arrayBuffer());
   if(bytes[0]!==0xff||bytes[1]!==0xd8)throw Error('La imagen no es un JPEG.');
   const saneado=sanear(bytes);
   const guardado=await db.storage.from('mimo-rescates-v1').upload(permiso.ruta,saneado,
      {upsert:true,contentType:'image/jpeg',cacheControl:'0'});
   if(guardado.error)throw Error('No se pudo actualizar la foto saneada.');
   const confirmado=await rpc('mimo_rescates_foto_sanear_v1',{
     accion:'confirmar',p_caso:caso_id,p_medio:medio_id,p_usuario:user.id
   });
   return respuesta({saneada:confirmado.saneada,publicada:false,
      mensaje:'Foto saneada. La publicación necesita revisión humana.'});
 }catch(e){
   console.warn('Saneado de fotografía rechazado',e.message);
   return respuesta({error:'No se pudo verificar la fotografía. Permanecerá privada.'},422);
 }
});
