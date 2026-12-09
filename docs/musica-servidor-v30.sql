-- BORRADOR ADITIVO. No aplicado en producción. Validar en una base de pruebas antes de publicar.
-- No modifica el formato de publicaciones anteriores ni el RPC existente.
begin;
create table if not exists mimo_mascota_social_privado.musica_publicacion (
 propietario uuid not null,
 id text not null,
 pista text not null check(pista in ('mimo-alegria','mimo-juntos','mimo-aventura','mimo-calma','mimo-celebra','mimo-recuerdo','fma-free-to-use-1','fma-no-need-to','fma-close-to-you','fma-level-2')),
 inicio integer not null check(inicio>=0),
 duracion integer not null check(duracion between 10 and 30),
 volumen integer not null check(volumen between 0 and 100),
 original integer not null check(original between 0 and 100),
 check(inicio+duracion<=case pista when 'fma-free-to-use-1' then 192 when 'fma-no-need-to' then 121 when 'fma-close-to-you' then 136 when 'fma-level-2' then 54 else 60 end),
 primary key(propietario,id),
 foreign key(propietario,id) references mimo_mascota_social_privado.publicaciones(propietario,id) on delete cascade
);
alter table mimo_mascota_social_privado.musica_publicacion enable row level security;
revoke all on table mimo_mascota_social_privado.musica_publicacion from public,anon,authenticated;
create or replace function public.mimo_musica_publicaciones_v1(accion text,datos jsonb default '{}'::jsonb)
returns jsonb language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid(); pid text; m jsonb;
begin
 if u is null or not exists(select 1 from auth.users a where a.id=u and a.email_confirmed_at is not null and a.deleted_at is null and not coalesce(a.is_anonymous,false)) then raise exception 'Cuenta confirmada requerida';end if;
 if accion='listar' then
  if jsonb_typeof(datos->'publicaciones') is distinct from 'array' or jsonb_array_length(datos->'publicaciones')>100 then raise exception 'Lista inválida';end if;
  return coalesce((select jsonb_agg(to_jsonb(q)) from (
   select distinct s.propietario,s.id,s.pista,s.inicio,s.duracion,s.volumen,s.original
   from jsonb_array_elements(datos->'publicaciones') v
   join mimo_mascota_social_privado.publicaciones p on p.propietario::text=v->>'propietario' and p.id=v->>'id'
   join mimo_mascota_social_privado.musica_publicacion s on s.propietario=p.propietario and s.id=p.id
   where mimo_mascota_social_privado.puede_ver(p.propietario,p.mascota,p.audiencia)
  ) q),'[]'::jsonb);
 elsif accion='guardar' then
  pid:=datos->>'id'; m:=datos->'musica';
  if not exists(select 1 from mimo_mascota_social_privado.publicaciones p where p.propietario=u and p.id=pid and p.formato in ('Fotos','Video','Reel') and mimo_mascota_social_privado.puede_ver(p.propietario,p.mascota,p.audiencia)) then raise exception 'Publicación no disponible';end if;
  if m is null or m='null'::jsonb then delete from mimo_mascota_social_privado.musica_publicacion s where s.propietario=u and s.id=pid;
  else
   insert into mimo_mascota_social_privado.musica_publicacion(propietario,id,pista,inicio,duracion,volumen,original)
   values(u,pid,m->>'pista',(m->>'inicio')::integer,(m->>'duracion')::integer,(m->>'volumen')::integer,(m->>'original')::integer)
   on conflict(propietario,id) do update set pista=excluded.pista,inicio=excluded.inicio,duracion=excluded.duracion,volumen=excluded.volumen,original=excluded.original;
  end if;
  return jsonb_build_object('ok',true);
 end if;
 raise exception 'Acción desconocida';
end $$;
revoke all on function public.mimo_musica_publicaciones_v1(text,jsonb) from public,anon;
grant execute on function public.mimo_musica_publicaciones_v1(text,jsonb) to authenticated;
commit;
