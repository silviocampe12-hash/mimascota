import {h} from './seguridad.js?v=15';
import {directorio,urlFoto} from './servicios-v301-api.js?v=30.1';
const sectores=[['todos','Avenida principal','Todas las vidrieras','✦'],['alimentos','Alimentos','Nutrición y premios','♧'],['accesorios','Accesorios','Paseo, juegos y descanso','◇'],['higiene','Higiene','Cuidado cotidiano','✧'],['salud','Salud y servicios','Espacio para futuros locales','♡']];
const colores=['terracota','salvia','azul','arena'];
const norm=v=>String(v??'').normalize('NFD').replace(/[\u0300-\u036f]/g,'').toLowerCase().trim();
const categoria=n=>/alimento|snack|comida|premio|nutricion/.test(norm(n))?'alimentos':/arena|higiene|shampoo|limpieza/.test(norm(n))?'higiene':/veterinari|consulta|servicio|vacuna/.test(norm(n))?'salud':'accesorios';
const pesos=new Intl.NumberFormat('es-AR',{style:'currency',currency:'ARS',maximumFractionDigits:0});
const tipo=n=>/alimento|snack|arena/.test(norm(n))?'bolsa':/rascador/.test(norm(n))?'torre':/cama/.test(norm(n))?'cama':/correa/.test(norm(n))?'correa':'caja';
function dibujo(p){const n=typeof p==='string'?p:p.nombre;return h('img',{src:urlFoto(p?.foto)||'./Imágenes/catalogos/'+tipo(n)+'.svg',alt:'',loading:'lazy'});}
function agrupar(productos){const m=new Map();for(const p of productos){if(!p||typeof p.nombre!=='string'||!p.nombre.trim())continue;const marca=String(p.marca||'Sin marca').trim()||'Sin marca',k=norm(marca);if(!m.has(k))m.set(k,{nombre:marca,productos:[],id:k});m.get(k).productos.push({...p,categoria:categoria(p.nombre)});}return [...m.values()].map((l,i)=>({...l,color:colores[i%colores.length],sectores:[...new Set(l.productos.map(p=>p.categoria))]}));}
// Configuración compartida entre editor y paseo. Valores acotados para CSS sin estilos inline.
export const FACHADA_OPCIONES={
 cartel:[['madera','Original enmarcado'],['liso','Rectangular'],['redondo','Bordes redondeados'],['oval','Ovalado'],['clasico','Clásico']],
 toldo:[['crema','Ondulado original'],['rayado','Rayado'],['recto','Recto'],['trapecio','Trapezoidal'],['ondas','Ondulado de color']],
 color:[['terracota','Terracota'],['salvia','Verde salvia'],['azul','Azul'],['arena','Arena']],
 materialCartel:[['madera','Madera'],['metal','Metal'],['pintado','Pintado'],['pizarra','Pizarra']],
 materialToldo:[['tela','Tela'],['lona','Lona'],['metal','Metal']],
 materialPared:[['revoque','Revoque'],['ladrillo','Ladrillo'],['madera','Madera'],['piedra','Piedra']]
};
export const FACHADA_MEDIDAS={
 anchoCartel:{min:60,max:100,paso:5,def:100,unidad:'%'},
 altoCartel:{min:35,max:80,paso:5,def:45,unidad:' px'},
 largoToldo:{min:70,max:100,paso:5,def:100,unidad:'%'},
 altoToldo:{min:15,max:55,paso:5,def:25,unidad:' px'}
};
const opcionFachada=(k,v,def)=>FACHADA_OPCIONES[k].some(([x])=>x===v)?v:def;
const medidaFachada=(k,v)=>{
 const {min,max,paso,def}=FACHADA_MEDIDAS[k],n=Number(v);
 return v==null||v===''||!Number.isFinite(n)?def:Math.max(min,Math.min(max,min+Math.round((n-min)/paso)*paso));
};
export function normalizarFachada(f={},colorAlternativo='terracota'){
 f=f&&typeof f==='object'&&!Array.isArray(f)?f:{};
 const cartel=opcionFachada('cartel',f.cartel,'madera');
 return {cartel,toldo:opcionFachada('toldo',f.toldo,'crema'),
  color:opcionFachada('color',f.color,colores.includes(colorAlternativo)?colorAlternativo:'terracota'),
  materialCartel:opcionFachada('materialCartel',f.materialCartel,cartel==='madera'?'madera':'pintado'),
  materialToldo:opcionFachada('materialToldo',f.materialToldo,'tela'),
  materialPared:opcionFachada('materialPared',f.materialPared,'revoque'),
  ...Object.fromEntries(Object.keys(FACHADA_MEDIDAS).map(k=>[k,medidaFachada(k,f[k])])),
  abierto:f.abierto!==false,logo:typeof f.logo==='string'?f.logo:''
 };
}
export function fachadaVista(l,alEntrar,vistaLuz='auto'){
 const f=normalizarFachada(l.fachada,l.color),{color,cartel,toldo,materialCartel,materialToldo,materialPared}=f,logo=urlFoto(f.logo),destacados=l.productos.filter(p=>p.destacado),vitrina=(destacados.length?destacados:l.productos).slice(0,3);
 const originalCartel=cartel==='madera'&&materialCartel==='madera',originalToldo=toldo==='crema'&&materialToldo==='tela';
 const cartelNodo=h('div',{class:'paseo-cartel paseo-cartel-'+(originalCartel?'madera':cartel==='madera'?'redondo':cartel)+(originalCartel?' paseo-cartel-original':' paseo-cartel-css')},originalCartel?h('img',{class:'paseo-cartel-fondo',src:'./Imágenes/tiendas/cartel-madera-1.png',alt:''}):null,h('span',{class:'paseo-cartel-texto'},logo?h('img',{class:'paseo-cartel-logo',src:logo,alt:''}):h('span',{class:'paseo-marca-icono','aria-hidden':'true'},l.nombre.slice(0,1).toUpperCase()),h('strong',{},l.nombre)));
 const toldoNodo=originalToldo?h('img',{class:'paseo-toldo-imagen',src:'./Imágenes/tiendas/marquesina-toldo-crema.png',alt:''}):h('div',{class:'paseo-toldo paseo-toldo-'+(toldo==='crema'?'ondas':toldo),'aria-hidden':'true'});
 const atributos={'data-ancho-cartel':f.anchoCartel,'data-alto-cartel':f.altoCartel,'data-largo-toldo':f.largoToldo,'data-alto-toldo':f.altoToldo,'data-material-cartel':materialCartel,'data-material-toldo':materialToldo,'data-material-pared':materialPared,'data-abierto':String(f.abierto),'data-vista-luz':['dia','noche'].includes(vistaLuz)?vistaLuz:'auto'};
 return h(alEntrar?'button':'div',{...(alEntrar?{type:'button',onclick:alEntrar,'aria-label':'Entrar a '+l.nombre+(f.abierto?'':' (cerrado)')}:{}),...atributos,class:'paseo-local paseo-'+color},cartelNodo,toldoNodo,h('div',{class:'paseo-fachada'},h('div',{class:'paseo-vidriera'},...vitrina.map(p=>h('div',{class:'paseo-exhibicion'},dibujo(p),h('span',{},p.nombre))),!vitrina.length?h('small',{},'Tu vidriera'):null),h('div',{class:'paseo-puerta','aria-hidden':'true'},h('span',{},f.abierto?'TIENDA':'CERRADO'),h('i',{}))),h('div',{class:'paseo-vereda','aria-hidden':'true'}),h('div',{class:'paseo-local-pie'},h('span',{},h('small',{},l.ciudad||'Demostración'),h('strong',{},l.productos.length+' productos'),!f.abierto?h('small',{class:'paseo-estado-cerrado'},'Local cerrado'):null),alEntrar?h('span',{class:'paseo-entrar'},'Entrar →'):null));
}
export function paseoComercial(productos=[]){
 let locales=agrupar(Array.isArray(productos)?productos:[]);let sector='todos',busqueda='',local=null;const raiz=h('section',{class:'paseo-comercial','aria-label':'Paseo comercial de Mimos'});
 const contenido=h('div',{class:'paseo-contenido'}),barra=h('div',{class:'paseo-busqueda'}),resultados=h('div',{class:'paseo-resultados','aria-live':'polite'});
 const input=h('input',{type:'search',placeholder:'Buscar marca o producto','aria-label':'Buscar marca o producto',oninput:e=>{busqueda=e.target.value;pintarLocales();}});
 barra.append(h('span',{'aria-hidden':'true'},'⌕'),input);
 const nav=h('nav',{class:'paseo-sectores','aria-label':'Sectores del paseo'});
 const botones=sectores.map(([id,t,sub,ico])=>h('button',{type:'button','aria-pressed':String(id===sector),onclick:()=>{sector=id;for(const [i,b] of botones.entries())b.setAttribute('aria-pressed',String(sectores[i][0]===id));pintarLocales();}},h('span',{class:'paseo-sector-icono','aria-hidden':'true'},ico),h('strong',{},t),h('small',{},sub)));
 nav.append(...botones);
 const portada=h('header',{class:'paseo-portada'},h('div',{},h('small',{},'MIMOS · PASEO DE COMPRAS'),h('h2',{},'Un paseo entre vidrieras'),h('p',{},'Recorré los locales y descubrí todo para tus mascotas.')),h('img',{src:'./Imágenes/catalogos/paseo.svg',alt:'Ilustración de una avenida comercial'}));
 const aviso=h('p',{class:'paseo-aviso'},'Locales de ejemplo identificados como Demostración. Los comercios aprobados pueden publicar su catálogo; los pedidos se coordinan con el comercio.');
 function escaparate(l){return fachadaVista(l,()=>abrir(l));}
 function pintarLocales(){const q=norm(busqueda);const ls=locales.filter(l=>(sector==='todos'||l.sectores.includes(sector))&&(!q||norm(l.nombre).includes(q)||l.productos.some(p=>norm(p.nombre).includes(q))));const nombre=sectores.find(x=>x[0]===sector)?.[1]||'Avenida principal';resultados.replaceChildren(h('div',{class:'paseo-encabezado'},h('div',{},h('small',{},'ESTÁS RECORRIENDO'),h('h3',{},nombre)),h('span',{},ls.length+' '+(ls.length===1?'local':'locales'))),ls.length?h('div',{class:'paseo-avenida'},...ls.map(escaparate)):h('div',{class:'paseo-vacio'},h('strong',{},q?'No encontramos coincidencias':'Próximamente más vidrieras'),h('p',{},q?'Probá con otro nombre o producto.':'Este sector todavía no tiene locales de demostración.'),h('button',{type:'button',onclick:()=>{sector='todos';busqueda='';input.value='';botones.forEach((b,i)=>b.setAttribute('aria-pressed',String(i===0)));pintarLocales();}},'Volver a la avenida principal')));}
 function abrir(l){local=l;const volver=h('button',{type:'button',class:'paseo-volver',onclick:principal},'← Volver al paseo');contenido.replaceChildren(volver,h('header',{class:'paseo-interior paseo-'+l.color},h('small',{},'ESTÁS EN EL LOCAL'),h('h2',{},l.nombre),h('p',{},l.real?(l.descripcion||'Explorá los productos del local.'):'Explorá su catálogo de demostración.')),l.real?h('p',{class:'paseo-aviso'},'Contacto comercial: '+(l.contacto||'Sin contacto publicado')):aviso,h('div',{class:'paseo-productos'},...l.productos.map(p=>h('article',{class:'paseo-producto'},h('div',{class:'paseo-producto-img'},dibujo(p)),h('small',{},l.real?(p.categoria||'Producto'):'Producto ilustrativo'),h('h3',{},p.nombre),h('strong',{},p.precio!=null&&Number.isFinite(Number(p.precio))&&Number(p.precio)>=0?pesos.format(Number(p.precio)):'Precio no disponible')))));raiz.closest('main')?.scrollTo(0,0);volver.focus();}
 function principal(){local=null;contenido.replaceChildren(portada,aviso,barra,nav,resultados);pintarLocales();raiz.closest('main')?.scrollTo(0,0);}
 raiz.append(contenido);principal();
 directorio('comercio').then(xs=>{if(!raiz.isConnected)return;const reales=xs.map(e=>({...e,real:true,productos:e.ofertas.filter(o=>o.tipo==='comercio').map(o=>({...o,categoria:['alimentos','accesorios','higiene','salud'].includes(o.categoria)?o.categoria:categoria(o.nombre)}))})).map(e=>({...e,sectores:[...new Set(e.productos.map(p=>p.categoria))]}));locales=[...reales,...locales];if(!local)pintarLocales();}).catch(e=>{aviso.textContent+=' No se pudo consultar el catálogo publicado: '+e.message;});
 return raiz;
}
