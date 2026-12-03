-- MIMOS Fase E: notificaciones Web Push por búsqueda, opcionales y limitadas.
-- No contiene claves privadas ni tokens, que se guardan por separado en Vault.
create table if not exists mimo_rescates_privado.push_config(
 id boolean primary key default true check(id),
 vapid_public text not null default '',
 habilitado boolean not null default false,
 actualizado_en timestamptz not null default now()
);
insert into mimo_rescates_privado.push_config(id) values(true) on conflict do nothing;
create table if not exists mimo_rescates_privado.push_dispositivos(
 id uuid primary key default gen_random_uuid(),
 usuario_id uuid not null references auth.users(id) on delete cascade,
 endpoint text not null unique,
 p256dh text not null,
 auth_key text not null,
 activo boolean not null default true,
 creado_en timestamptz not null default now(),
 actualizado_en timestamptz not null default now()
);
create index if not exists rescates_push_usuario on mimo_rescates_privado.push_dispositivos(usuario_id) where activo;
create table if not exists mimo_rescates_privado.push_entregas(
 id uuid primary key default gen_random_uuid(),
 caso_id uuid not null references mimo_rescates_privado.casos(id) on delete cascade,
 usuario_id uuid not null references auth.users(id) on delete cascade,
 dispositivo_id uuid not null references mimo_rescates_privado.push_dispositivos(id) on delete cascade,
 fuente_id uuid not null,
 tipo text not null check(tipo in ('avistamiento','novedad')),
 ventana bigint not null,
 estado text not null default 'pendiente' check(estado in ('pendiente','procesando','enviado','fallo')),
 intentos int not null default 0 check(intentos between 0 and 5),
 ultimo_intento timestamptz,
 enviado_en timestamptz,
 creado_en timestamptz not null default now(),
 unique(caso_id,dispositivo_id,ventana)
);
create index if not exists rescates_push_pendientes on mimo_rescates_privado.push_entregas(creado_en)
 where estado in ('pendiente','procesando') and intentos<4;
do $p$declare t text;begin
 foreach t in array array['push_config','push_dispositivos','push_entregas'] loop
  execute format('alter table mimo_rescates_privado.%I enable row level security',t);
  execute format('revoke all on mimo_rescates_privado.%I from public,anon,authenticated',t);
 end loop;
end $p$;

create or replace function public.mimo_rescates_push_v1(accion text,datos jsonb default '{}'::jsonb)
returns jsonb language plpgsql security definer set search_path='' as $publica$
declare u uuid:=auth.uid();c mimo_rescates_privado.push_config%rowtype;
 e text;host text;k1 text;k2 text;
begin
 if u is null or not exists(select 1 from auth.users a where a.id=u
   and a.email_confirmed_at is not null and a.deleted_at is null and not coalesce(a.is_anonymous,false))
 then raise exception 'Necesitás una cuenta confirmada.';end if;
 select * into c from mimo_rescates_privado.push_config where id=true;
 if accion='clave' then return jsonb_build_object('clave',c.vapid_public,'habilitado',c.habilitado);end if;
 if accion='estado' then
  return jsonb_build_object('dispositivos',(select count(*) from mimo_rescates_privado.push_dispositivos d
   where d.usuario_id=u and d.activo));
 end if;
 e:=coalesce(datos->>'endpoint','');
 if length(e)>2000 or length(e)<30 or e!~'^https://[^ /]+/[^ ]+' then
  raise exception 'La suscripción de este dispositivo es inválida.';end if;
 host:=lower(substring(e from '^https://([^/:?#]+)'));
 if host not in ('fcm.googleapis.com','updates.push.services.mozilla.com',
  'push.services.mozilla.com','web.push.apple.com','api.push.apple.com') then
  raise exception 'No se reconoce este proveedor de notificaciones push.';end if;
 if accion='desuscribir' then
  delete from mimo_rescates_privado.push_dispositivos
    where usuario_id=u and endpoint=e;
  return jsonb_build_object('activado',false);
 end if;
 if accion='suscribir' then
  if not c.habilitado then raise exception 'El servicio push aún no está habilitado.';end if;
  k1:=coalesce(datos->>'p256dh','');k2:=coalesce(datos->>'auth','');
  if length(k1) not between 65 and 200 or length(k2) not between 18 and 100
      or k1!~'^[a-zA-Z0-9_\\-]+$' or k2!~'^[a-zA-Z0-9_\\-]+$'
    then raise exception 'El navegador envió claves de notificación inválidas.';end if;
  if exists(select 1 from mimo_rescates_privado.push_dispositivos
   where endpoint=e and usuario_id<>u) then
    raise exception 'Este dispositivo ya pertenece a otra cuenta. Quitá la suscripción anterior.';
  end if;
  if (select count(*) from mimo_rescates_privado.push_dispositivos d where d.usuario_id=u and d.activo)>=4
    and not exists(select 1 from mimo_rescates_privado.push_dispositivos where endpoint=e and usuario_id=u)
    then raise exception 'Alcanzaste el máximo de cuatro dispositivos.';end if;
  insert into mimo_rescates_privado.push_dispositivos(usuario_id,endpoint,p256dh,auth_key)
    values(u,e,k1,k2)
  on conflict(endpoint) do update set p256dh=excluded.p256dh,
    auth_key=excluded.auth_key,activo=true,actualizado_en=now()
    where mimo_rescates_privado.push_dispositivos.usuario_id=u;
  return jsonb_build_object('activado',true);
 end if;
 raise exception 'Acción de push desconocida.';
end $publica$;
revoke all on function public.mimo_rescates_push_v1(text,jsonb) from public,anon,authenticated;
grant execute on function public.mimo_rescates_push_v1(text,jsonb) to authenticated;

create or replace function mimo_rescates_privado.encolar_push()
returns trigger language plpgsql security definer set search_path='' as $enc$
declare cid uuid;fuente uuid;clase text;informante uuid;
begin
 if TG_TABLE_NAME='avistamientos' then
   cid:=new.caso_id;fuente:=new.id;clase:='avistamiento';informante:=new.informante_id;
 else
   cid:=new.caso_id;fuente:=new.id;clase:='novedad';informante:=new.autor_id;
 end if;
 insert into mimo_rescates_privado.push_entregas(
   caso_id,usuario_id,dispositivo_id,fuente_id,tipo,ventana)
 select cid,g.usuario_id,d.id,fuente,clase,
   floor(extract(epoch from now())/600)::bigint
 from mimo_rescates_privado.seguidores g
 join mimo_rescates_privado.push_dispositivos d on d.usuario_id=g.usuario_id and d.activo
 join mimo_rescates_privado.casos c on c.id=g.caso_id and c.visible and c.publicado_en is not null
 where g.caso_id=cid and g.push_autorizado and g.silenciado_en is null
   and g.usuario_id<>informante
   and not exists(select 1 from mimo_v13_privado.bloqueos b
     where (b.origen=informante and b.destino=g.usuario_id)
       or (b.destino=informante and b.origen=g.usuario_id))
 on conflict(caso_id,dispositivo_id,ventana) do nothing;
 return new;
end $enc$;
drop trigger if exists rescates_push_al_avistar on mimo_rescates_privado.avistamientos;
create trigger rescates_push_al_avistar after insert on mimo_rescates_privado.avistamientos
 for each row execute function mimo_rescates_privado.encolar_push();
drop trigger if exists rescates_push_al_novedad on mimo_rescates_privado.novedades;
create trigger rescates_push_al_novedad after insert on mimo_rescates_privado.novedades
 for each row execute function mimo_rescates_privado.encolar_push();

-- Solo el Edge Function autenticado con service_role puede reclamar envíos o leer Vault.
create or replace function public.mimo_rescates_push_worker_v1(accion text,datos jsonb default '{}'::jsonb)
returns jsonb language plpgsql security definer set search_path='' as $worker$
declare
 jid uuid;status text;lote jsonb;
begin
 if accion='secreto' then
  return jsonb_build_object(
   'privada',(select decrypted_secret from vault.decrypted_secrets where name='mimos_rescates_vapid_privada' limit 1),
   'publica',(select vapid_public from mimo_rescates_privado.push_config where id=true),
   'cron_token',(select decrypted_secret from vault.decrypted_secrets where name='mimos_rescates_cron_token' limit 1));
 end if;
 if accion='lote' then
  with candidates as (
    select e.id from mimo_rescates_privado.push_entregas e
    join mimo_rescates_privado.push_dispositivos d on d.id=e.dispositivo_id and d.activo
    join mimo_rescates_privado.seguidores g on g.caso_id=e.caso_id and g.usuario_id=e.usuario_id
      and g.push_autorizado and g.silenciado_en is null
    join mimo_rescates_privado.casos c on c.id=e.caso_id and c.visible
    where e.estado='pendiente' and e.intentos<4
      and (e.ultimo_intento is null or e.ultimo_intento<now()-interval '3 minutes')
    order by e.creado_en limit 20 for update of e skip locked
   ),claimed as (
    update mimo_rescates_privado.push_entregas e set estado='procesando',intentos=e.intentos+1,ultimo_intento=now()
     from candidates x where e.id=x.id
     returning e.id,e.caso_id,e.tipo,e.dispositivo_id
   )
   select coalesce(jsonb_agg(jsonb_build_object(
     'id',q.id,'caso_id',q.caso_id,'tipo',q.tipo,
     'endpoint',d.endpoint,'p256dh',d.p256dh,'auth_key',d.auth_key)),'[]'::jsonb)
     into lote from claimed q
     join mimo_rescates_privado.push_dispositivos d on d.id=q.dispositivo_id;
   return lote;
 end if;
 if accion='resultado' then
  jid:=(datos->>'id')::uuid;status:=datos->>'estado';
  if status not in ('enviado','pendiente','fallo','expirado') then raise exception 'Estado inválido.';end if;
  if status='expirado' then
    update mimo_rescates_privado.push_dispositivos d set activo=false,actualizado_en=now()
      where d.id=(select dispositivo_id from mimo_rescates_privado.push_entregas e where e.id=jid and e.estado='procesando');
  end if;
  update mimo_rescates_privado.push_entregas set
    estado=case when status='expirado' then 'fallo' else status end,
    enviado_en=case when status='enviado' then now() else null end
    where id=jid and estado='procesando';
  if not found then raise exception 'El envío ya fue procesado.';end if;
  return jsonb_build_object('ok',true);
 end if;
 raise exception 'Operación no permitida.';
end $worker$;
revoke all on function public.mimo_rescates_push_worker_v1(text,jsonb) from public,anon,authenticated;
grant execute on function public.mimo_rescates_push_worker_v1(text,jsonb) to service_role;
