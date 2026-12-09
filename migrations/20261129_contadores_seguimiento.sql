-- Seguimientos asociados a la cuenta responsable. La ficha autoriza el acceso a la mascota.
create or replace function public.mimo_contadores_seguimiento_v1(propietario uuid, mascota text)
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare ficha jsonb;
begin
  if auth.uid() is null then raise exception 'Iniciá sesión'; end if;
  ficha:=public.mimo_ficha_mascota_v1($1,$2);
  if ficha is null or ficha='null'::jsonb then raise exception 'Mascota no disponible'; end if;
  return jsonb_build_object('seguidores',(select count(*) from mimo_v13_privado.seguidores s where s.destino=$1),'seguidos',(select count(*) from mimo_v13_privado.seguidores s where s.origen=$1));
end $$;
revoke all on function public.mimo_contadores_seguimiento_v1(uuid,text) from public,anon;
grant execute on function public.mimo_contadores_seguimiento_v1(uuid,text) to authenticated;
