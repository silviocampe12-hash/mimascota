// Rescates MIMOS: alta guiada y revisión antes de publicar.
import {h} from './seguridad.js?v=15';
import {cuentaActual} from './sesion.js?v=30.1.4-huellitas';
import {mascotasReales} from './usuario.js?v=80';
import {crearCaso,subirFotoRescate} from './rescate-api.js?v=2';
const situaciones=[['peligro','Está herido o en peligro'],['perdido_abandonado','Parece perdido o abandonado'],['a_salvo_necesita_ayuda','Está a salvo, pero necesita ayuda'],['no_se','No lo sé']];
const custodias=[['en_el_lugar','Sigue en el lugar'],['conmigo','Está conmigo'],['con_tercero','Está con otra persona'],['desconocida','No sé dónde está']];
const especies=['Perro','Gato','Ave','Conejo','Tortuga','Serpiente','Animal silvestre','No identificado','Otro'];
const necesidades=['Atención veterinaria','Traslado','Resguardo temporal','Agua y alimento','Ayuda para buscar','Encontrar a su familia','Adopción responsable','Otra ayuda'];
const base=()=>({tipo:'rescate',situacion:'',custodia:'',localidad:'',zona:'',zonaDesconocida:false,ubicacion_privada:'',especie:'',otro:'',metodo:'foto',tamano:'',color:'',pelaje:'',sexo:'',edad:'',senas:'',necesidad:'',otraAyuda:'',apodo:'',mascotaId:'',consentimiento:false,autorizaFotos:false});
const texto=x=>String(x??'').trim();
const etiqueta=(t,x,on,opts={})=>h('label',{class:'rescate-campo'},h('span',{},t),opts.area?
 h('textarea',{rows:opts.rows||3,maxlength:opts.max||800,placeholder:opts.placeholder||'',oninput:e=>on(e.target.value)},x||''):
 opts.opciones?h('select',{onchange:e=>on(e.target.value)},opts.opciones.map(([v,n])=>h('option',{value:v,selected:x===v},n))):
 h('input',{value:x||'',type:opts.type||'text',maxlength:opts.max||180,placeholder:opts.placeholder||'',oninput:e=>on(e.target.value)}));
const conjunto=(options,value,on)=>h('div',{class:'rescate-opciones'},...options.map(([v,label])=>h('button',{type:'button',class:'rescate-opcion','aria-pressed':String(value===v),onclick:()=>on(v)},label)));
const boton=(label,fn,primary=false)=>h('button',{type:'button',class:'rescate-boton'+(primary?' rescate-principal':''),onclick:fn},label);
const nota=x=>h('p',{class:'rescate-ayuda'},x);
const key=(adopcion=false)=> 'mimos_rescates_borrador_'+(cuentaActual()?.id||'sin-cuenta')+(adopcion?'_adopcion':'');
const rescatar=(adopcion=false)=>{try{const a=JSON.parse(sessionStorage.getItem(key(adopcion))||'null');if(a&&Date.now()-a.time<86400000)return {...base(),...a.data,consentimiento:false};}catch{}return adopcion?{...base(),necesidad:'Adopción responsable',situacion:'a_salvo_necesita_ayuda',custodia:'conmigo'}:base();};
const conservar=(data,adopcion=false)=>{try{sessionStorage.setItem(key(adopcion),JSON.stringify({time:Date.now(),data:{...data,consentimiento:false}}))}catch{}};
export function crearFormularioRescate(onVolver,onGuardado,{adopcion=false}={}){
 let paso=0,d=rescatar(adopcion),archivos=[],ocupado=false,error='',actual=null;
 const root=h('section',{class:'rescate-formulario'});
 const fotos=[];
 const liberar=()=>{for(const url of fotos)URL.revokeObjectURL(url);fotos.length=0;};
 const set=(k,v)=>{d[k]=v;conservar(d,adopcion);};
 const seguir=()=>{if(!d.localidad||d.localidad.trim().length<2)throw Error('Indicá la localidad o elegí ubicación desconocida.');
  if(!texto(d.especie==='Otro'?d.otro:d.especie))throw Error('Identificá el animal como puedas.');
  if(!texto(d.necesidad==='Otra ayuda'?d.otraAyuda:d.necesidad))throw Error('Indicá qué ayuda necesita.');
 };
 function archivo(){
  const div=h('div',{class:'rescate-fotos'});
  const pintar=()=>{liberar();div.replaceChildren(
   h('label',{class:'rescate-archivo'},'Añadir fotos desde galería o cámara',
    h('input',{type:'file',multiple:true,accept:'image/jpeg,image/png,image/webp,image/avif',onchange:e=>{
      error='';
      for(const f of e.target.files||[]){
       if(archivos.length>=5)break;
       if(f.size>12*1024*1024||!['image/jpeg','image/png','image/webp','image/avif'].includes(f.type)){
         error='Elegí JPG, PNG, WebP o AVIF de hasta 12 MB.';continue;
       }
       archivos.push(f);
      }
      pintar();
    }})),nota('Hasta cinco fotos. Ninguna es obligatoria. No te pongas en peligro por conseguirlas.'));
   archivos.forEach((f,i)=>{
    const url=URL.createObjectURL(f);fotos.push(url);
    div.append(h('div',{class:'rescate-foto-item'},h('img',{src:url,alt:'Vista previa de foto '+(i+1)}),
     h('span',{},f.name),boton('Quitar',()=>{archivos.splice(i,1);pintar();})));
   });
   if(error)div.append(h('p',{role:'alert',class:'rescate-error'},error));
  };pintar();return div;
 }
 function fotosRevision(){
  if(d.metodo!=='foto'||!archivos.length)return nota('No se adjuntaron fotografías. Podés publicar igualmente.');
  const panel=h('div',{class:'rescate-fotos'});
  panel.append(nota('Fotografías seleccionadas. Solo podrán hacerse públicas con autorización y revisión humana.'));
  for(const [i,f] of archivos.entries()){
    const url=URL.createObjectURL(f);fotos.push(url);
    panel.append(h('div',{class:'rescate-foto-item'},
      h('img',{src:url,alt:'Fotografía seleccionada '+(i+1)}),
      h('span',{},f.name)));
  }
  return panel;
 }
 function validar(){
  if(paso===0&&(!d.situacion||!d.custodia))throw Error('Seleccioná qué sucede y dónde está ahora el animal.');
  if(paso===1){
   if(!texto(d.localidad))throw Error('Indicá la localidad o elegí que la desconocés.');
   if(d.tipo==='perdido'&&!texto(d.zona)&&!d.zonaDesconocida)
    throw Error('Indicá la zona donde se perdió o fue visto por última vez, o marcá que no la conocés.');
  }
  if(paso===2&&!texto(d.especie==='Otro'?d.otro:d.especie))throw Error('Indicá qué animal observaste.');
  if(paso===3&&!texto(d.necesidad==='Otra ayuda'?d.otraAyuda:d.necesidad))throw Error('Elegí la ayuda principal.');
  if(paso===4){seguir();if(d.necesidad==='Adopción responsable'&&(d.tipo!=='rescate'||d.situacion!=='a_salvo_necesita_ayuda'||d.custodia!=='conmigo'))throw Error('Para buscar un hogar, el animal debe estar a salvo y bajo tu cuidado autorizado. Si está perdido, buscá primero a su familia.');if(adopcion&&d.necesidad!=='Adopción responsable')throw Error('Seleccioná Adopción responsable o abrí un aviso de rescate común.');if(!d.consentimiento)throw Error('Revisá y autorizá la información pública.');}
 }
 function dibujar(){
  liberar(); // Cerrar las URL de vistas previas anteriores.
  const titulos=['¿Qué está pasando?','¿Dónde está?','Conozcamos al animal','¿Qué necesita?','Revisá el aviso'];
  const cambio=(k,v,r=false)=>{set(k,v);if(r)dibujar();};
  const misMascotas=mascotasReales();
  let body;
  if(paso===0)body=h('div',{class:'rescate-stack'},
   nota('Podés avisar aunque no tengas al animal bajo tu cuidado.'),
   h('h3',{},'Tipo de caso'),conjunto([['rescate','Necesita ayuda'],['perdido','Animal perdido'],['encontrado','Animal encontrado']],d.tipo,v=>cambio('tipo',v,true)),
   h('h3',{},'¿Qué observaste?'),conjunto(situaciones,d.situacion,v=>cambio('situacion',v,true)),
   h('h3',{},'¿Dónde está ahora?'),conjunto(custodias,d.custodia,v=>cambio('custodia',v,true)),
   d.situacion==='peligro'?h('p',{class:'rescate-advertencia'},'Si hay peligro inmediato, no te acerques ni te pongas en riesgo. Buscá asistencia profesional o de las autoridades. MIMOS no es un servicio de emergencias.'):null);
  else if(paso===1)body=h('div',{class:'rescate-stack'},
   nota('No necesitás activar el GPS. La referencia exacta se mantiene privada.'),
   h('label',{class:'rescate-checkbox'},h('input',{type:'checkbox',checked:d.localidad==='Ubicación desconocida',
      onchange:e=>{set('localidad',e.target.checked?'Ubicación desconocida':'');dibujar();}}),'No conozco la localidad'),
   d.localidad==='Ubicación desconocida'?null:etiqueta('Localidad o ciudad',d.localidad,v=>cambio('localidad',v),{max:120,placeholder:'Ej.: Marcos Juárez'}),
   etiqueta(d.tipo==='perdido'?'¿Dónde se perdió o fue visto por última vez?':d.tipo==='encontrado'?'¿Dónde lo encontraste?':'Zona donde está o fue visto el animal',d.zona,
     v=>{cambio('zona',v);if(texto(v))set('zonaDesconocida',false);},
     {max:160,placeholder:'Barrio, plaza, parque o cruce de calles (sin domicilios privados)'}),
   d.tipo==='perdido'?h('label',{class:'rescate-checkbox'},
     h('input',{type:'checkbox',checked:d.zonaDesconocida===true,onchange:e=>{set('zonaDesconocida',e.target.checked);dibujar();}}),
     'No sé dónde se perdió o fue visto por última vez'):null,
   etiqueta('Referencia exacta para coordinación privada (opcional)',d.ubicacion_privada,v=>cambio('ubicacion_privada',v),{area:true,max:800}),
   nota('No se publicarán domicilios ni coordenadas precisas.'));
  else if(paso===2)body=h('div',{class:'rescate-stack'},
   misMascotas.length?etiqueta('¿Es una mascota de tu cuenta MIMOS? (opcional)',d.mascotaId,
      v=>cambio('mascotaId',v),{opciones:[['','No vincular mascota'],...misMascotas.map(x=>[x.id,(x.nombre||'Mascota')+' · '+(x.especie||'Animal')])]}):null,
   etiqueta('¿Qué animal es?',d.especie,v=>cambio('especie',v,true),{opciones:[['','Elegí una opción'],...especies.map(x=>[x,x])]}),
   d.especie==='Otro'?etiqueta('¿Qué animal?',d.otro,v=>cambio('otro',v),{max:90}):null,
   h('h3',{},'Elegí la opción más rápida'),conjunto([['foto','Fotografías'],['manual','Describir al animal']],d.metodo,v=>cambio('metodo',v,true)),
   d.metodo==='foto'?h('div',{class:'rescate-stack'},archivo(),
     h('label',{class:'rescate-checkbox'},
       h('input',{type:'checkbox',checked:d.autorizaFotos,onchange:e=>set('autorizaFotos',e.target.checked)}),
       'Autorizo que mis fotografías puedan publicarse una vez saneadas y revisadas por el responsable.'),
     nota('Aunque autorices, ninguna foto se publica automáticamente.')):h('div',{class:'rescate-grid'},
    ...[['tamano','Tamaño'],['color','Color'],['pelaje','Pelaje'],['sexo','Sexo aparente'],['edad','Edad aproximada']].map(([k,t])=>
       etiqueta(t+' (opcional)',d[k],v=>cambio(k,v),{max:100})),
    etiqueta('Señas particulares (opcional)',d.senas,v=>cambio('senas',v),{area:true,max:700})));
  else if(paso===3)body=h('div',{class:'rescate-stack'},
   etiqueta('Ayuda principal',d.necesidad,v=>cambio('necesidad',v,true),{opciones:[['','Elegí la ayuda principal'],...necesidades.map(x=>[x,x])]}),
   d.necesidad==='Otra ayuda'?etiqueta('Describí qué se necesita',d.otraAyuda,v=>cambio('otraAyuda',v),{max:160}):null,
   etiqueta('Nombre o apodo público (opcional)',d.apodo,v=>cambio('apodo',v),{max:80}),
   nota('El contacto es por mensajes privados MIMOS. Tu número y correo no se muestran.'),
   d.situacion==='peligro'?h('p',{class:'rescate-advertencia'},'Si hay peligro inmediato, pedí ayuda presencial profesional o de autoridades. MIMOS no despacha emergencias.'):null);
  else body=h('div',{class:'rescate-stack'},
   h('article',{class:'rescate-tarjeta'},h('h2',{},d.especie==='Otro'?d.otro:d.especie),
    h('p',{},d.localidad+' · '+d.necesidad),nota('Situación: '+situaciones.find(x=>x[0]===d.situacion)?.[1]),
    nota('Custodia: '+custodias.find(x=>x[0]===d.custodia)?.[1]),
    nota('Contacto: mensajes privados de MIMOS · Teléfono y correo no se publican'),
    d.tipo==='perdido'?nota('Último lugar conocido: '+(d.zona||'Desconocido')):
     d.zona?nota((d.tipo==='encontrado'?'Lugar del hallazgo: ':'Zona aproximada: ')+d.zona):null,
    d.apodo?nota('Nombre público elegido: '+d.apodo):null,
    d.metodo==='foto'?fotosRevision():nota(Object.values({tamano:d.tamano,color:d.color,pelaje:d.pelaje,sexo:d.sexo,edad:d.edad,senas:d.senas}).filter(Boolean).join(' · ')||'Sin descripción adicional'),
    d.metodo==='foto'&&archivos.length?nota(d.autorizaFotos?'Se autorizó revisión y eventual publicación de las fotografías.':'Las fotografías quedarán privadas; no se autorizó su publicación.'):null),
   h('label',{class:'rescate-checkbox'},h('input',{type:'checkbox',checked:d.consentimiento,
     onchange:e=>set('consentimiento',e.target.checked)}),d.necesidad==='Adopción responsable'?'Confirmo que tengo autorización para buscarle un hogar, que no estoy publicando un animal perdido y que autorizo la información visible.':'Confirmo que informo de buena fe y autorizo publicar solo la información visible.'),
   nota('Revisá que no hayas escrito nombres, domicilios o datos de terceros en los campos públicos.'));
  const acciones=h('div',{class:'rescate-acciones'},
   boton(paso===0?'Cancelar':'Anterior',()=>{error='';if(paso){paso--;dibujar();}else onVolver();}),
   boton(paso===4?(ocupado?'Guardando…':'Publicar aviso'):'Continuar',async()=>{
    if(ocupado)return;
    try{validar();error='';if(paso<4){paso++;dibujar();return;}
     ocupado=true;dibujar();
     const animal=d.especie==='Otro'?d.otro:d.especie;
     const need=d.necesidad==='Otra ayuda'?d.otraAyuda:d.necesidad;
     const desc=d.metodo==='manual'?{tamano:d.tamano,color:d.color,pelaje:d.pelaje,sexo:d.sexo,edad:d.edad,senas:d.senas}:{};
     const caso=await crearCaso({tipo:d.tipo,situacion:d.situacion,custodia:d.custodia,
      especie:animal,necesidad:need,descripcion:desc,localidad:d.localidad,
      zona:d.zona,ubicacion_privada:d.ubicacion_privada,apodo:d.apodo,mascota_id:d.mascotaId||null,confirmar_publicacion:true});
     const errores=[];
     for(const file of d.metodo==='foto'?archivos:[]){
      try{await subirFotoRescate(caso.id,file,{autoriza_publicacion:d.autorizaFotos===true})}
      catch(e){errores.push(e.message);}
     }
     sessionStorage.removeItem(key(adopcion));liberar();archivos=[];
     onGuardado(caso,errores);
    }catch(e){error=e.message;ocupado=false;dibujar();}
   },true));
  root.replaceChildren(h('p',{class:'rescate-paso'},'Paso '+(paso+1)+' de 5'),
   h('progress',{value:paso+1,max:5,'aria-label':'Progreso del aviso'}),
   h('h1',{},titulos[paso]),body,error?h('p',{role:'alert',class:'rescate-error'},error):null,acciones);
 }
 dibujar();
 return {elemento:root,limpiar:liberar};
}
