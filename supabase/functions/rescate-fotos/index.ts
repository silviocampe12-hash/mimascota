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
       const pixels=new Uint8Array(12*12*4);
       for(let i=0;i<pixels.length;i+=4){pixels[i]=180;pixels[i+1]=98;pixels[i+2]=40;pixels[i+3]=255;}
       const raw=new Uint8Array(jpeg.encode({data:pixels,width:12,height:12},74).data);
       // Inserta un segmento APP1 Exif válido en un JPEG real generado por el encoder.
       // El saneado debe retirarlo al regenerar la imagen desde píxeles.
       const app1=new Uint8Array([0xff,0xe1,0x00,0x10,0x45,0x78,0x69,0x66,
        0x00,0x00,0,0,0,0,0,0,0,0]);
       const conExif=new Uint8Array(raw.length+app1.length);
       conExif.set(raw.subarray(0,2),0);
       conExif.set(app1,2);
       conExif.set(raw.subarray(2),2+app1.length);
       const output=sanear(conExif);
       const salidaTexto=new TextDecoder('latin1').decode(output);
       if(salidaTexto.includes('Exif'))return respuesta({diagnostico:'Exif presente',indice:salidaTexto.indexOf('Exif'),tamano:output.length,bytes:Array.from(output.slice(Math.max(0,salidaTexto.indexOf('Exif')-8),salidaTexto.indexOf('Exif')+20))},422);
       return respuesta({saneador:'operativo',entrada:conExif.length,salida:output.length,
        exif_eliminado:true,formato:'image/jpeg'});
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
