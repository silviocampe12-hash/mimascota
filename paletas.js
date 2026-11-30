(()=>{'use strict';
 const opciones=['mandarina','salvia','uva','mango','cacao','oceano','lavanda','oliva','frambuesa'];
 const key='mimo_paleta_prueba_v29',temaKey='mimo_tema_v30',media=matchMedia('(prefers-color-scheme: dark)');
 let tema='claro',actual='salvia';try{actual=localStorage.getItem(key)||actual;tema=localStorage.getItem(temaKey)||tema;}catch{}
 function aplicar(v){if(!opciones.includes(v))v='salvia';document.documentElement.dataset.paleta=v;try{localStorage.setItem(key,v);}catch{}}
 function aplicarTema(v){if(!['claro','oscuro','sistema'].includes(v))v='claro';tema=v;document.documentElement.dataset.tema=v==='sistema'?(media.matches?'oscuro':'claro'):v;try{localStorage.setItem(temaKey,v);}catch{}}
 aplicar(actual);aplicarTema(tema);
 window.addEventListener('mimo-paleta-cambiar',e=>aplicar(e.detail));window.addEventListener('mimo-tema-cambiar',e=>aplicarTema(e.detail));
 media.addEventListener('change',()=>{if(tema==='sistema')aplicarTema(tema);});
 window.addEventListener('storage',e=>{if(e.key===temaKey)aplicarTema(e.newValue);if(e.key===key)aplicar(e.newValue);});
})();
