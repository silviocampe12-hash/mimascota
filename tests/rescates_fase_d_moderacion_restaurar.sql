-- Moderación reversible: propietario, usuario común y administrador.
select set_config('test.admin',(select u.id::text from auth.users u
 join public.permisos p on p.usuario_id=u.id
 where p.rol in ('administrador','superadministrador') and u.email_confirmed_at is not null
 order by u.created_at limit 1),true);
select set_config('test.owner',(select u.id::text from auth.users u where u.email_confirmed_at is not null
 and u.id<>current_setting('test.admin')::uuid order by u.created_at limit 1),true);
set local role authenticated;
select set_config('request.jwt.claim.sub',current_setting('test.owner'),true);
select set_config('test.caso',(public.mimo_rescates_v1('crear_caso',jsonb_build_object(
 'tipo','encontrado','situacion','a_salvo_necesita_ayuda','custodia','conmigo',
 'especie','Gato','necesidad','Encontrar a su familia',
 'localidad','Marcos Juárez','confirmar_publicacion',true))->>'id'),true);
select set_config('request.jwt.claim.sub',current_setting('test.admin'),true);
select public.mimo_rescates_v1('moderar_ocultar',jsonb_build_object(
 'caso_id',current_setting('test.caso')::uuid,'motivo','Prueba temporal moderación'));
DO $test$
declare listado jsonb;
begin
 listado:=public.mimo_rescates_extra_v1('casos_ocultos');
 if not exists(select 1 from jsonb_array_elements(listado) x
   where x->>'id'=current_setting('test.caso')) then raise exception 'FAIL lista ocultos';end if;
end $test$;
select set_config('request.jwt.claim.sub',current_setting('test.owner'),true);
DO $deny$
begin
 begin
  perform public.mimo_rescates_extra_v1('restaurar_caso',jsonb_build_object(
   'caso_id',current_setting('test.caso')::uuid,'motivo','Restauración no autorizada'));
  raise exception 'FAIL propietario restauró caso moderado';
 exception when others then if SQLERRM like 'FAIL %' then raise;end if;end;
end $deny$;
select set_config('request.jwt.claim.sub',current_setting('test.admin'),true);
DO $ok$
declare r jsonb;
begin
 r:=public.mimo_rescates_extra_v1('restaurar_caso',jsonb_build_object(
  'caso_id',current_setting('test.caso')::uuid,'motivo','Comprobamos que no hay riesgo de privacidad'));
 if r->>'visible'<>'true' then raise exception 'FAIL restauración admin';end if;
end $ok$;
reset role;
DO $audit$
begin
 if (select count(*) from mimo_rescates_privado.auditoria
  where caso_id=current_setting('test.caso')::uuid and evento in ('caso_ocultado','caso_restaurado'))<>2
 then raise exception 'FAIL auditoría moderación';end if;
end $audit$;