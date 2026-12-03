-- Test reversible: avisos de estado solo a seguidores con consentimiento interno activo.
select set_config('test.sa',(select id::text from auth.users where email_confirmed_at is not null order by created_at limit 1 offset 0),true);
select set_config('test.sb',(select id::text from auth.users where email_confirmed_at is not null order by created_at limit 1 offset 1),true);
select set_config('test.sc',(select id::text from auth.users where email_confirmed_at is not null order by created_at limit 1 offset 2),true);
set local role authenticated;
select set_config('request.jwt.claim.sub',current_setting('test.sa'),true);
select set_config('test.caso',(public.mimo_rescates_v1('crear_caso',jsonb_build_object(
 'tipo','rescate','situacion','peligro','custodia','en_el_lugar',
 'especie','Perro','necesidad','Atención veterinaria','localidad','Marcos Juárez',
 'confirmar_publicacion',true))->>'id'),true);
select set_config('request.jwt.claim.sub',current_setting('test.sb'),true);
select public.mimo_rescates_v1('seguir',jsonb_build_object('caso_id',current_setting('test.caso')::uuid));
select public.mimo_rescates_v1('preferencias_seguimiento',jsonb_build_object('caso_id',current_setting('test.caso')::uuid,'internas',false));
select set_config('request.jwt.claim.sub',current_setting('test.sc'),true);
select public.mimo_rescates_v1('seguir',jsonb_build_object('caso_id',current_setting('test.caso')::uuid));
select set_config('request.jwt.claim.sub',current_setting('test.sa'),true);
select public.mimo_rescates_v1('cambiar_estado',jsonb_build_object('caso_id',current_setting('test.caso')::uuid,'estado','a_salvo'));
select public.mimo_rescates_v1('cerrar',jsonb_build_object('caso_id',current_setting('test.caso')::uuid,'desenlace','familia_recuperada'));
reset role;
DO $prueba$
declare x integer;y integer;
begin
 select count(*) into x from mimo_rescates_privado.notificaciones
  where caso_id=current_setting('test.caso')::uuid
    and receptor_id=current_setting('test.sc')::uuid and tipo='estado';
 select count(*) into y from mimo_rescates_privado.notificaciones
  where caso_id=current_setting('test.caso')::uuid
    and receptor_id=current_setting('test.sb')::uuid and tipo='estado';
 if x<>2 or y<>0 then raise exception 'FAIL alertas: receptor activo %, receptor opt-out %',x,y;end if;
 raise notice 'PASS: cambios de estado y cierre generan 2 notificaciones a seguidores activos, 0 a silenciados';
end $prueba$;