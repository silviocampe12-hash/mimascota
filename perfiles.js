import { editorMascotaPublica } from './perfiles-v17.js?v=47';
import { h } from './seguridad.js?v=15';
import { avatar, COLORES, crearMascota,cargarMascotas,guardarMascotas,obtenerMascotaSeleccionadaId,guardarMascotaSeleccionadaId,nuevoId,fechaLocal,eliminarMascota } from './mascotas.js?v=80';
import { crearRegistroMascota } from './registro-mascota.js?v=97';
import { validarArchivo,guardarArchivoNube as guardarArchivo,leerArchivoNube as leerArchivo,borrarArchivoNube as borrarArchivo } from './multimedia.js?v=15';
import { retratoPublicoPropio,miniaturaMascota,abrirEncuadrador,portadaMascotaPropia } from './foto-mascota.js?v=48';
import { cuentaAlmacen } from './almacenamiento.js?v=15';
import { nombreMascotaLink,panelSocialMascota,contadoresSeguimiento,postGaleria,sincronizarPublicacionAnterior,dejarDeCompartirGaleria } from './mascota-social.js?v=80';
const H = h, boton = (texto,fn,clase='btn') => H('button',{type:'button',class:clase,onclick:async e=>{const b=e.currentTarget;b.disabled=true;try{await fn(e);}catch(error){aviso(error);}finally{b.disabled=false;}}},texto);
const card = (...hijos) => H('article',{class:'tarjeta'},...hijos);
const fila = (...hijos) => H('div',{class:'fila'},...hijos);
const vacio = texto => H('p',{class:'suave'},texto);
const aviso = error => alert(error?.message || String(error));
const opciones = (nombre,valores,valor) => H('select',{name:nombre},valores.map(v => H('option',{value:v,selected:v===valor},v||'Sin especificar')));
// Campos declarativos: nombre, etiqueta, tipo, opciones y obligatoriedad.
const C = (nombre,etiqueta,tipo='text',opts=null,required=false) => ({nombre,etiqueta,tipo,opts,required});
function campo(c,d={}) {
  const valor = d[c.nombre] ?? '', props = {name:c.nombre,required:c.required};
  let input;
  if (c.opts) input = opciones(c.nombre,c.opts,valor);
  else if (c.tipo==='textarea') input = H('textarea',{...props,rows:3,maxlength:2000},String(valor));
  else input = H('input',{...props,type:c.tipo,value:c.tipo==='file'?null:valor,maxlength:200,min:c.tipo==='number'?0:null,step:c.tipo==='number'?'any':null,accept:c.tipo==='file'?'image/*,application/pdf':null});
  if (c.required) input.required=true;
  return H('label',{class:'mimo-campo'},H('span',{},c.etiqueta),input);
}
function formulario(campos,datos,guardar,texto='Guardar') {
  return H('form',{class:'mimo-form',onsubmit:async e=>{
    e.preventDefault(); const form=e.currentTarget, submit=form.querySelector('button[type=submit]');
    submit.disabled=true;
    try { await guardar(Object.fromEntries(new FormData(form))); } catch(error) { aviso(error); }
    finally { submit.disabled=false; }
  }},campos.map(c=>campo(c,datos)),H('button',{class:'btn',type:'submit'},texto));
}
const perfilCampos = [C('nombre','Nombre','text',null,true),C('especie','Especie','text',null,true),C('raza','Raza'),C('sexo','Sexo','text',['','Hembra','Macho','Otro / desconocido']),C('nacimiento','Fecha de nacimiento','date'),C('edadAproximada','Edad aproximada','number'),C('edadAproximadaUnidad','Unidad de edad aproximada','text',['semanas','meses','años']),C('peso','Peso (kg)','number'),C('tamano','Tamaño'),C('color','Color y características'),C('castrado','Esterilizado / castrado','text',['','Sí','No','No corresponde']),C('sobreMi','Sobre mí','textarea')];
const fecha = (n='fecha',t='Fecha') => C(n,t,'date',null,true);
const texto = (n,t=n,req=false) => C(n,t,'text',null,req);
const notas = C('observaciones','Observaciones','textarea');
const lugar = texto('lugar','Lugar / establecimiento'), profesional = texto('profesional','Profesional');
const prox = C('proximaDosis','Próxima fecha / refuerzo','date');
const clinica = {
  vacunas:['Vacunas',[texto('nombre','Vacuna',true),C('fechaAplicacion','Fecha de aplicación','date'),lugar,profesional,prox,notas]],
  medicamentos:['Medicamentos',[texto('nombre','Medicamento',true),texto('dosis','Dosis indicada'),texto('frecuencia','Frecuencia indicada'),fecha('inicio','Inicio'),C('fin','Fin','date'),profesional,prox,notas]],
  consultas:['Consultas',[fecha(),texto('motivo','Motivo',true),lugar,profesional,texto('diagnostico','Diagnóstico registrado'),C('indicaciones','Indicaciones','textarea'),prox,notas]],
  estudios:['Estudios',[fecha(),texto('nombre','Estudio',true),lugar,profesional,C('resultado','Resultado','textarea'),notas]],
  cirugias:['Cirugías',[fecha(),texto('nombre','Procedimiento',true),lugar,profesional,C('evolucion','Evolución','textarea'),notas]],
  desparasitaciones:['Desparasitación',[fecha(),texto('nombre','Producto',true),profesional,prox,notas]],
  alergias:['Alergias',[texto('nombre','Alérgeno o sospecha',true),C('fecha','Fecha conocida','date'),notas]],
  antecedentes:['Enfermedades y antecedentes',[texto('nombre','Enfermedad / lesión / antecedente',true),C('fecha','Fecha conocida','date'),profesional,notas]],
  peso:['Control de peso',[fecha(),C('peso','Peso (kg)','number',null,true),notas]],
  otros:['Otros cuidados',[fecha(),texto('nombre','Cuidado o tratamiento',true),lugar,profesional,prox,notas]]
};
const paseoCampos=[fecha(),C('hora','Hora','time',null,true),C('duracion','Duración (minutos)','number',null,true),notas];
const agendaCampos = [C('tipo','Tipo','text',['Vacuna','Consulta','Medicamento','Peluquería','Desparasitación','Control','Paseo','Otro']),texto('titulo','Título',true),fecha(),C('hora','Hora','time'),lugar,notas];
const actividadCampos = [C('tipo','Tipo','text',['Paseo','Juego','Entrenamiento','Natación','Otro']),fecha(),C('hora','Hora','time'),C('duracion','Duración (minutos)','number',null,true),C('distancia','Distancia (km, opcional)','number'),C('intensidad','Intensidad','text',['Baja','Moderada','Alta']),notas];
const urls = new Set();
export function limpiarMedios() { for (const url of urls) URL.revokeObjectURL(url); urls.clear(); }
function medio(id,tipo,principal=false) {
  const caja=H('div',{class:principal?'mimo-principal':'mimo-medio'},globalThis.MimoAnimales.indicador(vacio('Cargando archivo…')));
  leerArchivo(id).then(blob=>{
    if (!caja.isConnected) return;
    if (!blob) { caja.replaceChildren(vacio('Archivo no disponible')); return; }
    const url=URL.createObjectURL(blob); urls.add(url);
    const el=tipo.startsWith('video/')?H('video',{src:url,controls:true,preload:'metadata'}):H('img',{src:url,alt:'Foto de mascota',loading:'lazy'});
    caja.replaceChildren(el);
  }).catch(()=>{ if(caja.isConnected) caja.replaceChildren(vacio('No se pudo abrir el archivo')); });
  return caja;
}
function retrato(m,mini=false) {
  if(mini) return miniaturaMascota(m);
  if(m.fotoPrincipalId && !mini) return medio(m.fotoPrincipalId,'image/jpeg',true);
  if(['perro','gato'].includes(m.especie.toLowerCase())) return avatar({...m,tipo:m.especie.toLowerCase()},mini);
  return H('div',{class:`avatar${mini?' mini':''}`,role:'img','aria-label':m.especie},'\u{1F43E}');
}
function edad(m) {
  if(!m.nacimiento){
    if(m.edadAproximada===''||m.edadAproximada==null)return 'Edad sin registrar';
    const unidad=['semanas','meses','años'].includes(m.edadAproximadaUnidad)?m.edadAproximadaUnidad:'años';
    const singular={semanas:'semana',meses:'mes','años':'año'}[unidad];
    return `${m.edadAproximada} ${Number(m.edadAproximada)===1?singular:unidad} aprox.`;
  }
  const hoy=fechaLocal(),n=m.nacimiento;
  const y=Number(n.slice(0,4)),mo=Number(n.slice(5,7)),d=Number(n.slice(8,10));
  const hoyD=new Date(),dias=Math.max(0,Math.floor((Date.UTC(hoyD.getFullYear(),hoyD.getMonth(),hoyD.getDate())-Date.UTC(y,mo-1,d))/86400000));
  if(dias<14)return `${dias} ${dias===1?'día':'días'}`;
  if(dias<60){const semanas=Math.floor(dias/7);return `${semanas} ${semanas===1?'semana':'semanas'}`;}
  const meses=(Number(hoy.slice(0,4))-y)*12+Number(hoy.slice(5,7))-mo-(Number(hoy.slice(8,10))<d?1:0);
  if(meses<12)return `${Math.max(1,meses)} ${meses===1?'mes':'meses'}`;
  const anios=Math.floor(meses/12);
  return `${anios} ${anios===1?'año':'años'}`;
}
export function crearVistaMascotas(render) {
  let mascotas=[], fallo=null, seleccion=null, tab='Datos', categoria='vacunas', editId=null, nuevo=false, editarPerfil=false, eliminar=false, registroAlta=null;
  try { mascotas=cargarMascotas(); seleccion=obtenerMascotaSeleccionadaId(); const q=new URLSearchParams(location.search);if(mascotas.some(m=>m.id===q.get('mascota'))){seleccion=q.get('mascota');guardarMascotaSeleccionadaId(seleccion);tab=['Datos','Salud','Agenda','Actividad','Galería privada','Fotos','Reels','Publicaciones'].includes(q.get('seccion'))?q.get('seccion'):'Datos';const url=new URL(location.href);url.searchParams.delete('mascota');url.searchParams.delete('seccion');history.replaceState(null,'',url);} } catch(e) { fallo=e; }
  const actual=()=>mascotas.find(m=>m.id===seleccion);
  async function persistir(next) { await guardarMascotas(next); mascotas=next; window.dispatchEvent(new Event('mimo-agenda-cambio'));window.dispatchEvent(new Event('mimo-mascotas-cambio')); }
  async function cambiar(id,fn) { if(!mascotas.some(m=>m.id===id)) throw Error('El perfil ya no existe.'); await persistir(mascotas.map(m=>m.id===id?fn(m):m)); }
  function elegir(id) { guardarMascotaSeleccionadaId(id); seleccion=id; tab='Datos'; editId=null; nuevo=false; eliminar=false; editarPerfil=false; render(); }
  function actualizar(m,datos) { return cambiar(m.id,x=>({...x,...datos})); }
  function ficha(m) {
    if(editarPerfil) return card(H('h2',{},'Editar perfil'),formulario(perfilCampos,m,async d=>{
      if(!String(d.nombre).trim()||!String(d.especie).trim()) throw Error('Completá nombre y especie.');
      if(d.nacimiento && d.nacimiento>fechaLocal()) throw Error('La fecha de nacimiento no puede ser futura.');
      await actualizar(m,{...d,nombre:d.nombre.trim(),especie:d.especie.trim()}); editarPerfil=false; render();
    }),boton('Cancelar',()=>{editarPerfil=false;render();},'chip'));
    return card(H('h2',{},'Perfil'),H('p',{},m.raza||'Raza sin registrar'),H('p',{},`Sexo: ${m.sexo||'Sin registrar'} · ${m.peso===''?'Peso sin registrar':m.peso+' kg'}`),H('p',{},`Tamaño: ${m.tamano||'—'} · Color: ${m.color||'—'}`),H('p',{},`Esterilización: ${m.castrado||'Sin registrar'}`),H('h3',{},'Sobre mí'),H('p',{},m.sobreMi||'Todavía no hay descripción.'),boton('Editar perfil',()=>{editarPerfil=true;render();}),H('p',{class:'suave'},'Colores del avatar'),fila(COLORES.map(c=>H('button',{type:'button',class:'muestra',style:{background:c},'aria-label':`Color principal ${c}`,'aria-pressed':String(m.c1===c),onclick:async e=>{const b=e.currentTarget;b.disabled=true;try{await actualizar(m,{c1:c});render();}catch(err){aviso(err);}finally{b.disabled=false;}}}))),fila(COLORES.map(c=>H('button',{type:'button',class:'muestra',style:{background:c},'aria-label':`Color secundario ${c}`,'aria-pressed':String(m.c2===c),onclick:async e=>{const b=e.currentTarget;b.disabled=true;try{await actualizar(m,{c2:c});render();}catch(err){aviso(err);}finally{b.disabled=false;}}}))));
  }
  function registros(m,clave,campos,items,guardar,extra=null) {
    const edit=items.find(r=>r.id===editId), conArchivo=clave==='salud';
    return H('div',{class:'mimo-pila'},items.length?[...items].sort((a,b)=>(b.fecha||b.fechaAplicacion||b.inicio||'').localeCompare(a.fecha||a.fechaAplicacion||a.inicio||'')).map(r=>card(H('h3',{},r.nombre||r.titulo||r.motivo||r.tipo||(r.peso!==undefined?`${r.peso} kg`:'Registro')),campos.filter(c=>r[c.nombre]!==''&&r[c.nombre]!=null).map(c=>H('p',{},H('strong',{},`${c.etiqueta}: `),String(r[c.nombre]))),r.archivoId?boton('Abrir adjunto privado',async()=>{try{const blob=await leerArchivo(r.archivoId);if(!blob)throw Error('Archivo no disponible');const url=URL.createObjectURL(blob);const a=H('a',{href:url,download:r.archivoNombre||'adjunto'});a.click();setTimeout(()=>URL.revokeObjectURL(url),60000);}catch(e){aviso(e);}},'chip'):null,extra?.(r),fila(boton('Editar',()=>{editId=r.id;render();},'chip'),boton('Eliminar',async()=>{if(!confirm('¿Eliminar este registro?'))return;try{await guardar(items.filter(x=>x.id!==r.id));editId=null;render();if(r.archivoId)await borrarArchivo(r.archivoId);}catch(e){aviso(e);}},'chip')))):vacio('Todavía no hay registros.'),card(H('h3',{},edit?'Editar registro':'Agregar registro'),formulario([...campos,...(conArchivo?[C('archivo','Adjunto privado (opcional)','file')]:[])],edit||{fecha:fechaLocal(),inicio:fechaLocal()},async d=>{
      const file=d.archivo; delete d.archivo;
      if(d.peso!==undefined && !(Number(d.peso)>0)) throw Error('El peso registrado debe ser mayor que cero.');
      if(clave==='actividad' && !(Number(d.duracion)>0)) throw Error('La duración debe ser mayor que cero.');
      if(clave==='actividad' && d.fecha>fechaLocal()) throw Error('Registrá actividades ya realizadas.');
      if(d.fin && d.inicio && d.fin<d.inicio) throw Error('El fin no puede ser anterior al inicio.');
      if(d.proximaDosis && d.fechaAplicacion && d.proximaDosis<d.fechaAplicacion) throw Error('La próxima dosis no puede ser anterior a la aplicación.');
      const r={...edit,...d,id:edit?.id||nuevoId()}; let archivoNuevo;
      if(file?.size){validarArchivo(file,true);archivoNuevo=nuevoId();await guardarArchivo(archivoNuevo,file);r.archivoId=archivoNuevo;r.archivoNombre=file.name;}
      try { await guardar(edit?items.map(x=>x.id===edit.id?r:x):[...items,r]); } catch(e){throw e;}
      editId=null;render();if(archivoNuevo&&edit?.archivoId)await borrarArchivo(edit.archivoId);
    }),edit?boton('Cancelar edición',()=>{editId=null;render();},'chip'):null));
  }
  function salud(m) {
    const key=categoria, [titulo,campos]=clinica[key];
    return H('div',{class:'mimo-pila'},fila(Object.entries(clinica).map(([k,[t]])=>H('button',{type:'button',class:'chip','aria-pressed':String(k===categoria),onclick:()=>{categoria=k;editId=null;render();}},t))),H('h2',{},titulo),registros(m,'salud',campos,m.salud[key],items=>cambiar(m.id,x=>({...x,salud:{...x.salud,[key]:items}}))));
  }
  let agendaFiltro='proximos',agendaDia='',agendaSemana=0,agendaEditor=false;
  function agenda(m) {
    const automaticos=Object.entries(m.salud).flatMap(([k,items])=>items.filter(r=>r.proximaDosis).map(r=>({id:r.id,titulo:r.nombre||r.motivo||clinica[k]?.[0],fecha:r.proximaDosis,tipo:clinica[k]?.[0]})));
    const hoy=fechaLocal(),agendaItems=m.agenda||[],todos=[...agendaItems.map(r=>({...r,origen:'manual'})),...automaticos.map(r=>({...r,origen:'salud'}))];
    const cerrado=r=>r.completado||['cancelado','rechazado','vencido','atendido','completado'].includes(r.turnoEstado);
    const estado=r=>r.turnoEstado|| (r.completado?'completado':r.fecha<hoy?'vencido':'pendiente');
    const estados={reservado:'Confirmado',confirmado:'Confirmado',pendiente:'Pendiente',cancelado:'Cancelado',rechazado:'Rechazado',vencido:'Vencido',atendido:'Atendido',completado:'Completado'};
    const badge=r=>H('span',{class:'citas-estado','data-estado':estado(r)},estados[estado(r)]||estado(r));
    const orden=(a,b)=>((a.fecha||'')+(a.hora||'')).localeCompare((b.fecha||'')+(b.hora||''));
    const activos=todos.filter(r=>!cerrado(r)&&r.fecha>=hoy).sort(orden),atrasados=todos.filter(r=>!cerrado(r)&&r.fecha<hoy);
    const fechaFmt=new Intl.DateTimeFormat('es-AR',{month:'short',timeZone:'UTC'}),diaFmt=new Intl.DateTimeFormat('es-AR',{weekday:'short',timeZone:'UTC'});
    const fechaD=r=>new Date((r.fecha||hoy)+'T12:00:00Z');
    const bloqueFecha=r=>H('div',{class:'citas-fecha'},H('strong',{},(r.fecha||'').slice(8,10)||'—'),H('small',{},Number.isFinite(+fechaD(r))?fechaFmt.format(fechaD(r)).replace('.',''):''));
    const nombre=r=>r.titulo||r.tipo||'Cuidado';
    const icono=r=>/vacun|consulta|medic|control|desparasit/i.test(r.tipo||'')?'✚':/peluquer/i.test(r.tipo||'')?'✂':/paseo/i.test(r.tipo||'')?'🐾':'◷';
    const root=H('div',{class:'citas-ui citas-agenda'});
    const editor=()=>{agendaEditor=true;render();requestAnimationFrame(()=>document.querySelector('.citas-agenda .citas-panel')?.scrollIntoView({block:'start'}));};
    const actual=agendaItems.find(r=>r.id===editId);
    const guardar=async d=>{const reg={...actual,...d,id:actual?.id||nuevoId()};await actualizar(m,{agenda:actual?agendaItems.map(x=>x.id===actual.id?reg:x):[...agendaItems,reg]});editId=null;agendaEditor=false;agendaFiltro='todos';agendaDia='';render();};
    root.append(H('header',{class:'citas-hero'},H('div',{},H('span',{class:'citas-kicker'},'BIENESTAR DÍA A DÍA'),H('h2',{class:'citas-titulo'},'Agenda de '+m.nombre),H('p',{},'Sus turnos, recordatorios y cuidados, siempre a mano.')),H('img',{src:'./img/cuidados/calendario.svg',alt:''})),
      H('div',{class:'citas-resumen'},...[['proximos',activos.length,'Próximos','◷'],['atrasados',atrasados.length,'Vencidos','!'],['historial',todos.filter(cerrado).length,'Cerrados','✓']].map(([v,n,t,i])=>H('button',{type:'button',class:'citas-stat','aria-pressed':String(agendaFiltro===v&&!agendaDia),onclick:()=>{agendaFiltro=v;agendaDia='';render();}},H('span',{class:'citas-stat-icon','aria-hidden':'true'},i),H('strong',{},String(n)),H('small',{},t)))),
      activos.length?H('section',{class:'citas-proxima'},H('div',{class:'citas-proxima-cab'},H('span',{class:'citas-kicker'},'PRÓXIMO CUIDADO'),badge(activos[0])),H('div',{class:'citas-proxima-datos'},bloqueFecha(activos[0]),H('div',{},H('h3',{},nombre(activos[0])),H('p',{},[activos[0].hora,activos[0].tipo,activos[0].lugar].filter(Boolean).join(' · '))))):null);
    const inicio=new Date(hoy+'T12:00:00Z');inicio.setUTCDate(inicio.getUTCDate()-((inicio.getUTCDay()+6)%7)+agendaSemana*7);
    const dias=Array.from({length:7},(_,i)=>{const d=new Date(inicio);d.setUTCDate(d.getUTCDate()+i);return {d,s:d.toISOString().slice(0,10)};});
    const semana=H('section',{class:'citas-semana'},H('div',{class:'citas-section-head'},H('h3',{},new Intl.DateTimeFormat('es-AR',{month:'long',year:'numeric',timeZone:'UTC'}).format(inicio)),H('div',{class:'citas-acciones'},H('button',{type:'button',class:'citas-nav-dia','aria-label':'Semana anterior',onclick:()=>{agendaSemana--;render();}},'‹'),H('button',{type:'button',class:'citas-nav-dia','aria-label':'Semana siguiente',onclick:()=>{agendaSemana++;render();}},'›'))),H('div',{class:'citas-semana-dias'},...dias.map(({d,s})=>H('button',{type:'button',class:s===hoy?'citas-dia-hoy':'','aria-pressed':String(agendaDia===s),'aria-label':s,onclick:()=>{agendaDia=agendaDia===s?'':s;render();}},H('small',{},diaFmt.format(d).replace('.','')),H('strong',{},String(d.getUTCDate())),H('span',{class:todos.some(r=>r.fecha===s)?'citas-punto tiene-evento':'citas-punto','aria-hidden':'true'})))),H('button',{type:'button',class:'citas-link',onclick:()=>{agendaDia='';agendaSemana=0;agendaFiltro='todos';render();}},'Volver a esta semana · ver todas las fechas'));
    const mostrar=todos.filter(r=>agendaDia?r.fecha===agendaDia:agendaFiltro==='todos'||agendaFiltro==='proximos'&&!cerrado(r)&&r.fecha>=hoy||agendaFiltro==='atrasados'&&!cerrado(r)&&r.fecha<hoy||agendaFiltro==='historial'&&cerrado(r)).sort(agendaFiltro==='historial'&&!agendaDia?(a,b)=>orden(b,a):orden);
    const evento=r=>H('article',{class:'citas-evento'},bloqueFecha(r),H('div',{class:'citas-evento-cuerpo'},H('div',{class:'citas-evento-cab'},H('span',{class:'citas-tipo'},icono(r)+' '+(r.origen==='salud'?'Recordatorio clínico':r.tipo||'Cuidado')),badge(r)),H('h3',{},nombre(r)),H('p',{class:'citas-meta'},[r.hora||'Sin hora',r.lugar].filter(Boolean).join(' · ')),r.observaciones?vacio(r.observaciones):null,r.notas?vacio(r.notas):null,r.turnoDemo?H('small',{class:'citas-demo'},'Simulación · no es una reserva real'):null,
      r.origen==='salud'?H('button',{type:'button',class:'citas-link',onclick:()=>{tab='Salud';editId=null;render();}},'Ver Salud →'):H('div',{class:'citas-acciones'},r.turnoId?H('a',{href:'#turnos',class:'citas-link'},'Gestionar turno →'):null,boton(r.completado?'Reabrir':'Marcar realizado',async()=>{await actualizar(m,{agenda:agendaItems.map(x=>x.id===r.id?{...x,completado:!x.completado}:x)});render();},'chip'),boton('Editar',()=>{editId=r.id;editor();},'chip'),boton('Eliminar',async()=>{if(!confirm('¿Eliminar este registro?'))return;await actualizar(m,{agenda:agendaItems.filter(x=>x.id!==r.id)});editId=null;render();},'chip'))));
    root.append(semana,H('div',{class:'citas-section-head'},H('h2',{},agendaDia?'Cuidados del '+agendaDia:'Mis cuidados'),H('button',{type:'button',class:'citas-cta',onclick:()=>{editId=null;editor();}},'＋ Nuevo cuidado')),H('div',{class:'citas-tabs',role:'group','aria-label':'Filtrar agenda'},...[['proximos','Próximos'],['atrasados','Vencidos'],['historial','Cerrados'],['todos','Todos']].map(([v,t])=>H('button',{type:'button','aria-pressed':String(agendaFiltro===v&&!agendaDia),onclick:()=>{agendaFiltro=v;agendaDia='';render();}},t))),H('div',{class:'citas-lista'},...(mostrar.length?mostrar.map(evento):[H('div',{class:'citas-vacio'},H('span',{'aria-hidden':'true'},'◷'),H('h3',{},'Sin cuidados en esta vista'),vacio('Elegí otra fecha o agregá un cuidado.'))])),H('a',{href:'#turnos',class:'citas-link'},'Reservar un servicio →'));
    if(agendaEditor||actual){root.append(H('section',{class:'citas-panel'},H('h3',{},actual?'Editar cuidado':'Nuevo cuidado'),formulario(agendaCampos,actual||{fecha:agendaDia||hoy},guardar),boton('Cancelar',()=>{agendaEditor=false;editId=null;render();},'chip'))); }
    root.append(H('details',{class:'citas-info'},H('summary',{},'Recordatorios y avisos'),vacio('Los recordatorios clínicos se editan desde Salud. Los avisos con hora aparecen 30 minutos antes y al iniciar. Sin hora, a las 09:00 (Argentina).')),m.rutinaPaseos.length?H('details',{class:'citas-info'},H('summary',{},'Rutina anterior conservada'),m.rutinaPaseos.map(r=>H('p',{},r.dia+' '+r.hora+' · '+r.min+' min programados'))):null);
    return root;

  }
  function programarPaseo(m){return card(H('h3',{},'Programar paseo'),vacio('Aviso 30 minutos antes y al comenzar, dentro de Mimos.'),formulario(paseoCampos,{fecha:fechaLocal(),hora:'09:00',duracion:30},async d=>{if(!d.hora||!(Number(d.duracion)>0)||d.fecha<fechaLocal())throw Error('Elegí fecha, hora y duración válidas.');await cambiar(m.id,x=>({...x,agenda:[...x.agenda,{...d,id:nuevoId(),tipo:'Paseo',titulo:'Paseo',completado:false}]}));render();},'Programar paseo'),...m.agenda.filter(r=>r.tipo==='Paseo'&&!r.completado).sort((a,b)=>(a.fecha+a.hora).localeCompare(b.fecha+b.hora)).map(r=>H('p',{},r.fecha+' · '+r.hora+' · '+(r.duracion||'—')+' min')),boton('Ver agenda',()=>{tab='Agenda';editId=null;render();},'chip'));}
  function actividad(m) {
    const desde=new Date();desde.setDate(desde.getDate()-6);const hoy=fechaLocal();
    const resumen=(inicio)=>{const a=m.actividades.filter(r=>r.fecha>=inicio&&r.fecha<=hoy);const min=a.reduce((s,r)=>s+Number(r.duracion||0),0);return `${a.length} actividades · ${a.filter(r=>r.tipo==='Paseo').length} paseos · ${min} min · promedio ${a.length?Math.round(min/a.length):0} min`;};
    return H('div',{class:'mimo-pila'},card(H('h2',{},'Actividad registrada'),H('h3',{},'Últimos 7 días'),H('p',{},resumen(fechaLocal(desde))),H('h3',{},'Mes actual'),H('p',{},resumen(hoy.slice(0,7)+'-01'))),programarPaseo(m),registros(m,'actividad',actividadCampos,m.actividades,items=>actualizar(m,{actividades:items})));
  }
  function galeria(m) {
    return H('div',{class:'mimo-pila'},card(H('h2',{},'Galería'),vacio('Los archivos quedan privados en tu cuenta. Al compartirlos, se crea una publicación vinculada a esta mascota.'),H('form',{class:'mimo-form',onsubmit:async e=>{e.preventDefault();const f=e.currentTarget,b=f.querySelector('button');b.disabled=true;let id;try{const file=f.elements.archivo.files[0];validarArchivo(file);id=nuevoId();await guardarArchivo(id,file);try{await cambiar(m.id,x=>({...x,galeria:[...x.galeria,{id,tipo:file.type,nombre:file.name,descripcion:f.elements.descripcion.value,compartido:false,creadoEn:new Date().toISOString()}]}));}catch(error){throw error;}render();}catch(error){aviso(error);}finally{b.disabled=false;}}},H('label',{class:'mimo-campo'},'Foto o video',H('input',{name:'archivo',type:'file',accept:'image/*,video/*',required:true})),campo(C('descripcion','Descripción','textarea')),H('button',{class:'btn',type:'submit'},'Guardar en mi galería'))),H('div',{class:'grilla'},m.galeria.map(a=>card(medio(a.id,a.tipo),H('p',{},a.descripcion||a.nombre),H('p',{class:'suave'},a.compartido?'Marcado para compartir en Comunidad':'Privado'),fila(a.tipo.startsWith('image/')?boton(m.fotoPrincipalId===a.id?'Quitar foto principal':'Usar como foto principal',async()=>{await actualizar(m,{fotoPrincipalId:m.fotoPrincipalId===a.id?null:a.id});render();},'chip'):null,boton(a.compartido?'Dejar de compartir':'Compartir en Comunidad',async()=>{if(!a.compartido){if(!confirm('¿Publicar este archivo en Comunidad y en el perfil público de '+m.nombre+'? Se respetará tu privacidad social.'))return;await sincronizarPublicacionAnterior(postGaleria(m,a),{restaurar:true});}else{await dejarDeCompartirGaleria(a);}await actualizar(m,{galeria:m.galeria.map(x=>x.id===a.id?{...x,compartido:!x.compartido}:x)});render();},'chip'),boton('Eliminar',async()=>{if(!confirm('¿Eliminar este archivo de la galería y Comunidad?'))return;try{await dejarDeCompartirGaleria(a);await actualizar(m,{galeria:m.galeria.filter(x=>x.id!==a.id),fotoPrincipalId:m.fotoPrincipalId===a.id?null:m.fotoPrincipalId});render();await borrarArchivo(a.id);}catch(e){aviso(e);}},'chip'))))));
  }
  window.addEventListener('mimo-agenda-cambio',()=>{try{mascotas=cargarMascotas();}catch(e){fallo=e;}});
  function prepararRuta(accion,id){
    if(accion==='agregar'){nuevo=true;eliminar=false;registroAlta?.renovarIlustracion();return;}
    registroAlta?.limpiar();registroAlta=null;
    if(accion==='eliminar'){eliminar=true;nuevo=false;return;}
    nuevo=false;eliminar=false;
    if(id&&mascotas.some(m=>m.id===id)){guardarMascotaSeleccionadaId(id);seleccion=id;tab='Datos';editId=null;editarPerfil=false;}
  }
  async function quitarMascota(m){
    if(!confirm('¿Eliminar a '+m.nombre+' y sus registros? Esta acción no se puede deshacer.'))return;
    await persistir(eliminarMascota(mascotas,m.id));if(seleccion===m.id){seleccion=null;guardarMascotaSeleccionadaId(null);}
    const ids=[...new Set([...m.galeria.map(a=>a.id),...Object.values(m.salud).flat().map(r=>r.archivoId).filter(Boolean)])];
    await Promise.allSettled(ids.map(borrarArchivo));eliminar=false;nuevo=false;location.hash='mascota';render();
  }
  function vista() {
    if(fallo) return card(H('h1',{},'Mis mascotas'),H('p',{},'No se pudo abrir el almacenamiento. No se sobrescribieron tus datos.'),vacio(fallo.message));
    const m=actual();
    if(eliminar)return H('section',{class:'mimo-pila'},H('h1',{},'Eliminar mascota'),vacio('Elegí el perfil que querés eliminar. Se solicitará confirmación.'),...mascotas.map(p=>card(H('h2',{},p.nombre),vacio(p.especie),boton('Eliminar a '+p.nombre,()=>quitarMascota(p),'chip'))),!mascotas.length?vacio('No hay mascotas registradas.'):null,H('a',{class:'chip',href:'#mascota'},'Cancelar'));
    if(nuevo){
      if(!registroAlta)registroAlta=crearRegistroMascota({
        guardar:async(datos,foto)=>{
          const pet=crearMascota(datos);
          let nuevaFotoId=null;
          if(foto){
            if(!['image/jpeg','image/png','image/webp','image/gif','image/avif'].includes(foto.type)||foto.size>12*1024*1024)
              throw Error('Elegí una fotografía válida de hasta 12 MB.');
            validarArchivo(foto,true);
            nuevaFotoId=nuevoId();
            await guardarArchivo(nuevaFotoId,foto);
            pet.fotoPrincipalId=nuevaFotoId;
          }
          try{await persistir([...mascotas,pet]);}
          catch(e){
            if(nuevaFotoId)await borrarArchivo(nuevaFotoId).catch(()=>{});
            throw e;
          }
          return pet;
        },
        cancelar:()=>{
          registroAlta?.limpiar();registroAlta=null;nuevo=false;eliminar=false;
          if(location.hash==='#mascota'||location.hash==='')render();
          else location.hash='mascota';
        },
        abrirPerfil:pet=>{
          registroAlta?.limpiar();registroAlta=null;nuevo=false;eliminar=false;
          guardarMascotaSeleccionadaId(pet.id);seleccion=pet.id;tab='Datos';
          if(location.hash==='#mascota/'+encodeURIComponent(pet.id))render();
          else location.hash='mascota/'+encodeURIComponent(pet.id);
        }
      });
      return registroAlta.elemento;
    }
    if(!m) return H('section',{class:'mimo-pila'},H('h1',{},'Mis mascotas'),vacio('Tus mascotas se guardan de forma privada en Supabase.'),H('div',{class:'grilla'},mascotas.map(p=>card(retratoPublicoPropio(p,retrato(p)),H('h2',{},p.nombre),H('p',{},`${p.especie} · ${edad(p)}${p.demo?' · Ejemplo':''}`),boton('Abrir perfil',()=>elegir(p.id))))),boton('Agregar mascota',()=>{nuevo=true;render();}));
    const sociales=['Fotos','Reels','Publicaciones'], privadas={Datos:ficha,Salud:salud,Agenda:agenda,Actividad:actividad,'Galería privada':galeria};
    const cambiarTab=t=>{tab=t;editId=null;editarPerfil=false;render();};
    const social=sociales.includes(tab);
    const menuCuidados=H('div',{class:'mimo-perfil-tabs',role:'group','aria-label':'Secciones de la mascota'},...[['Datos','Resumen'],['Salud','Salud'],['Agenda','Agenda'],['Fotos','Social']].map(([t,n])=>H('button',{type:'button',class:'chip','aria-pressed':String(t==='Fotos'?social:tab===t||t==='Datos'&&['Actividad','Galería privada'].includes(tab)),onclick:()=>cambiarTab(t)},n)));
    return H('section',{class:'mimo-pila'},
      !m.demo?portadaMascotaPropia(m,render):null,
      H('div',{class:'mascota-social-cabecera'},H('div',{class:'mascota-foto-col'},retratoPublicoPropio(m,retrato(m)),!m.demo?boton('Cambiar foto de perfil',()=>abrirEncuadrador(m,render),'mascota-cambiar-foto'):null),H('div',{},H('div',{class:'mascota-nombre-fila'},H('h1',{},m.nombre)),H('p',{},[m.especie,edad(m),m.demo?'Ejemplo ficticio':''].filter(Boolean).join(' · ')),m.sobreMi?H('p',{},m.sobreMi):null,!m.demo?contadoresSeguimiento(cuentaAlmacen(),m.id):null)),
      menuCuidados,
      ['Datos','Actividad','Galería privada'].includes(tab)?H('div',{class:'fila'},...['Datos','Actividad','Galería privada'].map(t=>H('button',{type:'button',class:'chip','aria-pressed':String(tab===t),onclick:()=>cambiarTab(t)},t==='Datos'?'Ficha personal':t))):null,
      social?panelSocialMascota(m,{propietario:cuentaAlmacen(),propia:true,pestana:tab}):H('div',{class:'mimo-pila'},privadas[tab](m)),
      tab==='Datos'&&!editarPerfil&&!m.demo?editorMascotaPublica(m,cuentaAlmacen()):null,
      tab==='Datos'?H('details',{},H('summary',{},'Opciones del perfil'),boton('Eliminar mascota',()=>quitarMascota(m),'chip')):null,
      null);
  }
  function publicaciones() {
    return mascotas.flatMap(m=>m.galeria.filter(a=>a.compartido===true).map(a=>card(fila(retrato(m,true),H('h3',{},m.demo?m.nombre:nombreMascotaLink(m.nombre,cuentaAlmacen(),m.id))),medio(a.id,a.tipo),H('p',{},a.descripcion||''),vacio('Publicación de demostración local'),boton('Dejar de compartir',async()=>{await dejarDeCompartirGaleria(a);await actualizar(m,{galeria:m.galeria.map(x=>x.id===a.id?{...x,compartido:false}:x)});render();},'chip'))));
  }
  return {vista,prepararRuta,publicaciones,colores:()=>({c1:actual()?.c1||'#5B3DF5',c2:actual()?.c2||'#FFC9B5'})};
}
