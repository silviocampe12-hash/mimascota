-- Mascota vinculada: aceptación por propietario y rechazo por cuenta ajena (reversible).
select set_config('test.pet_owner',(select d.propietario::text from public.mimo_cuenta_datos d
 join auth.users u on u.id=d.propietario
 where d.clave='mimo_mascotas' and jsonb_typeof(d.contenido)='array'
   and jsonb_array_length(d.contenido)>0 and u.email_confirmed_at is not null limit 1),true);
select set_config('test.pet_other',(select id::text from auth.users
 where email_confirmed_at is not null and id<>current_setting('test.pet_owner')::uuid limit 1),true);
select set_config('test.pet_id',(select d.contenido->0->>'id' from public.mimo_cuenta_datos d
 where d.propietario=current_setting('test.pet_owner')::uuid and d.clave='mimo_mascotas'),true);
set local role authenticated;
select set_config('request.jwt.claim.sub',current_setting('test.pet_owner'),true);
DO $owner$
declare x jsonb;y jsonb;
begin
 x:=public.mimo_rescates_v1('crear_caso',jsonb_build_object(
  'tipo','perdido','situacion','perdido_abandonado','custodia','desconocida','especie','Perro',
  'necesidad','Ayuda para encontrar','localidad','Marcos Juárez','confirmar_publicacion',true,
  'mascota_id',current_setting('test.pet_id')));
 y:=public.mimo_rescates_v1('ver_caso',jsonb_build_object('caso_id',x->>'id'));
 if y->>'mascota_propia'<>current_setting('test.pet_id') then
  raise exception 'FAIL propietario sin vínculo';end if;
 perform set_config('test.pet_case',x->>'id',true);
end $owner$;
select set_config('request.jwt.claim.sub',current_setting('test.pet_other'),true);
DO $other$
declare x jsonb;
begin
 x:=public.mimo_rescates_v1('ver_caso',jsonb_build_object('caso_id',current_setting('test.pet_case')));
 if x->>'mascota_propia' is not null then raise exception 'FAIL id privado publicado';end if;
 begin
  perform public.mimo_rescates_v1('crear_caso',jsonb_build_object(
   'tipo','perdido','situacion','no_se','custodia','desconocida','especie','Perro',
   'necesidad','Necesita ayuda','localidad','Marcos Juárez','confirmar_publicacion',true,
   'mascota_id',current_setting('test.pet_id')));
  raise exception 'FAIL usuario ajeno vinculó mascota';
 exception when others then if SQLERRM like 'FAIL %' then raise;end if;end;
end $other$;