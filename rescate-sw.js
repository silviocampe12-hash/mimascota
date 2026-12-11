// MIMOS · Service Worker exclusivo para notificaciones comunitarias.
// No intercepta recursos ni modifica las aplicaciones existentes.
self.addEventListener('push',event=>{
 let datos={};
 try{datos=event.data?.json()||{}}catch{datos={}}
 const id=typeof datos.caso_id==='string'&&/^[0-9a-f-]{36}$/i.test(datos.caso_id)?datos.caso_id:null;
 const url=id?'./#rescate/caso/'+encodeURIComponent(id):'./#rescate/notificaciones';
 const opts={body:'Nueva información en una búsqueda que seguís. Revisá su estado antes de actuar.',
  icon:'./Imágenes/identidad/mimos-icon-512.png',badge:'./Imágenes/identidad/mimos-icon-512.png',
  tag:'mimos-rescate-'+(id||'general'),renotify:false,
  data:{url},requireInteraction:false};
 event.waitUntil(self.registration.showNotification('MIMOS · Búsqueda comunitaria',opts));
});
self.addEventListener('notificationclick',event=>{
 event.notification.close();
 const url=new URL(event.notification.data?.url||'./#rescate/notificaciones',self.registration.scope);
 if(url.origin!==self.location.origin)return;
 event.waitUntil((async()=>{
   const clientes=await self.clients.matchAll({type:'window',includeUncontrolled:true});
   for(const c of clientes){
     if(new URL(c.url).origin===url.origin){await c.focus();if('navigate' in c)await c.navigate(url.href);return;}
   }
   await self.clients.openWindow(url.href);
 })());
});
