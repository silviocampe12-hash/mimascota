import {almacen} from './almacenamiento.js?v=15';
const KEY='mimo_audiencia_predeterminada_v29';
// Se conserva el valor interno amigos por compatibilidad con Supabase.
export const opcionesAudiencia=Object.freeze([Object.freeze(['publico','Público']),Object.freeze(['amigos','Seguidos']),Object.freeze(['solo_yo','Solo para mí'])]);
export const audienciaValida=v=>opcionesAudiencia.some(([valor])=>valor===v);
export function audienciaPredeterminada(){try{const v=almacen.getItem(KEY);return audienciaValida(v)?v:v===null?'publico':'solo_yo';}catch{return 'solo_yo';}}
export function guardarAudienciaPredeterminada(v){if(!audienciaValida(v))throw Error('Audiencia inválida');almacen.setItem(KEY,v);}
