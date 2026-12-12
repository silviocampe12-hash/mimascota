// Un solo catálogo para la publicidad y todos los indicadores de carga de Mimos.
(() => {
  'use strict';
  const especies=Object.freeze(['perro','gato','caballo','vaca','paloma','tortuga','perro-pelota','gato-jugando']);
  const juegos=new Set(['perro-pelota','gato-jugando']);
  const plazo=tipo=>juegos.has(tipo)?4100:2400;
  const especie=tipo=>tipo==='perro-pelota'?'perro':tipo==='gato-jugando'?'gato':tipo;
    const reducir=matchMedia('(prefers-reduced-motion: reduce)');
  const elegir=(lista)=>lista[Math.floor(Math.random()*lista.length)];
  const otro=(anterior)=>elegir(especies.filter(e=>especie(e)!==especie(anterior)));
  let ultimaEscena=null,ultimaCarga=null;
  function pareja(){
    const normales=especies.filter(a=>!juegos.has(a));
    const posibles=normales.flatMap(a=>normales.filter(b=>especie(a)!==especie(b)).map(b=>[a,b]));
    // Dos escenas de juego individuales, con peso suficiente para aparecer regularmente.
    for(const j of juegos)for(let i=0;i<5;i++)posibles.push([j]);
    const clave=p=>p.slice().sort().join(',');
    const p=elegir(posibles.filter(p=>clave(p)!==ultimaEscena));
    ultimaEscena=clave(p);return p;
  }
  function primero(){ultimaCarga=otro(ultimaCarga);return ultimaCarga;}
  function animal(tipo){if(!especies.includes(tipo))throw Error('Animal desconocido');return '<span class="mimo-animal-loading mimo-animal--'+tipo+'" aria-hidden="true"></span>';}
  const arcade=['brin','lumo','piki','gota'];
  const nuevos=['perrito','gatito','conejo','pollito','tortuguita','fantasia'];
  const mascotaArcade=()=>Math.random()<.55?'./Imágenes/tiendas/naranja/mascotas/'+elegir(nuevos)+'.webp':'./Imágenes/tiendas/mascotas/arcade/'+elegir(arcade)+'.svg';
  function duo(){
    const p=pareja(),catalogos=document.querySelector('nav.mimo-nav [data-nav="catalogos"][aria-current="page"]')||/^#(?:catalogo|tienda)(?:\/|$)/.test(location.hash);
    // Cada compañero tiene un sprite original de respaldo al cambiar de sección.
    const extra=catalogos&&p.length===2&&Math.random()<.40?Math.floor(Math.random()*2):-1;
    return p.map((tipo,i)=>'<span class="mimo-runner'+(juegos.has(tipo)?' mimo-runner--juego mimo-runner--'+tipo:'')+(i===extra?' mimo-runner--arcade':'')+'">'+animal(tipo)+(i===extra?'<img class="mimo-arcade-pet" alt="" src="'+mascotaArcade()+'">':'')+'</span>').join('');
  }
  function carga(){const tipo=primero();return '<div class="mimo-carga-animales" data-mimo-rotar="'+tipo+'" aria-hidden="true">'+animal(tipo)+'</div>';}
  const plazos=new WeakMap();
  function indicador(nodo){
    if(!nodo||nodo.querySelector(':scope > [data-mimo-rotar]'))return nodo;
    const e=document.createElement('span'),tipo=primero();
    e.className='mimo-indicador-animal';e.dataset.mimoRotar=tipo;e.setAttribute('aria-hidden','true');e.innerHTML=animal(tipo);
    nodo.prepend(e);return nodo;
  }
  function rotar(ahora=performance.now()){
    if(document.hidden||reducir.matches)return;
    for(const el of document.querySelectorAll('[data-mimo-rotar]')){
      if(!el.getClientRects().length||el.closest('[hidden]')){plazos.delete(el);continue;}
      if(!plazos.has(el)){plazos.set(el,ahora+plazo(el.dataset.mimoRotar));continue;}
      if(ahora<plazos.get(el))continue;
      const tipo=otro(el.dataset.mimoRotar);el.dataset.mimoRotar=tipo;el.innerHTML=animal(tipo);
      plazos.set(el,ahora+plazo(el.dataset.mimoRotar));
    }
  }
  // La pareja cambia al comenzar el siguiente ciclo, cuando está fuera de pantalla.
  document.addEventListener('animationiteration',e=>{
    if(e.animationName==='mimo-carrera-perros'&&e.target.matches('.mimo-carrera-publicitaria'))e.target.innerHTML=duo();
  });
  // Estados dinámicos ya existentes: solo mensajes breves de carga de la interfaz.
  const estadoCarga=/^(?:Conectando|Cargando|Consultando|Buscando|Guardando|Procesando|Enviando|Verificando)(?: [\p{L}\p{N} -]+)?(?:…|\.\.\.)$/u;
  function revisarEstado(nodo){
    if(nodo.nodeType!==1||!nodo.matches('[role="status"],#status,#aviso'))return;
    const hijos=[...nodo.children];
    if(hijos.length)return; // No tocar pantallas de carga ni controles que ya contienen contenido.
    if(estadoCarga.test(nodo.textContent.trim()))indicador(nodo);
  }
  function revisarArbol(nodo){
    if(nodo.nodeType!==1)return;
    revisarEstado(nodo);nodo.querySelectorAll('[role="status"],#status,#aviso').forEach(revisarEstado);
  }
  const observer=new MutationObserver(records=>{
    for(const r of records){
      const target=r.target.nodeType===1?r.target:r.target.parentElement;
      if(target)revisarEstado(target);
      for(const n of r.addedNodes)revisarArbol(n);
    }
  });
  observer.observe(document.body,{childList:true,subtree:true,characterData:true});
  revisarArbol(document.body);
  setInterval(rotar,200);
  // Preparar los ocho archivos locales antes de que entre la publicidad.
  for(const tipo of especies){const img=new Image();img.src='./icons/loading/'+tipo.replaceAll('-','_')+'.svg';}
  globalThis.MimoAnimales=Object.freeze({especies,animal,duo,carga,indicador});
})();
