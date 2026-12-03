-- Prueba C-D: tres cuentas confirmadas, reversible, sin avisos permanentes.
select set_config('test.res_owner',(select id::text from auth.users where email_confirmed_at is not null order by created_at limit 1 offset 0),true);
select set_config('test.res_collab',(select id::text from auth.users where email_confirmed_at is not null order by created_at limit 1 offset 1),true);
select set_config('test.res_other',(select id::text from auth.users where email_confirmed_at is not null order by created_at limit 1 offset 2),true);
set local role authenticated;
DO $proof$
declare owner uuid:=current_setting('test.res_owner')::uuid;
 collab uuid:=current_setting('test.res_collab')::uuid;
 other_user uuid:=current_setting('test.res_other')::uuid;
 cid uuid; sid uuid; result jsonb; mapa jsonb; invit jsonb;
begin
 perform set_config('request.jwt.claim.sub',owner::text,true);
 result:=public.mimo_rescates_v1('crear_caso',jsonb_build_object(
  'tipo','perdido','situacion','perdido_abandonado','custodia','desconocida',
  'especie','Gato','necesidad','Ayuda para buscar','localidad','Marcos Juárez',
  'zona','Una dirección privada 321','ubicacion_privada','Casa sensible','confirmar_publicacion',true));
 cid:=(result->>'id')::uuid;
 perform set_config('test.res_created',cid::text,true);
 result:=public.mimo_rescates_v1('invitar_colaborador',jsonb_build_object(
    'caso_id',cid,'usuario_id',collab,'alcances',jsonb_build_array('novedades','revisar')));
 perform set_config('request.jwt.claim.sub',collab::text,true);
 invit:=public.mimo_rescates_extra_v1('mis_invitaciones');
 if not exists(select 1 from jsonb_array_elements(invit) x where x->>'caso_id'=cid::text) then
  raise exception 'FAIL invitación no disponible';end if;
 perform public.mimo_rescates_v1('responder_colaboracion',jsonb_build_object('caso_id',cid,'respuesta','aceptar'));
 result:=public.mimo_rescates_v1('ver_caso',jsonb_build_object('caso_id',cid));
 if result->>'puede_novedades'<>'true' or result->>'puede_editar'<>'false' then
  raise exception 'FAIL alcances independientes';end if;
 perform public.mimo_rescates_v1('agregar_novedad',jsonb_build_object('caso_id',cid,'texto','El refugio está reuniendo ayuda.'));
 perform set_config('request.jwt.claim.sub',other_user::text,true);
 perform public.mimo_rescates_v1('seguir',jsonb_build_object('caso_id',cid));
 result:=public.mimo_rescates_extra_v1('mis_seguimientos');
 if not exists(select 1 from jsonb_array_elements(result) x where x->>'caso_id'=cid::text) then
  raise exception 'FAIL búsqueda seguida';end if;
 result:=public.mimo_rescates_v1('agregar_avistamiento',jsonb_build_object(
  'caso_id',cid,'localidad','Marcos Juárez','zona','Dirección privada XX',
  'ubicacion_privada','Dirección detallada','notas','Observación comunitaria sin foto',
  'observado_en',now()-interval '45 minutes','confirmar',true));
 sid:=(result->>'id')::uuid;
 mapa:=public.mimo_rescates_extra_v1('mapa',jsonb_build_object('limite',50));
 if not exists(select 1 from jsonb_array_elements(mapa) x where x->>'id'=sid::text) then
  raise exception 'FAIL avistamiento mapa';end if;
 if mapa::text like '%Dirección privada%' or mapa::text like '%Dirección detallada%'
    or mapa::text like '%Casa sensible%' then raise exception 'FAIL mapa filtró privacidad';end if;
 if mapa->0->>'latitud' is not null then raise exception 'FAIL coordenada pública';end if;
 result:=public.mimo_rescates_v1('denunciar',jsonb_build_object(
    'caso_id',cid,'motivo','privacidad','detalle','El caso necesita revisión.'));
 if result->>'estado'<>'pendiente' then raise exception 'FAIL denuncia';end if;
 perform set_config('request.jwt.claim.sub',owner::text,true);
 perform public.mimo_rescates_v1('cerrar',jsonb_build_object(
   'caso_id',cid,'desenlace','resguardado','mantener_activo',false));
 result:=public.mimo_rescates_extra_v1('reabrir',jsonb_build_object(
  'caso_id',cid,'motivo','Hay nuevas noticias y necesitamos seguir buscando.'));
 if result->>'estado'<>'necesita_ayuda' then raise exception 'FAIL reapertura';end if;
 raise notice 'PASS: invitaciones, alcances, noticias, mapa, privacidad, seguimiento, denuncia y reapertura';
end $proof$;
reset role;
DO $audit$
begin
 if (select count(*) from mimo_rescates_privado.auditoria where caso_id=current_setting('test.res_created')::uuid)<6 then
  raise exception 'FAIL auditoría';end if;
end $audit$;