-- Fase B: prueba reversible. Ejecutar dentro de BEGIN ... ROLLBACK.
-- Usa tres cuentas confirmadas existentes; nunca conserva casos ficticios.
select set_config('test.res_a',(select id::text from auth.users where email_confirmed_at is not null order by created_at limit 1 offset 0),true);
select set_config('test.res_b',(select id::text from auth.users where email_confirmed_at is not null order by created_at limit 1 offset 1),true);
select set_config('test.res_c',(select id::text from auth.users where email_confirmed_at is not null order by created_at limit 1 offset 2),true);
set local role authenticated;
DO $prueba$
declare a uuid:=current_setting('test.res_a')::uuid;
 b uuid:=current_setting('test.res_b')::uuid;
 c uuid:=current_setting('test.res_c')::uuid;
 caso uuid; visto uuid; ruta text; salida jsonb; notif jsonb;
begin
 perform set_config('request.jwt.claim.sub',a::text,true);
 salida:=public.mimo_rescates_v1('crear_caso',jsonb_build_object(
  'tipo','rescate','situacion','peligro','custodia','en_el_lugar',
  'especie','Perro','necesidad','Atención urgente',
  'localidad','Marcos Juárez','zona','Calle falsa 123','ubicacion_privada','Dirección privada, no publicar',
  'confirmar_publicacion',true));
 caso:=(salida->>'id')::uuid;
 if caso is null or salida->>'estado'<>'necesita_ayuda' then raise exception 'FAIL crear caso';end if;
 salida:=public.mimo_rescates_v1('ver_caso',jsonb_build_object('caso_id',caso));
 if salida::text like '%Dirección privada%' or salida::text like '%Calle falsa%' then raise exception 'FAIL privacidad';end if;
 perform public.mimo_rescates_v1('invitar_colaborador',
   jsonb_build_object('caso_id',caso,'usuario_id',b,'alcances',jsonb_build_array('novedades','revisar')));
 perform set_config('request.jwt.claim.sub',c::text,true);
 perform public.mimo_rescates_v1('seguir',jsonb_build_object('caso_id',caso));
 perform set_config('request.jwt.claim.sub',b::text,true);
 salida:=public.mimo_rescates_v1('responder_colaboracion',jsonb_build_object('caso_id',caso,'respuesta','aceptar'));
 if salida->>'ok'<>'true' then raise exception 'FAIL aceptar colaboración';end if;
 salida:=public.mimo_rescates_v1('agregar_avistamiento',jsonb_build_object('caso_id',caso,'localidad','Marcos Juárez',
  'zona','Casa privada','ubicacion_privada','Un domicilio','notas','Parece el mismo animal',
  'observado_en',now()-interval '2 hours','confirmar',true));
 visto:=(salida->>'id')::uuid;
 if visto is null or salida->>'revision'<>'sin_verificar' then raise exception 'FAIL avistamiento';end if;
 salida:=public.mimo_rescates_v1('listar_avistamientos',jsonb_build_object('caso_id',caso));
 if jsonb_array_length(salida)<>1 or salida::text like '%Un domicilio%' or salida::text like '%Casa privada%' then
   raise exception 'FAIL avistamiento privado';end if;
 salida:=public.mimo_rescates_v1('reservar_foto',jsonb_build_object('caso_id',caso,'avistamiento_id',visto));
 ruta:=salida->>'ruta';
 if not public.mimo_rescates_archivo_acceso(ruta,'escribir') then raise exception 'FAIL subida permitida';end if;
 perform set_config('request.jwt.claim.sub',c::text,true);
 if public.mimo_rescates_archivo_acceso(ruta,'escribir') then raise exception 'FAIL subida ajena';end if;
 notif:=public.mimo_rescates_v1('mis_notificaciones');
 if not exists(select 1 from jsonb_array_elements(notif) x where x->>'tipo'='avistamiento') then
   raise exception 'FAIL alertas seguidores';end if;
 perform set_config('request.jwt.claim.sub',a::text,true);
 notif:=public.mimo_rescates_v1('mis_notificaciones');
 if not exists(select 1 from jsonb_array_elements(notif) x where x->>'tipo'='avistamiento') then
   raise exception 'FAIL alerta autor';end if;
 perform public.mimo_rescates_v1('revisar_avistamiento',jsonb_build_object('caso_id',caso,'avistamiento_id',visto,'revision','confirmado'));
 perform public.mimo_rescates_v1('revocar_colaborador',jsonb_build_object('caso_id',caso,'usuario_id',b));
 perform set_config('request.jwt.claim.sub',b::text,true);
 begin
   perform public.mimo_rescates_v1('agregar_novedad',jsonb_build_object('caso_id',caso,'texto','Novedad sin permiso'));
   raise exception 'FAIL revocado conserva permisos';
 exception when others then if SQLERRM like 'FAIL %' then raise;end if;end;
 perform set_config('request.jwt.claim.sub',c::text,true);
 begin
   perform public.mimo_rescates_v1('actualizar_caso',jsonb_build_object('caso_id',caso,'necesidad','Modificación ajena'));
   raise exception 'FAIL tercero modifica';
 exception when others then if SQLERRM like 'FAIL %' then raise;end if;end;
 perform set_config('request.jwt.claim.sub',a::text,true);
 salida:=public.mimo_rescates_v1('cambiar_estado',jsonb_build_object('caso_id',caso,'estado','a_salvo'));
 if salida->>'estado'<>'a_salvo' then raise exception 'FAIL a salvo';end if;
 begin
   perform public.mimo_rescates_v1('cerrar',jsonb_build_object('caso_id',caso,'desenlace','final_no_feliz'));
   raise exception 'FAIL cierre sin confirmar';
 exception when others then if SQLERRM like 'FAIL %' then raise;end if;end;
 salida:=public.mimo_rescates_v1('cerrar',jsonb_build_object('caso_id',caso,'desenlace','final_no_feliz','confirmacion_reforzada',true));
 if salida->>'estado'<>'cerrado' then raise exception 'FAIL cierre';end if;
 perform set_config('test.res_caso',caso::text,true);
 raise notice 'PASS: tres cuentas, avistamiento, alertas, fotos privadas, permisos revocables y cierre';
end $prueba$;
reset role;
DO $audit$
begin
 if (select count(*) from mimo_rescates_privado.auditoria where caso_id=current_setting('test.res_caso')::uuid)<5 then
  raise exception 'FAIL auditoría';
 end if;
 raise notice 'PASS: auditoría preservada y acceso directo denegado a usuarios comunes';
end $audit$;
