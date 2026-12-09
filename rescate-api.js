// MIMOS · Rescates · API Fase B.
// Esta capa NO cambia las pantallas actuales. La UI guiada se integrará en Fase C.
// No usar localStorage como sustituto de un aviso publicado en Supabase.
import {sb,resultado} from './supabase.js?v=11';

const rpc=(accion,datos={})=>resultado(sb.rpc('mimo_rescates_v1',{accion,datos}));
const fotoBucket=()=>sb.storage.from('mimo-rescates-v1');

export const TIPOS_CASO=['rescate','perdido','encontrado'];
export const ESTADOS_CASO=['necesita_ayuda','ayuda_en_camino','a_salvo','cerrado'];
export const ESTADOS_AVISTAMIENTO=['sin_verificar','confirmado','descartado'];
export const DESENLACES=['familia_recuperada','resguardado','derivado','final_no_feliz'];
export const PERMISOS_COLABORADOR=['novedades','editar','avistamientos','revisar','estado','cerrar'];

export const crearCaso=datos=>rpc('crear_caso',datos);
export const listarCasos=({limite=30,desde=0}={})=>rpc('listar_casos',{limite,desde});
export const misCasos=()=>rpc('mis_casos');
export const verCaso=caso_id=>rpc('ver_caso',{caso_id});
export const misDatosRestringidos=caso_id=>rpc('mis_datos_privados',{caso_id});
export const actualizarCaso=(caso_id,datos)=>rpc('actualizar_caso',{caso_id,...datos});
export const agregarNovedad=(caso_id,texto)=>rpc('agregar_novedad',{caso_id,texto});
export const listarNovedades=caso_id=>rpc('listar_novedades',{caso_id});
export const cambiarEstado=(caso_id,estado)=>rpc('cambiar_estado',{caso_id,estado});
export const cerrarCaso=(caso_id,desenlace,{mantener_activo=false,confirmacion_reforzada=false}={})=>
  rpc('cerrar',{caso_id,desenlace,mantener_activo,confirmacion_reforzada});
export const invitarColaborador=(caso_id,usuario_id,alcances)=>rpc('invitar_colaborador',{caso_id,usuario_id,alcances});
export const responderColaboracion=(caso_id,respuesta)=>rpc('responder_colaboracion',{caso_id,respuesta});
export const revocarColaborador=(caso_id,usuario_id)=>rpc('revocar_colaborador',{caso_id,usuario_id});
export const agregarAvistamiento=(caso_id,datos)=>rpc('agregar_avistamiento',{caso_id,...datos});
export const listarAvistamientos=caso_id=>rpc('listar_avistamientos',{caso_id});
export const revisarAvistamiento=(caso_id,avistamiento_id,revision,motivo='')=>
  rpc('revisar_avistamiento',{caso_id,avistamiento_id,revision,motivo});
export const seguirBusqueda=caso_id=>rpc('seguir',{caso_id});
export const dejarSeguirBusqueda=caso_id=>rpc('dejar_seguir',{caso_id});
export const preferenciasBusqueda=(caso_id,{internas,push,silenciar}={})=>
  rpc('preferencias_seguimiento',{caso_id,internas,push,silenciar});
export const misNotificacionesRescates=()=>rpc('mis_notificaciones');
export const marcarNotificacionRescate=id=>rpc('leer_notificacion',{id});
export const denunciarRescate=(caso_id,motivo,detalle='',avistamiento_id=null)=>
  rpc('denunciar',{caso_id,motivo,detalle,avistamiento_id});
export const moderarOcultarRescate=(caso_id,motivo)=>rpc('moderar_ocultar',{caso_id,motivo});
export const listarFotografiasRescate=caso_id=>rpc('listar_fotos',{caso_id});
export const publicarFotoRescate=(caso_id,id)=>rpc('publicar_foto',{caso_id,id,confirmar_publicacion:true});

// Re-encodear JPEG mediante canvas elimina EXIF y coordenadas incrustadas.
// No reconoce rostros, domicilios ni patentes: siguen requiriendo revisión humana.
export async function prepararFotoRescate(archivo){
  if(!archivo||!['image/jpeg','image/png','image/webp','image/avif'].includes(archivo.type)
       ||archivo.size>12*1024*1024)
    throw Error('Elegí una fotografía JPG, PNG, WebP o AVIF de hasta 12 MB.');
  if(typeof createImageBitmap!=='function')throw Error('Este navegador no permite preparar imágenes de forma segura.');
  const imagen=await createImageBitmap(archivo);
  try{
    if(imagen.width<1||imagen.height<1)throw Error('La fotografía no se pudo abrir.');
    for(const max of [1400,1100,900,720]){
      const factor=Math.min(1,max/Math.max(imagen.width,imagen.height));
      const canvas=document.createElement('canvas');
      canvas.width=Math.max(1,Math.round(imagen.width*factor));
      canvas.height=Math.max(1,Math.round(imagen.height*factor));
      const ctx=canvas.getContext('2d');
      if(!ctx)throw Error('No se pudo preparar la fotografía.');
      ctx.fillStyle='#fff';ctx.fillRect(0,0,canvas.width,canvas.height);
      ctx.drawImage(imagen,0,0,canvas.width,canvas.height);
      for(const calidad of [.84,.70,.55,.42]){
        const blob=await new Promise(resolve=>canvas.toBlob(resolve,'image/jpeg',calidad));
        if(blob&&blob.type==='image/jpeg'&&blob.size<=500000)return blob;
      }
    }
    throw Error('No se pudo reducir la foto. Probá con una imagen más pequeña.');
  }finally{imagen.close();}
}

// Es necesario reservar la ruta; no se aceptan nombres de archivo construidos en el cliente.
export async function subirFotoRescate(caso_id,archivo,{avistamiento_id=null,autoriza_publicacion=false}={}){
  const blob=await prepararFotoRescate(archivo);
  const reserva=await rpc('reservar_foto',{caso_id,avistamiento_id,autoriza_publicacion});
  let subida=false;
  try{
    await resultado(fotoBucket().upload(reserva.ruta,blob,{contentType:'image/jpeg',upsert:false}));
    subida=true;
    const confirmacion=await rpc('confirmar_foto',{caso_id,id:reserva.id});
    // Solo un servidor con service_role puede acreditar que el JPEG no contiene EXIF.
    // Si falla el saneado, el archivo permanece privado y nunca se declara público.
    let saneada=false;
    let aviso='';
    try{
      const validada=await resultado(sb.functions.invoke('rescate-fotos',{
        body:{caso_id,medio_id:reserva.id}
      }));
      saneada=validada?.saneada===true;
      if(!saneada)aviso='La fotografía está privada, pendiente de revisión técnica.';
    }catch(e){aviso='La fotografía está privada. No se pudo completar el saneado: '+e.message;}
    return {...confirmacion,saneada,aviso};
  }catch(error){
    // La reserva y el objeto no deben quedar marcados como publicados.
    try{
      await resultado(sb.rpc('mimo_rescates_foto_retirar_v1',{p_caso:caso_id,p_medio:reserva.id}));
      if(subida)await resultado(fotoBucket().remove([reserva.ruta]));
    }catch(e){console.warn('No se pudo completar la limpieza de una foto fallida:',e.message);}
    throw error;
  }
}
export async function retirarFotoRescate(caso_id,id){
  const retirada=await resultado(sb.rpc('mimo_rescates_foto_retirar_v1',{p_caso:caso_id,p_medio:id}));
  if(retirada.puede_borrar_archivo&&retirada.ruta){
    try{await resultado(fotoBucket().remove([retirada.ruta]));}
    catch(e){console.warn('La foto está oculta pero el archivo no pudo eliminarse:',e.message);}
  }
  return retirada;
}
export const descargarFotoRescate=ruta=>resultado(fotoBucket().download(ruta));
