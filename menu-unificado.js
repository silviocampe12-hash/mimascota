// Navegación única para todas las páginas de Mimos.
// La plantilla se define una sola vez: las páginas solo contienen <nav class="mimo-nav">.
(() => {
  'use strict';
  const nav = document.querySelector('nav.mimo-nav');
  if (!nav) return;
  const home = location.pathname.endsWith('/') || location.pathname.endsWith('/index.html');
  const route = (hash) => './#' + hash;
  const icon = {
    profile: '<circle cx="12" cy="8" r="4"/><path d="M4 21v-2a8 8 0 0 1 16 0v2"/>',
    community: '<path d="M3 11a7 7 0 0 1 14 0v1a3 3 0 0 1-3 3H9l-4 3v-4a7 7 0 0 1-2-3Z"/><path d="M17 7a6 6 0 0 1 3 10l1 4-4-3h-3"/>',
    explore: '<circle cx="12" cy="12" r="9"/><path d="m15.5 8.5-2 5-5 2 2-5 5-2Z"/>',
    help: '<path d="M12 20s-8-4.5-8-11a4 4 0 0 1 8-1 4 4 0 0 1 8 1c0 6.5-8 11-8 11Z"/>',
    messages: '<path d="M20 11.5a8 8 0 0 1-8 8 8 8 0 0 1-3.5-.8L4 20l1.3-4.5A8 8 0 1 1 20 11.5Z"/><path d="M8 11h8M8 14h5"/>',
    sos: '<path d="M12 5v14M5 12h14"/>'
  };
  const svg = (key) => '<svg viewBox="0 0 24 24" aria-hidden="true">' + icon[key] + '</svg>';

  nav.innerHTML = `
    <div class="mimo-top"><div class="mimo-banner">
      <span class="mimo-brand mimo-wordmark" aria-label="mimos">mim<span class="mimo-wordmark-o">o<span class="mimo-wordmark-paw" aria-hidden="true"><i></i><i></i><i></i></span></span>s</span>
      <div class="mimo-publicidad" role="region" aria-label="Publicidades ficticias de demostración">
        <div class="mimo-anuncio mimo-anuncio-uno">
          <span class="mimo-anuncio-logo mimo-logo-construccion"><svg viewBox="0 0 36 36" aria-hidden="true"><path d="M5 16 18 5l13 11M9 14v16h18V14M15 30V20h6v10M24 9V5h5v9"/><path d="m12 13 12 10m0-10L12 23" class="mimo-logo-detalle"/></svg></span>
          <span class="mimo-anuncio-copy"><span class="mimo-anuncio-nombre"><strong>Constructora X</strong><small>Demo</small></span><span class="mimo-anuncio-eslogan">Construimos futuro.</span></span>
        </div>
        <div class="mimo-anuncio mimo-anuncio-dos">
          <span class="mimo-anuncio-logo mimo-logo-huella"><svg viewBox="0 0 36 36" aria-hidden="true"><path d="M18 30C7 31 6 22 12 20c3-1 3-5 6-5s3 4 6 5c6 2 5 11-6 10Z"/><ellipse cx="8" cy="13" rx="3" ry="4"/><ellipse cx="16" cy="8" rx="3" ry="4"/><ellipse cx="25" cy="10" rx="3" ry="4"/><ellipse cx="30" cy="18" rx="2.5" ry="3.5"/></svg></span>
          <span class="mimo-anuncio-copy"><span class="mimo-anuncio-nombre"><strong>Huella Verde</strong><small>Demo</small></span><span class="mimo-anuncio-eslogan">Cuidamos cada huella.</span></span>
        </div>
      </div>
    </div><div class="mimo-actions">
      <a class="mimo-header-messages" data-nav="mensajes" href="./social-v13.html?vista=mensajes" aria-label="Abrir Mensajes">${svg('messages')}<span>Mensajes</span></a>
      <div class="mimo-perfil-anchor">
        <button type="button" data-menu="perfil" aria-controls="menu-perfil" aria-expanded="false" aria-label="Abrir menú de mi perfil">
          ${svg('profile')}<span>Perfil</span>
        </button>
        <section class="mimo-panel" data-panel="perfil" id="menu-perfil" hidden>
          <h2>Mi cuenta</h2><button type="button" class="mimo-close" aria-label="Cerrar menú">×</button>
          <a href="${route('mascota')}">Mis mascotas</a>
          <a href="${route('turnos')}">Mis turnos</a>
          <label class="mimo-paleta-label">Paleta de prueba<select id="mimo-paleta" aria-label="Paleta de colores temporal"></select></label><label class="mimo-paleta-label">Apariencia<select id="mimo-tema" aria-label="Modo de apariencia"><option value="claro">Modo claro</option><option value="oscuro">Modo oscuro</option><option value="sistema">Según el dispositivo</option></select></label>
          <a href="./social-v13.html?vista=privacidad">Configuración y perfil</a>
          <a href="${route('admin')}" id="nav-admin" hidden>Administración</a>
          ${home?'<button type="button" id="cerrar-sesion">Cerrar sesión</button>':'<button type="button" data-salir>Cerrar sesión</button>'}
        </section>
      </div>
    </div></div>
    <section class="mimo-panel" data-panel="explorar" id="menu-explorar" hidden>
      <h2>Explorar</h2><button type="button" class="mimo-close" aria-label="Cerrar menú">×</button>
      <a href="${route('mapa')}">Mapa</a>
      <a href="./social-v13.html?vista=eventos">Eventos</a>
      <a href="${route('biblioteca')}">Biblioteca</a>
      <a href="${route('catalogo')}">Catálogo</a>
      <a href="${route('tienda')}">Tienda</a>
      <a href="${route('profesionales')}">Directorio veterinario</a>
    </section>
    <section class="mimo-panel" data-panel="ayudar" id="menu-ayudar" hidden>
      <h2>Ayudar</h2><button type="button" class="mimo-close" aria-label="Cerrar menú">×</button>
      <a href="${route('ayuda')}">Adopción y ayuda</a>
      <a href="${route('rescatistas')}">Rescatistas y protectoras</a>
      <a href="./invitaciones.html">Perfiles institucionales</a>
    </section>
    <section class="mimo-panel" data-panel="urgencias" id="menu-urgencias" hidden>
      <h2>Alertas y urgencias</h2><button type="button" class="mimo-close" aria-label="Cerrar menú">×</button>
      <a href="${route('urgencias')}">Guardia veterinaria</a>
      <a href="${route('perdidos')}">Mascota perdida o encontrada</a>
      <a href="${route('fauna')}">Alerta por fauna silvestre</a>
    </section>
    <div class="mimo-bottom">
      <a class="mimo-bottom-destino" data-nav="comunidad" href="${route('social')}" aria-label="Ir a Comunidad">${svg('community')}<span>Comunidad</span></a>
      <button type="button" data-menu="explorar" aria-controls="menu-explorar" aria-expanded="false">${svg('explore')}<span>Explorar</span></button>
      <button type="button" data-menu="ayudar" aria-controls="menu-ayudar" aria-expanded="false">${svg('help')}<span>Ayudar</span></button>
      <button type="button" class="mimo-urgencias" data-menu="urgencias" aria-controls="menu-urgencias" aria-expanded="false" aria-label="Alertas y urgencias">
        <span class="mimo-sos-circle">${svg('sos')}</span><span class="mimo-sos-label">Alertas</span>
      </button>
    </div>`;

  // Reservar el alto real del banner y los controles, también con zoom o fuente grande.
  const topBar=nav.querySelector('.mimo-top'), bottomBar=nav.querySelector('.mimo-bottom');
  function medirBarras(){
    if(nav.hidden||!topBar||!bottomBar)return;
    const root=document.documentElement;
    const top=Math.ceil(topBar.getBoundingClientRect().height);
    const bottom=Math.ceil(nav.getBoundingClientRect().height);
    if(top>0)root.style.setProperty('--mimo-top-height',top+'px');
    if(bottom>0)root.style.setProperty('--mimo-bottom-height',bottom+'px');
  }
  if(typeof ResizeObserver==='function'){const obs=new ResizeObserver(medirBarras);obs.observe(topBar);obs.observe(bottomBar);}
  window.addEventListener('resize',medirBarras,{passive:true});
  window.visualViewport?.addEventListener('resize',medirBarras,{passive:true});
  medirBarras();
  const panels = [...nav.querySelectorAll('[data-panel]')];
  const triggers = [...nav.querySelectorAll('[data-menu]')];
  let opened = null;
  function closeMenus(returnFocus = false) {
    const former = opened;
    opened = null;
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
      trigger.setAttribute('aria-expanded','true');
      panel.querySelector('a,button:not(.mimo-close)')?.focus();
    });
  }
  nav.addEventListener('click', e=>{
    if (e.target.closest('.mimo-close')) closeMenus(true);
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

  function updateCurrent() {
    const page = location.pathname.split('/').pop();
    const view = new URLSearchParams(location.search).get('vista');
    const hash = location.hash.slice(1);
    const isHome = !page || page==='index.html';
    const category = isHome
      ? hash==='social' ? 'comunidad' : ['urgencias','perdidos','fauna'].includes(hash) ? 'urgencias' :
        ['ayuda','rescatistas'].includes(hash)?'ayudar':
        ['mapa','catalogo','tienda','biblioteca','profesionales'].includes(hash)?'explorar':'perfil'
      :page==='social-v13.html'
        ? view==='mensajes'?'mensajes':view==='eventos'?'explorar':view==='privacidad'?'perfil':view==='buscar'?'buscar':'comunidad'
        :page==='invitaciones.html'?'ayudar':'';
    for (const a of nav.querySelectorAll('[data-nav]')) {
      if (a.dataset.nav===category) a.setAttribute('aria-current','page');
      else a.removeAttribute('aria-current');
    }
    for (const b of triggers) b.dataset.current=String(b.dataset.menu===category);

  }
  function visibility(){
    document.body.classList.toggle('mimo-menu-activo',!nav.hidden);
    if(nav.hidden){closeMenus();}else medirBarras();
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
  visibility();
  updateCurrent();
  window.addEventListener('hashchange',()=>{closeMenus();updateCurrent();});
  window.addEventListener('popstate',updateCurrent);
  window.addEventListener('mimo-navegacion',updateCurrent);
})();
