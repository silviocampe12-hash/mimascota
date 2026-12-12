// Centro de configuración de MIMOS. Reutiliza Auth y RPC existentes, sin cambios de esquema.
// Los archivos privados y los datos de otras cuentas nunca se consultan para generar la vista.
import {h} from './seguridad.js?v=15';
import {sb,resultado,REDIRECT_URL} from './supabase.js?v=11';
import {cuentaActual} from './sesion.js?v=30.1.4-huellitas';
import {audienciaPredeterminada,guardarAudienciaPredeterminada,opcionesAudiencia} from './audiencia-publicaciones.js?v=52';
import {cargarPreferenciasComunidad} from './preferencias-comunidad.js?v=53';
import {leerPreferenciasAvisos,guardarPreferenciasAvisos} from './preferencias-avisos.js?v=2';
import {MIMOS_VERSION,MIMOS_FECHA,MIMOS_ESTADO} from './version.js?v=30.1.4-huellitas';

const texto=s=>String(s??'');
const nota=s=>h('p',{class:'suave mimo-config-nota'},s);
const aviso=()=>h('p',{class:'mimo-config-estado',role:'status','aria-live':'polite'});
const link=(url,t)=>h('a',{class:'chip',href:url},t);
const campo=(etiqueta,props)=>h('label',{class:'mimo-config-campo'},h('span',{},etiqueta),h('input',props));
const check=(id,t,checked=true)=>h('label',{class:'mimo-config-check'},h('input',{name:id,type:'checkbox',checked}),h('span',{},t));
const selector=(titulo,nombre,opciones,actual)=>h('label',{class:'mimo-config-campo'},h('span',{},titulo),h('select',{name:nombre},...opciones.map(([valor,nombreOpcion])=>h('option',{value:valor,selected:valor===actual},nombreOpcion))));
const enviar=(etiqueta)=>h('button',{type:'submit',class:'btn'},etiqueta);
const panel=(nombre,subtitulo,interior,abierto=false)=>h('details',{class:'tarjeta mimo-config-panel',open:abierto},
  h('summary',{class:'mimo-config-resumen'},h('span',{},h('strong',{},nombre),h('small',{},subtitulo)),h('span',{class:'mimo-config-flecha','aria-hidden':'true'},'⌄')),
  h('div',{class:'mimo-config-contenido'},interior));
async function guardarFormulario(e,accion,estado){
 e.preventDefault();
 const formulario=e.currentTarget,boton=formulario.querySelector('button[type=submit]');
 if(!boton||boton.disabled)return;boton.disabled=true;estado.textContent='Guardando…';
 try{estado.textContent=await accion(new FormData(formulario),formulario)||'Cambios guardados.';}
 catch(err){estado.textContent='No se pudo completar: '+(err?.message||'Error desconocido');}
 finally{boton.disabled=false;}
}

function cuentaSeguridad(){
 const usuario=cuentaActual(),estadoCorreo=aviso(),estadoClave=aviso(),estadoSesiones=aviso();
 const correo=h('form',{class:'mimo-config-form',onsubmit:e=>guardarFormulario(e,async data=>{
   const nuevo=texto(data.get('correo')).trim().toLowerCase();
   if(!nuevo||!nuevo.includes('@')||nuevo.length>254)throw Error('Ingresá un correo válido.');
   if(nuevo===texto(cuentaActual()?.email).toLowerCase())throw Error('Ya estás usando ese correo.');
   if(!confirm('¿Querés solicitar el cambio de correo? Puede requerir confirmación por email.'))return 'No se realizaron cambios.';
   await resultado(sb.auth.updateUser({email:nuevo,options:{emailRedirectTo:REDIRECT_URL}}));
   return 'Solicitud enviada. Revisá los mensajes de confirmación que indique tu proveedor de correo. El cambio no se considera confirmado hasta completar ese proceso.';
 },estadoCorreo)},
 campo('Nuevo correo',{name:'correo',type:'email',required:true,maxlength:254,autocomplete:'email',placeholder:'nombre@correo.com'}),enviar('Solicitar cambio de correo'));
 const clave=h('form',{class:'mimo-config-form',onsubmit:e=>guardarFormulario(e,async(data,form)=>{
   const password=texto(data.get('clave')),confirmacion=texto(data.get('repetir'));
   if(password.length<8||password.length>128)throw Error('La contraseña debe tener entre 8 y 128 caracteres.');
   if(password!==confirmacion)throw Error('Las contraseñas no coinciden.');
   await resultado(sb.auth.updateUser({password}));
   form.reset();
   return 'Contraseña actualizada. Si el servidor exige verificar nuevamente tu identidad, seguí el procedimiento indicado.';
 },estadoClave)},
 campo('Nueva contraseña',{name:'clave',type:'password',required:true,minlength:8,maxlength:128,autocomplete:'new-password'}),
 campo('Repetir contraseña',{name:'repetir',type:'password',required:true,minlength:8,maxlength:128,autocomplete:'new-password'}),
 enviar('Cambiar contraseña'));
 const cerrarOtras=h('button',{type:'button',class:'chip',onclick:async e=>{
  if(!confirm('¿Cerrar las sesiones de MIMOS en otros dispositivos? Esta sesión permanecerá abierta.'))return;
  const boton=e.currentTarget;boton.disabled=true;estadoSesiones.textContent='Cerrando otras sesiones…';
  try{await resultado(sb.auth.signOut({scope:'others'}));estadoSesiones.textContent='Se invalidaron las otras sesiones renovables. Las sesiones con un token vigente pueden permanecer activas hasta su vencimiento.';}
  catch(err){estadoSesiones.textContent='No se pudo cerrar otras sesiones: '+err.message;}
  finally{boton.disabled=false;}
 }},'Cerrar sesiones en otros dispositivos');
 return h('div',{class:'mimo-config-columna'},nota('Correo actual: '+(usuario?.email||'No disponible')),
  link('#persona','Editar datos personales'),h('h3',{},'Cambiar correo'),correo,estadoCorreo,
  h('h3',{},'Cambiar contraseña'),clave,estadoClave,
  h('h3',{},'Sesiones abiertas'),nota('La sesión actual seguirá abierta. Otros dispositivos pueden tardar hasta que venza su token en reconocer el cierre.'),cerrarOtras,estadoSesiones);
}

async function cargarPrivacidad(destino,id){
 destino.replaceChildren(nota('Cargando ajustes de privacidad…'));
 try{
  const perfil=await resultado(sb.rpc('mimo_v13',{accion:'mi_perfil',datos:{}}));
  if(!destino.isConnected||cuentaActual()?.id!==id)return;
  if(!perfil?.id){
   destino.replaceChildren(nota('Primero activá tu perfil social para configurar estos controles.'),
    link('./social-v13.html?vista=privacidad','Activar y configurar perfil social'));
   return;
  }
  const [estado,prefs]=await Promise.all([
   resultado(sb.rpc('mimo_v16',{accion:'mi_estado',datos:{}})),
   resultado(sb.rpc('mimo_preferencias_publicaciones',{accion:'leer'}))
  ]);
  if(!destino.isConnected||cuentaActual()?.id!==id)return;
  const status=aviso();
  const form=h('form',{class:'mimo-config-form',onsubmit:e=>guardarFormulario(e,async data=>{
    if(cuentaActual()?.id!==id)throw Error('La sesión cambió; recargá la página.');
    const modo=texto(data.get('modo'));
    if(!['todos','seguidos','nadie'].includes(modo))throw Error('Preferencia de mensajes inválida.');
    const audiencia=texto(data.get('audiencia'));
    // Mantener el nombre existente: este formulario no edita el perfil social.
    await resultado(sb.rpc('mimo_v13',{accion:'guardar_perfil',datos:{
      nombre:perfil.nombre,modo,leidos:data.has('leidos'),presencia:data.has('presencia')
    }}));
    await resultado(sb.rpc('mimo_v16',{accion:'guardar_privacidad',datos:{privado:data.has('privado')}}));
    await resultado(sb.rpc('mimo_preferencias_publicaciones',{accion:'guardar',mostrar:data.has('mostrar'),comentarios:data.has('comentarios')}));
    guardarAudienciaPredeterminada(audiencia);
    await cargarPreferenciasComunidad();
    return 'Privacidad actualizada. Si otra persona tenía esta sección abierta, deberá recargarla para ver los nuevos valores.';
  },status)},
   check('privado','Perfil privado: mis mascotas y detalles requieren seguimiento aceptado',estado?.privado===true),
   selector('Quién puede enviarme mensajes','modo',[
    ['todos','Todos'],['seguidos','Personas que sigo (otros van a solicitudes)'],['nadie','Nadie']],perfil.modo||'seguidos'),
   check('leidos','Mostrar confirmaciones de lectura en mensajes',perfil.leidos!==false),
   check('presencia','Mostrar presencia y última actividad en Mensajes',perfil.presencia===true),
   check('mostrar','Mostrar mis publicaciones en Comunidad',prefs?.mostrar!==false),
   check('comentarios','Permitir comentarios en mis publicaciones',prefs?.comentarios!==false),
   selector('Visibilidad inicial de nuevas publicaciones','audiencia',opcionesAudiencia,audienciaPredeterminada()),
   nota('Estos cambios no modifican la audiencia de publicaciones anteriores. La visibilidad inicial se guarda solo en este navegador para tu cuenta.'),
   enviar('Guardar privacidad'));
  destino.replaceChildren(form,status,h('div',{class:'mimo-config-enlaces'},
   link('./social-v13.html?vista=privacidad','Solicitudes, seguidores y usuarios bloqueados'),
   link('#persona','Datos personales privados')));
 }catch(err){
  if(destino.isConnected)destino.replaceChildren(nota('No se pudieron consultar las preferencias sociales: '+err.message),
   link('./social-v13.html?vista=privacidad','Abrir privacidad social'));
 }
}
function privacidad(){
 const id=cuentaActual()?.id;
 const destino=h('div',{class:'mimo-config-columna'},nota('La privacidad social se guarda en Supabase. Los cambios que hagas acá también se aplican a Comunidad.'));
 if(id)Promise.resolve().then(()=>cargarPrivacidad(destino,id));
 return destino;
}
function notificaciones(){
 const id=cuentaActual()?.id,actual=leerPreferenciasAvisos(id),estado=aviso();
 const form=h('form',{class:'mimo-config-form',onsubmit:e=>guardarFormulario(e,async data=>{
  if(!id||cuentaActual()?.id!==id)throw Error('Sesión no disponible.');
  guardarPreferenciasAvisos(id,{agenda:data.has('agenda'),paseos:data.has('paseos'),salud:data.has('salud'),turnos:data.has('turnos'),silencio:data.has('silencio'),desde:texto(data.get('desde')),hasta:texto(data.get('hasta'))});
  return 'Preferencias de avisos guardadas en este dispositivo.';
 },estado)},
  check('agenda','Avisos de agenda y cuidados programados',actual.agenda),
  check('paseos','Avisos de paseos y rutinas',actual.paseos),
  check('salud','Recordatorios de salud y próximas dosis',actual.salud),
  check('turnos','Avisos de reservas y turnos veterinarios',actual.turnos),
  check('silencio','Silenciar banners durante un horario',actual.silencio),
  campo('Silenciar desde',{name:'desde',type:'time',value:actual.desde,required:true}),
  campo('Hasta',{name:'hasta',type:'time',value:actual.hasta,required:true}),
  nota('El horario silencioso se interpreta en la zona horaria de este dispositivo; al finalizar, podrán aparecer avisos todavía pendientes.'),
  enviar('Guardar avisos'));
 return h('div',{class:'mimo-config-columna'},nota('Activá o desactivá los banners que aparecen mientras usás MIMOS. Esta preferencia se guarda por cuenta y dispositivo.'),form,estado,
  nota('Los avisos personales y de turnos son internos, sin push con la aplicación cerrada. Los casos de rescate tienen configuración push separada. Las conversaciones se consultan desde Notificaciones. Los registros y avisos pendientes de Mis turnos no se eliminan al desactivar un banner.'));
}
function aparienciaAccesible(){
 const estado=aviso();
 const tema=localStorage.getItem('mimo_texto_v1')||'normal';
 const movimiento=localStorage.getItem('mimo_movimiento_v1')||'sistema';
 const form=h('form',{class:'mimo-config-form',onsubmit:e=>guardarFormulario(e,async data=>{
  const textoElegido=texto(data.get('texto')),mov=texto(data.get('movimiento'));
  if(!['pequeno','normal','grande','muy-grande'].includes(textoElegido)||!['sistema','reducido'].includes(mov))throw Error('Opción inválida.');
  try{localStorage.setItem('mimo_texto_v1',textoElegido);localStorage.setItem('mimo_movimiento_v1',mov);}catch{throw Error('Este navegador no permite guardar la configuración.');}
  window.dispatchEvent(new CustomEvent('mimo-accesibilidad-cambiar',{detail:{texto:textoElegido,movimiento:mov}}));
  return 'Cambios de accesibilidad aplicados en este dispositivo.';
 },estado)},
  selector('Tamaño de texto','texto',[['pequeno','Pequeño (90 %)'],['normal','Normal (100 %)'],['grande','Grande (112,5 %)'],['muy-grande','Muy grande (125 %)']],['pequeno','normal','grande','muy-grande'].includes(tema)?tema:'normal'),
  selector('Movimiento y animaciones','movimiento',[['sistema','Seguir preferencia del dispositivo'],['reducido','Reducir animaciones']],['sistema','reducido'].includes(movimiento)?movimiento:'sistema'),
  enviar('Aplicar accesibilidad'));
 return h('div',{class:'mimo-config-columna'},link('#apariencia','Modo claro/oscuro y fondo de Mimos'),
  h('h3',{},'Accesibilidad'),h('div',{class:'mimo-tipografia-muestra'},h('h3',{},'Así se ven los títulos'),h('p',{},'Texto de ejemplo: cuidamos cada huella.')),form,estado,
  nota('El tamaño del texto y las animaciones se ajustan en este navegador. No se sincronizan entre dispositivos.'));
}
function exportacion(){
 const estado=aviso(),uso=aviso();
 const espacio=h('button',{type:'button',class:'chip',onclick:async e=>{
  const b=e.currentTarget;b.disabled=true;uso.textContent='Consultando almacenamiento…';
  try{
   if(!navigator.storage?.estimate)throw Error('Este navegador no ofrece estimación de espacio.');
   const datos=await navigator.storage.estimate();
   if(!Number.isFinite(datos.usage))throw Error('No fue posible obtener el dato.');
   const mb=n=>(n/1048576).toLocaleString('es-AR',{maximumFractionDigits:1});
   uso.textContent='Este sitio ocupa aproximadamente '+mb(datos.usage)+' MB en este navegador'+(Number.isFinite(datos.quota)?' (cuota estimada: '+mb(datos.quota)+' MB)':'')+'. No incluye todo lo almacenado en Supabase.';
  }catch(err){uso.textContent='No se pudo consultar: '+err.message;}
  finally{b.disabled=false;}
 }},'Consultar espacio usado en este dispositivo');
 const boton=h('button',{type:'button',class:'btn',onclick:async e=>{
   if(!confirm('Esta copia incluirá datos personales y registros de salud de tus mascotas. Guardala en un lugar privado. ¿Descargar el archivo JSON?'))return;
   const usuario=cuentaActual(),b=e.currentTarget;
   if(!usuario?.id){estado.textContent='Iniciá sesión para exportar los datos.';return;}
   b.disabled=true;estado.textContent='Preparando copia de los datos…';
   try{
    const datos=await resultado(sb.from('mimo_cuenta_datos')
     .select('clave,contenido').eq('propietario',usuario.id).in('clave',['mimo_persona_v1','mimo_mascotas']));
    if(cuentaActual()?.id!==usuario.id)throw Error('La cuenta cambió durante la exportación.');
    const salida={
     formato:'mimos-exportacion-parcial-v1',
     fecha:new Date().toISOString(),
     alcance:'Datos personales y registros estructurados de mascotas en mimo_cuenta_datos. No incluye medios originales, publicaciones sociales, chats, eventos ni otros archivos.',
     registros:Object.fromEntries((datos||[]).map(x=>[x.clave,x.contenido])),
     preferenciasAvisosEnEsteDispositivo:leerPreferenciasAvisos(usuario.id)
    };
    const blob=new Blob([JSON.stringify(salida,null,2)],{type:'application/json;charset=utf-8'});
    const url=URL.createObjectURL(blob),a=document.createElement('a');
    a.href=url;a.download='mimos-datos-parciales-'+new Date().toISOString().slice(0,10)+'.json';
    document.body.append(a);a.click();a.remove();setTimeout(()=>URL.revokeObjectURL(url),30000);
    estado.textContent='Copia parcial generada. Verificá la descarga y guardá el archivo de forma privada.';
   }catch(err){estado.textContent='No se pudo generar la copia: '+err.message;}
   finally{b.disabled=false;}
 }},'Descargar mis datos personales y mascotas (JSON)');
 return h('div',{class:'mimo-config-columna'},
  nota('Exportación parcial y explícita: datos de tu perfil privado y registros estructurados de mascotas. No incluye las fotografías y videos originales, publicaciones, chats, eventos ni la totalidad de la información de Supabase.'),
  boton,estado,h('h3',{},'Espacio utilizado en este dispositivo'),espacio,uso,
  h('h3',{},'Eliminación de cuenta'),
  nota('La eliminación definitiva de cuenta y datos asociados todavía no está habilitada: requiere un proceso de servidor que borre de forma coordinada Auth, Storage, publicaciones, mensajes y referencias. No hacemos borrados parciales ni irreversibles desde esta pantalla.'),
  link('https://github.com/silviocampe12-hash/mimascota/blob/feature/perfiles-mascotas/docs/politica-de-privacidad.md','Consultar el borrador de privacidad'));
}
function ayudaAcerca(){
 const copiar=h('button',{type:'button',class:'chip',onclick:async e=>{
  const boton=e.currentTarget;
  try{
   await navigator.clipboard.writeText('MIMOS '+MIMOS_VERSION+' · '+MIMOS_FECHA+' · '+MIMOS_ESTADO+' · '+navigator.userAgent);
   boton.textContent='Información copiada';
  }catch{boton.textContent='No se pudo copiar';}
 }},'Copiar información técnica para reportar un error');
 return h('div',{class:'mimo-config-columna'},
  h('p',{},h('strong',{},'MIMOS '+MIMOS_VERSION)),
  nota('Fecha: '+MIMOS_FECHA+' · '+MIMOS_ESTADO),
  link('https://github.com/silviocampe12-hash/mimascota/blob/feature/perfiles-mascotas/CHANGELOG.md','Historial de versiones'),
  link('https://github.com/silviocampe12-hash/mimascota/blob/feature/perfiles-mascotas/docs/manual-de-uso.md','Manual de uso (referencia v28)'),
  link('https://github.com/silviocampe12-hash/mimascota/issues/new','Informar un error en GitHub (requiere cuenta)'),
  nota('No incluyas nombres, correos, contraseñas, ubicaciones privadas ni datos de mascotas en un reporte público.'),
  copiar,
  nota('La documentación legal está en revisión. El piloto no ofrece atención de emergencias ni asistencia profesional garantizada.'));
}

export function configuracionVista(){
 return h('section',{class:'mimo-pila apariencia-pagina mimo-config-pagina'},
  h('header',{class:'mimo-config-cabecera'},h('h1',{},'Configuración'),nota('Administrá tu cuenta, privacidad, avisos y preferencias desde un solo lugar.')),
  panel('Cuenta y seguridad','Datos personales, correo, contraseña y sesiones',cuentaSeguridad(),true),
  panel('Mis perfiles especiales','Solicitar y gestionar comercios y servicios profesionales',h('div',{class:'mimo-config-columna'},link('#mi-establecimiento','Administrar mis establecimientos y servicios'))),
  panel('Privacidad','Perfil social, mensajes, publicaciones y bloqueos',privacidad()),
  panel('Notificaciones','Elegí los avisos que ves mientras usás MIMOS',notificaciones()),
  panel('Apariencia y accesibilidad','Identidad naranja, modo oscuro, texto y movimiento',aparienciaAccesible()),
  panel('Mis datos','Copia parcial y estado de la eliminación de cuenta',exportacion()),
  panel('Ayuda y acerca de MIMOS','Manual, historial y versión de desarrollo',ayudaAcerca()));
}
