// Registro inicial guiado: usa el modelo, el almacenamiento privado y el perfil existentes.
// Las ilustraciones de prueba son decorativas; no cambian los datos ni la foto de la mascota.
import {h} from './seguridad.js?v=15';
import {fechaLocal,huella} from './mascotas.js?v=80';

export const ESPECIES_MIMOS=[
  'Perro','Gato','Tortuga','Serpiente','Tarántula','Conejo','Ave','Pez',
  'Hámster','Cobayo','Hurón','Caballo','Vaca','Paloma','Erizo','Iguana',
  'Gecko','Ratón','Rata','Chinchilla','Pájaro','Loro','Canario','Otro'
];
const NOMBRES_CONOCIDOS=new Set(ESPECIES_MIMOS.map(s=>s.toLocaleLowerCase('es')));
const TIPOS_IMAGEN=new Set(['image/jpeg','image/png','image/webp','image/gif','image/avif']);
const MAX_FOTO=12*1024*1024;
const ANIMALES_PRUEBA=['perro','gato','conejo','hamster','guacamayo'];
const NOMBRES_PRUEBA={perro:'Perro',gato:'Gato',conejo:'Conejo',hamster:'Hámster',guacamayo:'Guacamayo'};
const MODELOS_PRUEBA=[
 {carpeta:'animales-op1',parte:'cabeza',etiqueta:'Biblioteca 1 · Cabeza'},
 {carpeta:'animales-op1',parte:'cuerpo',etiqueta:'Biblioteca 1 · Cuerpo'},
 {carpeta:'animales-mimos',parte:'cabeza',etiqueta:'Biblioteca 2 · Cabeza'},
 {carpeta:'animales-mimos',parte:'cuerpo',etiqueta:'Biblioteca 2 · Cuerpo'}
];
// El azar se utiliza exclusivamente al iniciar una visita, nunca al pulsar Cambiar estilo.
export function elegirIlustracionRegistro(azar=Math.random){
 return {animal:ANIMALES_PRUEBA[Math.floor(azar()*ANIMALES_PRUEBA.length)],modelo:Math.floor(azar()*MODELOS_PRUEBA.length)};
}
export function avanzarIlustracionRegistro(actual){
 return {...actual,modelo:(actual.modelo+1)%MODELOS_PRUEBA.length};
}
export function imagenIlustracionRegistro({animal,modelo}){
 const m=MODELOS_PRUEBA[modelo];
 return {src:'./Im%C3%A1genes/'+m.carpeta+'/'+animal+'-'+m.parte+'.webp',
   nombre:NOMBRES_PRUEBA[animal],etiqueta:m.etiqueta};
}
const texto=(s,n)=>String(s??'').trim().slice(0,n);
const opciones=(nombre,items,valor)=>h('select',{name:nombre,id:'registro-'+nombre},items.map(([key,label])=>h('option',{value:key,selected:key===valor},label)));
const btn=(label,accion,clase='registro-btn registro-btn-secundario')=>h('button',{type:'button',class:clase,onclick:accion},label);
const campo=(etiqueta,elemento,ayuda)=>h('label',{class:'registro-campo'},h('span',{class:'registro-etiqueta'},etiqueta),elemento,ayuda?h('small',{class:'registro-ayuda'},ayuda):null);
const nota=mensaje=>h('p',{class:'registro-nota'},mensaje);
export function fechaNacimientoValida(valor,hoy=fechaLocal()){
 if(!/^\d{4}-\d{2}-\d{2}$/.test(valor))return false;
 const [y,m,d]=valor.split('-').map(Number);
 const real=new Date(Date.UTC(y,m-1,d));
 return real.getUTCFullYear()===y&&real.getUTCMonth()+1===m&&real.getUTCDate()===d&&valor<=hoy&&y>=1800;
}
export function edadAproximadaValida(valor,unidad){
 const max={semanas:10400,meses:2400,'años':200}[unidad];
 return !!max&&/^\d+$/.test(String(valor))&&Number(valor)>=1&&Number(valor)<=max;
}
export function edadCalculada(fecha,hoy=fechaLocal()){
 if(!fechaNacimientoValida(fecha,hoy))return '';
 const [a,m,d]=fecha.split('-').map(Number),[ya,ma,da]=hoy.split('-').map(Number);
 const dias=Math.max(0,Math.floor((Date.UTC(ya,ma-1,da)-Date.UTC(a,m-1,d))/86400000));
 if(dias<14)return `${dias} ${dias===1?'día':'días'}`;
 if(dias<60){const semanas=Math.floor(dias/7);return `${semanas} ${semanas===1?'semana':'semanas'}`;}
 const meses=Math.max(0,(ya-a)*12+ma-m-(da<d?1:0));
 if(meses<12)return `${Math.max(1,meses)} ${meses===1?'mes':'meses'}`;
 const anios=Math.floor(meses/12);
 return `${anios} ${anios===1?'año':'años'}`;
}
export function especieEspecifica(especie){
 const s=texto(especie,60).toLocaleLowerCase('es');
 // Una identificación personalizada de varias palabras ya aporta especie/variedad.
 return !NOMBRES_CONOCIDOS.has(s)&&s.split(/\s+/).filter(Boolean).length>=2;
}
export function crearRegistroMascota({guardar,cancelar,abrirPerfil}){
 const estado={nombre:'',especie:'',otro:'',foto:null,edadModo:'desconocida',nacimiento:'',
   edadValor:'',edadUnidad:'años',sexo:'',razaModo:'',razaTexto:'',guardando:false,guardada:null};
 let pantalla='inicio',desdeActa=false,fotoURL=null,error='';
 let ilustracion=elegirIlustracionRegistro();
 const raiz=h('section',{class:'registro-mascota','aria-label':'Registro guiado de una mascota'});
 const pasos=['inicio','edad','sexo','variedad','acta'];
 function limpiarFoto(){if(fotoURL){URL.revokeObjectURL(fotoURL);fotoURL=null;}}
 function terminar(){limpiarFoto();}
 function especieFinal(){return texto(estado.especie.toLocaleLowerCase('es')==='otro'?estado.otro:estado.especie,60);}
 function necesitaVariedad(){return !especieEspecifica(especieFinal());}
 function etiquetaVariedad(){
  const tipo=especieFinal().toLocaleLowerCase('es');
  if(['tortuga','serpiente','tarántula','iguana','gecko','pez','ave','loro','canario','paloma'].includes(tipo))return '¿Conocés la especie o variedad más específica?';
  if(['perro','gato','conejo','caballo','vaca','hámster','cobayo','hurón'].includes(tipo))return '¿Sabés qué raza es?';
  return '¿Sabés qué raza o variedad es?';
 }
 function razaOpciones(){
  const tipo=especieFinal().toLocaleLowerCase('es');
  const tabla={
    perro:['Labrador','Caniche','Golden retriever','Pastor alemán','Bulldog francés'],
    gato:['Siamés','Persa','Maine Coon','Europeo de pelo corto'],
    tortuga:['Trachemys scripta','Testudo hermanni'],
    serpiente:['Python regius','Pantherophis guttatus'],
    'tarántula':['Grammostola rosea','Brachypelma hamorii']
  };
  return tabla[tipo]||[];
 }
 function variedadFinal(){
  if(estado.razaModo==='manual')return texto(estado.razaTexto,80);
  if(estado.razaModo==='mestizo')return 'Mestizo / sin raza definida';
  if(estado.razaModo.startsWith('sugerencia:'))return estado.razaModo.slice(11);
  return '';
 }
 function datos(){
  const nacimiento=estado.edadModo==='fecha'?estado.nacimiento:'';
  const aprox=estado.edadModo==='aproximada'?Number(estado.edadValor):'';
  return {nombre:texto(estado.nombre,40),especie:especieFinal(),sexo:estado.sexo==='Macho'||estado.sexo==='Hembra'?estado.sexo:'',
    raza:necesitaVariedad()?variedadFinal():'',nacimiento,edadAproximada:aprox,
    edadAproximadaUnidad:aprox!==''?estado.edadUnidad:'años',
    edadAproximadaEsEstimada:aprox!=='',edadOrigen:estado.edadModo,
    // Los campos clínicos siguen siendo responsabilidad del perfil, no de este registro.
  };
 }
 function validarInicio(){
  const nombre=texto(estado.nombre,40),especie=especieFinal();
  if(!nombre)throw Error('Contanos cómo se llama tu mascota.');
  if(!especie)throw Error('Elegí qué animal es o escribí su especie.');
  if(especie.length<2)throw Error('Escribí una especie reconocible.');
  if(estado.foto&&(!TIPOS_IMAGEN.has(estado.foto.type)||estado.foto.size>MAX_FOTO))
    throw Error('Elegí una foto JPG, PNG, WebP, GIF o AVIF de hasta 12 MB.');
 }
 function validarEdad(){
  if(estado.edadModo==='fecha'&&!fechaNacimientoValida(estado.nacimiento))
    throw Error('Elegí una fecha de nacimiento válida que no sea futura.');
  if(estado.edadModo==='aproximada'&&!edadAproximadaValida(estado.edadValor,estado.edadUnidad))
    throw Error('Ingresá una edad aproximada válida en la unidad seleccionada.');
 }
 function moverse(destino,edicion=false){
  error='';
  desdeActa=edicion;
  pantalla=destino==='variedad'&&!necesitaVariedad()?'acta':destino;
  pintar();
  raiz.querySelector('h1, h2, input:not([hidden]), button')?.focus({preventScroll:true});
  raiz.scrollIntoView?.({block:'start',behavior:'auto'});
 }
 function siguiente(){
  try{
   error='';
   if(pantalla==='inicio')validarInicio();
   if(pantalla==='edad')validarEdad();
   if(desdeActa){moverse('acta');return;}
   if(pantalla==='inicio')moverse('edad');
   else if(pantalla==='edad')moverse('sexo');
   else if(pantalla==='sexo')moverse(necesitaVariedad()?'variedad':'acta');
   else if(pantalla==='variedad')moverse('acta');
  }catch(e){error=e.message;pintar();}
 }
 function anterior(){
  if(desdeActa){moverse('acta');return;}
  if(pantalla==='edad')moverse('inicio');
  else if(pantalla==='sexo')moverse('edad');
  else if(pantalla==='variedad')moverse('sexo');
  else if(pantalla==='acta')moverse(necesitaVariedad()?'variedad':'sexo');
  else cancelarRegistro();
 }
 function cancelarRegistro(){if(estado.guardando)return;terminar();cancelar();}
 function lola(mensaje,variante='saludo'){
  return h('aside',{class:'registro-lola','data-expresion':variante},
    h('span',{class:'registro-lola-espacio','aria-hidden':'true','data-ilustracion':'lola-'+variante}),
    h('p',{class:'registro-lola-texto'},mensaje));
 }
 function actualizarIlustraciones(){
  const actual=imagenIlustracionRegistro(ilustracion);
  raiz.querySelectorAll('.registro-animal-prueba').forEach(img=>{
   if(img.getAttribute('src')!==actual.src)img.setAttribute('src',actual.src);
   if(!img.hasAttribute('aria-hidden'))img.alt=actual.nombre+' · '+actual.etiqueta;
  });
  raiz.querySelectorAll('.registro-animal-modelo').forEach(el=>{el.textContent=actual.etiqueta;});
 }
 function renovarIlustracion(){
  ilustracion=elegirIlustracionRegistro();
  actualizarIlustraciones();
 }
 function cambiarIlustracion(){
  ilustracion=avanzarIlustracionRegistro(ilustracion);
  actualizarIlustraciones();
 }
 function ilustrarFormulario(contenido){
  const actual=imagenIlustracionRegistro(ilustracion);
  const titulo=contenido.querySelector('h1');
  if(!titulo)return;
  const superior=h('img',{class:'registro-animal-prueba registro-animal-superior',
   src:actual.src,alt:actual.nombre+' · '+actual.etiqueta,width:144,height:144,decoding:'async'});
  const inferior=h('img',{class:'registro-animal-prueba registro-animal-inferior',
   src:actual.src,alt:'','aria-hidden':'true',width:100,height:100,decoding:'async'});
  const muestra=h('div',{class:'registro-animal-selector'},
   superior,h('span',{class:'registro-animal-modelo',role:'status','aria-live':'polite'},actual.etiqueta),
   h('button',{type:'button',class:'registro-animal-cambiar',onclick:cambiarIlustracion,'aria-label':'Cambiar estilo de la ilustración sin cambiar de animal'},'Cambiar estilo'));
  const encabezado=h('div',{class:'registro-animal-encabezado'});
  titulo.replaceWith(encabezado);encabezado.append(titulo,muestra);
  contenido.append(h('div',{class:'registro-animal-pie','aria-hidden':'true'},inferior));
 }
 function progreso(){
  const i=pasos.indexOf(pantalla);
  return h('div',{class:'registro-progreso','aria-label':`Paso ${i+1} de 5`},
    h('span',{class:'registro-progreso-texto'},pantalla==='inicio'?'Conocemos a tu mascota':pantalla==='acta'?'Su bienvenida':'La conocemos un poquito más'),
    h('span',{class:'registro-progreso-cuenta'},`${i+1} de 5`),
    h('div',{class:'registro-progreso-pista','aria-hidden':'true'},h('span',{style:{width:`${(i+1)*20}%`}})));
 }
 function fotoVista(){
  if(fotoURL)return h('img',{class:'registro-foto',src:fotoURL,alt:'Foto elegida de tu mascota'});
  return h('div',{class:'registro-foto-vacia',role:'img','aria-label':'Sin foto todavía'},
    h('span',{'aria-hidden':'true'},huella('perro')));
 }
 function inicio(){
  const nombre=h('input',{id:'registro-nombre',type:'text',maxlength:40,required:true,autocomplete:'off',value:estado.nombre,placeholder:'Por ejemplo, Luna'});
  nombre.addEventListener('input',()=>{estado.nombre=nombre.value;});
  const lista=h('datalist',{id:'registro-especies'},ESPECIES_MIMOS.map(s=>h('option',{value:s})));
  const especie=h('input',{id:'registro-especie',type:'search',list:'registro-especies',autocomplete:'off',maxlength:60,required:true,value:estado.especie,
    placeholder:'Buscá o escribí una especie','aria-describedby':'registro-ayuda-especie'});
  const otro=h('input',{id:'registro-especie-otro',type:'text',maxlength:60,value:estado.otro,
    placeholder:'Escribí qué animal es','aria-label':'Especie no incluida en la lista'});
  const otroBox=h('label',{class:'registro-campo',hidden:estado.especie.toLocaleLowerCase('es')!=='otro'},h('span',{class:'registro-etiqueta'},'¿Cuál es la especie?'),otro);
  function cambiaEspecie(){
   const a=estado.especie;
   estado.especie=especie.value;otroBox.hidden=estado.especie.trim().toLocaleLowerCase('es')!=='otro';
   if(a!==estado.especie)estado.razaModo='';
  }
  especie.addEventListener('input',cambiaEspecie);
  especie.addEventListener('change',cambiaEspecie);
  otro.addEventListener('input',()=>{estado.otro=otro.value;});
  const archivo=h('input',{id:'registro-foto-archivo',type:'file',accept:'image/jpeg,image/png,image/webp,image/gif,image/avif','aria-describedby':'registro-foto-ayuda'});
  const previsual=h('div',{class:'registro-foto-previa'},fotoVista());
  archivo.addEventListener('change',()=>{
   const f=archivo.files?.[0];
   if(!f)return;
   if(!TIPOS_IMAGEN.has(f.type)||f.size>MAX_FOTO){error='Elegí una foto JPG, PNG, WebP, GIF o AVIF de hasta 12 MB.';archivo.value='';pintar();return;}
   limpiarFoto();estado.foto=f;fotoURL=URL.createObjectURL(f);previsual.replaceChildren(fotoVista());
  });
  const quitar=btn('Quitar foto',()=>{limpiarFoto();estado.foto=null;archivo.value='';previsual.replaceChildren(fotoVista());},'registro-link');
  return h('form',{class:'registro-form',onsubmit:e=>{e.preventDefault();siguiente();}},
   progreso(),h('h1',{tabindex:-1},'¡Vamos a conocer a tu mascota!'),
   nota('Empecemos con algunas cositas sobre tu compañero.'),
   lola('¡Vamos a conocer a tu mascota!'),
   campo('¿Cómo se llama?',nombre,'Obligatorio · Hasta 40 caracteres'),
   campo('¿Qué animal es?',especie,'Obligatorio · Podés buscarlo por su nombre o escribirlo.'),
   lista,otroBox,
   h('div',{class:'registro-foto-elegir'},previsual,
     h('div',{class:'registro-foto-controles'},
       h('label',{class:'registro-campo'},h('span',{class:'registro-etiqueta'},'¿Querés agregar una foto?'),archivo),
       h('small',{id:'registro-foto-ayuda',class:'registro-ayuda'},'Podés hacerlo ahora o más adelante.'),
       estado.foto?quitar:null)),
   h('div',{class:'registro-navegacion'},
     desdeActa?btn('Volver al acta',()=>moverse('acta')):btn('Cancelar',cancelarRegistro),
     h('button',{class:'registro-btn registro-btn-primario',type:'submit'},'Continuar')));
 }
 function edadvista(){
  const radios=[['fecha','Sé su fecha de nacimiento'],['aproximada','Conozco su edad aproximada'],['desconocida','No lo sé todavía']];
  const extras=h('div',{class:'registro-extra'});
  function renderExtra(){
   extras.replaceChildren();
   if(estado.edadModo==='fecha'){
    const input=h('input',{type:'date',id:'registro-nacimiento',value:estado.nacimiento,max:fechaLocal(),'aria-label':'Fecha de nacimiento'});
    input.addEventListener('input',()=>{estado.nacimiento=input.value;});
    extras.append(campo('Fecha de nacimiento',input,'La edad se calculará automáticamente. No se permiten fechas futuras.'));
   }else if(estado.edadModo==='aproximada'){
    const valor=h('input',{type:'number',id:'registro-edad',min:1,max:10400,step:1,inputmode:'numeric',value:estado.edadValor,placeholder:'Por ejemplo, 8','aria-label':'Cantidad aproximada'});
    valor.addEventListener('input',()=>{estado.edadValor=valor.value;});
    const unidad=opciones('unidad',[['semanas','Semanas'],['meses','Meses'],['años','Años']],estado.edadUnidad);
    unidad.addEventListener('change',()=>{estado.edadUnidad=unidad.value;});
    extras.append(h('div',{class:'registro-edad-campos'},campo('Edad aproximada',valor),campo('Unidad',unidad)));
   }
  }
  const opcionesRadio=h('fieldset',{class:'registro-radios'},h('legend',{class:'registro-sr'},'¿Qué sabés sobre su edad?'),radios.map(([val,text])=>{
   const radio=h('input',{type:'radio',name:'edad-modo',value:val,checked:estado.edadModo===val});
   radio.addEventListener('change',()=>{estado.edadModo=val;renderExtra();});
   return h('label',{class:'registro-radio'},radio,h('span',{},text));
  }));
  renderExtra();
  return h('div',{class:'registro-form'},progreso(),h('h1',{tabindex:-1},'¿Sabés cuándo nació?'),
   nota('No importa si no conocés su cumpleaños exacto.'),lola('No pasa nada si todavía no sabés este dato.','pensando'),
   opcionesRadio,extras,h('div',{class:'registro-navegacion'},btn('Volver',anterior),btn('Omitir',()=>{
    estado.edadModo='desconocida';estado.nacimiento='';estado.edadValor='';siguiente();
   }),btn('Continuar',siguiente,'registro-btn registro-btn-primario')));
 }
 function sexoVista(){
  const preguntas=[['Macho','Macho'],['Hembra','Hembra'],['No lo sé','No lo sé'],['Prefiero omitirlo','Prefiero omitirlo']];
  return h('div',{class:'registro-form'},progreso(),h('h1',{tabindex:-1},'¿Es macho o hembra?'),
   nota('Podés dejarlo sin especificar.'),
   lola('Contanos un poquito más.','explicacion'),
   h('fieldset',{class:'registro-radios'},h('legend',{class:'registro-sr'},'Sexo de la mascota'),preguntas.map(([valor,label])=>{
    const radio=h('input',{type:'radio',name:'sexo',value:valor,checked:estado.sexo===valor});
    radio.addEventListener('change',()=>{estado.sexo=valor;});
    return h('label',{class:'registro-radio'},radio,h('span',{},label));
   })),
   h('div',{class:'registro-navegacion'},btn('Volver',anterior),btn('Omitir',()=>{estado.sexo='';siguiente();}),btn('Continuar',siguiente,'registro-btn registro-btn-primario')));
 }
 function variedadVista(){
  const tipo=especieFinal().toLocaleLowerCase('es');
  const opcionesRaza=[...razaOpciones().map(s=>['sugerencia:'+s,s]),
    ...(['perro','gato','conejo','caballo','vaca'].includes(tipo)?[['mestizo','Mestizo / sin raza definida']]:[]),
    ['no_se','No lo sé'],['manual','Escribir manualmente']];
  const selector=opciones('raza',[['','Elegí una opción (opcional)'],...opcionesRaza],estado.razaModo);
  const entrada=h('input',{type:'text',id:'registro-variedad-libre',maxlength:80,value:estado.razaTexto,placeholder:'Escribí la raza o variedad'});
  entrada.addEventListener('input',()=>{estado.razaTexto=entrada.value;});
  const manualBox=campo('Raza o variedad',entrada);
  manualBox.hidden=estado.razaModo!=='manual';
  selector.addEventListener('change',()=>{estado.razaModo=selector.value;manualBox.hidden=estado.razaModo!=='manual';});
  return h('div',{class:'registro-form'},progreso(),h('h1',{tabindex:-1},etiquetaVariedad()),
    nota('Si no la conocés, podés seguir igual.'),
    lola('¡Ya casi terminamos!','pensando'),
    campo('Raza o variedad (opcional)',selector),manualBox,
    h('div',{class:'registro-navegacion'},btn('Volver',anterior),btn('No lo sé',()=>{estado.razaModo='no_se';estado.razaTexto='';siguiente();}),btn('Continuar',siguiente,'registro-btn registro-btn-primario')));
 }
 function mostrarEdad(){
  if(estado.edadModo==='fecha'&&estado.nacimiento)return ['Fecha de nacimiento',`${estado.nacimiento} · ${edadCalculada(estado.nacimiento)}`];
  if(estado.edadModo==='aproximada'&&edadAproximadaValida(estado.edadValor,estado.edadUnidad))
    return ['Edad aproximada',`${estado.edadValor} ${estado.edadUnidad} (aproximada)`];
  return null;
 }
 function acta(){
  const d=datos(),filas=[['Nombre',d.nombre],['Especie',d.especie],d.sexo?['Sexo',d.sexo]:null,mostrarEdad(),d.raza?['Raza o variedad',d.raza]:null].filter(Boolean);
  return h('div',{class:'registro-form'},progreso(),h('h1',{tabindex:-1},'Acta de bienvenida a MIMOS'),
    nota('Esta es una vista previa de presentación, no un certificado legal.'),
    lola(`¡Qué alegría conocerte, ${d.nombre}!`,'felicitacion'),
    h('article',{class:'registro-acta'},
      h('span',{class:'registro-acta-decoracion registro-acta-decoracion-uno','aria-hidden':'true'}),
      h('span',{class:'registro-acta-decoracion registro-acta-decoracion-dos','aria-hidden':'true'}),
      h('header',{class:'registro-acta-encabezado'},
        h('span',{class:'registro-acta-marca'},'MIMOS'),h('span',{},'Acta de bienvenida')),
      h('div',{class:'registro-acta-contenido'},h('div',{class:'registro-acta-retrato'},fotoVista()),
        h('div',{class:'registro-acta-resumen'},
          h('h2',{},d.nombre),
          h('dl',{},filas.map(([name,value])=>h('div',{class:'registro-acta-dato'},h('dt',{},name),h('dd',{},String(value))))))),
      h('footer',{class:'registro-acta-pie'},h('span',{class:'registro-huella','aria-hidden':'true'},huella('perro')),
        h('span',{},'Con mucho cariño, MIMOS'))),
    h('div',{class:'registro-editar-acta'},h('h2',{},'¿Querés corregir algo?'),
      btn('Nombre, especie o foto',()=>moverse('inicio',true),'registro-link'),
      btn('Nacimiento o edad',()=>moverse('edad',true),'registro-link'),
      btn('Sexo',()=>moverse('sexo',true),'registro-link'),
      necesitaVariedad()?btn('Raza o variedad',()=>moverse('variedad',true),'registro-link'):null),
    h('div',{class:'registro-navegacion'},btn('Editar información',()=>moverse('inicio',true)),
      btn('Guardar mascota',guardarDefinitivo,'registro-btn registro-btn-primario')));
 }
 async function guardarDefinitivo(){
  if(estado.guardando||estado.guardada)return;
  error='';
  try{validarInicio();validarEdad();}catch(e){error=e.message;pintar();return;}
  estado.guardando=true;pintar();
  try{
    const pet=await guardar(datos(),estado.foto);
    estado.guardada=pet;
    limpiarFoto();
    pantalla='exito';
    error='';
  }catch(e){error=e.message||'No pudimos guardar la mascota. Revisá tu conexión e intentá nuevamente.';pantalla='acta';}
  finally{estado.guardando=false;pintar();}
 }
 function exito(){
  const m=estado.guardada;
  return h('div',{class:'registro-form registro-exito'},
    h('div',{class:'registro-exito-icono','aria-hidden':'true'},'✓'),
    h('h1',{tabindex:-1},`¡Bienvenido a MIMOS, ${m.nombre}!`),
    nota('Tu mascota ya está guardada en tu cuenta.'),
    lola('¡Mirá qué linda quedó su ficha!','felicitacion'),
    btn('Ver el perfil de '+m.nombre,()=>{terminar();abrirPerfil(m);},'registro-btn registro-btn-primario'));
 }
 function pintar(){
  if(pantalla==='variedad'&&!necesitaVariedad())pantalla='acta';
  const contenido=pantalla==='inicio'?inicio():pantalla==='edad'?edadvista():pantalla==='sexo'?sexoVista():
    pantalla==='variedad'?variedadVista():pantalla==='acta'?acta():exito();
  if(pantalla!=='exito')ilustrarFormulario(contenido);
  raiz.replaceChildren(error?h('p',{class:'registro-error',role:'alert'},error):null,
    estado.guardando?h('p',{role:'status','aria-live':'polite',class:'registro-guardando'},'Guardando en tu cuenta de MIMOS…'):null,contenido);
  if(estado.guardando)raiz.querySelectorAll('input,select,button').forEach(el=>{el.disabled=true;});
 }
 pintar();
 return {elemento:raiz,limpiar:terminar,renovarIlustracion,estado:()=>({...estado,foto:estado.foto?.name||null}),ir:dest=>moverse(dest)};
}
