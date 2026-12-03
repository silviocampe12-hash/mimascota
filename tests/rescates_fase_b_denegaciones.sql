-- Prueba de denegaciones de Fase B: ejecutar en BEGIN ... ROLLBACK.
select set_config('test.ra',(select id::text from auth.users where email_confirmed_at is not null order by created_at limit 1 offset 0),true);
select set_config('test.rb',(select id::text from auth.users where email_confirmed_at is not null order by created_at limit 1 offset 1),true);
select set_config('test.rc',(select id::text from auth.users where email_confirmed_at is not null order by created_at limit 1 offset 2),true);
set local role authenticated;
DO $checks$
declare a uuid:=current_setting('test.ra')::uuid;
 b uuid:=current_setting('test.rb')::uuid;
 c uuid:=current_setting('test.rc')::uuid;
 caso uuid; aviso uuid; foto uuid; ruta text; r jsonb; errores integer:=0;
begin
 perform set_config('request.jwt.claim.sub',a::text,true);
 r:=public.mimo_rescates_v1('crear_caso',jsonb_build_object('tipo','perdido','situacion','perdido_abandonado',
 'custodia','desconocida','especie','Gato','necesidad','Ayuda para buscar','localidad','Marcos Juárez',
 'confirmar_publicacion',true));
 caso:=(r->>'id')::uuid;
 r:=public.mimo_rescates_v1('reservar_foto',jsonb_build_object('caso_id',caso,'autoriza_publicacion',false));
 foto:=(r->>'id')::uuid;ruta:=r->>'ruta';
 if not public.mimo_rescates_archivo_acceso(ruta,'escribir') then raise exception 'FAIL reserva autor';end if;
 if public.mimo_rescates_archivo_acceso('otra/carpeta/imagen.jpg','escribir') then raise exception 'FAIL ruta no reservada';end if;
 perform set_config('request.jwt.claim.sub',b::text,true);
 if public.mimo_rescates_archivo_acceso(ruta,'leer') then raise exception 'FAIL lectura privada ajena';end if;
 if public.mimo_rescates_archivo_acceso(ruta,'escribir') then raise exception 'FAIL escritura ajena';end if;
 begin
  perform public.mimo_rescates_v1('moderar_ocultar',jsonb_build_object('caso_id',caso,'motivo','Contenido peligroso'));
  raise exception 'FAIL moderacion de usuario comun';
 exception when others then if SQLERRM like 'FAIL %' then raise;end if; errores:=errores+1; end;
 begin
  perform public.mimo_rescates_v1('cerrar',jsonb_build_object('caso_id',caso,'desenlace','familia_recuperada'));
  raise exception 'FAIL cierre de tercero';
 exception when others then if SQLERRM like 'FAIL %' then raise;end if; errores:=errores+1; end;
 begin
  perform public.mimo_rescates_foto_retirar_v1(caso,foto);
  raise exception 'FAIL eliminar foto ajena';
 exception when others then if SQLERRM like 'FAIL %' then raise;end if; errores:=errores+1; end;
 perform set_config('request.jwt.claim.sub',a::text,true);
 r:=public.mimo_rescates_foto_retirar_v1(caso,foto);
 if r->>'estado'<>'oculto' or not public.mimo_rescates_archivo_acceso(ruta,'borrar') then
  raise exception 'FAIL retirada propia';end if;
 if public.mimo_rescates_archivo_acceso(ruta,'escribir') then raise exception 'FAIL re-subir foto retirada';end if;
 begin
  perform public.mimo_rescates_v1('publicar_foto',jsonb_build_object('caso_id',caso,'id',foto,'confirmar_publicacion',true));
  raise exception 'FAIL foto sin consentimiento publico';
 exception when others then if SQLERRM like 'FAIL %' then raise;end if; errores:=errores+1; end;
 perform set_config('request.jwt.claim.sub',c::text,true);
 begin
  perform public.mimo_rescates_v1('seguir',jsonb_build_object('caso_id',caso));
  perform public.mimo_rescates_v1('preferencias_seguimiento',jsonb_build_object('caso_id',caso,'internas',false,'push',false,'silenciar',true));
 exception when others then raise exception 'FAIL preferencias %',SQLERRM;end;
 if errores<>4 then raise exception 'FAIL total de denegaciones';end if;
 raise notice 'PASS: cuatro denegaciones, fotos ocultas, ruta restringida y preferencias';
end $checks$;
reset role;
DO $access$
begin
 if has_function_privilege('anon','public.mimo_rescates_v1(text,jsonb)','EXECUTE') then raise exception 'FAIL anon RPC';end if;
 if has_table_privilege('authenticated','mimo_rescates_privado.casos','SELECT')
    or has_table_privilege('authenticated','mimo_rescates_privado.casos','INSERT') then
   raise exception 'FAIL acceso directo a tablas privadas';end if;
end $access$;