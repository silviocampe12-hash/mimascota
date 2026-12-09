-- Moderación administrativa: no expone publicaciones privadas ni archivos clínicos.
create table if not exists mimo_mascota_social_privado.moderacion (
 propietario uuid not null, id text not null, administrador uuid not null, fecha timestamptz not null default now(), primary key(propietario,id)
);
alter table mimo_mascota_social_privado.moderacion enable row level security;
revoke all on mimo_mascota_social_privado.moderacion from public,anon,authenticated;
create or replace function mimo_mascota_social_privado.impedir_restauracion_moderada() returns trigger
language plpgsql security definer set search_path='' as $$
begin
 if exists(select 1 from mimo_mascota_social_privado.moderacion m where m.propietario=new.propietario and m.id=new.id) then raise exception 'Publicación retirada por moderación'; end if;
 return new;
end $$;
drop trigger if exists mimo_no_restaurar_moderada on mimo_mascota_social_privado.publicaciones;
create trigger mimo_no_restaurar_moderada before insert or update on mimo_mascota_social_privado.publicaciones for each row execute function mimo_mascota_social_privado.impedir_restauracion_moderada();
revoke all on function mimo_mascota_social_privado.impedir_restauracion_moderada() from public,anon,authenticated;
create or replace function public.mimo_moderar_publicacion_v1(propietario uuid, publicacion text)
returns jsonb language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid();
begin
 if u is null or not exists(select 1 from public.permisos r where r.usuario_id=u and r.rol in ('administrador','superadministrador')) then raise exception 'Permiso administrativo requerido'; end if;
 if $1 is null or $2 is null or $2 !~ '^[A-Za-z0-9_-]{1,100}$' then raise exception 'Publicación inválida'; end if;
 perform pg_advisory_xact_lock(hashtextextended($1::text,24));
 if not exists(select 1 from mimo_mascota_social_privado.publicaciones p where p.propietario=$1 and p.id=$2 and p.audiencia<>'solo_yo') then raise exception 'Publicación social no disponible'; end if;
 insert into mimo_mascota_social_privado.moderacion(propietario,id,administrador) values($1,$2,u) on conflict do nothing;
 insert into mimo_mascota_social_privado.eliminadas(propietario,id) values($1,$2) on conflict do nothing;
 delete from mimo_mascota_social_privado.publicaciones p where p.propietario=$1 and p.id=$2;
 return jsonb_build_object('ok',true);
end $$;
revoke all on function public.mimo_moderar_publicacion_v1(uuid,text) from public,anon;
grant execute on function public.mimo_moderar_publicacion_v1(uuid,text) to authenticated;

-- Cambiar solo la portada, sin sobrescribir foto, descripción ni galería.
create or replace function public.mimo_portada_mascota_v1(mascota text, portada text)
returns jsonb language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid();
begin
 if u is null or not exists(select 1 from auth.users a where a.id=u and a.email_confirmed_at is not null and a.deleted_at is null and not coalesce(a.is_anonymous,false)) then raise exception 'Iniciá sesión'; end if;
 if $1 is null or char_length($1) not between 1 and 100 or not exists(select 1 from public.mimo_cuenta_datos d cross join lateral jsonb_array_elements(case when jsonb_typeof(d.contenido)='array' then d.contenido else '[]'::jsonb end) x where d.propietario=u and d.clave='mimo_mascotas' and x->>'id'=$1 and x->>'demo' is distinct from 'true') then raise exception 'Mascota inexistente'; end if;
 if $2 is null or char_length($2)>180000 or ($2<>'' and $2 !~ '^data:image/jpeg;base64,[A-Za-z0-9+/]+={0,2}$') then raise exception 'Imagen inválida'; end if;
 insert into mimo_v17_privado.mascotas_publicas(propietario,mascota,portada) values(u,$1,$2) on conflict(propietario,mascota) do update set portada=excluded.portada;
 return jsonb_build_object('ok',true);
end $$;
revoke all on function public.mimo_portada_mascota_v1(text,text) from public,anon;
grant execute on function public.mimo_portada_mascota_v1(text,text) to authenticated;
