// Un solo catálogo para la publicidad y todos los indicadores de carga de Mimos.
(() => {
  'use strict';
  const especies=Object.freeze(['perro','gato','caballo','vaca','paloma','tortuga','perro-pelota','gato-ovillo','caballo-alzado','vaca-pasto','paloma-picoteando','tortuga-caparazon']);
  // Cada variante conserva la especie de su sprite original.
  const especie=tipo=>tipo?.split('-')[0];
  const intervalo=2400;
  const reducir=matchMedia('(prefers-reduced-motion: reduce)');
  const elegir=(lista)=>lista[Math.floor(Math.random()*lista.length)];
  const otro=(anterior)=>elegir(especies.filter(e=>especie(e)!==especie(anterior)));
  let ultimaPareja=null,ultimaCarga=null;
  function pareja(){
    const posibles=especies.flatMap(a=>especies.filter(b=>especie(a)!==especie(b)).map(b=>[a,b]));
    const p=elegir(posibles.filter(([a,b])=>!ultimaPareja||!ultimaPareja.includes(especie(a))||!ultimaPareja.includes(especie(b))));
    ultimaPareja=p.map(especie);return p;
  }
  function primero(){ultimaCarga=otro(ultimaCarga);return ultimaCarga;}
  function animal(tipo){if(!especies.includes(tipo))throw Error('Animal desconocido');return '<span class="mimo-animal-loading mimo-animal--'+tipo+'" aria-hidden="true"></span>';}
  function duo(){return pareja().map(tipo=>'<span class="mimo-runner">'+animal(tipo)+'</span>').join('');}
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
      if(!plazos.has(el)){plazos.set(el,ahora+intervalo);continue;}
      if(ahora<plazos.get(el))continue;
      const tipo=otro(el.dataset.mimoRotar);el.dataset.mimoRotar=tipo;el.innerHTML=animal(tipo);
      plazos.set(el,ahora+intervalo);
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
  // Preparar los doce archivos locales antes de que entre la publicidad.
  for(const tipo of especies){const img=new Image();img.src='./icons/loading/'+tipo.replaceAll('-','_')+'.svg';}
  globalThis.MimoAnimales=Object.freeze({especies,animal,duo,carga,indicador});
})();
