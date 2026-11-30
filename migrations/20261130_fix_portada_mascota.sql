create or replace function public.mimo_portada_mascota_v1(mascota text, portada text)
returns jsonb language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid();
begin
 if u is null or not exists(select 1 from auth.users a where a.id=u and a.email_confirmed_at is not null and a.deleted_at is null and not coalesce(a.is_anonymous,false)) then raise exception 'Iniciá sesión'; end if;
 if $1 is null or char_length($1) not between 1 and 100 or not exists(select 1 from public.mimo_cuenta_datos d cross join lateral jsonb_array_elements(case when jsonb_typeof(d.contenido)='array' then d.contenido else '[]'::jsonb end) x where d.propietario=u and d.clave='mimo_mascotas' and x->>'id'=$1 and x->>'demo' is distinct from 'true') then raise exception 'Mascota inexistente'; end if;
 if $2 is null or char_length($2)>180000 or ($2<>'' and $2 !~ '^data:image/jpeg;base64,[A-Za-z0-9+/]+={0,2}$') then raise exception 'Imagen inválida'; end if;
 insert into mimo_v17_privado.mascotas_publicas(propietario,mascota,portada) values(u,$1,$2) on conflict on constraint mascotas_publicas_pkey do update set portada=excluded.portada;
 return jsonb_build_object('ok',true);
end $$;
revoke all on function public.mimo_portada_mascota_v1(text,text) from public,anon;
grant execute on function public.mimo_portada_mascota_v1(text,text) to authenticated;
