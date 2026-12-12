// MIMOS · Pantallas de búsqueda comunitaria: listados, mapa, alertas y moderación.
import {h} from './seguridad.js?v=15';
import {esAdmin} from './sesion.js?v=30.1.4-huellitas';
import {sb,resultado} from './supabase.js?v=11';
import * as api from './rescate-api.js?v=2';
import {crearFormularioRescate} from './rescate-formulario.js?v=30.1.4-huellitas';
import {fichaRescate,formularioAvistamiento} from './rescate-ficha.js?v=30.1.4-huellitas';
import {mapaAvistamientos,ordenarCronologia} from './rescate-mapa.js?v=1';
import {configurarPushRescate,estadoPushRescate} from './rescate-push.js?v=2';
const extra=(accion,datos={})=>resultado(sb.rpc('mimo_rescates_extra_v1',{accion,datos}));
const nota=t=>h('p',{class:'rescate-ayuda'},t);
const btn=(t,fn,primary=false)=>h('button',{type:'button',class:'rescate-boton'+(primary?' rescate-principal':''),onclick:fn},t);
const enlace=(t,path)=>h('a',{href:path,class:'rescate-enlace'},t);
const tarjeta=(...c)=>h('article',{class:'rescate-tarjeta'},...c);
const fila=(...c)=>h('div',{class:'rescate-fila'},...c);
const tiempo=x=>x?new Date(x).toLocaleString('es-AR',{dateStyle:'short',timeStyle:'short'}):'Fecha desconocida';
const estados={necesita_ayuda:'Necesita ayuda',ayuda_en_camino:'Ayuda en camino',a_salvo:'A salvo',cerrado:'Cerrado'};
const revision={sin_verificar:'Sin verificar',confirmado:'Revisado por el responsable',descartado:'Descartado'};
const texto=x=>String(x??'').trim();
const err=e=>h('p',{class:'rescate-error',role:'alert'},e.message||String(e));
const casoLink=id=>'#rescate/caso/'+id;
const mapLink='#rescate/mapa';
export function crearVistasRescate(){
 let activo=null,limpieza=()=>{},mapaLimpieza=()=>{},timer=null;
 const ir=hash=>{if(location.hash!==hash)location.hash=hash;else window.dispatchEvent(new Event('hashchange'));}; 
 function salirVista(){limpieza();limpieza=()=>{};mapaLimpieza();mapaLimpieza=()=>{};if(timer){clearInterval(timer);timer=null;}}
 const barra=()=>h('nav',{class:'rescate-barra','aria-label':'Búsquedas comunitarias'},enlace('Búsquedas','#perdidos'),
   enlace('Rescates','#ayuda'),enlace('Adopciones','#adopciones'),enlace('📍 Mapa de avistamientos',mapLink),enlace('Siguiendo','#rescate/seguimientos'),
   enlace('Avisos internos','#rescate/notificaciones'),esAdmin()?enlace('Moderación','#rescate/moderacion'):null);
 function vista(origen='ayuda'){
  salirVista();
  const root=h('section',{class:'rescate-pagina'});
  activo=root;
  const [padre,accion,id]=decodeURIComponent(location.hash.slice(1)).split('/');
  root.append(barra());
  let componente;
  if(padre==='rescate'&&accion==='crear'){
    const adopcion=id==='adopcion';const f=crearFormularioRescate(()=>ir(adopcion?'#adopciones':'#ayuda'),(caso,errores)=>{
      if(errores.length)alert('Aviso publicado, pero algunas fotos no pudieron cargarse. Se pueden reintentar más adelante.');
      ir(casoLink(caso.id));
    },{adopcion});
    componente=f.elemento;limpieza=f.limpiar;
  }else if(padre==='rescate'&&accion==='caso'&&id){
    const f=fichaRescate(id,ir);componente=f.elemento;limpieza=f.limpiar;
  }else if(padre==='rescate'&&accion==='avistar'&&id){componente=formularioAvistamiento(id,ir);limpieza=()=>componente?.limpiarPrevia?.();}
  else if(padre==='rescate'&&accion==='mapa')componente=mapa(root);
  else if(padre==='rescate'&&accion==='seguimientos')componente=seguimientos(root);
  else if(padre==='rescate'&&accion==='notificaciones')componente=notificaciones(root);
  else if(padre==='rescate'&&accion==='moderacion')componente=moderacion(root);
  else componente=listado(root,origen);
  root.append(componente);
  return root;
 }
 const vivo=root=>root===activo&&root.isConnected;
 function listado(root,origen){
  const perdidos=origen==='perdidos',adopcion=origen==='adopciones';
  const panel=h('section',{class:'rescate-stack'},h('header',{class:'rescate-cabecera'},
   h('h1',{},perdidos?'Perdidos y encontrados':adopcion?'Adopciones responsables':'Rescate y ayuda comunitaria'),
   nota(adopcion?'Avisos de animales a salvo que buscan hogar. Consultá al responsable: Mimos no verifica por sí solo la aptitud ni autoriza una adopción.':'Publicaciones entre cuentas reales de MIMOS. Los registros de demostración siguen separados.'),
   fila(btn(adopcion?'＋ Publicar búsqueda de hogar':'＋ Informar un animal',()=>ir(adopcion?'#rescate/crear/adopcion':'#rescate/crear'),true),enlace('Mapa de búsquedas',mapLink))),
   h('label',{class:'rescate-campo'},'Filtrar búsquedas',h('input',{name:'filtrar',type:'search',placeholder:'Animal, localidad o ayuda'})),
   h('div',{class:'rescate-lista'},nota('Consultando avisos…')),
   h('details',{class:'rescate-local'},h('summary',{},'Abrir mis avisos locales anteriores (de prueba)'),
     nota('No se publican ni migran automáticamente.'),
     enlace('Perdidos locales','#perdidos-local'),enlace('Ayuda local','#ayuda-local')));
  const buscar=panel.querySelector('input[name=filtrar]'),lista=panel.querySelector('.rescate-lista');
  let registros=[],offset=0,acabado=false,cargando=false;
  const pintar=()=>{
   const q=texto(buscar.value).toLocaleLowerCase('es');
   const items=registros.filter(x=>(!perdidos||['perdido','encontrado'].includes(x.tipo))&&(!adopcion||x.tipo==='rescate'&&x.necesidad==='Adopción responsable'&&x.estado!=='cerrado')&&
     [x.especie,x.necesidad,x.localidad_publica].join(' ').toLocaleLowerCase('es').includes(q));
   lista.replaceChildren(...(items.length?items.map(x=>tarjeta(
     fila(h('strong',{},x.especie),h('span',{class:'rescate-estado'},estados[x.estado]||x.estado)),
     nota(x.localidad_publica+' · '+(x.tipo==='perdido'?'Perdido':x.tipo==='encontrado'?'Encontrado':'Rescate')),
     x.zona_publica?nota((x.tipo==='perdido'?'Último lugar conocido: ':x.tipo==='encontrado'?'Lugar del hallazgo: ':'Zona: ')+x.zona_publica):null,
     h('p',{},x.necesidad),nota('Publicado '+tiempo(x.publicado_en)),enlace('Ver ficha y ayudar',casoLink(x.id))))
     :[nota('No hay casos con estos filtros.')]),
     !acabado?btn(cargando?'Cargando…':'Cargar más',()=>cargar()):null);
  };
  async function cargar(){
   if(cargando||acabado)return;cargando=true;try{
    const x=await api.listarCasos({desde:offset,limite:30});
    if(!vivo(root))return;
    registros.push(...x);offset+=x.length;acabado=x.length<30;
   }catch(e){if(vivo(root))lista.replaceChildren(err(e));return;}finally{cargando=false;}
   if(vivo(root))pintar();
  }
  buscar.addEventListener('input',pintar);Promise.resolve().then(cargar);return panel;
 }
 function mapa(root){
  const p=h('section',{class:'rescate-stack'},
    h('header',{class:'rescate-cabecera'},h('h1',{},'Mapa comunitario de avistamientos'),
     nota('Los marcadores muestran centros de localidades, no posiciones del animal ni direcciones privadas. Nunca se dibujan rutas.')),
    h('div',{class:'rescate-filtros'},
     h('label',{},'Revisión',h('select',{name:'revision'},[['todas','Todos'],['sin_verificar','Sin verificar'],['confirmado','Revisados']].map(([v,t])=>h('option',{value:v},t)))),
     h('label',{},'Foto',h('select',{name:'foto'},[['todas','Cualquier foto'],['si','Con foto pública'],['no','Sin foto pública']].map(([v,t])=>h('option',{value:v},t)))),
     h('label',{},'Fecha desde',h('input',{name:'fecha',type:'date'}))),
    h('div',{class:'rescate-mapa',role:'region','aria-label':'Mapa comunitario orientativo'}),
    h('h2',{},'Cronología histórica'),h('div',{class:'rescate-lista'},nota('Consultando avistamientos…')));
  const filtro=p.querySelector('.rescate-filtros'),lista=p.querySelector('.rescate-lista'),mapel=p.querySelector('.rescate-mapa');
  let puntos=[],offset=0,cargando=false,terminado=false;
  const dibujar=()=>{
   const rev=filtro.querySelector('select[name=revision]').value,
    foto=filtro.querySelector('select[name=foto]').value,
    date=filtro.querySelector('input[name=fecha]').value;
   const observados=ordenarCronologia(puntos.filter(x=>(rev==='todas'||x.revision===rev)&&
    (foto==='todas'||(foto==='si'?x.tiene_foto:!x.tiene_foto))&&(!date||x.observado_en.slice(0,10)>=date)));
   lista.replaceChildren(...(observados.length?observados.map((x,i)=>tarjeta(
      h('h3',{},'Punto '+(i+1)+' · '+x.especie),
      h('strong',{class:'rescate-revision'},revision[x.revision]||x.revision),
      nota(x.localidad_publica+' · Precisión textual u orientativa'),
      nota('Observado: '+tiempo(x.observado_en)),
      nota('Informado: '+tiempo(x.informado_en)),
      x.notas?nota(x.notas):null,nota(x.tiene_foto?'Con fotografía pública revisada':'Sin foto pública'),
      enlace('Abrir caso',casoLink(x.caso_id)))):[nota('Sin avistamientos con esos filtros.')]),
     !terminado?btn('Cargar más reportes',()=>cargar()):null);
   mapaLimpieza();mapel.replaceChildren();mapaLimpieza=mapaAvistamientos(mapel,observados,id=>ir(casoLink(id)));
  };
  async function cargar(){
   if(cargando||terminado)return;cargando=true;
   try{const x=await extra('mapa',{desde:offset,limite:50});if(!vivo(root))return;
    puntos.push(...x);offset+=x.length;terminado=x.length<50;dibujar();
   }catch(e){if(vivo(root))lista.replaceChildren(err(e));}finally{cargando=false;}
  }
  filtro.querySelectorAll('select,input').forEach(x=>x.addEventListener('change',dibujar));
  Promise.resolve().then(cargar);return p;
 }
 function seguimientos(root){
  const p=h('section',{class:'rescate-stack'},h('h1',{},'Búsquedas que sigo'),
    nota('Podés controlar cada búsqueda y desactivar avisos sin dejar de participar.'),
    h('div',{class:'rescate-lista'},nota('Cargando búsquedas e invitaciones…')));
  const lista=p.querySelector('.rescate-lista');
  const cargar=async()=>{
   try{
    const [invitaciones,seguidas]=await Promise.all([extra('mis_invitaciones'),extra('mis_seguimientos')]);
    if(!vivo(root))return;
    lista.replaceChildren(h('h2',{},'Invitaciones para colaborar'),
      ...(invitaciones.length?invitaciones.map(x=>tarjeta(h('h3',{},x.especie+' · '+x.localidad_publica),
       nota('Permisos ofrecidos: '+x.alcances.join(', ')),
       fila(btn('Aceptar',async()=>{await api.responderColaboracion(x.caso_id,'aceptar');cargar();},true),
        btn('Rechazar',async()=>{await api.responderColaboracion(x.caso_id,'rechazar');cargar();}),
        enlace('Ver caso',casoLink(x.caso_id))))):[nota('No tenés invitaciones pendientes.')]),
      h('h2',{},'Seguimientos'),
      ...(seguidas.length?seguidas.map(x=>tarjeta(
       h('h3',{},x.especie+' · '+x.localidad_publica),
       nota(estados[x.estado]||x.estado),
       h('label',{class:'rescate-checkbox'},h('input',{type:'checkbox',checked:x.notificacion_interna,
        onchange:async e=>{try{await api.preferenciasBusqueda(x.caso_id,{internas:e.target.checked});}catch(err){alert(err.message);e.target.checked=!e.target.checked;}}}),
        'Recibir avisos internos'),
       h('label',{class:'rescate-checkbox'},h('input',{type:'checkbox',checked:x.push_autorizado,
        onchange:async e=>{const val=e.target.checked;try{
         if(val)await configurarPushRescate();
         await api.preferenciasBusqueda(x.caso_id,{push:val});
        }catch(err){alert(err.message);e.target.checked=!val;}}}),
        'Avisos push (si el dispositivo lo permite)'),
       fila(enlace('Ver caso',casoLink(x.caso_id)),btn('Dejar de seguir',async()=>{
        await api.dejarSeguirBusqueda(x.caso_id);cargar();
       })))):[nota('No seguís ninguna búsqueda todavía.')]));
   }catch(e){if(vivo(root))lista.replaceChildren(err(e));}
  };
  Promise.resolve().then(cargar);return p;
 }
 function notificaciones(root){
  const p=h('section',{class:'rescate-stack'},h('h1',{},'Notificaciones internas'),
    h('div',{class:'rescate-lista'},nota('Consultando notificaciones…')));
  const lista=p.querySelector('.rescate-lista');
  async function cargar(){
    try{const datos=await api.misNotificacionesRescates();if(!vivo(root))return;
      lista.replaceChildren(...(datos.length?datos.map(x=>tarjeta(
       h('h3',{},x.tipo==='avistamiento'?'Nuevo avistamiento sin verificar':x.tipo==='colaboracion'?'Invitación a colaborar':'Novedades'),
       nota(x.contenido),nota(tiempo(x.creado_en)),fila(
         !x.leido_en?btn('Marcar leído',async()=>{await api.marcarNotificacionRescate(x.id);cargar();}):nota('Leído'),
         enlace('Abrir caso',casoLink(x.caso_id))))):[nota('Todavía no tenés avisos internos.')]));
    }catch(e){if(vivo(root))lista.replaceChildren(err(e));}
  }
  Promise.resolve().then(cargar);
  timer=setInterval(()=>{if(vivo(root))cargar();},45000);
  return p;
 }
 function moderacion(root){
  const p=h('section',{class:'rescate-stack'},h('h1',{},'Moderación de rescates'),
    h('div',{class:'rescate-lista'},nota('Cargando denuncias y casos ocultos…')));
  const lista=p.querySelector('.rescate-lista');
  if(!esAdmin()){lista.replaceChildren(nota('Solo Administración puede revisar denuncias.'));return p;}
  async function cargar(){
   try{
    const [denuncias,ocultos]=await Promise.all([
      extra('denuncias_moderacion'),extra('casos_ocultos')
    ]);
    if(!vivo(root))return;
    lista.replaceChildren(
      h('h2',{},'Denuncias pendientes'),
      ...(denuncias.length?denuncias.map(x=>tarjeta(
       h('h3',{},x.especie+' · '+x.localidad_publica),
       nota('Motivo: '+x.motivo+' · '+tiempo(x.creado_en)),
       x.detalle?nota(x.detalle):null,
       fila(enlace('Ver caso',casoLink(x.caso_id)),
        btn('Ocultar caso',async()=>{
          const motivo=prompt('Motivo de ocultación (quedará auditado):');
          if(!motivo)return;
          try{
            await api.moderarOcultarRescate(x.caso_id,motivo);
            await extra('resolver_denuncia',{denuncia_id:x.id,decision:'revisada'});
            cargar();
          }catch(e){alert(e.message);}
        }),
        btn('Revisada',async()=>{
          try{await extra('resolver_denuncia',{denuncia_id:x.id,decision:'revisada'});cargar();}
          catch(e){alert(e.message);}
        }),
        btn('Descartar denuncia',async()=>{
          try{await extra('resolver_denuncia',{denuncia_id:x.id,decision:'descartada'});cargar();}
          catch(e){alert(e.message);}
        }))
      )):[nota('Sin denuncias pendientes.')]),
      h('h2',{},'Casos ocultos'),
      ...(ocultos.length?ocultos.map(x=>tarjeta(
       h('h3',{},x.especie+' · '+x.localidad_publica),
       nota('Ocultado / modificado: '+tiempo(x.actualizado_en)),
       btn('Restaurar caso',async()=>{
        const motivo=prompt('Motivo de restauración (queda auditado):');
        if(!motivo)return;
        try{await extra('restaurar_caso',{caso_id:x.id,motivo});cargar();}
        catch(e){alert(e.message);}
       })
      )):[nota('No hay casos ocultos.')])
    );
   }catch(e){if(vivo(root))lista.replaceChildren(err(e));}
  }
  Promise.resolve().then(cargar);return p;
 }
 return {vista,limpiar:salirVista};
}
