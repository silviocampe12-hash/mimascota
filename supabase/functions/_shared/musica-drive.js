// Acceso servidor a Google Drive privado, solo para un futuro mezclador audiovisual.
 // NO importar desde el frontend ni retornar el MP3 original a un cliente.
const enc=new TextEncoder();
const b64url=bytes=>btoa(String.fromCharCode(...bytes)).replace(/\+/g,'-').replace(/\//g,'_').replace(/=+$/,'');
const json64=obj=>b64url(enc.encode(JSON.stringify(obj)));
let cache=null;
async function tokenDrive(){
 if(cache&&cache.expira>Date.now()+60000)return cache.token;
 const raw=Deno.env.get('MIMOS_DRIVE_SERVICE_ACCOUNT_JSON');
 if(!raw)throw Error('Falta configurar la autorización privada de Google Drive.');
 const cfg=JSON.parse(raw);
 if(cfg.type!=='service_account'||typeof cfg.client_email!=='string'||typeof cfg.private_key!=='string')throw Error('Credencial de Drive inválida.');
 const pem=cfg.private_key.replace(/-----BEGIN PRIVATE KEY-----|-----END PRIVATE KEY-----|\s/g,'');
 const key=await crypto.subtle.importKey('pkcs8',Uint8Array.from(atob(pem),x=>x.charCodeAt(0)),{name:'RSASSA-PKCS1-v1_5',hash:'SHA-256'},false,['sign']);
 const now=Math.floor(Date.now()/1000);
 const aud='https://oauth2.googleapis.com/token';
 const claim=json64({alg:'RS256',typ:'JWT'})+'.'+json64({iss:cfg.client_email,scope:'https://www.googleapis.com/auth/drive.readonly',aud,iat:now,exp:now+3600});
 const signature=await crypto.subtle.sign('RSASSA-PKCS1-v1_5',key,enc.encode(claim));
 const resp=await fetch(aud,{method:'POST',headers:{'Content-Type':'application/x-www-form-urlencoded'},body:new URLSearchParams({grant_type:'urn:ietf:params:oauth:grant-type:jwt-bearer',assertion:claim+'.'+b64url(new Uint8Array(signature))}),signal:AbortSignal.timeout(12000),redirect:'error'});
 if(!resp.ok)throw Error('Google rechazó la autorización de Drive.');
 const data=await resp.json();
 if(typeof data.access_token!=='string'||!Number.isFinite(data.expires_in))throw Error('Respuesta de autorización inválida.');
 cache={token:data.access_token,expira:Date.now()+data.expires_in*1000};
 return cache.token;
}
// Esta función solo recibe filas del catálogo privado ya verificadas por el servidor.
// No acepta enlaces ni identificadores arbitrarios suministrados por usuarios.
export async function abrirOriginalDrive(pista,lanzamiento){
 if(lanzamiento?.habilitada!==true||lanzamiento?.revision_legal_confirmada!==true||pista?.licencia_estado!=='autorizada'||!pista.evidencia_licencia)throw Error('Biblioteca no autorizada para publicación.');
 const id=pista.drive_file_id;
 if(typeof id!=='string'||!/^[A-Za-z0-9_-]{1,200}$/.test(id))throw Error('Pista de Drive inválida.');
 const bytes=Number(pista.bytes_esperados);
 if(!Number.isSafeInteger(bytes)||bytes<=0||bytes>52428800)throw Error('Tamaño de pista inválido.');
 const headers={Authorization:'Bearer '+await tokenDrive()};
 const url='https://www.googleapis.com/drive/v3/files/'+encodeURIComponent(id);
 const meta=await fetch(url+'?fields=id,mimeType,size,trashed,capabilities(canDownload)',{headers,signal:AbortSignal.timeout(12000),redirect:'error'});
 if(!meta.ok)throw Error('No se pudo verificar la pista en Drive.');
 const m=await meta.json();
 if(m.id!==id||m.trashed||m.mimeType!=='audio/mpeg'||Number(m.size)!==bytes||m.capabilities?.canDownload!==true)throw Error('El archivo no coincide con el inventario autorizado.');
 const media=await fetch(url+'?alt=media',{headers,signal:AbortSignal.timeout(45000),redirect:'error'});
 if(!media.ok||!media.body||!/^audio\/(mpeg|mp3)(;|$)/i.test(media.headers.get('content-type')||'')){await media.body?.cancel();throw Error('No se pudo leer la pista de Drive.');}
 // Consumir el stream exclusivamente en el mezclador de servidor, nunca como respuesta HTTP al usuario.
 return media.body;
}
