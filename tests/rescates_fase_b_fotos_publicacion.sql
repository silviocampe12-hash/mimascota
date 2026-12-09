-- Validación reversible del bloqueo de publicación de fotos sin saneado en servidor.
select set_config('test.res_usuario',
  (select id::text from auth.users where email_confirmed_at is not null order by created_at limit 1),true);
set local role authenticated;
select set_config('request.jwt.claim.sub',current_setting('test.res_usuario'),true);
select set_config('test.res_caso',
 (public.mimo_rescates_v1('crear_caso',jsonb_build_object(
 'tipo','rescate','situacion','no_se','custodia','desconocida','especie','Perro',
 'necesidad','Ayuda para encontrarlo','localidad','Marcos Juárez','confirmar_publicacion',true))->>'id'),true);
select set_config('test.res_foto',
 (public.mimo_rescates_v1('reservar_foto',jsonb_build_object('caso_id',current_setting('test.res_caso')::uuid,
 'autoriza_publicacion',true))->>'id'),true);
reset role;
-- Se simula el estado privado sin subir un archivo real.
update mimo_rescates_privado.medios set estado='privado'
 where id=current_setting('test.res_foto')::uuid;
set local role authenticated;
DO $test$
begin
  begin
    perform public.mimo_rescates_v1('publicar_foto',jsonb_build_object(
      'caso_id',current_setting('test.res_caso')::uuid,'id',current_setting('test.res_foto')::uuid,
      'confirmar_publicacion',true));
    raise exception 'FAIL: publicación sin saneado permitida';
  exception when others then
    if SQLERRM like 'FAIL:%' then raise;end if;
    if SQLERRM not like '%requiere verificación de privacidad%' then raise;end if;
  end;
  raise notice 'PASS: JPEG privado no se publica sin saneado por servidor';
end $test$;