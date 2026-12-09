-- Zonas por país, provincia y ciudad registrados. No devuelve GPS ni domicilio.
create or replace function mimo_v13_privado.clave_zona(ubicacion jsonb)
returns text language sql immutable set search_path='' as $$
select case when upper(btrim(ubicacion->>'pais')) ~ '^[A-Z]{2}$'
and nullif(btrim(ubicacion->>'provincia'),'') is not null
and nullif(btrim(ubicacion->>'ciudad'),'') is not null then
upper(btrim(ubicacion->>'pais')) || '|' ||
translate(lower(regexp_replace(btrim(ubicacion->>'provincia'),'[[:space:]]+',' ','g')),'áéíóúüñ','aeiouun') || '|' ||
translate(lower(regexp_replace(btrim(ubicacion->>'ciudad'),'[[:space:]]+',' ','g')),'áéíóúüñ','aeiouun') end
$$;
revoke all on function mimo_v13_privado.clave_zona(jsonb) from public,anon,authenticated;

create or replace function public.mimo_feed_local_v1()
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare u uuid:=auth.uid(); zona text;
begin
 if u is null or not exists(select 1 from auth.users a where a.id=u and a.email_confirmed_at is not null and a.deleted_at is null and not coalesce(a.is_anonymous,false)) then raise exception 'Iniciá sesión con una cuenta confirmada'; end if;
 select mimo_v13_privado.clave_zona(d.contenido->'ubicacion') into zona from public.mimo_cuenta_datos d where d.propietario=u and d.clave='mimo_persona_v1' and d.contenido->>'creado'='true';
 if zona is null then raise exception 'Completá tu ciudad en Mi perfil'; end if;
 return coalesce((select jsonb_agg(z order by z.fecha desc,z.id) from (
 select p.id,p.propietario,p.mascota as "mascotaId",p.formato,p.texto,p.audiencia,p.media,p.fecha,
 mimo_mascota_social_privado.nombre_mascota(p.propietario,p.mascota) as autor,p.propietario=u as propio,
 coalesce(s.permitir_comentarios,true) as comentarios
 from mimo_mascota_social_privado.publicaciones p
 join mimo_v13_privado.perfiles s on s.id=p.propietario
 join public.mimo_cuenta_datos d on d.propietario=p.propietario and d.clave='mimo_persona_v1' and d.contenido->>'creado'='true'
 where mimo_v13_privado.clave_zona(d.contenido->'ubicacion')=zona
 and p.audiencia<>'solo_yo' and coalesce(s.mostrar_en_comunidad,false)
 and mimo_mascota_social_privado.puede_ver(p.propietario,p.mascota,p.audiencia)
 order by p.fecha desc,p.id limit 100
 ) z),'[]'::jsonb);
end $$;
revoke all on function public.mimo_feed_local_v1() from public,anon;
grant execute on function public.mimo_feed_local_v1() to authenticated;

create or replace function public.mimo_buscar_local_v1(consulta text default '')
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare u uuid:=auth.uid(); zona text;
begin
 if u is null or not exists(select 1 from auth.users a where a.id=u and a.email_confirmed_at is not null and a.deleted_at is null and not coalesce(a.is_anonymous,false)) then raise exception 'Iniciá sesión con una cuenta confirmada'; end if;
 select mimo_v13_privado.clave_zona(d.contenido->'ubicacion') into zona from public.mimo_cuenta_datos d where d.propietario=u and d.clave='mimo_persona_v1' and d.contenido->>'creado'='true';
 if zona is null then raise exception 'Completá tu ciudad en Mi perfil'; end if;
 return coalesce((select jsonb_agg(x.value order by x.ord) from jsonb_array_elements(public.mimo_buscar_v2(consulta)) with ordinality x(value,ord)
 join public.mimo_cuenta_datos d on d.propietario=(x.value->>'id')::uuid and d.clave='mimo_persona_v1' and d.contenido->>'creado'='true'
 where mimo_v13_privado.clave_zona(d.contenido->'ubicacion')=zona
 and (not coalesce((x.value->>'privado')::boolean,false) or coalesce((x.value->>'seguido')::boolean,false) or x.value->>'id'=u::text)),'[]'::jsonb);
end $$;
revoke all on function public.mimo_buscar_local_v1(text) from public,anon;
grant execute on function public.mimo_buscar_local_v1(text) to authenticated;
