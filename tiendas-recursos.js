// Catálogo local de piezas SVG. Sólo valores enumerados pueden construir rutas.
export const PIEZAS={"carteles":[["madera","Enmarcado"],["liso","Rectangular"],["redondo","Redondeado"],["oval","Ovalado"],["clasico","Clásico"],["arco","Arco"],["colgante","Colgante"],["cinta","Cinta"]],"marquesinas":[["crema","Ondulada"],["rayado","Rayada"],["recto","Recta"],["trapecio","Trapezoidal"],["ondas","Ondas"],["domo","Domo"],["compacta","Compacta"],["vintage","Vintage"]],"vidrieras":[["recta","Rectangular"],["doble","Doble"],["arco","Arqueada"],["moderna","Moderna"],["mirador","Mirador"],["panelada","Panelada"]],"puertas":[["vidrio","Vidrio"],["madera","Madera"],["arco","Arqueada"],["doble","Doble"],["moderna","Corrediza"],["acogedora","Acogedora"]],"items":[["bolsa","Alimento"],["caja","Caja"],["frasco","Premios"],["correa","Correa"],["cama","Cama"],["torre","Rascador"],["pelota","Pelota"],["cepillo","Cepillo"]],"decoraciones":[["maceta","Maceta"],["farol","Farol"],["banderines","Banderines"],["felpudo","Felpudo"],["pizarra","Pizarra"],["estante","Estante"],["huella","Huella"],["banco","Banco"]],"marcos":[["ninguno","Sin moldura"],["clasico","Moldura clásica"],["panel","Panel inferior"],["columnas","Columnas"]]};
const DIM={"carteles":[300,90],"marquesinas":[300,85],"vidrieras":[220,150],"puertas":[100,160],"items":[100,100],"decoraciones":[100,100],"marcos":[300,140]};
export const ESTILOS=[['clasico','Mimos naranja y crema'],['lapiz','Ilustraciones originales · lápiz'],['vector-clasico','Vector clásico'],['vector-lapiz','Vector lápiz']];
export const FUENTES=[['mimos','Mimos redondeada'],['nunito','Nunito'],['serif','Clásica serif'],['sans','Moderna'],['mono','Retro digital'],['cursiva','Manuscrita']];
export const COLORES={terracota:['#a9573e','#f2c8a5'],salvia:['#536c50','#d7dfbd'],azul:['#466477','#bed8dc'],arena:['#8c6539','#f5db9e']};
export const hex=v=>typeof v==='string'&&/^#[0-9a-f]{6}$/i.test(v)?v:'';

// Las ilustraciones son los recortes transparentes de las láminas originales.
// No se alteran sus archivos: el color personalizado es una variante local.
export const ILUSTRACIONES={"clasico-ilustrado":{"marquesinas":["rayado","crema","trapecio","domo","ondas","compacta","recto","vintage"],"carteles":["clasico","redondo","oval","madera","arco"],"vidrieras":["recta","mirador","arco","doble","moderna"],"puertas":["arco","doble","vidrio","madera","moderna"],"marcos":["columnas","clasico","panel"],"items":["bolsa","caja","frasco","correa","cama","torre","pelota","cepillo"],"decoraciones":["maceta","farol","banderines","felpudo","pizarra","estante","huella"]},"lapiz-ilustrado":{"marquesinas":["crema","ondas","rayado","domo"],"carteles":["clasico","oval","madera","arco"],"vidrieras":["recta","arco","mirador"],"puertas":["arco","doble","madera"],"marcos":["clasico","panel"],"items":["bolsa","caja","frasco","correa","cama","torre","pelota","cepillo"],"decoraciones":["maceta","farol","banderines","felpudo","pizarra","estante"]}};
export const NARANJA={"marquesinas":["rayado","domo","trapecio","ondas","compacta","recto","vintage","crema"],"carteles":["liso","redondo","oval","arco","colgante","madera","cinta","clasico"],"vidrieras":["recta","doble","arco","mirador","moderna","panelada"],"puertas":["vidrio","madera","arco","doble","moderna","acogedora"],"decoraciones":["maceta","farol","banderines","felpudo","pizarra","estante","huella","banco"],"items":["bolsa","caja","frasco","correa","cama","torre","pelota","cepillo"]};
const aliasAnterior={colgante:'clasico',cinta:'redondo',panelada:'doble',acogedora:'arco',banco:'estante'};
const cacheIlustradas=new Map();
const rgb=h=>[1,3,5].map(i=>parseInt(h.slice(i,i+2),16));
function recolorearImagen(im,primario,secundario,clave){
 const c=document.createElement('canvas');c.width=im.naturalWidth;c.height=im.naturalHeight;
 const ctx=c.getContext('2d',{willReadFrequently:true});if(!ctx||!c.width||!c.height)return;
 ctx.drawImage(im,0,0);const data=ctx.getImageData(0,0,c.width,c.height),a=data.data;
 const p=primario?rgb(primario):null,s=secundario?rgb(secundario):null;
 const lum=(r,g,b)=>.2126*r+.7152*g+.0722*b;
 for(let i=0;i<a.length;i+=4){
  if(a[i+3]<8)continue;const r=a[i],g=a[i+1],b=a[i+2],hi=Math.max(r,g,b),lo=Math.min(r,g,b),l=lum(r,g,b);
  // Selecciona sólo naranjas/maderas y cremas; conserva vegetación, vidrio frío y contornos.
  if(!(r>=g&&g>=b&&r-b>8)||l<45)continue;
  const cream=l>170&&hi-lo<90,target=cream?s:p;if(!target)continue;
  const ref=cream?214:145,delta=(l-ref)*.82,amount=Math.min(1,(r-b)/24)*.9;
  for(let k=0;k<3;k++)a[i+k]=Math.max(0,Math.min(255,a[i+k]*(1-amount)+(target[k]+delta)*amount));
 }
 ctx.putImageData(data,0,0);
 const result=c.toDataURL('image/webp',.93);if(cacheIlustradas.size>=100)cacheIlustradas.delete(cacheIlustradas.keys().next().value);
 cacheIlustradas.set(clave,result);im.src=result;
}
function imagenIlustrada(cat,id,estilo,primario,secundario){
 const nueva=estilo==='clasico'&&NARANJA[cat]?.includes(id);
 const familia=nueva?'naranja':estilo==='clasico'?'clasico-ilustrado':estilo==='lapiz'?'lapiz-ilustrado':'';
 if(!nueva&&!ILUSTRACIONES[familia]?.[cat]?.includes(id))return null;
 const url='./Imágenes/tiendas/'+familia+'/'+cat+'/'+id+'.webp?v=1';
 const im=document.createElement('img');im.className='paseo-pieza pieza-'+cat+' pieza-ilustrada';im.alt='';im.decoding='async';im.dataset.piezaId=id;im.dataset.familia=familia;
 const cortes={vidrieras:{recta:.365,doble:.365,mirador:.31},puertas:{vidrio:.325,madera:.325,doble:.31,acogedora:.31}};
 if(nueva&&cortes[cat]?.[id])im.dataset.recorteToldo=String(cortes[cat][id]);
 // La combinación terracota inicial usa los colores de las láminas sin modificaciones.
 const p=hex(primario)&&primario!==(nueva?'#ff922e':'#a9573e')?primario:'',s=hex(secundario)&&secundario!==(nueva?'#fce2be':'#f2c8a5')?secundario:'';
 const clave=url+'|'+p+'|'+s;
 if(p||s){const cached=cacheIlustradas.get(clave);if(cached){im.src=cached;return im;}im.addEventListener('load',()=>{try{recolorearImagen(im,p,s,clave)}catch(e){console.warn('No se pudo aplicar color a la ilustración',e)}},{once:true});}
 im.src=url;return im;
}

export function pieza(cat,id,estilo,primario='',secundario=''){
 if(!PIEZAS[cat]?.some(([k])=>k===id)||id==='ninguno')return null;
 const ilustracion=imagenIlustrada(cat,id,estilo,primario,secundario);if(ilustracion){if(cat==='marcos'&&id==='columnas'){const par=document.createElement('span');par.className='paseo-pieza pieza-columnas-ilustradas';par.append(ilustracion,imagenIlustrada(cat,id,estilo,primario,secundario));return par;}return ilustracion;}
 if(aliasAnterior[id])id=aliasAnterior[id];
 const ns='http://www.w3.org/2000/svg',svg=document.createElementNS(ns,'svg'),use=document.createElementNS(ns,'use');
 svg.setAttribute('viewBox','0 0 '+DIM[cat].join(' '));svg.setAttribute('preserveAspectRatio', ['carteles','marquesinas','marcos'].includes(cat)?'none':'xMidYMax meet');
 svg.setAttribute('class','paseo-pieza pieza-'+cat);svg.setAttribute('aria-hidden','true');svg.setAttribute('focusable','false');
 if(hex(primario))svg.style.setProperty('--pc-primario',primario);if(hex(secundario))svg.style.setProperty('--pc-secundario',secundario);
 use.setAttribute('href','./Imágenes/tiendas/'+(['lapiz','vector-lapiz'].includes(estilo)?'lapiz':'clasico')+'/'+cat+'/'+id+'.svg?v=1#art');
 svg.append(use);return svg;
}
