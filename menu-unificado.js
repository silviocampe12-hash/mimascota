// Navegación única para todas las páginas de Mimos.
// La plantilla se define una sola vez: las páginas solo contienen <nav class="mimo-nav">.
(() => {
  'use strict';
  const nav = document.querySelector('nav.mimo-nav');
  if (!nav) return;
  const home = location.pathname.endsWith('/') || location.pathname.endsWith('/index.html');
  const route = (hash) => home ? '#' + hash : './#' + hash;
  const icon = {
    home: '<path d="m3 11 9-8 9 8v10H3z"/><path d="M9 21v-7h6v7"/>',
    walk: '<path d="M3 20h18M5 18c1-4 2-6 4-6s3 2 4 2 3-2 6-3"/><circle cx="7" cy="7" r="2"/><path d="m8 10 3 2 3 4"/>',
    profile: '<circle cx="12" cy="8" r="4"/><path d="M4 21v-2a8 8 0 0 1 16 0v2"/>',
    community: '<path d="M3 11a7 7 0 0 1 14 0v1a3 3 0 0 1-3 3H9l-4 3v-4a7 7 0 0 1-2-3Z"/><path d="M17 7a6 6 0 0 1 3 10l1 4-4-3h-3"/>',
    explore: '<circle cx="12" cy="12" r="9"/><path d="m15.5 8.5-2 5-5 2 2-5 5-2Z"/>',
    help: '<path d="M12 20s-8-4.5-8-11a4 4 0 0 1 8-1 4 4 0 0 1 8 1c0 6.5-8 11-8 11Z"/>',
    messages: '<path d="M20 11.5a8 8 0 0 1-8 8 8 8 0 0 1-3.5-.8L4 20l1.3-4.5A8 8 0 1 1 20 11.5Z"/><path d="M8 11h8M8 14h5"/>',
    menu: '<path d="M4 6h16M4 12h16M4 18h16"/>',
    search: '<circle cx="10" cy="10" r="6"/><path d="m15 15 5 5"/>',
    trash: '<path d="M4 7h16M9 7V4h6v3M6 7l1 14h10l1-14M10 11v6m4-6v6"/>',
    sos: '<path d="M12 5v14M5 12h14"/>',
    vet: '<path d="M4 4v6a5 5 0 0 0 10 0V4M2 4h4m6 0h4M9 15v2a4 4 0 0 0 8 0v-2"/><circle cx="18" cy="12" r="3"/>',
    paw: '<ellipse cx="5.5" cy="9" rx="2" ry="3"/><ellipse cx="10" cy="5.5" rx="2" ry="3"/><ellipse cx="15" cy="5.5" rx="2" ry="3"/><ellipse cx="19.5" cy="9" rx="2" ry="3"/><path d="M12 12c-4 0-7 4-6 7 1 3 4 2 6 1 2 1 5 2 6-1 1-3-2-7-6-7Z"/>',
    bird: '<path d="M3 19c4-3 5-6 5-10a5 5 0 0 1 10 0l3 2-3 1c-1 5-5 7-10 7H3Z"/><path d="M10 14c3 0 5-2 5-4"/><circle cx="15" cy="8" r=".5"/>',
    map: '<path d="m3 5 6-2 6 2 6-2v16l-6 2-6-2-6 2V5Zm6-2v16m6-14v16"/>',
    sightings: '<path d="M20 10c0 5-8 11-8 11S4 15 4 10a8 8 0 0 1 16 0Z"/><path d="M7 10c2-2.5 8-2.5 10 0-2 2.5-8 2.5-10 0Z"/><circle cx="12" cy="10" r="1.25"/>',
    calendar: '<rect x="3" y="5" width="18" height="16" rx="2"/><path d="M7 3v4m10-4v4M3 10h18"/>',
    book: '<path d="M12 5C9 3 5 3 3 4v15c3-1 6-1 9 1 3-2 6-2 9-1V4c-2-1-6-1-9 1Zm0 0v15"/>',
    bag: '<path d="M5 8h14l2 13H3L5 8Z"/><path d="M8 8V6a4 4 0 0 1 8 0v2"/>',
    store: '<path d="M4 10v11h16V10M3 10l2-6h14l2 6a3 3 0 0 1-6 0 3 3 0 0 1-6 0 3 3 0 0 1-6 0Zm6 11v-6h6v6"/>',
    people: '<circle cx="9" cy="7" r="3"/><path d="M2 20v-2a7 7 0 0 1 14 0v2m2-16a3 3 0 0 1 0 6m1 4a5 5 0 0 1 3 4v2"/>',
    shield: '<path d="M12 3 3 7v5c0 4 4 7 9 9 5-2 9-5 9-9V7l-9-4Z"/><path d="m8 12 3 3 5-6"/>',
    settings: '<circle cx="12" cy="12" r="3"/><path d="M12 2v3m0 14v3M2 12h3m14 0h3M5 5l2 2m10 10 2 2M19 5l-2 2M7 17l-2 2"/><circle cx="12" cy="12" r="8"/>',
    logout: '<path d="M10 3H4v18h6m4-14 5 5-5 5m-5-5h12"/>',
    local: '<path d="M20 10c0 5-8 11-8 11S4 15 4 10a8 8 0 0 1 16 0Z"/><circle cx="12" cy="10" r="2.4"/>',
    globe: '<circle cx="12" cy="12" r="9"/><path d="M3 12h18M12 3a14 14 0 0 1 0 18M12 3a14 14 0 0 0 0 18"/>',
    video: '<rect x="3" y="3" width="18" height="18" rx="3"/><path d="m10 8 6 4-6 4Z"/>',
    refresh: '<path d="M20 8a8.5 8.5 0 0 0-14-3L3 8m0-5v5h5M4 16a8.5 8.5 0 0 0 14 3l3-3m0 5v-5h-5"/>',
    chevron: '<path d="m9 5 7 7-7 7"/>'
  };
  const svg = (key) => '<svg viewBox="0 0 24 24" aria-hidden="true">' + icon[key] + '</svg>';

  nav.innerHTML = `
    <div class="mimo-menu-overlay" aria-hidden="true" hidden></div>
    <div class="mimo-top"><div class="mimo-banner">
      <span class="mimo-brand-recorte"><span class="mimo-brand mimo-logo" role="img" aria-label="Mimos"></span></span>
      <span class="mimo-carrera-publicitaria" aria-hidden="true">${globalThis.MimoAnimales.duo()}</span>
      <div class="mimo-publicidad" role="region" aria-label="Publicidades y empresas amigas de Mimos">
        <div class="mimo-anuncio mimo-anuncio-uno">
          <span class="mimo-anuncio-logo mimo-logo-construccion"><svg viewBox="0 0 36 36" aria-hidden="true"><path d="M5 16 18 5l13 11M9 14v16h18V14M15 30V20h6v10M24 9V5h5v9"/><path d="m12 13 12 10m0-10L12 23" class="mimo-logo-detalle"/></svg></span>
          <span class="mimo-anuncio-copy"><span class="mimo-anuncio-nombre"><strong>Constructora X</strong><small>Demo</small></span><span class="mimo-anuncio-eslogan">Construimos futuro.</span></span>
        </div>
        <div class="mimo-anuncio mimo-anuncio-dos">
          <span class="mimo-anuncio-logo mimo-logo-huella"><svg viewBox="0 0 36 36" aria-hidden="true"><path d="M18 30C7 31 6 22 12 20c3-1 3-5 6-5s3 4 6 5c6 2 5 11-6 10Z"/><ellipse cx="8" cy="13" rx="3" ry="4"/><ellipse cx="16" cy="8" rx="3" ry="4"/><ellipse cx="25" cy="10" rx="3" ry="4"/><ellipse cx="30" cy="18" rx="2.5" ry="3.5"/></svg></span>
          <span class="mimo-anuncio-copy"><span class="mimo-anuncio-nombre"><strong>Huella Verde</strong><small>Demo</small></span><span class="mimo-anuncio-eslogan">Cuidamos cada huella.</span></span>
        </div>
        <div class="mimo-anuncio mimo-anuncio-tres mimo-anuncio-dulce-suenos" aria-label="Dulces Sueños, blanquería, empresa amiga">
          <img class="mimo-anuncio-imagen" src="./empresas_amigas/dulce_sueños/banner_dulces_suenos.png" alt="Dulces Sueños - Blanquería" width="1200" height="300" decoding="async" hidden>
          <span class="mimo-anuncio-copy mimo-anuncio-respaldo">
            <span class="mimo-anuncio-nombre"><strong>Dulces Sueños</strong><small>Empresa amiga</small></span>
            <span class="mimo-anuncio-eslogan">Blanquería</span>
          </span>
        </div>
      </div>
    </div><div class="mimo-actions">
      <div class="mimo-perfil-anchor">
        <button type="button" class="mimo-hamburguesa" data-menu="perfil" aria-controls="menu-perfil" aria-expanded="false" aria-label="Abrir menú principal">${svg('menu')}</button>
        <section class="mimo-panel" data-panel="perfil" id="menu-perfil" hidden>
          <h2>Menú</h2><button type="button" class="mimo-close" aria-label="Cerrar menú">×</button>
          <div class="mimo-accesos-rapidos" role="group" aria-label="Accesos rápidos">
      <button type="button" class="mimo-tema-rapido" aria-label="Cambiar a modo oscuro" title="Cambiar tema">☾</button>
      <a class="mimo-aviso-rapido" href="${route('avisos')}" aria-label="Notificaciones" title="Notificaciones"><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M18 8a6 6 0 0 0-12 0c0 7-3 7-3 9h18c0-2-3-2-3-9M10 21h4"/></svg></a>
      <button type="button" class="mimo-fondo-rapido" aria-label="Desactivar fondo" title="Desactivar fondo" aria-pressed="true"><svg viewBox="0 0 24 24" aria-hidden="true"><rect x="3" y="3" width="18" height="18" rx="3"/><circle cx="8.5" cy="8.5" r="1.5"/><path d="m3 17 5-5 4 4 4-5 5 6"/><path class="mimo-fondo-tachado" d="M3 3 21 21"/></svg></button>
          </div>
          <div class="mimo-menu-seccion" role="group" aria-labelledby="mimo-grupo-comunidad">
            <h3 class="mimo-menu-grupo" id="mimo-grupo-comunidad">Comunidad y contactos</h3>
            <a href="./social-v13.html?vista=buscar">Buscar personas y mascotas</a>
            <a href="./social-v13.html?vista=mensajes">Mensajes</a>
          </div>
          <div class="mimo-menu-seccion" role="group" aria-labelledby="mimo-grupo-ayuda">
            <h3 class="mimo-menu-grupo" id="mimo-grupo-ayuda">Ayuda y rescate</h3>
            <a href="${route('proteccion')}">Protección animal</a>
            <a href="./invitaciones.html">Gestión profesional e institucional</a>
          </div>
          <div class="mimo-menu-seccion" role="group" aria-labelledby="mimo-grupo-cuenta">
            <h3 class="mimo-menu-grupo" id="mimo-grupo-cuenta">Mi cuenta</h3>
            <a href="${route('persona')}">Mi perfil</a>
            <a href="${route('configuracion')}">Configuración</a>
            <a href="${route('admin')}" id="nav-admin" hidden>Administración</a>
            ${home?'<button type="button" id="cerrar-sesion">Cerrar sesión</button>':'<button type="button" data-salir>Cerrar sesión</button>'}
          </div>
        </section>
      </div>
    </div>
      <div class="mimo-top-atajos" role="group" aria-label="Accesos rápidos de Comunidad">
        <a data-comunidad-atajo="local" href="${route('social/local')}" aria-label="Publicaciones locales" title="Publicaciones locales">${svg('local')}</a>
        <a data-comunidad-atajo="global" href="${route('social/global')}" aria-label="Publicaciones globales" title="Publicaciones globales">${svg('globe')}</a>
        <a href="${route('publicar/nueva')}" aria-label="Crear publicación" title="Crear publicación">${svg('sos')}</a>
        <a href="./social-v13.html?vista=buscar" aria-label="Buscar personas y mascotas" title="Buscar">${svg('search')}</a>
        <a href="./social-v13.html?vista=mensajes" aria-label="Mensajes" title="Mensajes">${svg('messages')}</a>
        <a data-comunidad-atajo="reels" href="${route('social/reels')}" aria-label="Ver reels" title="Reels">${svg('video')}</a>
        <div class="mimo-top-filtros"></div>
        <a data-comunidad-atajo="actualizar" href="${route('social/actualizar')}" aria-label="Actualizar publicaciones" title="Actualizar publicaciones">${svg('refresh')}</a>
      </div>
    </div>
    <section class="mimo-panel" data-panel="explorar" id="menu-explorar" hidden>
      <h2>Explorar</h2><button type="button" class="mimo-close" aria-label="Cerrar menú">×</button>
      <a href="${route('mapa')}">Mapa</a>
      <a href="${route('proteccion')}">Protección animal</a>
      <a href="${route('perritos')}">Huellitas del barrio</a>
      <a href="./social-v13.html?vista=eventos">Eventos</a>
      <a href="${route('biblioteca')}">Biblioteca</a>
      <a href="${route('profesionales')}">Directorio veterinario</a>
    </section>
    <section class="mimo-panel" data-panel="urgencias" id="menu-urgencias" hidden>
      <h2>Alertas y urgencias</h2><button type="button" class="mimo-close" aria-label="Cerrar menú">×</button>
      <a href="${route('urgencias')}">Guardia veterinaria</a>
      <a href="${route('perdidos')}">Mascota perdida o encontrada</a>
      <a href="${route('rescate/mapa')}">Mapa comunitario de avistamientos</a>
      <a href="${route('fauna')}">Alerta por fauna silvestre</a>
    </section>
    <section class="mimo-panel" data-panel="mascotas" id="menu-mascotas" hidden>
      <div class="mimo-mascotas-cabecera">
        <h2>Mis mascotas</h2><a class="mimo-mascotas-agregar" href="${route('agregar-mascota')}" aria-label="Agregar mascota" title="Agregar mascota">${svg('sos')}</a>
      </div><button type="button" class="mimo-close" aria-label="Cerrar menú">×</button>
      <div class="mimo-menu-mascotas-lista" id="mimo-menu-mascotas-lista" aria-live="polite"></div>
      <div class="mimo-mascotas-comunitarias"><a href="${route('perritos')}">Huellitas Comunitarias</a></div>
    </section>
    <div class="mimo-bottom">
      <a data-nav="inicio" href="${route('inicio')}" aria-label="Ir a Inicio">${svg('home')}<span>Inicio</span></a>
      <button type="button" data-menu="mascotas" aria-controls="menu-mascotas" aria-expanded="false" aria-label="Mis mascotas">${svg('paw')}<span>Mascotas</span></button>
      <a data-nav="turnos" href="${route('turnos')}" aria-label="Ir a Turnos">${svg('calendar')}<span>Turnos</span></a>
      <a data-nav="comunidad" href="${route('social')}" aria-label="Ir a Comunidad">${svg('community')}<span>Comunidad</span></a>
      <a data-nav="catalogos" href="${route('catalogo')}" aria-label="Ir a Catálogos">${svg('bag')}<span>Catálogos</span></a>
      <button type="button" data-menu="explorar" aria-controls="menu-explorar" aria-expanded="false" aria-label="Explorar">${svg('explore')}<span>Explorar</span></button>
      <button type="button" class="mimo-urgencias" data-menu="urgencias" aria-controls="menu-urgencias" aria-expanded="false" aria-label="Alertas y urgencias">
        <span class="mimo-sos-marca" aria-hidden="true">SOS</span><span class="mimo-sos-label">Alertas</span>
      </button>
    </div>`;

  // La imagen se muestra solo si el PNG local existe. Mientras tanto la publicidad
  // conserva su identificación textual; no se depende de URLs temporales de Canva.
  const dulceImagen = nav.querySelector('.mimo-anuncio-dulce-suenos .mimo-anuncio-imagen');
  const dulceRespaldo = nav.querySelector('.mimo-anuncio-dulce-suenos .mimo-anuncio-respaldo');
  function actualizarDulceImagen(){
    const disponible = !!dulceImagen?.complete && dulceImagen.naturalWidth > 0;
    if(dulceImagen) dulceImagen.hidden = !disponible;
    if(dulceRespaldo) dulceRespaldo.hidden = disponible;
  }
  dulceImagen?.addEventListener('load', actualizarDulceImagen);
  dulceImagen?.addEventListener('error', actualizarDulceImagen);
  actualizarDulceImagen();

  // Reservar el alto real del banner y los controles, también con zoom o fuente grande.
  const topBar=nav.querySelector('.mimo-top'), bottomBar=nav.querySelector('.mimo-bottom');
  function medirBarras(){
    if(nav.hidden||!topBar||!bottomBar)return;
    const root=document.documentElement;
    const top=Math.ceil(topBar.getBoundingClientRect().bottom);
    const bottom=Math.ceil(document.documentElement.clientHeight-bottomBar.getBoundingClientRect().top);
    if(top>0)root.style.setProperty('--mimo-top-height',top+'px');
    if(bottom>0)root.style.setProperty('--mimo-bottom-height',bottom+'px');
  }
  if(typeof ResizeObserver==='function'){const obs=new ResizeObserver(medirBarras);obs.observe(topBar);obs.observe(bottomBar);}
  window.addEventListener('resize',medirBarras,{passive:true});
  window.visualViewport?.addEventListener('resize',medirBarras,{passive:true});
  function medirDespues(){medirBarras();requestAnimationFrame(medirBarras);}
  window.addEventListener('load',medirDespues,{once:true});
  window.addEventListener('mimo-navegacion',medirDespues);
  window.addEventListener('mimo-accesibilidad-cambiar',medirDespues);
  document.fonts?.ready.then(medirDespues);
  medirDespues();
  const panels = [...nav.querySelectorAll('[data-panel]')];
  const triggers = [...nav.querySelectorAll('[data-menu]')];
  const overlay=nav.querySelector('.mimo-menu-overlay');
  const iconos=new Map([["Inicio","home"],["Crear publicación","sos"],["Mi perfil","profile"],["Buscar personas y mascotas","search"],["Mensajes","messages"],["Configuración","settings"],["Agregar mascota","sos"],["Eliminar mascota","trash"],["Mis mascotas","paw"],["Mis turnos","calendar"],["Configuración y perfil","settings"],["Administración","shield"],["Cerrar sesión","logout"],["Mapa","map"],["Mapa comunitario de avistamientos","sightings"],["Eventos","calendar"],["Biblioteca","book"],["Catálogo","bag"],["Tienda","store"],["Directorio veterinario","vet"],["Perritos comunitarios","paw"],["Huellitas del barrio","paw"],["Huellitas Comunitarias","paw"],["Protección animal","help"],["Gestión profesional e institucional","shield"],["Turnero de paseadores","walk"],["Turnero de peluquería","paw"],["Adopción y ayuda","help"],["Rescatistas y protectoras","people"],["Perfiles institucionales","shield"],["Guardia veterinaria","vet"],["Mascota perdida o encontrada","paw"],["Alerta por fauna silvestre","bird"]]);
  // Conservar los mismos enlaces, permisos e identificadores existentes.
  for(const panel of panels){
    const titulo=panel.querySelector('h2');
    titulo.id=panel.id+'-titulo';
    panel.setAttribute('aria-labelledby',titulo.id);
    panel.setAttribute('role','region');
    const cabecera=document.createElement('span');cabecera.className='mimo-panel-titulo-icono';
    cabecera.innerHTML=svg(({perfil:'menu',mascotas:'paw',explorar:'explore',ayudar:'help',urgencias:'sos'})[panel.dataset.panel]);
    titulo.prepend(cabecera);
    for(const item of panel.querySelectorAll('a,button:not(.mimo-close)')){
      const texto=item.textContent.trim(),key=iconos.get(texto);if(!key)continue;
      const badge=document.createElement('span');badge.className='mimo-panel-icono';badge.innerHTML=svg(key);
      const label=document.createElement('span');label.className='mimo-panel-texto';label.textContent=texto;
      const arrow=document.createElement('span');arrow.className='mimo-panel-flecha';arrow.innerHTML=svg('chevron');
      item.replaceChildren(badge,label,arrow);item.classList.add('mimo-panel-opcion');
    }
  }
  let opened = null;
  function closeMenus(returnFocus = false) {
    const former = opened;
    opened = null;
    overlay.hidden=true;
    nav.classList.remove('mimo-menu-abierto');
    for (const panel of panels) panel.hidden = true;
    for (const trigger of triggers) trigger.setAttribute('aria-expanded','false');
    if (returnFocus && former) former.focus();
  }
  for (const trigger of triggers) {
    trigger.addEventListener('click', () => {
      const wasOpen = opened === trigger;
      closeMenus();
      if (wasOpen) return;
      const panel = panels.find(x => x.dataset.panel === trigger.dataset.menu);
      if (!panel) return;
      opened = trigger;
      panel.hidden = false;
      if(trigger.dataset.menu==='mascotas')window.dispatchEvent(new Event('mimo-menu-mascotas'));
      overlay.hidden=false;
      nav.classList.add('mimo-menu-abierto');
      trigger.setAttribute('aria-expanded','true');
      panel.querySelector('a:not([hidden]),button:not(.mimo-close):not([hidden])')?.focus({preventScroll:true});
    });
  }
  nav.addEventListener('click', e=>{
    if (e.target.closest('.mimo-close,.mimo-menu-overlay')) closeMenus(true);
    else if (e.target.closest('a')) {closeMenus(); }
  });
  document.addEventListener('keydown',e=>{
    if (e.key==='Escape') {
      closeMenus(true);
    }
  });
  document.addEventListener('pointerdown',e=>{
    if (!nav.contains(e.target)) {closeMenus();}
  });

  let filtrosComunidad={ambito:'local',tipo:'Todos'};
  function actualizarAtajos(){
    const comunidad=home&&location.hash.slice(1).split('/')[0]==='social';
    for(const a of nav.querySelectorAll('[data-comunidad-atajo]')){
      const k=a.dataset.comunidadAtajo;
      const activo=comunidad&&(k==='reels'?filtrosComunidad.tipo==='Reels':k===filtrosComunidad.ambito&&filtrosComunidad.tipo!=='Reels');
      a.dataset.active=String(activo);
      if(activo)a.setAttribute('aria-current','true');else a.removeAttribute('aria-current');
    }
  }
  window.addEventListener('mimo-comunidad-filtros',e=>{filtrosComunidad=e.detail;actualizarAtajos();});
  nav.querySelector('.mimo-top-atajos').addEventListener('click',e=>{
    const a=e.target.closest('a[data-comunidad-atajo]');
    if(!a||!home||a.hash!==location.hash||e.ctrlKey||e.metaKey||e.shiftKey||e.altKey)return;
    e.preventDefault();window.dispatchEvent(new CustomEvent('mimo-comunidad-atajo',{detail:a.dataset.comunidadAtajo}));
  });
  function updateCurrent() {
    actualizarAtajos();
    const page = location.pathname.split('/').pop();
    const view = new URLSearchParams(location.search).get('vista');
    const hash = location.hash.slice(1).split('/')[0];
    const isHome = !page || page==='index.html';
    const category = isHome
      ? (!hash||hash==='inicio')?'inicio':
        ['mascota','agregar-mascota','eliminar-mascota'].includes(hash)?'mascotas':
        hash==='paseos'?'mascotas':
        ['turnos','turnero-paseador','turnero-peluqueria'].includes(hash)?'turnos':
        ['social','publicar'].includes(hash)?'comunidad':
        ['catalogo','tienda'].includes(hash)?'catalogos':
        ['urgencias','perdidos','fauna','rescate'].includes(hash)?'urgencias':
        ['mapa','biblioteca','profesionales','proteccion','perritos','ayuda','rescatistas','adopciones'].includes(hash)?'explorar':''
      :page==='social-v13.html'
        ? view==='eventos'?'explorar':view==='mascota'?'mascotas':view==='mensajes'?'comunidad':''
        :'';
    for (const a of nav.querySelectorAll('[data-nav]')) {
      if(a.dataset.nav===category)a.setAttribute('aria-current','page');
      else a.removeAttribute('aria-current');
    }
    for (const b of triggers) b.dataset.current=String(b.dataset.menu===category);

  }
  function visibility(){
    document.body.classList.toggle('mimo-menu-activo',!nav.hidden);
    if(nav.hidden){closeMenus();}else medirDespues();
  }
  if (!nav.classList.contains('dock')) {
    const old = document.getElementById('salir');
    const sync = () => {nav.hidden=!!old?.hidden;visibility();};
    if(old) {
      new MutationObserver(sync).observe(old,{attributes:true,attributeFilter:['hidden']});
      nav.querySelector('[data-salir]')?.addEventListener('click',()=>old.click());
      sync();
    }
  }
  new MutationObserver(visibility).observe(nav,{attributes:true,attributeFilter:['hidden']});
  const temaBoton=nav.querySelector('.mimo-tema-rapido');
  function actualizarTema(){const oscuro=document.documentElement.dataset.tema==='oscuro';temaBoton.textContent=oscuro?'☀':'☾';temaBoton.setAttribute('aria-label',oscuro?'Cambiar a modo claro':'Cambiar a modo oscuro');temaBoton.setAttribute('aria-pressed',String(oscuro));}
  temaBoton.addEventListener('click',()=>window.dispatchEvent(new CustomEvent('mimo-tema-cambiar',{detail:document.documentElement.dataset.tema==='oscuro'?'claro':'oscuro'})));
  window.addEventListener('mimo-tema-aplicado',actualizarTema);actualizarTema();
  const fondoBoton=nav.querySelector('.mimo-fondo-rapido');
  function actualizarFondo(){const activo=document.documentElement.dataset.mimoFondo!=='no';fondoBoton.setAttribute('aria-pressed',String(activo));const label=activo?'Desactivar fondo':'Activar fondo';fondoBoton.title=label;fondoBoton.setAttribute('aria-label',label);}
  fondoBoton.addEventListener('click',()=>window.dispatchEvent(new CustomEvent('mimo-fondo-cambiar',{detail:document.documentElement.dataset.mimoFondo==='no'})));
  window.addEventListener('mimo-fondo-aplicado',actualizarFondo);actualizarFondo();
  visibility();
  updateCurrent();
  window.addEventListener('hashchange',()=>{closeMenus();updateCurrent();});
  window.addEventListener('popstate',()=>{closeMenus();updateCurrent();});
  window.addEventListener('mimo-navegacion',updateCurrent);
})();
