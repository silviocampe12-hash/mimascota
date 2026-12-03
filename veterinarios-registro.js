// Registro veterinario de Mimos: una única cuenta, un perfil especial y permiso otorgado solo por RPC.
import {h} from './seguridad.js?v=15';
import {sb,resultado} from './supabase.js?v=11';
const rpc=(accion,datos={})=>resultado(sb.rpc('mimo_vet_registro_v1',{accion,datos}));
export const OPCIONES_ANIMALES=[['perros','🐶','Perros'],['gatos','🐱','Gatos'],['aves','🦜','Aves'],['exoticos','🦎','Animales exóticos'],['equinos','🐴','Equinos'],['granja','🐮','Animales de granja'],['otros','🐾','Otros animales']];
export const OPCIONES_SERVICIOS=[['clinica','✚','Clínica general'],['vacunacion','✚','Vacunación'],['diagnostico','◉','Diagnóstico'],['odontologia','◈','Odontología'],['cirugia','✚','Cirugía'],['rehabilitacion','↗','Rehabilitación'],['nutricion','◉','Nutrición'],['otros','＋','Otros servicios']];
const MODALIDADES=[['consultorio','⌂','Consultorio o clínica'],['domicilio','⌁','Atención a domicilio'],['distancia','☎','Orientación a distancia'],['guardias','✚','Urgencias y guardias']];
const MEDIOS=[['whatsapp','WhatsApp'],['telefono','Llamada telefónica'],['video','Videollamada'],['otro','Otro medio']];
const DIAS=[['lunes','Lunes'],['martes','Martes'],['miercoles','Miércoles'],['jueves','Jueves'],['viernes','Viernes'],['sabado','Sábado'],['domingo','Domingo']];
const titul=['¡Empecemos por conocerte! 🐾','Contanos sobre tu profesión 🩺','¿Cómo atendés a tus pacientes?','Organicemos tus horarios','¿Cómo pueden comunicarse con vos? 💬','¿Qué animales atendés? 🐶🐱','¿Qué tipo de atención ofrecés?','¡Queremos conocerte un poquito más!','Así se verá tu perfil'];
const explicaciones=['Tu nombre y apellido, como te gustaría presentarte.','La matrícula que declarás se comprobará más adelante.','Elegí todas las modalidades que ofrecés.','Estos horarios son orientativos: no representan turnos disponibles.','Vos decidís qué contactos se mostrarán públicamente.','Podés elegir varias categorías.','Los servicios no equivalen a especialidades acreditadas.','La foto y la presentación son opcionales.','Revisá lo que van a ver otras personas antes de enviar.'];
const texto=(v,max=120)=>String(v??'').trim().slice(0,max);
export function avatarVeterinarioCodigo(){
 const ns='http://www.w3.org/2000/svg',el=document.createElementNS(ns,'svg');
 el.setAttribute('viewBox','0 0 64 64');el.setAttribute('aria-hidden','true');
 el.setAttribute('fill','none');el.setAttribute('stroke','currentColor');el.setAttribute('stroke-width','3.5');
 el.setAttribute('stroke-linecap','round');el.setAttribute('stroke-linejoin','round');
 const trazo=document.createElementNS(ns,'path');
 trazo.setAttribute('d','M16 14v12a12 12 0 0 0 24 0V14M16 14h-4m28 0h4M28 38v4a13 13 0 0 0 26 0V27');
 const circulo=document.createElementNS(ns,'circle');
 circulo.setAttribute('cx','54');circulo.setAttribute('cy','22');circulo.setAttribute('r','5');
 el.append(trazo,circulo);
 return el;
}
export const horarioVacio=()=>({modo:'franjas',dias:[]});
export const consultorioVacio=()=>({id:crypto.randomUUID?.()??String(Date.now()+Math.random()),nombre:'',calle:'',ciudad:'',provincia:'',usarGenerales:true,contactos:{whatsapp:'',telefono:'',publicarWhatsapp:false,publicarTelefono:false},horarios:horarioVacio()});
export const formularioVacio=()=>({personal:{nombre:'',apellido:''},matricula:{numero:'',jurisdiccion:''},modalidades:[],
 consultorios:[],domicilio:{localidades:'',zonas:'',contacto:'',horarios:horarioVacio()},
 distancia:{medios:[],otro:'',horarios:horarioVacio()},contactos:{whatsapp:'',telefono:'',publicarWhatsapp:false,publicarTelefono:false,correoPublico:''},
 animales:[],otrosAnimales:'',servicios:[],otrosServicios:'',presentacion:'',foto_path:'',acepta:false});
export function validarPaso(p,d){
 if(p===0&&(!texto(d.personal.nombre,100)||!texto(d.personal.apellido,100)))throw Error('Completá tu nombre y apellido.');
 if(p===1&&(!texto(d.matricula.numero,80)||!texto(d.matricula.jurisdiccion,100)))throw Error('Indicá tu número de matrícula y jurisdicción.');
 if(p===2){
  if(!d.modalidades.length)throw Error('Seleccioná por lo menos una modalidad de atención.');
  if(d.modalidades.includes('consultorio')){
   if(!d.consultorios.length)throw Error('Agregá un consultorio o quitá esa modalidad.');
   for(const c of d.consultorios)if(!c.nombre.trim()||!c.calle.trim()||!c.ciudad.trim()||!c.provincia.trim())throw Error('Completá el nombre, la dirección, la ciudad y la provincia de cada consultorio.');
  }
  if(d.modalidades.includes('domicilio')&&!d.domicilio.localidades.trim())throw Error('Indicá las localidades donde hacés visitas.');
  if(d.modalidades.includes('distancia')&&!d.distancia.medios.length)throw Error('Elegí cómo ofrecés orientación a distancia.');
 }
 if(p===3){
  for(const [nombre,h] of [...(d.modalidades.includes('consultorio')?d.consultorios.map(c=>[c.nombre,c.horarios]):[]),
   ...(d.modalidades.includes('domicilio')?[['Atención a domicilio',d.domicilio.horarios]]:[]),
   ...(d.modalidades.includes('distancia')?[['Orientación a distancia',d.distancia.horarios]]:[])]){
    if(h.modo==='franjas'&&!h.dias.length)throw Error('Elegí días y horarios para '+nombre+' o marcá «A coordinar» o «Horarios variables».');
    for(const x of h.dias)if((x.modo||'franjas')==='franjas')for(const franja of x.franjas)if(!franja.desde||!franja.hasta||franja.desde>=franja.hasta)throw Error('Corregí una franja de horarios en '+nombre+'.');
  }
 }
 if(p===4){
  const correo=texto(d.contactos.correoPublico,254);
  if(correo&&!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(correo))throw Error('Revisá el correo profesional público.');
  for(const telefono of [d.contactos.whatsapp,d.contactos.telefono])
    if(telefono&&(!/^[+\d\s()\-]{6,35}$/.test(telefono)))throw Error('Revisá el formato del teléfono o WhatsApp.');
 }
 if(p===5&&(!d.animales.length||(d.animales.includes('otros')&&!d.otrosAnimales.trim())))throw Error('Elegí los animales que atendés y especificá «Otros» si corresponde.');
 if(p===6&&(!d.servicios.length||(d.servicios.includes('otros')&&!d.otrosServicios.trim())))throw Error('Elegí tus servicios y especificá «Otros» si corresponde.');
 if(p===8&&!d.acepta)throw Error('Antes de enviar necesitás aceptar expresamente las condiciones.');
}
const boton=(txt,fn,primary=false)=>h('button',{type:'button',class:primary?'vet-guiado-btn vet-guiado-primario':'vet-guiado-btn',onclick:fn},txt);
const aviso=t=>h('p',{class:'vet-guiado-ayuda'},t);
const field=(titulo,valor,change,opt={})=>h('label',{class:'vet-guiado-campo'},h('span',{},titulo),opt.area?
 h('textarea',{rows:opt.rows||3,maxlength:opt.max||600,placeholder:opt.placeholder||'',oninput:e=>change(e.target.value)},valor||''):
 h('input',{type:opt.type||'text',value:valor||'',maxlength:opt.max||120,placeholder:opt.placeholder||'',oninput:e=>change(e.target.value),
   autocomplete:opt.autocomplete||'off',inputmode:opt.inputmode||null}));
function check(t,checked,onChange){return h('label',{class:'vet-guiado-check'},h('input',{type:'checkbox',checked:!!checked,onchange:e=>onChange(e.target.checked)}),h('span',{},t));}
function cards(options,selected,set){return h('div',{class:'vet-guiado-opciones'},options.map(([value,icon,label])=>h('button',
 {type:'button',class:'vet-guiado-opcion','aria-pressed':String(selected.includes(value)),onclick:()=>set(value)},h('span',{'aria-hidden':'true'},icon),h('span',{},label))));}
const estadoInicial=async()=>{const x=await rpc('mi');return x;};
export async function fotoOptimizada(file){
 if(!file||!['image/jpeg','image/png','image/webp','image/avif'].includes(file.type)||file.size>12*1024*1024)throw Error('Elegí una foto JPG, PNG, WebP o AVIF de hasta 12 MB.');
 const bitmap=await createImageBitmap(file);try{
  const max=640,scale=Math.min(1,max/Math.max(bitmap.width,bitmap.height)),c=document.createElement('canvas');
  c.width=Math.max(1,Math.round(bitmap.width*scale));c.height=Math.max(1,Math.round(bitmap.height*scale));
  const ctx=c.getContext('2d');ctx.fillStyle='#fff';ctx.fillRect(0,0,c.width,c.height);ctx.drawImage(bitmap,0,0,c.width,c.height);
  for(const q of [.86,.72,.58,.43]){const blob=await new Promise(resolve=>c.toBlob(resolve,'image/jpeg',q));if(blob&&blob.size<=290000)return blob;}
  throw Error('No se pudo reducir la fotografía.');
 }finally{bitmap.close();}
}
export function panelVeterinarioGuiado(inicial){
 const root=h('section',{class:'vet-guiado',role:'region','aria-label':'Inscripción profesional veterinaria'});
 let d={...formularioVacio(),...(inicial?.datos||{})};
 d.personal={...formularioVacio().personal,...d.personal};
 d.matricula={...formularioVacio().matricula,...d.matricula};
 d.contactos={...formularioVacio().contactos,...d.contactos};
 d.domicilio={...formularioVacio().domicilio,...d.domicilio,horarios:{...horarioVacio(),...d.domicilio?.horarios}};
 d.distancia={...formularioVacio().distancia,...d.distancia,horarios:{...horarioVacio(),...d.distancia?.horarios}};
 d.consultorios=Array.isArray(d.consultorios)?d.consultorios:[];d.modalidades=Array.isArray(d.modalidades)?d.modalidades:[];
 d.animales=Array.isArray(d.animales)?d.animales:[];d.servicios=Array.isArray(d.servicios)?d.servicios:[];
 d.acepta=false;
 let paso=0,estadoActual=inicial.estado||'borrador',visible=!['pendiente','verificado'].includes(estadoActual);
 let guardarEnCurso=false,error='',fotoArchivo=null,fotoUrl=null,quitarFoto=false;
 const perfilId=inicial.id,correo=inicial.correo||'';
 const photoSrc=()=>fotoUrl||(d.foto_path?sb.storage.from('mimo-veterinarios-publico-v1').getPublicUrl(d.foto_path).data.publicUrl:'');
 function fotoLimpiar(){if(fotoUrl){URL.revokeObjectURL(fotoUrl);fotoUrl=null;}}
 const cambiarArray=(list,v)=>{const arr=d[list];d[list]=arr.includes(v)?arr.filter(x=>x!==v):[...arr,v];render();};
 const linea=(titulo,cont)=>h('section',{class:'vet-guiado-grupo'},h('h3',{},titulo),cont);
 function modoHorario(nombre,horario){
  const es=horario;
  const selector=h('div',{class:'vet-guiado-horarios'},
   ...[['franjas','Días y franjas'],['coordinar','A coordinar'],['variables','Horarios variables']].map(([value,label])=>
    h('label',{class:'vet-guiado-check'},h('input',{type:'radio',name:'modo-'+nombre,value,checked:es.modo===value,onchange:()=>{es.modo=value;render();}}),label)));
  if(es.modo!=='franjas')return selector;
  selector.append(aviso('Podés añadir más de una franja por día. Son horarios informativos.'));
  for(const [key,label] of DIAS){
   let item=(es.dias||[]).find(x=>x.dia===key);
   const header=check(label,!!item,yes=>{if(yes){es.dias=[...(es.dias||[]),{dia:key,modo:'franjas',franjas:[{desde:'09:00',hasta:'12:00'}]}];}
     else es.dias=(es.dias||[]).filter(x=>x.dia!==key);render();});
   const fila=h('div',{class:'vet-guiado-dia'},header);
   if(item){
    fila.append(h('div',{class:'vet-guiado-dos'},
      ...[['franjas','Franjas horarias'],['coordinar','A coordinar'],['variables','Horario variable']].map(([v,label])=>
        h('label',{class:'vet-guiado-check'},h('input',{type:'radio',name:'dia-'+nombre+'-'+key,value:v,
          checked:(item.modo||'franjas')===v,onchange:()=>{item.modo=v;render();}}),label))));
    if((item.modo||'franjas')==='franjas'){
      for(const [index,slot] of item.franjas.entries())fila.append(h('div',{class:'vet-guiado-franja'},
        h('input',{type:'time',value:slot.desde,'aria-label':label+' desde',onchange:e=>slot.desde=e.target.value}),
        h('span',{},'a'),
        h('input',{type:'time',value:slot.hasta,'aria-label':label+' hasta',onchange:e=>slot.hasta=e.target.value}),
        boton('Quitar',()=>{item.franjas.splice(index,1);if(!item.franjas.length)es.dias=es.dias.filter(x=>x.dia!==key);render();})));
      fila.append(boton('＋ Otra franja',()=>{item.franjas.push({desde:'16:00',hasta:'20:00'});render();}));
    }
   }
   selector.append(fila);
  }
  return selector;
 }
 function tarjetaConsultorio(c,index){
  const cambio=(key)=>value=>{c[key]=value;};
  const bloque=h('section',{class:'vet-guiado-consultorio'},h('div',{class:'vet-guiado-titulo-fila'},
   h('h3',{},c.nombre||'Lugar de atención '+(index+1)),boton('Eliminar lugar',()=>{
    if(confirm('¿Eliminar este consultorio del borrador?')){d.consultorios=d.consultorios.filter(x=>x.id!==c.id);render();}
   })),
   field('Nombre del establecimiento',c.nombre,cambio('nombre'),{max:100}),
   field('Calle y número',c.calle,cambio('calle'),{max:150}),
   h('div',{class:'vet-guiado-dos'},field('Ciudad',c.ciudad,cambio('ciudad')),field('Provincia',c.provincia,cambio('provincia'))),
   check('Utilizar mis datos de contacto generales',c.usarGenerales,value=>{c.usarGenerales=value;render();}));
  if(!c.usarGenerales)bloque.append(linea('Contactos del establecimiento',h('div',{},
    field('WhatsApp',c.contactos.whatsapp,value=>c.contactos.whatsapp=value,{type:'tel'}),
    check('Mostrar WhatsApp',c.contactos.publicarWhatsapp,v=>c.contactos.publicarWhatsapp=v),
    field('Teléfono',c.contactos.telefono,value=>c.contactos.telefono=value,{type:'tel'}),
    check('Mostrar teléfono',c.contactos.publicarTelefono,v=>c.contactos.publicarTelefono=v))));
  return bloque;
 }
 function cuerpo(){
  if(paso===0)return h('div',{class:'vet-guiado-pila'},
    field('¿Cómo te llamás?',d.personal.nombre,v=>d.personal.nombre=v,{max:100,autocomplete:'given-name'}),
    field('¿Cuál es tu apellido?',d.personal.apellido,v=>d.personal.apellido=v,{max:100,autocomplete:'family-name'}),
    aviso('Tu correo de acceso se mantiene privado: '+correo));
  if(paso===1)return h('div',{class:'vet-guiado-pila'},
    field('Número de matrícula profesional',d.matricula.numero,v=>d.matricula.numero=v,{max:80}),
    field('Provincia o jurisdicción de la matrícula',d.matricula.jurisdiccion,v=>d.matricula.jurisdiccion=v,{max:100}),
    aviso('Por ahora no necesitás adjuntar documentación. La matrícula todavía no está verificada.'));
  if(paso===2)return h('div',{class:'vet-guiado-pila'},
    cards(MODALIDADES,d.modalidades,v=>cambiarArray('modalidades',v)),
    d.modalidades.includes('consultorio')?linea('Tus consultorios o clínicas',h('div',{class:'vet-guiado-pila'},
      ...d.consultorios.map(tarjetaConsultorio),
      boton('＋ Agregar otro lugar de atención',()=>{if(d.consultorios.length>=12){error='Se permite un máximo de 12 lugares.';render();return;}d.consultorios.push(consultorioVacio());render();},true))):null,
    d.modalidades.includes('domicilio')?linea('Atención a domicilio',h('div',{class:'vet-guiado-pila'},
      field('Ciudades o localidades',d.domicilio.localidades,v=>d.domicilio.localidades=v,{area:true,max:500,placeholder:'Marcos Juárez, Leones, General Roca…'}),
      field('Zonas habituales',d.domicilio.zonas,v=>d.domicilio.zonas=v,{area:true,max:500}),
      aviso('Podés indicar varias localidades. La disponibilidad de cada visita se coordinará con vos. No indiques tu dirección particular.'))):null,
    d.modalidades.includes('distancia')?linea('Orientación a distancia',h('div',{class:'vet-guiado-pila'},
      ...MEDIOS.map(([value,label])=>check(label,d.distancia.medios.includes(value),()=>cambiarArrayMedio(value))),
      d.distancia.medios.includes('otro')?field('¿Qué otro medio?',d.distancia.otro,v=>d.distancia.otro=v):null,
      aviso('La orientación remota no siempre reemplaza una consulta veterinaria presencial.'))):null,
    d.modalidades.includes('guardias')?aviso('Podrás ofrecer guardias una vez verificada tu matrícula. La programación se incorporará más adelante.'):null);
  if(paso===3)return h('div',{class:'vet-guiado-pila'},
    ...d.consultorios.filter(()=>d.modalidades.includes('consultorio')).map(c=>linea(c.nombre||'Consultorio',modoHorario(c.id,c.horarios))),
    d.modalidades.includes('domicilio')?linea('Atención a domicilio',modoHorario('domicilio',d.domicilio.horarios)):null,
    d.modalidades.includes('distancia')?linea('Orientación a distancia',modoHorario('distancia',d.distancia.horarios)):null,
    d.modalidades.length===1&&d.modalidades[0]==='guardias'?aviso('Los horarios de guardia se definirán desde una herramienta independiente, después de la verificación.'):null);
  if(paso===4)return h('div',{class:'vet-guiado-pila'},
    field('WhatsApp',d.contactos.whatsapp,v=>d.contactos.whatsapp=v,{type:'tel',max:35}),
    check('Mostrar WhatsApp en mi perfil',d.contactos.publicarWhatsapp,v=>d.contactos.publicarWhatsapp=v),
    field('Teléfono para llamadas',d.contactos.telefono,v=>d.contactos.telefono=v,{type:'tel',max:35}),
    check('Mostrar teléfono en mi perfil',d.contactos.publicarTelefono,v=>d.contactos.publicarTelefono=v),
    aviso('Correo electrónico de tu cuenta (privado): '+correo),
    field('Correo profesional público (opcional)',d.contactos.correoPublico,v=>d.contactos.correoPublico=v,{type:'email',max:254}),
    aviso('Los lugares de atención que usan tus contactos generales heredarán únicamente los que autorizaste.'));
  if(paso===5)return h('div',{class:'vet-guiado-pila'},cards(OPCIONES_ANIMALES,d.animales,v=>cambiarArray('animales',v)),
    d.animales.includes('otros')?field('¿Qué otros animales?',d.otrosAnimales,v=>d.otrosAnimales=v,{max:200}):null);
  if(paso===6)return h('div',{class:'vet-guiado-pila'},cards(OPCIONES_SERVICIOS,d.servicios,v=>cambiarArray('servicios',v)),
    d.servicios.includes('otros')?field('¿Qué otros servicios?',d.otrosServicios,v=>d.otrosServicios=v,{max:200}):null,
    aviso('Seleccionar cirugía, diagnóstico u otros servicios no acredita una especialidad profesional.'));
  if(paso===7){
   const previa=photoSrc();
   const archivo=h('input',{type:'file',accept:'image/jpeg,image/png,image/webp,image/avif','aria-label':'Elegir fotografía'});
   archivo.addEventListener('change',()=>{
    const x=archivo.files?.[0];if(!x)return;
    if(!['image/jpeg','image/png','image/webp','image/avif'].includes(x.type)||x.size>12*1024*1024){error='Elegí JPG, PNG, WebP o AVIF de hasta 12 MB.';render();return;}
    fotoLimpiar();fotoArchivo=x;quitarFoto=false;fotoUrl=URL.createObjectURL(x);render();
   });
   return h('div',{class:'vet-guiado-pila'},
    h('div',{class:'vet-guiado-avatar'},previa?h('img',{src:previa,alt:'Vista previa de la foto profesional'}):h('span',{'aria-hidden':'true'},avatarVeterinarioCodigo())),
    aviso('Foto opcional. Si la publicás, podrá verla cualquier visitante de Mimos.'),
    archivo,
    previa?boton('Quitar foto',()=>{fotoArchivo=null;fotoLimpiar();quitarFoto=!!d.foto_path;d.foto_path='';render();}):null,
    field('Contanos unas palabras sobre tu trabajo',d.presentacion,v=>d.presentacion=v,{area:true,max:1200,rows:5,placeholder:'¡Hola! Acompaño a las familias en el cuidado de sus mascotas…'}));
  }
  return vistaPrevia();
 }
 function cambiarArrayMedio(value){d.distancia.medios=d.distancia.medios.includes(value)?d.distancia.medios.filter(x=>x!==value):[...d.distancia.medios,value];render();}
 function dato(label,value){return value?h('p',{class:'vet-guiado-dato'},h('strong',{},label+': '),String(value)):null;}
 function contactPublico(c){return [c.publicarWhatsapp?c.whatsapp:'',c.publicarTelefono?c.telefono:'',c.correoPublico||''].filter(Boolean).join(' · ');}
 function textoHorario(h){if(h.modo==='variables')return 'Horarios variables';if(h.modo==='coordinar')return 'A coordinar';return (h.dias||[]).map(x=>DIAS.find(y=>y[0]===x.dia)?.[1]+': '+(x.modo==='coordinar'?'A coordinar':x.modo==='variables'?'Horario variable':x.franjas.map(f=>f.desde+'–'+f.hasta).join(', '))).join(' · ');}
 function vistaPrevia(){
  const p=d.personal,c=d.contactos;
  return h('div',{class:'vet-guiado-pila'},
   h('article',{class:'vet-guiado-preview'},h('div',{class:'vet-guiado-identity'},
     photoSrc()?h('img',{src:photoSrc(),alt:'Fotografía del profesional'}):h('span',{class:'vet-guiado-icono','aria-hidden':'true'},avatarVeterinarioCodigo()),
     h('div',{},h('h3',{},texto(p.nombre)+' '+texto(p.apellido)),h('p',{},'Profesional veterinario · Matrícula pendiente de verificación'))),
    dato('Matrícula declarada',d.matricula.numero+' · '+d.matricula.jurisdiccion),
    dato('Modalidades',d.modalidades.map(x=>MODALIDADES.find(y=>y[0]===x)?.[2]).join(', ')),
    dato('Animales',d.animales.map(x=>OPCIONES_ANIMALES.find(y=>y[0]===x)?.[2]).join(', ')),
    dato('Servicios',d.servicios.map(x=>OPCIONES_SERVICIOS.find(y=>y[0]===x)?.[2]).join(', ')),
    ...d.consultorios.filter(()=>d.modalidades.includes('consultorio')).map(l=>h('div',{class:'vet-guiado-preview-establecimiento'},
      h('h4',{},l.nombre),dato('Ubicación',[l.calle,l.ciudad,l.provincia].filter(Boolean).join(' · ')),
      dato('Horarios',textoHorario(l.horarios)),dato('Contacto',l.usarGenerales?contactPublico(c):contactPublico(l.contactos)))),
    d.modalidades.includes('domicilio')?dato('Domicilio',d.domicilio.localidades+' · '+textoHorario(d.domicilio.horarios)):null,
    d.modalidades.includes('distancia')?dato('Orientación a distancia',d.distancia.medios.join(', ')+' · '+textoHorario(d.distancia.horarios)):null,
    dato('Contacto visible',contactPublico(c)),dato('Presentación',d.presentacion)),
   aviso('Vista previa de los datos que autorizaste a compartir. El correo de acceso y los teléfonos no publicados no aparecen.'),
   check('Acepto que Mimos almacene mis datos profesionales y publique los datos que marqué como visibles. Declaro que la matrícula y los servicios informados son correctos y entiendo que requieren verificación independiente.',d.acepta,v=>d.acepta=v),
   h('div',{class:'vet-guiado-volver'},...titul.slice(0,8).map((name,index)=>boton('Editar: '+name.split(' 🐾')[0].split(' 🩺')[0],()=>{paso=index;render();}))));
 }
 async function persistir(enviar=false){
  if(guardarEnCurso)return;
  error='';try{
   validarPaso(paso,d);
   if(enviar)for(const index of [0,1,2,3,4,5,6,8])validarPaso(index,d);
   if(!enviar&&estadoActual==='verificado'){paso++;render();return;}
   guardarEnCurso=true;render();
   if(enviar&&(fotoArchivo||quitarFoto)){
    const {user}=await resultado(sb.auth.getUser());
    if(!user)throw Error('Iniciá sesión antes de subir tu fotografía.');
    const filename=user.id+'/'+perfilId+'.jpg';
    if(fotoArchivo){
      const blob=await fotoOptimizada(fotoArchivo);
      await resultado(sb.storage.from('mimo-veterinarios-publico-v1').upload(filename,blob,{contentType:'image/jpeg',upsert:true}));
      d.foto_path=filename;
    }else if(quitarFoto){
      await resultado(sb.storage.from('mimo-veterinarios-publico-v1').remove([filename]));
      quitarFoto=false;
    }
   }
   const response=await rpc(enviar?'enviar':'guardar',{formulario:d});
   if(enviar&&!['pendiente','verificado'].includes(response.estado))throw Error('No se recibió confirmación del envío.');
   if(enviar){estadoActual=response.estado;visible=false;fotoLimpiar();fotoArchivo=null;}
   else if(paso<8)paso++;
   render();
  }catch(e){error=e.message||'No se pudieron guardar los datos. Intentá nuevamente.';render();}
  finally{guardarEnCurso=false;render();}
 }
 function render(){
  if(!visible){
   const verificada=estadoActual==='verificado';
   root.replaceChildren(h('div',{class:'vet-guiado-exito'},h('span',{class:'vet-guiado-icono','aria-hidden':'true'},'✓'),
    h('h2',{},'¡Gracias por sumarte a Mimos, '+d.personal.nombre+'!'),
    aviso(verificada?'Matrícula verificada. La activación de herramientas específicas se gestionará por separado.':'Inscripción completada. Matrícula pendiente de verificación. Las herramientas profesionales aún no están habilitadas.'),
    !verificada?boton('Verificar mi matrícula',()=>{const m='La presentación de documentación se habilitará desde la sección de verificación del perfil.';root.append(aviso(m));},true):null,
    boton(verificada?'Editar mis datos profesionales':'Corregir mis datos',()=>{visible=true;paso=0;render();}),
    boton('Completar mi perfil más adelante',()=>{location.hash='mascota';})));return;
  }
  root.replaceChildren(h('div',{class:'vet-guiado-tarjeta'},
   h('div',{class:'vet-guiado-progreso'},h('span',{},'Tu inscripción · '+(paso+1)+' de 9'),h('progress',{value:paso+1,max:9,'aria-label':'Progreso del formulario'})),
   h('header',{},h('h2',{tabindex:-1},titul[paso]),aviso(explicaciones[paso])),
   ['observado','rechazado'].includes(estadoActual)?h('p',{class:'vet-guiado-error',role:'status'},'Tu matrícula requiere correcciones. '+(inicial.observacion||'Revisá y enviá nuevamente la información.')):null,
   error?h('p',{class:'vet-guiado-error',role:'alert'},error):null,
   cuerpo(),h('div',{class:'vet-guiado-navegacion'},
    paso>0?boton('Anterior',()=>{if(!guardarEnCurso){error='';paso--;render();}}):null,
    paso<8?boton('Continuar',()=>persistir(false),true):boton('Enviar mi inscripción',()=>persistir(true),true),
    guardarEnCurso?aviso('Guardando tu avance de forma segura…'):null)));
  if(guardarEnCurso)root.querySelectorAll('button,input,select,textarea').forEach(x=>x.disabled=true);
 }
 render();
 return root;
}
