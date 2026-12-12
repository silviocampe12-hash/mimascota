// MIMOS · Ficha, colaboración, seguimiento y avistamientos.
import {h} from './seguridad.js?v=15';
import {sb,resultado} from './supabase.js?v=11';
import {cuentaActual,esAdmin} from './sesion.js?v=30.1.4-huellitas';
import * as api from './rescate-api.js?v=2';
import {ordenarCronologia} from './rescate-mapa.js?v=1';
const extra=(accion,datos={})=>resultado(sb.rpc('mimo_rescates_extra_v1',{accion,datos}));
const nota=x=>h('p',{class:'rescate-ayuda'},x);
const boton=(label,fn,primary=false)=>h('button',{type:'button',class:'rescate-boton'+(primary?' rescate-principal':''),onclick:fn},label);
const fila=(...kids)=>h('div',{class:'rescate-fila'},...kids);
const tarjeta=(...kids)=>h('article',{class:'rescate-tarjeta'},...kids);
const tiempo=x=>x?new Date(x).toLocaleString('es-AR',{dateStyle:'short',timeStyle:'short'}):'Sin fecha';
const estados={necesita_ayuda:'Necesita ayuda',ayuda_en_camino:'Ayuda en camino',a_salvo:'A salvo',cerrado:'Cerrado'};
const cierre={familia_recuperada:'Regresó con su familia',resguardado:'Resguardado',derivado:'Derivado',final_no_feliz:'Final no feliz'};
const revision={sin_verificar:'Sin verificar',confirmado:'Revisado por el responsable',descartado:'Descartado'};
const texto=(v,n=2000)=>String(v??'').trim().slice(0,n);
const label=(t,name,area=false)=>h('label',{class:'rescate-campo'},h('span',{},t),area?
 h('textarea',{name,rows:3,maxlength:2000}):h('input',{name,type:'text',maxlength:1000}));
const err=e=>h('p',{class:'rescate-error',role:'alert'},e.message||String(e));

export function fichaRescate(id,ir){
 let viva=true,urls=[];
 const root=h('section',{class:'rescate-detalle'});
 const soltar=()=>{viva=false;for(const u of urls)URL.revokeObjectURL(u);urls=[];};
 const aviso=h('div',{role:'status','aria-live':'polite'});
 async function actuar(f){
  aviso.replaceChildren(nota('Guardando cambios…'));
  try{const r=await f();aviso.replaceChildren(nota('Cambios guardados.'));return r;}
  catch(e){aviso.replaceChildren(err(e));return null;}
 }
 function cargar(){
  root.replaceChildren(nota('Consultando el caso y su historial…'));
  Promise.all([api.verCaso(id),api.listarNovedades(id),api.listarAvistamientos(id),api.listarFotografiasRescate(id)]).then(([c,novedades,avistamientos,fotos])=>{
   if(!viva||!root.isConnected)return;
   if(!c)throw Error('No encontramos la ficha solicitada.');
   pintar(c,novedades,avistamientos,fotos);
  }).catch(e=>{if(viva)root.replaceChildren(err(e),boton('Volver',()=>ir('#perdidos')));});
 }
 function fotosGaleria(fotos,c){
  const panel=h('div',{class:'rescate-galeria'});
  for(const m of fotos.filter(x=>x.estado!=='oculto')){
    const cont=h('figure',{class:'rescate-figura'},nota(m.estado==='publico'?'Imagen revisada y autorizada':'Imagen privada. Todavía no es pública.'));
    panel.append(cont);
    api.descargarFotoRescate(m.ruta).then(blob=>{
      if(!viva||!cont.isConnected)return;
      const url=URL.createObjectURL(blob);urls.push(url);
      cont.prepend(h('img',{src:url,alt:'Foto del caso, no verifica un avistamiento',loading:'lazy'}));
    }).catch(e=>{if(viva&&cont.isConnected)cont.append(nota('No se pudo cargar la foto.'))});
    if((c.es_autor||esAdmin())&&m.estado==='privado'&&m.saneada&&m.autoriza_publicacion){
      cont.append(boton('Publicar foto revisada',async()=>{
       if(!confirm('¿Revisaste esta foto? Verificá que no exponga rostros, domicilios, matrículas, ubicaciones sensibles ni terceros vulnerables.'))return;
       if(await actuar(()=>api.publicarFotoRescate(c.id,m.id)))cargar();
      }));
    }
    if(c.es_autor||esAdmin()||m.autor_id===cuentaActual()?.id)cont.append(boton('Retirar foto',async()=>{
      if(!confirm('¿Retirar esta imagen del caso?'))return;
      if(await actuar(()=>api.retirarFotoRescate(c.id,m.id)))cargar();
    }));
  }
  if(!panel.children.length)panel.append(nota('No hay fotografías disponibles para tu cuenta.'));
  return panel;
 }
 function formularioNovedad(c){
  if(c.estado==='cerrado'||!c.puede_novedades&&!c.es_autor&&!esAdmin())return null;
  const f=h('form',{class:'rescate-inline',onsubmit:async e=>{
    e.preventDefault();const txt=texto(e.currentTarget.elements.novedad.value,2000);
    if(txt.length<2){aviso.replaceChildren(err(Error('Escribí al menos dos caracteres.')));return;}
    if(await actuar(()=>api.agregarNovedad(c.id,txt)))cargar();
  }},label('Contanos qué cambió','novedad',true),
    h('button',{type:'submit',class:'rescate-boton'},'Publicar novedad'));
  return tarjeta(h('h3',{},'Publicar una novedad'),f);
 }
 function gestionar(c){
  if(!c.es_autor&&!esAdmin()&&!c.puede_cerrar&&!c.puede_editar)return null;
  const contenido=h('div',{class:'rescate-stack'});
  if(c.puede_editar){
    contenido.append(h('form',{class:'rescate-inline',onsubmit:async e=>{
      e.preventDefault();const f=e.currentTarget;
      const datos={necesidad:texto(f.elements.necesidad.value,160)};
      if(f.elements.referencia.value.trim())datos.ubicacion_privada=texto(f.elements.referencia.value,800);
      if(await actuar(()=>api.actualizarCaso(c.id,datos)))cargar();
    }},h('h3',{},'Corregir la información'),
      h('label',{class:'rescate-campo'},'Necesidad principal',
        h('input',{name:'necesidad',value:c.necesidad,required:true,maxlength:160})),
      label('Cambiar referencia privada (opcional)','referencia',true),
      nota('La referencia privada no se mostrará en el anuncio. Dejala vacía para conservar la anterior.'),
      h('button',{type:'submit',class:'rescate-boton'},'Guardar corrección')));
  }
  if(c.estado!=='cerrado'&&c.puede_cerrar){
   const estado=h('form',{class:'rescate-inline',onsubmit:async e=>{
    e.preventDefault();const x=e.currentTarget.elements.estado.value;
    if(await actuar(()=>api.cambiarEstado(c.id,x)))cargar();
   }},h('label',{class:'rescate-campo'},'Estado de la ayuda',
     h('select',{name:'estado'},Object.entries(estados).filter(([v])=>v!=='cerrado').map(([v,t])=>h('option',{value:v,selected:c.estado===v},t)))),
     h('button',{type:'submit',class:'rescate-boton'},'Actualizar estado'));
   contenido.append(estado);
   contenido.append(h('form',{class:'rescate-inline',onsubmit:async e=>{
    e.preventDefault();const f=e.currentTarget,desenlace=f.elements.desenlace.value;
    if(!confirm('¿Confirmás el desenlace informado?'))return;
    const reforzado=desenlace==='final_no_feliz'&&confirm('Confirmación adicional: ¿seguro que querés cerrar como «Final no feliz»?');
    if(desenlace==='final_no_feliz'&&!reforzado)return;
    const activo=f.elements.mantener_activo.checked;
    if(await actuar(()=>api.cerrarCaso(c.id,desenlace,{mantener_activo:activo,confirmacion_reforzada:reforzado})))cargar();
   }},h('label',{class:'rescate-campo'},'Desenlace',
     h('select',{name:'desenlace'},Object.entries(cierre).map(([v,t])=>h('option',{value:v},t)))),
    h('label',{class:'rescate-checkbox'},h('input',{name:'mantener_activo',type:'checkbox'}),
     'El animal está resguardado o derivado, pero necesita más ayuda'),
    h('button',{type:'submit',class:'rescate-boton'},'Registrar desenlace')));
  }
  if(c.estado==='cerrado'&&(c.es_autor||esAdmin())){
   contenido.append(h('form',{class:'rescate-inline',onsubmit:async e=>{
    e.preventDefault();if(await actuar(()=>extra('reabrir',{caso_id:c.id,motivo:texto(e.currentTarget.elements.motivo.value,1200)})))cargar();
   }},label('¿Por qué reabrís el caso?','motivo',true),h('button',{type:'submit',class:'rescate-boton'},'Reabrir búsqueda')));
  }
  if(c.es_autor){
    const colaboradores=h('div',{},nota('Cargando colaboradores…'));
    extra('colaboradores',{caso_id:c.id}).then(x=>{
     if(!viva||!colaboradores.isConnected)return;
     colaboradores.replaceChildren(...(x.length?x.map(i=>fila(
      h('small',{},i.usuario_id.slice(0,8)+' · '+i.alcances.join(', ')+' · '+(i.revocado_en?'Revocado':i.aceptado_en?'Aceptado':'Pendiente')),
      i.revocado_en?null:boton('Revocar',async()=>{if(confirm('¿Revocar estos permisos?')){await actuar(()=>api.revocarColaborador(c.id,i.usuario_id));cargar();}}))):[nota('Sin colaboradores todavía.')]));
    }).catch(e=>colaboradores.replaceChildren(err(e)));
    const buscar=h('div',{class:'rescate-stack'});
    buscar.append(h('form',{class:'rescate-inline',onsubmit:async e=>{
      e.preventDefault();const q=texto(e.currentTarget.elements.busqueda.value,70);
      const r=await actuar(()=>resultado(sb.rpc('mimo_buscar_v2',{consulta:q})));
      if(r)buscarResultados.replaceChildren(...r.filter(p=>p.id!==cuentaActual()?.id).slice(0,12).map(p=>
       boton('Elegir: '+p.nombre,()=>{buscar.dataset.elegido=p.id;busquedaElegida.textContent='Cuenta elegida: '+p.nombre;})));
    }},label('Buscar persona por su nombre','busqueda'),h('button',{type:'submit',class:'rescate-boton'},'Buscar cuenta')));
    const buscarResultados=h('div',{class:'rescate-opciones'}),busquedaElegida=nota('Todavía no elegiste a nadie.');
    buscar.append(busquedaElegida,buscarResultados);
    const scopes=[['novedades','Publicar novedades'],['editar','Editar caso'],['revisar','Revisar avistamientos'],['estado','Cambiar estado'],['cerrar','Cerrar caso']];
    buscar.append(h('form',{class:'rescate-inline',onsubmit:async e=>{
      e.preventDefault();const uid=buscar.dataset.elegido;
      if(!uid){aviso.replaceChildren(err(Error('Primero elegí una persona.')));return;}
      const seleccion=Array.from(e.currentTarget.querySelectorAll('input[name=scope]:checked')).map(x=>x.value);
      if(await actuar(()=>api.invitarColaborador(c.id,uid,seleccion)))cargar();
    }},...scopes.map(([v,t])=>h('label',{class:'rescate-checkbox'},h('input',{type:'checkbox',name:'scope',value:v}),t)),
      h('button',{type:'submit',class:'rescate-boton'},'Enviar invitación')));
    contenido.append(h('h3',{},'Colaboradores'),colaboradores,buscar);
  }
  contenido.append(h('details',{},h('summary',{},'Añadir fotografías privadas'),
   nota('Una imagen privada no es una verificación del animal. Las imágenes públicas requieren saneado y revisión.'),
   h('form',{class:'rescate-inline',onsubmit:async e=>{
    e.preventDefault();const formulario=e.currentTarget,files=Array.from(formulario.elements.foto.files||[]).slice(0,5);
    const permiso=formulario.elements.autorizar?.checked===true;
    for(const f of files){
      const ok=await actuar(()=>api.subirFotoRescate(c.id,f,{autoriza_publicacion:permiso}));
      if(!ok)break;
    }
    cargar();
   }},h('input',{name:'foto',type:'file',multiple:true,accept:'image/jpeg,image/png,image/webp,image/avif'}),
    h('label',{class:'rescate-checkbox'},h('input',{type:'checkbox',name:'autorizar'}),
      'Autorizo la publicación de estas fotos únicamente después del saneado y la revisión humana.'),
    h('button',{type:'submit',class:'rescate-boton'},'Subir fotografías'))));
  return tarjeta(h('h2',{},'Gestionar este caso'),contenido);
 }
 function contacto(c){
  if(c.es_autor)return null;
  const cont=h('div',{class:'rescate-contacto'});
  const f=h('form',{onsubmit:async e=>{
   e.preventDefault();const form=e.currentTarget,msg=texto(form.elements.mensaje.value,2000),b=form.querySelector('[type=submit]');
   if(msg.length<2){aviso.replaceChildren(err(Error('Escribí un mensaje.')));return;}
   b.disabled=true;
   const link=location.origin+location.pathname+'#rescate/caso/'+c.id;
   const r=await actuar(()=>resultado(sb.rpc('mimo_v13',{accion:'enviar',
    datos:{persona:c.autor,texto:'Sobre el caso MIMOS '+c.id.slice(0,8)+': '+msg+'\n'+link}})));
   if(r){cont.replaceChildren(nota(r.estado==='solicitud'?'Solicitud de mensaje enviada.':'Mensaje enviado.'),
      h('a',{class:'rescate-enlace',href:'./social-v13.html?vista=mensajes'},'Abrir mis mensajes'));}
   else b.disabled=false;
  }},label('Mensaje privado al responsable','mensaje',true),
    h('button',{type:'submit',class:'rescate-boton rescate-principal'},'Enviar por MIMOS'));
  cont.append(nota('Se usa la mensajería ya existente. El primer contacto puede quedar como solicitud y admite bloqueos.'),
   f);
  return cont;
 }
 function avistamientosPanel(c,list){
  return tarjeta(h('h2',{},'Avistamientos y cronología'),
   nota('El orden representa cuándo se observó cada punto; no se dibuja ni supone una ruta de desplazamiento.'),
   ...ordenarCronologia(list).map((a,i)=>h('div',{class:'rescate-hito'},
    h('h3',{},'Punto '+(i+1)+' · '+a.localidad_publica),
    h('strong',{class:'rescate-revision'},revision[a.revision]||a.revision),
    nota('Visto: '+tiempo(a.observado_en)+' · Informado: '+tiempo(a.informado_en)),
    a.notas?nota(a.notas):null,a.tiene_foto_publica?nota('Hay foto pública revisada'):nota('Sin foto pública'),
    (c.es_autor||esAdmin())&&a.revision==='sin_verificar'?fila(
      boton('Revisar como coincidente',async()=>{if(await actuar(()=>api.revisarAvistamiento(c.id,a.id,'confirmado')))cargar();}),
      boton('Descartar',async()=>{const motivo=prompt('Motivo de descarte para la auditoría:');if(motivo&&await actuar(()=>api.revisarAvistamiento(c.id,a.id,'descartado',motivo)))cargar();})):null)),
   !list.length?nota('Todavía no hay reportes de avistamiento.'):null);
 }
 function pintar(c,novedades,avistamientos,fotos){
  const descripcion=Object.entries(c.descripcion||{}).filter(([,v])=>v);
  root.replaceChildren(h('header',{class:'rescate-cabecera'},
    h('h1',{},c.especie+' · '+c.localidad),
    h('p',{class:'rescate-estado'},estados[c.estado]||c.estado),nota(c.necesidad),
    nota('Última actualización: '+tiempo(c.publicado_en)),c.cierre_tipo?nota('Desenlace: '+(cierre[c.cierre_tipo]||c.cierre_tipo)):null),
   tarjeta(h('h2',{},'Información del animal'),
     nota('Situación: '+c.situacion+' · Custodia: '+c.custodia),
     ...descripcion.map(([k,v])=>h('p',{},k+': '+v)),
     nota(c.tipo==='perdido'?'Dónde se perdió o fue visto por última vez: '+(c.zona||'Lugar desconocido; solo se conoce la localidad'):
       c.tipo==='encontrado'?'Dónde fue encontrado: '+(c.zona||'Solo localidad'):
       'Zona pública: '+(c.zona||'Solo localidad')),
     c.es_autor&&c.mascota_propia?h('a',{class:'rescate-enlace',href:'#mascota/'+encodeURIComponent(c.mascota_propia)},'Ver perfil de mi mascota vinculada'):null),
   fotosGaleria(fotos,c),
   fila(!c.es_autor?boton(c.sigo?'Dejar de seguir':'Seguir búsqueda',async()=>{
     const r=await actuar(()=>c.sigo?api.dejarSeguirBusqueda(c.id):api.seguirBusqueda(c.id));if(r)cargar();
   },!c.sigo):null,c.estado!=='cerrado'?boton('Informar avistamiento',()=>ir('#rescate/avistar/'+c.id),true):null,
   boton('Ver mapa comunitario',()=>ir('#rescate/mapa'))),
   c.es_autor?null:tarjeta(h('h2',{},'Contacto privado'),contacto(c)),
   avistamientosPanel(c,avistamientos),
   tarjeta(h('h2',{},'Novedades'),
    ...(novedades.length?novedades.map(n=>h('div',{class:'rescate-hito'},nota(n.contenido),nota(tiempo(n.creado_en)))):[nota('Sin novedades todavía.')])),
   formularioNovedad(c),gestionar(c),
   !c.es_autor?tarjeta(h('h2',{},'Denunciar este contenido'),h('form',{onsubmit:async e=>{
      e.preventDefault();const f=e.currentTarget;
      const r=await actuar(()=>api.denunciarRescate(c.id,f.elements.motivo.value,texto(f.elements.detalle.value,1200)));
      if(r)f.replaceChildren(nota('Tu denuncia fue registrada y puede ser revisada por moderación.'));
    }},h('label',{class:'rescate-campo'},'Motivo',h('select',{name:'motivo'},[
      ['privacidad','Información sensible'],['falso','Reporte falso'],['maltrato','Maltrato'],['spam','Spam'],['otro','Otro']].map(([v,t])=>h('option',{value:v},t)))),
     label('Detalle (opcional)','detalle',true),h('button',{class:'rescate-boton',type:'submit'},'Enviar denuncia'))):null,
   aviso,boton('Volver',()=>ir('#perdidos')));
 }
 cargar();
 return {elemento:root,limpiar:soltar};
}
export function formularioAvistamiento(casoId,ir){
 const root=h('section',{class:'rescate-formulario'});
 api.verCaso(casoId).then(c=>{
  if(!root.isConnected)return;
  const now=new Date(),local=new Date(now.getTime()-now.getTimezoneOffset()*60000).toISOString().slice(0,16);
  let busy=false,previewURL=null;
  root.limpiarPrevia=()=>{if(previewURL){URL.revokeObjectURL(previewURL);previewURL=null;}};
  const preview=h('div',{class:'rescate-fotos'});
  root.replaceChildren(h('h1',{},'Nuevo avistamiento'),
   nota('El reporte quedará Sin verificar, tenga o no foto. Guardamos hora observada e informada por separado.'),
   h('h2',{},c.especie+' · '+c.localidad),
   h('form',{class:'rescate-stack',onsubmit:async e=>{
    e.preventDefault();if(busy)return;busy=true;
    const f=e.currentTarget,b=f.querySelector('[type=submit]');b.disabled=true;
    const d=new FormData(f),observed=new Date(String(d.get('observado_en')||''));
    const status=f.querySelector('[role=alert]');
    try{
      if(!Number.isFinite(+observed)||+observed>Date.now()+300000)throw Error('Indicá fecha y hora válidas, no futuras.');
      if(!d.has('confirmar'))throw Error('Confirmá la advertencia sobre veracidad y privacidad.');
      const r=await api.agregarAvistamiento(casoId,{
        localidad:texto(d.get('localidad'),120),zona:texto(d.get('zona'),160),
        ubicacion_privada:texto(d.get('ubicacion_privada'),800),notas:texto(d.get('notas'),1200),
        observado_en:observed.toISOString(),confirmar:true
      });
      const foto=f.elements.foto.files?.[0];
      if(foto)try{await api.subirFotoRescate(casoId,foto,{
        avistamiento_id:r.id,autoriza_publicacion:d.has('autorizar_foto')
      });}
       catch(err){alert('Avistamiento guardado sin fotografía: '+err.message);}
      ir('#rescate/caso/'+casoId);
    }catch(err){status.textContent=err.message;busy=false;b.disabled=false;}
   }},h('label',{class:'rescate-campo'},'Cuándo lo viste',h('input',{name:'observado_en',type:'datetime-local',value:local,max:local,required:true})),
    h('label',{class:'rescate-campo'},'Localidad',h('input',{name:'localidad',value:c.localidad||'',maxlength:120,required:true})),
    label('Zona aproximada (opcional)','zona'),
    label('Referencia precisa privada (opcional)','ubicacion_privada',true),
    label('Qué observaste (opcional)','notas',true),
    h('label',{class:'rescate-archivo'},'Foto opcional',h('input',{name:'foto',type:'file',
      accept:'image/jpeg,image/png,image/webp,image/avif',onchange:e=>{
        if(previewURL)URL.revokeObjectURL(previewURL);
        previewURL=e.target.files?.[0]?URL.createObjectURL(e.target.files[0]):null;
        preview.replaceChildren(previewURL?h('img',{
          src:previewURL,alt:'Vista previa de la foto del avistamiento',
          class:'rescate-foto-avistamiento'}):null);
      }})),
    preview,
    h('label',{class:'rescate-checkbox'},h('input',{name:'autorizar_foto',type:'checkbox'}),
      'Autorizo que mi foto pueda publicarse únicamente tras saneado del servidor y revisión humana.'),
    h('label',{class:'rescate-checkbox'},h('input',{name:'confirmar',type:'checkbox'}),'Confirmo que es lo que observé de buena fe. Una foto no confirma automáticamente la identidad.'),
    h('p',{class:'rescate-error',role:'alert'}),
    fila(boton('Volver',()=>ir('#rescate/caso/'+casoId)),h('button',{type:'submit',class:'rescate-boton rescate-principal'},'Enviar avistamiento'))));
 }).catch(e=>root.replaceChildren(err(e)));
 return root;
}
