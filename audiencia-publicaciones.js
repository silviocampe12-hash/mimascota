import {almacen} from './almacenamiento.js?v=15';
const KEY='mimo_audiencia_predeterminada_v29';
const valida=v=>['solo_yo','amigos','publico'].includes(v);
export function audienciaPredeterminada(){try{const v=almacen.getItem(KEY);return valida(v)?v:'solo_yo';}catch{return 'solo_yo';}}
export function guardarAudienciaPredeterminada(v){if(!valida(v))throw Error('Audiencia inválida');almacen.setItem(KEY,v);}
