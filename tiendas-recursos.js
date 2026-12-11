// Catálogo local de piezas SVG. Sólo valores enumerados pueden construir rutas.
export const PIEZAS={"carteles":[["madera","Enmarcado"],["liso","Rectangular"],["redondo","Redondeado"],["oval","Ovalado"],["clasico","Clásico"],["arco","Arco"]],"marquesinas":[["crema","Ondulada"],["rayado","Rayada"],["recto","Recta"],["trapecio","Trapezoidal"],["ondas","Ondas"],["domo","Domo"],["compacta","Compacta"],["vintage","Vintage"]],"vidrieras":[["recta","Rectangular"],["doble","Doble"],["arco","Arqueada"],["moderna","Moderna"],["mirador","Mirador"]],"puertas":[["vidrio","Vidrio"],["madera","Madera"],["arco","Arqueada"],["doble","Doble"],["moderna","Corrediza"]],"items":[["bolsa","Alimento"],["caja","Caja"],["frasco","Premios"],["correa","Correa"],["cama","Cama"],["torre","Rascador"],["pelota","Pelota"],["cepillo","Cepillo"]],"decoraciones":[["maceta","Maceta"],["farol","Farol"],["banderines","Banderines"],["felpudo","Felpudo"],["pizarra","Pizarra"],["estante","Estante"],["huella","Huella"]],"marcos":[["ninguno","Sin moldura"],["clasico","Moldura clásica"],["panel","Panel inferior"],["columnas","Columnas"]]};
const DIM={"carteles":[300,90],"marquesinas":[300,85],"vidrieras":[220,150],"puertas":[100,160],"items":[100,100],"decoraciones":[100,100],"marcos":[300,140]};
export const ESTILOS=[['clasico','Clásico v30'],['lapiz','Lápiz ilustrado']];
export const FUENTES=[['mimos','Mimos redondeada'],['nunito','Nunito'],['serif','Clásica serif'],['sans','Moderna'],['mono','Retro digital'],['cursiva','Manuscrita']];
export const COLORES={terracota:['#a9573e','#f2c8a5'],salvia:['#536c50','#d7dfbd'],azul:['#466477','#bed8dc'],arena:['#8c6539','#f5db9e']};
export const hex=v=>typeof v==='string'&&/^#[0-9a-f]{6}$/i.test(v)?v:'';
export function pieza(cat,id,estilo,primario='',secundario=''){
 if(!PIEZAS[cat]?.some(([k])=>k===id)||id==='ninguno')return null;
 const ns='http://www.w3.org/2000/svg',svg=document.createElementNS(ns,'svg'),use=document.createElementNS(ns,'use');
 svg.setAttribute('viewBox','0 0 '+DIM[cat].join(' '));svg.setAttribute('preserveAspectRatio', ['carteles','marquesinas','marcos'].includes(cat)?'none':'xMidYMax meet');
 svg.setAttribute('class','paseo-pieza pieza-'+cat);svg.setAttribute('aria-hidden','true');svg.setAttribute('focusable','false');
 if(hex(primario))svg.style.setProperty('--pc-primario',primario);if(hex(secundario))svg.style.setProperty('--pc-secundario',secundario);
 use.setAttribute('href','./Imágenes/tiendas/'+(estilo==='lapiz'?'lapiz':'clasico')+'/'+cat+'/'+id+'.svg?v=1#art');
 svg.append(use);return svg;
}
