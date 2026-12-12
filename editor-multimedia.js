// Editor local de adjuntos Mimos. No envía medios a servicios de edición.
import {h} from './seguridad.js?v=15';
import {validarArchivo} from './multimedia.js?v=15';
const CDN='https://cdn.jsdelivr.net/';
const dependencias=new Map();
function cargarScript(ruta,global){
  if(window[global])return Promise.resolve(window[global]);
  if(!dependencias.has(global))dependencias.set(global,new Promise((ok,fail)=>{
    const s=document.createElement('script');s.src=CDN+ruta;s.crossOrigin='anonymous';
    const timer=setTimeout(()=>{s.remove();fail(Error('No se pudo cargar '+global));},12000);
    s.onload=()=>{clearTimeout(timer);window[global]?ok(window[global]):fail(Error('Biblioteca no disponible'));};
    s.onerror=()=>{clearTimeout(timer);s.remove();fail(Error('Biblioteca no disponible'));};document.head.append(s);
  }).catch(e=>{dependencias.delete(global);throw e;}));
  return dependencias.get(global);
}
const fabric=()=>cargarScript('npm/fabric@5.3.0/dist/fabric.min.js','fabric');
const konva=()=>cargarScript('npm/konva@9.3.18/konva.min.js','Konva');
// Brillo, contraste, saturación, sepia, gris, giro de tono (grados).
export const FILTROS=[
 ['Original',0,0,0,0,0,0],['Cálido',.08,.03,.12,.22,0,-5],['Frío',.02,.05,.08,0,0,18],
 ['B&N',0,.1,0,0,1,0],['Sepia',.02,.05,0,1,0,0],['Pastel',.12,-.14,-.25,.08,0,0],
 ['Intenso',.02,.17,.45,0,0,0],['Retro',.03,-.08,-.2,.55,0,0],['Cine',-.06,.22,-.12,.1,0,-12],
 ['Sol',.16,.06,.22,.12,0,0],['Noche',-.22,.14,-.18,0,0,25],['Mate',.05,-.22,-.2,.14,0,0],
 ['Bosque',0,.12,.26,0,0,32],['Océano',.03,.08,.2,0,0,55],['Rosado',.08,-.05,.1,.1,0,-32],
 ['Dorado',.08,.12,.32,.4,0,0],['Dramático',-.09,.35,-.25,0,0,0],['Suave',.05,-.1,-.08,0,0,0],
 ['Nostalgia',.04,.03,-.35,.35,0,0],['Brillante',.22,.12,.2,0,0,0]
];
// Fuentes OFL de Google Fonts y alternativas del sistema. Cada texto conserva su estilo.
const FUENTES={
 sistema:{nombre:'Clásica',familia:'sans-serif',peso:700},
 nunito:{nombre:'Nunito · redonda',familia:'Nunito',peso:800,web:true},
 baloo:{nombre:'Baloo 2 · divertida',familia:'Baloo 2',peso:800,web:true},
 pacifico:{nombre:'Pacifico · cursiva',familia:'Pacifico',peso:400,web:true},
 bebas:{nombre:'Bebas Neue · titular',familia:'Bebas Neue',peso:400,web:true},
 caveat:{nombre:'Caveat · manuscrita',familia:'Caveat',peso:700,web:true},
 pixel:{nombre:'Press Start 2P · pixel',familia:'Press Start 2P',peso:400,web:true},
 lilita:{nombre:'Lilita One · cómic',familia:'Lilita One',peso:400,web:true},
 playfair:{nombre:'Playfair · elegante',familia:'Playfair Display',peso:700,web:true},
 mono:{nombre:'Monoespaciada',familia:'monospace',peso:700},
 serif:{nombre:'Serif clásica',familia:'serif',peso:700}
};
const EFECTOS={limpio:'Sin efecto',contorno:'Contorno',sombra:'Sombra suave',neon:'Neón',relieve:'Relieve 3D',degradado:'Degradado',fondo:'Fondo sólido',marcador:'Resaltador',retro:'Doble sombra'};
const ANIMACIONES={fijo:'Sin movimiento',pulso:'Pulso',flotar:'Flotar',aparecer:'Aparecer'};
const estiloTexto=()=>({fuente:'sistema',efecto:'contorno',color:'#ffffff',secundario:'#242424',opacidad:1,animacion:'fijo'});
const fontCSS=(id,s)=>{const f=FUENTES[id]||FUENTES.sistema;return f.peso+' '+Math.max(1,Math.round(s))+'px '+(f.web?'"'+f.familia+'"':f.familia);};
const cargarFuente=async(id,texto='Mimos')=>{
 if(!FUENTES[id]?.web)return;
 if(!document.fonts?.load)throw Error('Este navegador no permite cargar esta tipografía.');
 let timer;
 try{const faces=await Promise.race([document.fonts.load(fontCSS(id,32),texto),new Promise((_,reject)=>{timer=setTimeout(()=>reject(Error('No se pudo cargar la tipografía.')),8000);})]);if(!faces.length)throw Error('Tipografía no disponible.');}finally{clearTimeout(timer);}
};
function medirTexto(target,o,s,maxWidth){
 target.font=fontCSS(o.fuente,s);
 const width=Math.max(1,Math.min(maxWidth,target.measureText(o.text).width));
 return {width,height:s*1.35};
}
function dibujarTexto(target,o,s,maxWidth,t=0){
 const st={...estiloTexto(),...o};
 const {width,height}=medirTexto(target,st,s,maxWidth);
 target.textAlign='center';target.textBaseline='middle';target.lineJoin='round';
 target.globalAlpha=st.opacidad;
 if(st.animacion==='pulso'){const k=1+.09*Math.sin(t*2*Math.PI);target.scale(k,k);}
 if(st.animacion==='flotar')target.translate(0,Math.sin(t*Math.PI*2/2)*s*.18);
 if(st.animacion==='aparecer')target.globalAlpha*=Math.min(1,Math.max(0,t/.9));
 const fill=()=>target.fillText(st.text,0,0,maxWidth);
 const stroke=(color,w)=>{target.strokeStyle=color;target.lineWidth=w;target.strokeText(st.text,0,0,maxWidth);};
 target.fillStyle=st.color;
 if(st.efecto==='fondo'||st.efecto==='marcador'){
  const pad=s*.19;target.save();target.fillStyle=st.secundario;if(st.efecto==='marcador')target.globalAlpha*=.65;
  target.fillRect(-width/2-pad,-height/2,width+pad*2,height);target.restore();
 }
 if(st.efecto==='contorno')stroke(st.secundario,Math.max(2,s*.08));
 if(st.efecto==='sombra'){target.shadowColor=st.secundario;target.shadowBlur=s*.13;target.shadowOffsetX=s*.045;target.shadowOffsetY=s*.07;}
 if(st.efecto==='neon'){target.shadowColor=st.secundario;target.shadowBlur=s*.23;stroke(st.secundario,Math.max(1,s*.045));target.shadowBlur=s*.12;}
 if(st.efecto==='relieve'||st.efecto==='retro'){
  target.fillStyle=st.secundario;const depth=Math.max(2,Math.round(s*.085));
  for(let i=depth;i>=1;i--)target.fillText(st.text,i,i,maxWidth);
  if(st.efecto==='retro'){target.fillStyle='#ed537c';target.fillText(st.text,-depth,-depth,maxWidth);}
  target.fillStyle=st.color;
 }
 if(st.efecto==='degradado'){const g=target.createLinearGradient(-width/2,-s/2,width/2,s/2);g.addColorStop(0,st.color);g.addColorStop(1,st.secundario);target.fillStyle=g;}
 fill();
}
const ICONOS=[['🐶','Perro','1f436'],['🐱','Gato','1f431'],['🐕','Perrito','1f415'],['🐈','Gatito','1f408'],['🐾','Huellas','1f43e'],['🐰','Conejo','1f430'],['🐹','Hámster','1f439'],['🐦','Pájaro','1f426'],['🦜','Loro','1f99c'],['🐢','Tortuga','1f422'],['🐟','Pez','1f41f'],['🦴','Hueso','1f9b4'],['❤️','Corazón','2764'],['⭐','Estrella','2b50'],['🌈','Arcoíris','1f308'],['🎂','Torta','1f382'],['🎉','Fiesta','1f389'],['🎁','Regalo','1f381'],['👑','Corona','1f451'],['😎','Cool','1f60e'],['😍','Amor','1f60d'],['😂','Risa','1f602'],['🥰','Cariño','1f970'],['🌸','Flor','1f338'],['🏠','Casa','1f3e0'],['💖','Corazón brillante','1f496'],['✨','Brillos','2728'],['🎀','Moño','1f380'],['🦋','Mariposa','1f98b'],['🐝','Abeja','1f41d']];
const PROPIOS=['patita','corazon','hueso','corona','estrella','adopcion','cumple','mimos'];
const LOCALES={"noto":["1f436"],"twemoji":["1f436","1f431"],"openmoji":["1f436","1f431"],"fluent":["dog_face"]};
const asset=(pack,code,ext,remote)=>LOCALES[pack].includes(code)?new URL('./stickers-terceros/'+pack+'/'+code+ext,import.meta.url).href:remote;
const PACKS={
 'Mimos':PROPIOS.map(x=>({nombre:x,url:new URL('./stickers-mimos/'+x+'.svg',import.meta.url).href})),
 'Emojis':ICONOS.map(([emoji,nombre])=>({emoji,nombre})),
 'Noto':ICONOS.map(([emoji,nombre,c])=>({emoji,nombre,url:asset('noto',c,'.png',CDN+'gh/googlefonts/noto-emoji@v2.047/png/128/emoji_u'+c+'.png'),credito:'Noto Emoji · Google · Apache 2.0'})),
 'Twemoji':ICONOS.map(([emoji,nombre,c])=>({emoji,nombre,url:asset('twemoji',c,'.svg',CDN+'gh/twitter/twemoji@v14.0.2/assets/svg/'+c+'.svg'),credito:'Twemoji · Twitter, Inc. · CC BY 4.0 · creativecommons.org/licenses/by/4.0/'})),
 'OpenMoji':ICONOS.map(([emoji,nombre,c])=>({emoji,nombre,url:asset('openmoji',c,'.svg',CDN+'npm/openmoji@15.0.0/color/svg/'+c.toUpperCase()+'.svg'),credito:'OpenMoji · CC BY-SA 4.0 · creativecommons.org/licenses/by-sa/4.0/'}))
};
const FLUENT=[['🐶','Dog face','dog_face'],['🐱','Cat face','cat_face'],['🐾','Paw prints','paw_prints'],['🦴','Bone','bone'],['⭐','Star','star'],['👑','Crown','crown'],['🎂','Birthday cake','birthday_cake'],['🎉','Party popper','party_popper'],['🌈','Rainbow','rainbow'],['🎀','Ribbon','ribbon']];
PACKS.Fluent=FLUENT.map(([emoji,nombre,c])=>({emoji,nombre,url:asset('fluent',c,'.png',CDN+'gh/microsoft/fluentui-emoji@1ffb34c752ecf5d402f04cfb4b392c77f57c54bc/assets/'+encodeURIComponent(nombre)+'/3D/'+c+'_3d.png'),credito:'Fluent Emoji · Microsoft · MIT'}));
// Animados: archivos oficiales bajo demanda. No se descargan bibliotecas completas.
const NOTO_ANIM=[['🐶','Perro','1f436'],['🐱','Gato','1f431'],['🐕','Perrito','1f415'],['🐈','Gatito','1f408'],['🐾','Huellas','1f43e'],['🐰','Conejo','1f430'],['🐦','Pájaro','1f426'],['🐢','Tortuga','1f422'],['🦋','Mariposa','1f98b'],['🐝','Abeja','1f41d'],['🐟','Pez','1f41f'],['🦴','Hueso','1f9b4'],['❤️','Corazón','2764'],['💓','Latido','1f493'],['💖','Corazón brillante','1f496'],['⭐','Estrella','2b50'],['✨','Brillos','2728'],['🎉','Fiesta','1f389'],['🎊','Confeti','1f38a'],['😍','Amor','1f60d'],['😂','Risa','1f602'],['🥰','Cariño','1f970'],['😻','Gato enamorado','1f63b'],['😹','Gato riendo','1f639']];
PACKS['Noto animados']=NOTO_ANIM.map(([emoji,nombre,c])=>({emoji,nombre,animado:true,tipo:'image/webp',url:'https://fonts.gstatic.com/s/e/notoemoji/latest/'+c+'/512.webp',alternativa:'https://fonts.gstatic.com/s/e/notoemoji/latest/'+c+'/512.gif',credito:'Noto Animated Emoji · Google · CC BY 4.0 · creativecommons.org/licenses/by/4.0/ · adaptado'}));
const FLUENT_ANIM=[['🐱','Gato','Cat face','cat_face'],['💓','Latido','Beating heart','beating_heart'],['🦋','Mariposa','Butterfly','butterfly'],['🎂','Cumpleaños','Birthday cake','birthday_cake']];
PACKS['Fluent animados']=FLUENT_ANIM.map(([emoji,nombre,dir,c])=>({emoji,nombre,animado:true,tipo:'image/png',url:'https://media.githubusercontent.com/media/microsoft/fluentui-emoji-animated/main/assets/'+encodeURIComponent(dir)+'/animated/'+c+'_animated.png',credito:'Fluent Emoji Animated · Microsoft · MIT'}));
// Se decodifican fotogramas reales: drawImage(HTMLImageElement) solo no preserva la animación.
async function cargarAnimado(item){
 if(typeof ImageDecoder!=='function')throw Error('Este navegador no permite editar stickers animados. Probá con Chrome o Edge actualizado.');
 let ultimo;
 for(const [url,type] of [[item.url,item.tipo],...(item.alternativa?[[item.alternativa,'image/gif']]:[])]){
  let decoder,frames=[];
  try{
   if(!await ImageDecoder.isTypeSupported(type))throw Error('Formato animado no compatible.');
   const res=await fetch(url,{mode:'cors',credentials:'omit',signal:AbortSignal.timeout(20000)});
   if(!res.ok)throw Error('No se pudo descargar la animación.');
   const data=await res.arrayBuffer();if(!data.byteLength||data.byteLength>15*1024*1024)throw Error('Animación demasiado pesada.');
   decoder=new ImageDecoder({data,type,preferAnimation:true});
   await decoder.tracks.ready;const n=decoder.tracks.selectedTrack?.frameCount||0;
   if(n<2||n>240)throw Error('El recurso no contiene una animación compatible.');
   const tmp=document.createElement('canvas');tmp.width=tmp.height=160;const c=tmp.getContext('2d');
   let total=0;
   for(let i=0;i<n;i++){
    const {image}=await decoder.decode({frameIndex:i});
    try{const delay=Math.max(20,Math.min(2000,(image.duration||100000)/1000));c.clearRect(0,0,160,160);c.drawImage(image,0,0,160,160);frames.push({img:await createImageBitmap(tmp),fin:total+=delay});}finally{image.close();}
   }
   return {frames,total};
  }catch(e){ultimo=e;frames.forEach(f=>f.img.close());}finally{decoder?.close();}
 }
 throw ultimo||Error('Animación no disponible.');
}
function cuadroAnimado(a,ms){
 const t=((ms%a.total)+a.total)%a.total;return (a.frames.find(f=>f.fin>t)||a.frames[0]).img;
}
const liberarAnimado=o=>o?.animado?.frames.forEach(f=>f.img.close());
const btn=(t,fn,props={})=>h('button',{type:'button',class:'mimo-media-btn',onclick:fn,...props},t);
const campo=(t,el)=>h('label',{class:'mimo-media-campo'},t,el);
const cargarImagen=url=>new Promise((ok,fail)=>{const i=new Image();i.crossOrigin='anonymous';i.onload=()=>ok(i);i.onerror=()=>fail(Error('No se pudo cargar el sticker.'));i.src=url;});
const blobCanvas=c=>new Promise((ok,fail)=>c.toBlob(b=>b?ok(b):fail(Error('No se pudo exportar la foto.')),'image/jpeg',.9));
const limitar=(n,a,b)=>Math.max(a,Math.min(b,n));
const fileFinal=(b,n)=>new File([b],n,{type:b.type});
const filterCSS=p=>'brightness('+Math.max(.1,1+p[0])+') contrast('+Math.max(.1,1+p[1])+') saturate('+Math.max(0,1+p[2])+') sepia('+p[3]+') grayscale('+p[4]+') hue-rotate('+p[5]+'deg)';
let detectorProm;
async function detectarMascota(canvas){
 if(!detectorProm)detectorProm=(async()=>{
  const base=CDN+'npm/@mediapipe/tasks-vision@0.10.21';
  const {FilesetResolver,ObjectDetector}=await import(base+'/vision_bundle.mjs');
  const files=await FilesetResolver.forVisionTasks(base+'/wasm');
  return ObjectDetector.createFromOptions(files,{baseOptions:{modelAssetPath:'https://storage.googleapis.com/mediapipe-models/object_detector/efficientdet_lite0/float16/1/efficientdet_lite0.tflite',delegate:'CPU'},runningMode:'IMAGE',scoreThreshold:.35,maxResults:8});
 })().catch(e=>{detectorProm=null;throw e;});
 const d=await detectorProm;
 return d.detect(canvas).detections.find(x=>x.categories.some(c=>['dog','cat','bird','horse','sheep','cow'].includes(c.categoryName.toLowerCase())))?.boundingBox;
}
export async function editarMedio(file,{permitirFotoAnimada=true}={}){
 validarArchivo(file);
 const video=file.type.startsWith('video/');
 const url=URL.createObjectURL(file);
 let source,dialog,stage,anim=0,closed=false,recording=false,recorder,audio,stream,abortRender;
 let inicioClip=null,cargandoAnimados=0;const tieneAnimados=()=>objects.some(o=>o.animado);const tiempoAnimado=()=>recording&&video?(source.currentTime||0)*1000:inicioClip!==null?performance.now()-inicioClip:performance.now();
 let overlayCanvas,engine=null,photoEngine=null,active=null,objects=[],params=[0,0,0,0,0,0],brightness=0,contrast=0,saturation=0,drag=null;
 const canvas=document.createElement('canvas'),ctx=canvas.getContext('2d');
 const base=document.createElement('canvas'),baseCtx=base.getContext('2d',{willReadFrequently:true});
 const status=h('p',{class:'mimo-media-status','role':'status'});
 const msg=t=>{status.textContent=t;};
 const combined=()=>[limitar(params[0]+brightness,-.85,1),limitar(params[1]+contrast,-.85,1),limitar(params[2]+saturation,-1,1),...params.slice(3)];
 function drawBase(){
  baseCtx.clearRect(0,0,base.width,base.height);
  baseCtx.drawImage(source,0,0,base.width,base.height);
 }
 function fotoFabric(p){
  if(!photoEngine)return null;
  try{
   const F=photoEngine.Image.filters;
   // Fabric ejecuta filtros sobre una copia; no se importan SVG externos.
   const tmp=new photoEngine.Image(base);
   tmp.filters=[new F.Brightness({brightness:p[0]}),new F.Contrast({contrast:p[1]}),new F.Saturation({saturation:p[2]})];
   if(p[3])tmp.filters.push(new F.BlendColor({color:'#ba925e',mode:'tint',alpha:p[3]*.36}));
   if(p[4])tmp.filters.push(new F.Grayscale());
   if(p[5])tmp.filters.push(new F.HueRotation({rotation:p[5]/180}));
   tmp.applyFilters();return tmp.getElement();
  }catch(e){return null;}
 }
 function nativeObjects(target){
  for(const o of objects){
   const x=o.x*canvas.width,y=o.y*canvas.height,s=o.size*Math.min(canvas.width,canvas.height);
   target.save();target.translate(x,y);target.rotate(o.angle*Math.PI/180);
   if(o.animado)target.drawImage(cuadroAnimado(o.animado,tiempoAnimado()),-s/2,-s/2,s,s);
   else if(o.img)target.drawImage(o.img,-s/2,-s/2,s,s);
   else if(o.text)dibujarTexto(target,o,s,canvas.width*.85,video?(recording||!source.paused?(source.currentTime||0):Math.max(1,source.currentTime||0)):1);
   else{target.font=Math.round(s)+'px sans-serif';target.textAlign='center';target.textBaseline='middle';target.fillStyle='#fff';target.fillText(o.emoji,0,0,canvas.width*.85);}
   target.restore();
  }
 }
 function rebuildOverlay(){
  overlayCanvas=null;
  if(!engine||objects.some(o=>o.text||o.animado))return; // Texto y stickers conservan orden y aspecto con el mismo Canvas al exportar.
  try{
   if(!stage)stage=new engine.Stage({container:document.createElement('div'),width:canvas.width,height:canvas.height});
   stage.destroyChildren();const layer=new engine.Layer({listening:false});stage.add(layer);
   for(const o of objects){
    const s=o.size*Math.min(canvas.width,canvas.height),x=o.x*canvas.width,y=o.y*canvas.height;
    if(o.img)layer.add(new engine.Image({image:o.img,x,y,width:s,height:s,offsetX:s/2,offsetY:s/2,rotation:o.angle}));
    else{
     const item=new engine.Text({text:o.text||o.emoji,fontSize:s,fontFamily:'sans-serif',fontStyle:o.text?'bold':'normal',fill:'white',stroke:o.text?'#222':undefined,strokeWidth:o.text?Math.max(2,s*.035):0,rotation:o.angle,x,y,align:'center',width:canvas.width*.85});
     item.offsetX(item.width()/2);item.offsetY(item.height()/2);layer.add(item);
    }
   }
   layer.draw();overlayCanvas=stage.toCanvas({pixelRatio:1});
  }catch(e){overlayCanvas=null;}
 }
 function credit(){
  const credits=[...new Set(objects.map(o=>o.credito).filter(Boolean))];if(!credits.length)return;
  const size=Math.max(11,Math.round(canvas.width*.021));ctx.save();ctx.font=size+'px sans-serif';ctx.textBaseline='top';
  credits.forEach((t,i)=>{const y=canvas.height-(credits.length-i)*(size+5);ctx.fillStyle='rgba(0,0,0,.75)';ctx.fillRect(0,y,canvas.width,size+5);ctx.fillStyle='white';ctx.fillText(t,5,y+2,canvas.width-10);});ctx.restore();
 }
 let cachedPhoto=null;
 function render(){
  if(closed||!source)return;
  ctx.clearRect(0,0,canvas.width,canvas.height);const p=combined();
  if(video){ctx.save();ctx.filter=filterCSS(p);ctx.drawImage(source,0,0,canvas.width,canvas.height);ctx.restore();}
  else{
   ctx.save();
   if(cachedPhoto)ctx.drawImage(cachedPhoto,0,0,canvas.width,canvas.height);
   else{ctx.filter=filterCSS(p);ctx.drawImage(base,0,0,canvas.width,canvas.height);}
   ctx.restore();
  }
  if(overlayCanvas)ctx.drawImage(overlayCanvas,0,0);else nativeObjects(ctx);
  credit();
 }
 function cambiarFiltro(){if(!video)cachedPhoto=fotoFabric(combined());render();}
 function actualizar(){rebuildOverlay();loop();}
 function loop(){if(anim)cancelAnimationFrame(anim);anim=0;render();if(!closed&&(tieneAnimados()||video&&!source.paused||inicioClip!==null))anim=requestAnimationFrame(loop);}
 function limpiar(){
  if(closed)return;closed=true;cancelAnimationFrame(anim);if(abortRender)abortRender();
  if(recorder?.state==='recording')recorder.stop();stream?.getTracks().forEach(t=>t.stop());audio?.close().catch(()=>{});
  if(video&&source){source.pause();source.removeAttribute('src');source.load();}
  objects.forEach(liberarAnimado);if(!video&&source?.close)source.close();stage?.destroy();URL.revokeObjectURL(url);dialog?.remove();
 }
 try{
  if(video){
   source=document.createElement('video');source.preload='auto';source.playsInline=true;
   await new Promise((ok,fail)=>{const timer=setTimeout(()=>fail(Error('No se pudo abrir el video.')),15000);source.onloadeddata=()=>{clearTimeout(timer);ok();};source.onerror=()=>{clearTimeout(timer);fail(Error('Video incompatible.'));};source.src=url;});
   if(!Number.isFinite(source.duration)||source.duration<=0)throw Error('Video inválido.');
  }else source=await createImageBitmap(file);
  const w=video?source.videoWidth:source.width,ht=video?source.videoHeight:source.height,max=video?720:1400,s=Math.min(1,max/Math.max(w,ht));
  canvas.width=base.width=Math.max(2,Math.round(w*s/2)*2);canvas.height=base.height=Math.max(2,Math.round(ht*s/2)*2);
  canvas.className='mimo-media-canvas';canvas.setAttribute('aria-label','Vista previa: tocá o arrastrá textos y stickers para moverlos.');
  if(!video)drawBase();
  const supportsFilter=typeof ctx.filter==='string';if(video&&!supportsFilter)msg('Este navegador no admite filtros de video; podés usar stickers o conservar el original.');
  const fselect=h('select',{'aria-label':'Filtro'},FILTROS.map((p,i)=>h('option',{value:i},p[0])));
  fselect.disabled=video&&!supportsFilter;fselect.onchange=()=>{params=FILTROS[+fselect.value].slice(1);cambiarFiltro();};
  function range(t,min,max,value,on){const el=h('input',{type:'range',min,max,value,'aria-label':t});el.oninput=()=>on(+el.value);return campo(t,el);}
  const ajustes=h('div',{class:'mimo-media-rangos'},
    range('Brillo',-50,50,0,v=>{brightness=v/100;cambiarFiltro();}),
    range('Contraste',-50,50,0,v=>{contrast=v/100;cambiarFiltro();}),
    range('Saturación',-50,50,0,v=>{saturation=v/100;cambiarFiltro();}));
  if(video&&!supportsFilter)for(const i of ajustes.querySelectorAll('input'))i.disabled=true;
  const packSelect=h('select',{'aria-label':'Colección de stickers'},Object.keys(PACKS).map(k=>h('option',{value:k},k)));
  const packGrid=h('div',{class:'mimo-media-stickers'});
  const packNotice=h('p',{class:'mimo-media-status'});
  const size= h('input',{type:'range',min:3,max:55,value:22,'aria-label':'Tamaño del elemento'});
  const rotate=h('input',{type:'range',min:-180,max:180,value:0,'aria-label':'Rotación del elemento'});
  function sync(){size.disabled=rotate.disabled=remove.disabled=!active;if(active){size.value=Math.round(active.size*100);rotate.value=active.angle;}syncTexto();}
  size.oninput=()=>{if(active){active.size=+size.value/100;actualizar();}};
  rotate.oninput=()=>{if(active){active.angle=+rotate.value;actualizar();}};
  const remove=btn('Quitar seleccionado',()=>{liberarAnimado(active);objects=objects.filter(o=>o!==active);active=objects.at(-1)||null;sync();actualizar();});
  function add(o){if(objects.length>=16){msg('Hasta 16 elementos por archivo.');return null;}active={x:.5,y:.5,size:.22,angle:0,...o};objects.push(active);sync();actualizar();return active;}
  function populate(){
   const k=packSelect.value;packGrid.replaceChildren();
   packNotice.textContent=k.endsWith('animados')?'Stickers con movimiento. '+(!video?(permitirFotoAnimada?'La foto se exporta como clip de 6 segundos.':'Para animar una foto, seleccioná una sola imagen.'):'El movimiento se conserva en el video.')+' Créditos incluidos.':k==='OpenMoji'?'CC BY-SA 4.0: las adaptaciones del gráfico mantienen esta licencia. El crédito se incorpora al resultado.':k==='Twemoji'?'CC BY 4.0: se incorpora atribución en el resultado.':k==='Noto'||k==='Fluent'?'Recursos de terceros: ver licencias al pie.':'';
   for(const item of PACKS[k]){
    const image=item.url?h('img',{src:item.url,alt:item.nombre,loading:'lazy',crossorigin:'anonymous'}):null;
    if(image)image.onerror=()=>{image.replaceWith(document.createTextNode(item.emoji||item.nombre));};
    packGrid.append(btn(image||item.emoji,async()=>{
      try{
       if(recording||closed)return;
       if(item.animado){
        if(!video&&!permitirFotoAnimada)throw Error('Seleccioná una sola foto para convertirla en un clip animado.');
        if(objects.length>=16||objects.filter(o=>o.animado).length+cargandoAnimados>=4)throw Error('Hasta cuatro stickers animados por archivo.');
        cargandoAnimados++;msg('Cargando sticker animado…');
        let animado;try{animado=await cargarAnimado(item);}finally{cargandoAnimados--;}
        if(closed||recording||!add({animado,emoji:item.emoji,credito:item.credito})){liberarAnimado({animado});return;}
        msg('Sticker animado agregado. Podés moverlo, girarlo y cambiar su tamaño.');
       }else if(item.url){const img=await cargarImagen(item.url);if(!closed&&!recording)add({img,credito:item.credito});}else add({emoji:item.emoji});
      }catch(e){if(!closed)msg(e.message||'No se pudo cargar el sticker.');}
    },{'aria-label':item.nombre,title:item.nombre}));
   }
  }
  packSelect.onchange=populate;populate();
  const txt=h('input',{type:'text',maxlength:60,placeholder:'Escribí sobre la foto o video','aria-label':'Texto del elemento'});
  let borrador=estiloTexto(),solicitudFuente=0;
  const fontSelect=h('select',{'aria-label':'Tipografía'},Object.entries(FUENTES).map(([k,f])=>h('option',{value:k},f.nombre)));
  const fxSelect=h('select',{'aria-label':'Efecto de texto'},Object.entries(EFECTOS).map(([k,n])=>h('option',{value:k},n)));
  const color=h('input',{type:'color','aria-label':'Color del texto',value:'#ffffff'});
  const secondary=h('input',{type:'color','aria-label':'Color del efecto',value:'#242424'});
  const opacity=h('input',{type:'range',min:10,max:100,value:100,'aria-label':'Opacidad del texto'});
  const animation=h('select',{'aria-label':'Animación del texto'},Object.entries(ANIMACIONES).map(([k,n])=>h('option',{value:k},n)));
  const muestra=h('div',{class:'mimo-media-text-preview','aria-live':'polite'},'Mimos');
  const layerSelect=h('select',{'aria-label':'Elemento seleccionado'});
  const editLabel=h('p',{class:'mimo-media-status'});
  const addText=btn('Agregar texto',()=>{
   if(recording||closed)return;
   const text=txt.value.trim();
   if(!text){msg('Escribí un texto primero.');txt.focus();return;}
   const st={...borrador},duplicado=!!active?.text;
   const n=objects.filter(o=>o.text).length;
   const nuevo=add({text,size:.12,...st,y:limitar(.43+n*.075,.15,.85)});
   if(!nuevo)return;
   msg('Texto agregado. Arrastralo sobre la imagen o ajustá su tamaño.');
   if(FUENTES[st.fuente]?.web)cargarFuente(st.fuente,text).then(()=>{if(!closed&&objects.includes(nuevo)&&nuevo.fuente===st.fuente)actualizar();}).catch(()=>{if(!closed&&objects.includes(nuevo)&&nuevo.fuente===st.fuente){nuevo.fuente='sistema';if(active===nuevo){borrador.fuente='sistema';fontSelect.value='sistema';muestraTexto();}actualizar();msg('Texto agregado con la fuente clásica porque la elegida no cargó.');}});
   if(duplicado)msg('Texto duplicado. Podés moverlo por separado.');
  });
  const nuevoTexto=btn('Nuevo texto',()=>{active=null;solicitudFuente++;txt.value='';borrador=estiloTexto();sync();txt.focus();});
  function muestraTexto(){
   const st=active?.text?active:borrador;
   muestra.textContent=txt.value.trim()||'Mimos';
   muestra.style.font=fontCSS(st.fuente,23);
   muestra.style.color=st.color;
   muestra.style.opacity=String(st.opacidad);
   muestra.style.textShadow=st.efecto==='neon'?'0 0 9px '+st.secundario:st.efecto==='contorno'||st.efecto==='sombra'?'1px 2px 3px '+st.secundario:'none';
  }
  function syncTexto(){
   if(active?.text){borrador={...estiloTexto(),...Object.fromEntries(Object.keys(estiloTexto()).map(k=>[k,active[k]??estiloTexto()[k]]))};txt.value=active.text;editLabel.textContent='Editando texto seleccionado. Los cambios se aplican al instante.';}
   else{editLabel.textContent='Escribí y elegí el estilo antes de agregar un texto.';}
   fontSelect.value=borrador.fuente;fxSelect.value=borrador.efecto;color.value=borrador.color;secondary.value=borrador.secundario;opacity.value=Math.round(borrador.opacidad*100);animation.value=borrador.animacion;
   layerSelect.replaceChildren(h('option',{value:''},'Ninguno / nuevo'),...objects.map((o,i)=>h('option',{value:String(i)},(i+1)+'. '+(o.text?o.text.slice(0,24):o.emoji||'Sticker'))));
   layerSelect.value=active?String(objects.indexOf(active)):'';
   addText.textContent=active?.text?'Duplicar texto':'Agregar texto';
   muestraTexto();
  }
  function actualizarEstilo(k,v){borrador[k]=v;if(active?.text){active[k]=v;actualizar();}muestraTexto();}
  fontSelect.onchange=async()=>{
   const id=fontSelect.value,objetivo=active,req=++solicitudFuente;const texto=txt.value.trim()||'Mimos';
   try{await cargarFuente(id,texto);if(closed||recording||req!==solicitudFuente||objetivo!==active)return;actualizarEstilo('fuente',id);}
   catch(e){if(!closed&&req===solicitudFuente){fontSelect.value=borrador.fuente;msg(e.message+' Se mantiene la anterior.');}}
  };
  fxSelect.onchange=()=>actualizarEstilo('efecto',fxSelect.value);
  color.oninput=()=>actualizarEstilo('color',color.value);
  secondary.oninput=()=>actualizarEstilo('secundario',secondary.value);
  opacity.oninput=()=>actualizarEstilo('opacidad',+opacity.value/100);
  animation.onchange=()=>actualizarEstilo('animacion',animation.value);
  txt.oninput=()=>{if(active?.text&&txt.value.trim()){active.text=txt.value.trim();actualizar();}muestraTexto();};
  txt.onkeydown=e=>{if(e.key==='Enter'){e.preventDefault();if(!active?.text)addText.click();}};
  layerSelect.onchange=()=>{active=layerSelect.value===''?null:objects[+layerSelect.value];solicitudFuente++;sync();};
  const textRow=h('section',{class:'mimo-media-text-panel'},h('h3',{},'Texto y estilo'),editLabel,txt,h('div',{class:'mimo-media-inline mimo-media-text-actions'},addText,nuevoTexto),muestra,
   campo('Tipografía',fontSelect),campo('Efecto',fxSelect),h('div',{class:'mimo-media-colors'},campo('Texto',color),campo('Efecto',secondary)),campo('Opacidad',opacity),video?campo('Animación',animation):null);
  sync();
  function pos(e){const r=canvas.getBoundingClientRect();return{x:limitar((e.clientX-r.left)/r.width,0,1),y:limitar((e.clientY-r.top)/r.height,0,1)};}
  canvas.onpointerdown=e=>{if(recording)return;const p=pos(e);const o=[...objects].reverse().find(o=>{const s=o.size*Math.min(canvas.width,canvas.height);let dx=(p.x-o.x)*canvas.width,dy=(p.y-o.y)*canvas.height;const a=-o.angle*Math.PI/180,x=dx*Math.cos(a)-dy*Math.sin(a),y=dx*Math.sin(a)+dy*Math.cos(a);ctx.save();const m=o.text?medirTexto(ctx,o,s,canvas.width*.85):{width:s,height:s};ctx.restore();return Math.abs(x)<Math.max(15,m.width/2+s*.15)&&Math.abs(y)<Math.max(15,m.height/2+s*.15);});if(!o)return;active=o;solicitudFuente++;drag={o,dx:o.x-p.x,dy:o.y-p.y};canvas.setPointerCapture(e.pointerId);sync();};
  canvas.onpointermove=e=>{if(!drag)return;const p=pos(e);drag.o.x=limitar(p.x+drag.dx,0,1);drag.o.y=limitar(p.y+drag.dy,0,1);actualizar();};
  canvas.onpointerup=canvas.onpointercancel=()=>{drag=null;};
  const auto=btn('✨ Mejorar luz',()=>{try{if(video)drawBase();const data=baseCtx.getImageData(0,0,base.width,base.height).data;let sum=0,n=0;for(let i=0;i<data.length;i+=64){sum+=.2126*data[i]+.7152*data[i+1]+.0722*data[i+2];n++;}params=[limitar((135-sum/n)/255,-.18,.24),.08,.08,0,0,0];fselect.value='0';cambiarFiltro();msg('Ajuste automático de iluminación aplicado.');}catch(e){msg('No se pudo analizar el archivo.');}});
  if(video&&!supportsFilter)auto.disabled=true;
  const smart=btn('🐾 Detectar mascota',async()=>{smart.disabled=true;msg('Cargando detector local de animales…');try{if(video)drawBase();const b=await detectarMascota(base);if(closed)return;if(!b){msg('No se detectó una mascota con suficiente confianza.');return;}const img=await cargarImagen(PACKS.Mimos.find(x=>x.nombre==='corona').url);if(closed)return;add({img,x:limitar((b.originX+b.width/2)/base.width,0,1),y:limitar((b.originY-b.height*.06)/base.height,.06,.94),size:limitar(b.width/base.width*.35,.09,.33)});msg('Corona ubicada sobre el animal. Ajustala a mano si hace falta. No sigue la cara.');}catch(e){if(!closed)msg('Detector no disponible en este dispositivo. Podés poner la corona manualmente.');}finally{smart.disabled=false;}});
  const playback=video?btn('▶ Previsualizar',async()=>{if(recording)return;if(source.paused){try{await source.play();loop();playback.textContent='Pausar';}catch(e){msg('No se pudo reproducir.');}}else{source.pause();loop();playback.textContent='▶ Previsualizar';}}):null;
  if(video)source.onended=()=>{if(!recording&&playback)playback.textContent='▶ Previsualizar';};
  async function exportVideo(){
   if(!window.MediaRecorder||!canvas.captureStream||!window.AudioContext)throw Error('Este navegador no permite exportar videos editados. Conservá el original.');
   if(source.duration>30)throw Error('Por rendimiento, editá videos de hasta 30 segundos. El original puede publicarse sin cambios.');
   source.pause();cancelAnimationFrame(anim);
   // La salida conserva audio a través de Web Audio. No se exporta silenciosamente sin pista.
   audio=new AudioContext();const a=audio.createMediaElementSource(source),dest=audio.createMediaStreamDestination();a.connect(dest);
   await audio.resume();if(audio.state!=='running')throw Error('No se pudo iniciar el audio.');
   if(source.currentTime>.01)await new Promise((ok,fail)=>{const timer=setTimeout(()=>fail(Error('No se pudo reiniciar el video.')),6000);source.addEventListener('seeked',()=>{clearTimeout(timer);ok();},{once:true});source.currentTime=0;});
   stream=canvas.captureStream(24);dest.stream.getAudioTracks().forEach(t=>stream.addTrack(t));
   const mime=['video/mp4','video/webm;codecs=vp8,opus','video/webm'].find(x=>MediaRecorder.isTypeSupported(x));
   if(!mime)throw Error('El navegador no dispone de un formato de grabación compatible.');
   recorder=new MediaRecorder(stream,{mimeType:mime,videoBitsPerSecond:2400000,audioBitsPerSecond:96000});
   const chunks=[];return new Promise((ok,fail)=>{
    let done=false;const finish=(err,result)=>{if(done)return;done=true;clearTimeout(timeout);source.removeEventListener('ended',end);source.removeEventListener('error',error);abortRender=null;err?fail(err):ok(result);};
    const end=()=>{if(recorder.state==='recording')recorder.stop();};
    const error=()=>finish(Error('No se pudo procesar el video.'));
    const timeout=setTimeout(()=>{end();finish(Error('Se agotó el tiempo de procesamiento.'));},(source.duration+15)*1000);
    abortRender=()=>finish(Error('Exportación cancelada.'));
    recorder.ondataavailable=e=>{if(e.data.size)chunks.push(e.data);};
    recorder.onerror=error;recorder.onstop=()=>{const type=recorder.mimeType.startsWith('video/mp4')?'video/mp4':'video/webm';const b=new Blob(chunks,{type});if(!b.size)finish(Error('Video vacío.'));else finish(null,b);};
    source.addEventListener('ended',end,{once:true});source.addEventListener('error',error,{once:true});
    render();recorder.start(500);source.play().then(loop).catch(error);
   });
  }
  const duracionFotoAnimada=6;
  async function exportFotoAnimada(){
   if(!window.MediaRecorder||!canvas.captureStream)throw Error('Este navegador no permite crear clips animados.');
   const mime=['video/mp4','video/webm;codecs=vp8','video/webm'].find(x=>MediaRecorder.isTypeSupported(x));
   if(!mime)throw Error('No hay un formato de video compatible.');
   const salida=document.createElement('canvas'),escala=Math.min(1,720/Math.max(canvas.width,canvas.height));
   salida.width=Math.max(2,Math.round(canvas.width*escala/2)*2);salida.height=Math.max(2,Math.round(canvas.height*escala/2)*2);
   const dest=salida.getContext('2d');stream=salida.captureStream(24);
   recorder=new MediaRecorder(stream,{mimeType:mime,videoBitsPerSecond:1800000});
   return new Promise((ok,fail)=>{
    const chunks=[];let raf=0,timer=0,done=false;
    const terminar=(err,b)=>{if(done)return;done=true;cancelAnimationFrame(raf);clearTimeout(timer);inicioClip=null;abortRender=null;stream?.getTracks().forEach(t=>t.stop());if(recorder.state==='recording')recorder.stop();err?fail(err):ok(b);};
    recorder.ondataavailable=e=>{if(e.data.size)chunks.push(e.data);};
    recorder.onerror=()=>terminar(Error('No se pudo grabar el clip animado.'));
    recorder.onstop=()=>{const type=recorder.mimeType.startsWith('video/mp4')?'video/mp4':'video/webm';const b=new Blob(chunks,{type});terminar(b.size?null:Error('Clip vacío.'),b);};
    abortRender=()=>terminar(Error('Exportación cancelada.'));
    inicioClip=performance.now();
    const tick=()=>{if(done||closed)return;render();dest.drawImage(canvas,0,0,salida.width,salida.height);if(performance.now()-inicioClip>=duracionFotoAnimada*1000){if(recorder.state==='recording')recorder.stop();return;}raf=requestAnimationFrame(tick);};
    render();dest.drawImage(canvas,0,0,salida.width,salida.height);recorder.start(250);raf=requestAnimationFrame(tick);
    timer=setTimeout(()=>terminar(Error('Se agotó el tiempo de exportación.')),16000);
   });
  }
  return await new Promise(resolve=>{
   const finish=f=>{limpiar();resolve(f);};
   const cancel=btn('Cancelar',()=>finish(null));
   const save=btn('Aplicar cambios',async()=>{
    if(recording)return;if(cargandoAnimados){msg('Esperá a que termine de cargar el sticker.');return;}recording=true;save.disabled=true;
    for(const el of controls.querySelectorAll('button,input,select'))el.disabled=true;if(playback)playback.disabled=true;
    try{
     const clip=video||tieneAnimados();msg(clip?'Exportando en tu dispositivo. Mantené esta pantalla abierta…':'Preparando imagen…');
     await Promise.all(objects.filter(o=>o.text).map(async o=>{try{await cargarFuente(o.fuente,o.text);}catch{ o.fuente='sistema'; }}));if(closed)return;
     render();let b=video?await exportVideo():clip?await exportFotoAnimada():await blobCanvas(canvas);
     if(closed)return;
     if(clip&&b.type==='video/webm'){const fix=await cargarScript('npm/fix-webm-duration@1.0.6/fix-webm-duration.js','ysFixWebmDuration');b=await new Promise((ok,fail)=>{const timer=setTimeout(()=>fail(Error('No se pudo corregir la duración WebM.')),12000);fix(b,(video?source.duration:duracionFotoAnimada)*1000,result=>{clearTimeout(timer);ok(result);},{logger:false});});}
     if(closed)return;const type=b.type==='video/mp4'?'mp4':clip?'webm':'jpg';const f=fileFinal(b,file.name.replace(/\.[^.]+$/,'')+'-mimos.'+type);validarArchivo(f,!clip);finish(f);
    }catch(e){if(closed)return;msg(e.message+' Podés cancelar y conservar el original.');if(video){save.disabled=true;source.pause();cancelAnimationFrame(anim);stream?.getTracks().forEach(t=>t.stop());audio?.close().catch(()=>{});}else{save.disabled=false;for(const el of controls.querySelectorAll('button,input,select'))el.disabled=false;sync();}recording=false;}
   },{class:'btn mimo-media-apply'});
   const panels=[
    ['Filtros',h('section',{class:'mimo-media-panel'},campo('Filtro',fselect),ajustes,h('div',{class:'mimo-media-inline'},auto,smart))],
    ['Texto',h('section',{class:'mimo-media-panel'},textRow)],
    ['Stickers',h('section',{class:'mimo-media-panel'},campo('Colección',packSelect),packNotice,packGrid)],
    ['Elementos',h('section',{class:'mimo-media-panel'},campo('Elemento',layerSelect),campo('Tamaño',size),campo('Giro',rotate),remove)]
   ];
   const panelScroll=h('div',{class:'mimo-media-panel-scroll'},...panels.map(p=>p[1]));
   const tabButtons=panels.map(([name],i)=>btn(name,()=>mostrarPanel(i),{'aria-pressed':String(i===0)}));
   function mostrarPanel(i){panels.forEach((p,j)=>{p[1].hidden=i!==j;tabButtons[j].setAttribute('aria-pressed',String(i===j));});panelScroll.scrollTop=0;}
   const tabs=h('div',{class:'mimo-media-tabs',role:'group','aria-label':'Herramientas de edición'},...tabButtons);
   const controls=h('div',{class:'mimo-media-controls'},tabs,panelScroll);
   mostrarPanel(0);
   const stageBox=h('div',{class:'mimo-media-stage'},canvas,playback);
   const workspace=h('div',{class:'mimo-media-workspace'},stageBox,controls);
   const footer=h('div',{class:'mimo-media-footer'},status,h('small',{},video?'Video editado: hasta 30 s.':'JPEG o clip de 6 s con stickers animados.'),h('a',{href:'./licencias-multimedia.html',target:'_blank',rel:'noopener'},'Licencias'),save);
   dialog=h('dialog',{class:'mimo-media-dialog','aria-label':'Editar multimedia'},h('div',{class:'mimo-media-head'},h('h2',{},video?'Editar video':'Editar foto'),cancel),workspace,footer);
   dialog.addEventListener('cancel',e=>{e.preventDefault();finish(null);});document.body.append(dialog);dialog.showModal();render();
   // Carga perezosa: el editor básico funciona aunque el CDN no responda.
   if(!video)fabric().then(f=>{if(!closed&&!recording){photoEngine=f;f.filterBackend=new f.Canvas2dFilterBackend();cambiarFiltro();}}).catch(()=>{if(!closed&&!supportsFilter)msg('Filtros no disponibles sin la biblioteca.');});
   konva().then(k=>{if(!closed&&!recording){engine=k;actualizar();}}).catch(()=>{});
  });
 }catch(e){limpiar();throw e;}
}
