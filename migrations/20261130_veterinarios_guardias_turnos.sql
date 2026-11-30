-- Aplicar después de 20261130_veterinarios_alta.sql, únicamente en entorno autorizado.
begin;
create table if not exists mimo_v12_privado.vet_guardias (
 id uuid primary key default gen_random_uuid(), perfil_id uuid not null references mimo_v12_privado.vet_alta(perfil_id),
 inicio timestamptz not null, fin timestamptz not null, zona_horaria text not null default 'America/Argentina/Cordoba',
 localidad text not null check(char_length(localidad) between 1 and 100), lugar text not null check(char_length(lugar) between 1 and 180),
 modalidad text not null check(modalidad in ('Presencial','Telefónica','A domicilio')),
 telefono text not null default '', whatsapp text not null default '',
 estado text not null default 'programada' check(estado in ('programada','cancelada','indisponible')),
 confirmada_en timestamptz not null default now(),
 check(fin>inicio and fin<=inicio+interval '7 days'),
 check(telefono ~ '^[+0-9() .-]{6,30}$' or whatsapp ~ '^\+?[0-9]{8,15}$')
);
create index if not exists vet_guardias_disponibilidad on mimo_v12_privado.vet_guardias(inicio,fin,estado);
alter table mimo_v12_privado.vet_guardias enable row level security;
revoke all on mimo_v12_privado.vet_guardias from public,anon,authenticated;
create or replace function mimo_v12_privado.vet_guardias_operar(accion text,datos jsonb)
returns jsonb language plpgsql security definer set search_path='' as $$
declare p uuid; g uuid; i timestamptz; f timestamptz; zona text; v_estado text; l text; lugar_v text; modo text; tel text; wa text;
begin
 if mimo_v12_privado.vet_confirmado() is null then raise exception 'Iniciá sesión con correo confirmado'; end if;
 if accion='publico' then
  return coalesce((select jsonb_agg(jsonb_build_object('id',x.id,'nombre',v.profesional->>'nombre','localidad',x.localidad,'provincia',v.profesional->>'provincia','lugar',x.lugar,'modalidad',x.modalidad,'inicio',x.inicio,'fin',x.fin,'zona_horaria',x.zona_horaria,'confirmada_en',x.confirmada_en,'estado',case when x.inicio<=now() then 'vigente' else 'proxima' end,'telefono',case when x.inicio<=now() then x.telefono else null end,'whatsapp',case when x.inicio<=now() then x.whatsapp else null end) order by x.inicio)
  from mimo_v12_privado.vet_guardias x join mimo_v12_privado.vet_alta v on v.perfil_id=x.perfil_id join public.perfiles_especiales s on s.id=x.perfil_id
  where x.estado='programada' and x.inicio<=now()+interval '1 hour' and x.fin>now() and s.estado<>'Archivado' and mimo_v12_privado.vet_aprobado(x.perfil_id)
  and (coalesce(datos->>'localidad','')='' or lower(x.localidad)=lower(btrim(datos->>'localidad')))),'[]'::jsonb);
 end if;
 select a.perfil_id into p from mimo_v12_privado.vet_alta a where a.titular=auth.uid() and mimo_v12_privado.vet_titular(a.perfil_id);
 if p is null then raise exception 'No tenés un perfil veterinario vinculado'; end if;
 if accion='mis' then return coalesce((select jsonb_agg(to_jsonb(x) order by x.inicio desc) from mimo_v12_privado.vet_guardias x where x.perfil_id=p),'[]'::jsonb); end if;
 if not mimo_v12_privado.vet_aprobado(p) or not exists(select 1 from public.perfiles_especiales s where s.id=p and s.estado<>'Archivado') then raise exception 'Requiere perfil veterinario aprobado'; end if;
 perform pg_advisory_xact_lock(hashtextextended(p::text,52));
 if accion='guardar' then
  g:=nullif(datos->>'id','')::uuid;
  zona:=coalesce(datos->>'zona_horaria','America/Argentina/Cordoba');
  if not exists(select 1 from pg_timezone_names z where z.name=zona) or coalesce(datos->>'inicio','') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}$' or coalesce(datos->>'fin','') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}$' then raise exception 'Fecha o zona horaria inválida'; end if;
  i:=(datos->>'inicio')::timestamp at time zone zona; f:=(datos->>'fin')::timestamp at time zone zona;
  if f<=now() or f<=i or f>i+interval '7 days' then raise exception 'Intervalo de guardia inválido'; end if;
  l:=btrim(coalesce(datos->>'localidad','')); lugar_v:=btrim(coalesce(datos->>'lugar','')); modo:=datos->>'modalidad';tel:=btrim(coalesce(datos->>'telefono',''));wa:=btrim(coalesce(datos->>'whatsapp',''));
  if exists(select 1 from mimo_v12_privado.vet_guardias x where x.perfil_id=p and x.id is distinct from g and x.estado='programada' and x.inicio<f and x.fin>i) then raise exception 'Se superpone con otra guardia'; end if;
  if g is null then insert into mimo_v12_privado.vet_guardias(perfil_id,inicio,fin,zona_horaria,localidad,lugar,modalidad,telefono,whatsapp) values(p,i,f,zona,l,lugar_v,modo,tel,wa) returning id into g;
  else update mimo_v12_privado.vet_guardias x set inicio=i,fin=f,zona_horaria=zona,localidad=l,lugar=lugar_v,modalidad=modo,telefono=tel,whatsapp=wa,estado='programada',confirmada_en=now() where x.id=g and x.perfil_id=p;
   if not found then raise exception 'Guardia no disponible'; end if;
  end if;
  return jsonb_build_object('id',g);
 elsif accion='estado' then
  v_estado:=datos->>'estado';
  if v_estado not in ('cancelada','indisponible') then raise exception 'Estado inválido'; end if;
  update mimo_v12_privado.vet_guardias x set estado=v_estado,confirmada_en=now() where x.id=(datos->>'id')::uuid and x.perfil_id=p;
  if not found then raise exception 'Guardia no disponible'; end if;
  return jsonb_build_object('ok',true);
 end if;
 raise exception 'Operación inválida';
end $$;
create or replace function public.mimo_vet_guardias_v1(accion text,datos jsonb default '{}'::jsonb)
returns jsonb language sql set search_path='' as $$ select mimo_v12_privado.vet_guardias_operar(accion,datos) $$;
revoke all on function mimo_v12_privado.vet_guardias_operar(text,jsonb),public.mimo_vet_guardias_v1(text,jsonb) from public,anon;
grant execute on function mimo_v12_privado.vet_guardias_operar(text,jsonb),public.mimo_vet_guardias_v1(text,jsonb) to authenticated;

-- Extensión de las agendas y reservas EXISTENTES. No se crea una segunda tabla de turnos.
create table if not exists mimo_turnos_privado.vet_config (
 perfil text not null, tipo text not null,
 dias int[] not null default '{1,2,3,4,5}', apertura time not null default '09:00', cierre time not null default '20:00',
 minutos int not null default 30 check(minutos between 15 and 240 and minutos%15=0),
 servicios text[] not null default '{}', primary key(perfil,tipo),
 foreign key(perfil,tipo) references mimo_turnos_privado.agendas(perfil,tipo),
 check(dias <@ array[1,2,3,4,5,6,7] and cardinality(dias)>0), check(cierre>apertura)
);
create table if not exists mimo_turnos_privado.vet_bloqueos (
 id uuid primary key default gen_random_uuid(), perfil text not null,tipo text not null,
 inicio timestamptz not null,fin timestamptz not null,activo boolean not null default true,
 foreign key(perfil,tipo) references mimo_turnos_privado.agendas(perfil,tipo), check(fin>inicio)
);
alter table mimo_turnos_privado.vet_config enable row level security;
alter table mimo_turnos_privado.vet_bloqueos enable row level security;
revoke all on mimo_turnos_privado.vet_config,mimo_turnos_privado.vet_bloqueos from public,anon,authenticated;
create or replace function mimo_turnos_privado.vet_visible(p text,t text)
returns boolean language sql stable security definer set search_path='' as $$
 select exists(select 1 from mimo_v12_privado.vet_alta a join public.perfiles_especiales f on f.id=a.perfil_id
 where a.perfil_id::text=$1 and mimo_v12_privado.vet_aprobado(a.perfil_id) and f.estado<>'Archivado' and
 ( ($2='veterinaria' and a.profesional->>'pais'='AR' and a.solicita and f.estado='Publicado local' and f.autorizado)
 or ($2='peluqueria' and exists(select 1 from mimo_v12_privado.vet_clinicas c join mimo_v12_privado.vet_esteticas e on e.clinica_id=c.id where c.perfil_id=a.perfil_id and c.datos->>'pais'='AR' and c.activa and e.activa and e.solicita and e.estado='aprobado'))))
$$;
create or replace function mimo_turnos_privado.vet_validar(p text,t text,i timestamptz,f timestamptz,s text,excluir uuid default null)
returns void language plpgsql security definer set search_path='' as $$
declare c mimo_turnos_privado.vet_config%rowtype; local_i timestamp; local_f timestamp;
begin
 select * into c from mimo_turnos_privado.vet_config x where x.perfil=p and x.tipo=t;
 if not found then raise exception 'Configurá la agenda profesional'; end if;
 local_i:=i at time zone 'America/Argentina/Cordoba';local_f:=f at time zone 'America/Argentina/Cordoba';
 if i<=now() or f<>i+make_interval(mins=>c.minutos) or local_i::date<>local_f::date or not(extract(isodow from local_i)::int=any(c.dias)) or local_i::time<c.apertura or local_f::time>c.cierre or mod(extract(epoch from (local_i::time-c.apertura))::numeric,c.minutos*60)<>0 or s is null or not(s=any(c.servicios)) then raise exception 'Horario, duración o servicio fuera de disponibilidad'; end if;
 if exists(select 1 from mimo_turnos_privado.vet_bloqueos b where b.perfil=p and b.tipo=t and b.activo and b.inicio<f and b.fin>i) or exists(select 1 from mimo_turnos_privado.turnos x where x.perfil=p and x.tipo=t and x.id is distinct from excluir and x.estado<>'cancelado' and x.inicio<f and x.fin>i) then raise exception 'Horario ocupado o bloqueado'; end if;
end $$;
-- Protege también llamadas antiguas y cambios de duración de mimo_turnos_extra.
create or replace function mimo_turnos_privado.vet_proteger_turno()
returns trigger language plpgsql security definer set search_path='' as $$
begin
 if exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id::text=new.perfil and a.titular is not null) and new.estado='reservado' then
  if tg_op='INSERT' then
   if not mimo_turnos_privado.vet_visible(new.perfil,new.tipo) or not exists(select 1 from mimo_turnos_privado.agendas a where a.perfil=new.perfil and a.tipo=new.tipo and a.habilitada) then raise exception 'Agenda no habilitada'; end if;
  end if;
  if tg_op='UPDATE' and (new.inicio is distinct from old.inicio or new.fin is distinct from old.fin or new.servicio is distinct from old.servicio) and not mimo_v12_privado.vet_titular(new.perfil::uuid) then raise exception 'Solo el titular puede modificar la disponibilidad'; end if;
  if tg_op='INSERT' or new.inicio is distinct from old.inicio or new.fin is distinct from old.fin or new.servicio is distinct from old.servicio then
   perform pg_advisory_xact_lock(hashtextextended(new.perfil||':'||new.tipo,53));
   perform mimo_turnos_privado.vet_validar(new.perfil,new.tipo,new.inicio,new.fin,new.servicio,new.id);
  end if;
 end if;
 return new;
end $$;
create trigger vet_proteger_turno before insert or update on mimo_turnos_privado.turnos for each row execute function mimo_turnos_privado.vet_proteger_turno();
create or replace function mimo_turnos_privado.vet_dispatch(accion text,datos jsonb)
returns jsonb language plpgsql security definer set search_path='' as $$
declare p text:=datos->>'perfil';t text:=datos->>'tipo';u uuid:=auth.uid();g boolean;vis boolean;habil boolean;
 d date; c mimo_turnos_privado.vet_config%rowtype; i timestamptz;f timestamptz;tid uuid; dias_v int[];serv_v text[];min_v int; a time; b time; servicio_v text; mascota_v text;
begin
 if mimo_v12_privado.vet_confirmado() is null then raise exception 'Iniciá sesión con correo confirmado'; end if;
 if not exists(select 1 from mimo_v12_privado.vet_alta x where x.perfil_id::text=p and x.titular is not null) then return mimo_turnos_privado.operar(accion,datos); end if;
 if t is null or t not in ('veterinaria','peluqueria') then raise exception 'Agenda inválida'; end if;
 g:=mimo_v12_privado.vet_titular(p::uuid);
 vis:=mimo_turnos_privado.vet_visible(p,t);
 if not vis and not g and accion<>'cancelar' then raise exception 'Agenda no disponible'; end if;
 if g and not mimo_v12_privado.vet_admin() and exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id::text=p and v.estado='suspendido') and accion not in ('listar','cancelar','atender') then raise exception 'Perfil suspendido'; end if;
 if t='peluqueria' and g and not exists(select 1 from mimo_v12_privado.vet_clinicas c1 join mimo_v12_privado.vet_esteticas e on e.clinica_id=c1.id where c1.perfil_id::text=p and c1.activa and e.activa) and accion not in ('listar','cancelar','atender') then raise exception 'No tiene estética activa'; end if;
 select coalesce((select x.habilitada from mimo_turnos_privado.agendas x where x.perfil=p and x.tipo=t),false) into habil;
 select * into c from mimo_turnos_privado.vet_config x where x.perfil=p and x.tipo=t;
 d:=coalesce((datos->>'fecha')::date,(now() at time zone 'America/Argentina/Cordoba')::date);
 if d<(now() at time zone 'America/Argentina/Cordoba')::date-90 or d>(now() at time zone 'America/Argentina/Cordoba')::date+90 then raise exception 'Fecha fuera del rango de agenda';end if;
 if accion='listar' then
  return jsonb_build_object('gestionada',true,'gestor',g,'activa',habil and vis,'habilitada',habil,'puede_habilitar',g,'config',case when g then to_jsonb(c) else null end,'servicios',coalesce(to_jsonb(c.servicios),'[]'),
    'minutos',c.minutos,'slots',coalesce((select jsonb_agg(z.i order by z.i) from generate_series((d+c.apertura) at time zone 'America/Argentina/Cordoba',((d+c.cierre) at time zone 'America/Argentina/Cordoba')-make_interval(mins=>c.minutos),make_interval(mins=>c.minutos)) z(i)
    where habil and vis and extract(isodow from d)::int=any(c.dias) and z.i>now() and not exists(select 1 from mimo_turnos_privado.turnos x where x.perfil=p and x.tipo=t and x.estado<>'cancelado' and x.inicio<z.i+make_interval(mins=>c.minutos) and x.fin>z.i) and not exists(select 1 from mimo_turnos_privado.vet_bloqueos x where x.perfil=p and x.tipo=t and x.activo and x.inicio<z.i+make_interval(mins=>c.minutos) and x.fin>z.i)),'[]'),
    'bloqueos',case when g then coalesce((select jsonb_agg(to_jsonb(x)) from mimo_turnos_privado.vet_bloqueos x where x.perfil=p and x.tipo=t and x.activo and x.fin>now()),'[]') else '[]'::jsonb end,
    'turnos',coalesce((select jsonb_agg(jsonb_build_object('id',x.id,'inicio',x.inicio,'fin',x.fin,'mascota',x.mascota,'servicio',x.servicio,'estado',x.estado,'propio',x.usuario_id=u) order by x.inicio) from mimo_turnos_privado.turnos x where x.perfil=p and x.tipo=t and (x.inicio at time zone 'America/Argentina/Cordoba')::date=d and (g or x.usuario_id=u)),'[]'));
 end if;
 perform pg_advisory_xact_lock(hashtextextended(p||':'||t,53));
 if accion='configurar' then
  if not g then raise exception 'Solo el titular configura la agenda'; end if;
  dias_v:=array(select value::int from jsonb_array_elements_text(datos->'dias'));serv_v:=array(select btrim(value) from jsonb_array_elements_text(datos->'servicios'));min_v:=(datos->>'minutos')::int;a:=(datos->>'apertura')::time;b:=(datos->>'cierre')::time;
  if cardinality(serv_v) not between 1 and 30 or exists(select 1 from unnest(serv_v) x where char_length(x) not between 1 and 80) or a is null or b is null or min_v is null then raise exception 'Configuración incompleta'; end if;
  insert into mimo_turnos_privado.agendas(perfil,tipo,habilitada) values(p,t,false) on conflict on constraint agendas_pkey do nothing;
  insert into mimo_turnos_privado.vet_config(perfil,tipo,dias,apertura,cierre,minutos,servicios) values(p,t,dias_v,a,b,min_v,serv_v) on conflict on constraint vet_config_pkey do update set dias=excluded.dias,apertura=excluded.apertura,cierre=excluded.cierre,minutos=excluded.minutos,servicios=excluded.servicios;
 elsif accion='habilitar' then
  if not g or c.perfil is null then raise exception 'Configurá primero la agenda'; end if;
  update mimo_turnos_privado.agendas x set habilitada=coalesce((datos->>'habilitada')::boolean,false) where x.perfil=p and x.tipo=t;
 elsif accion='bloquear' then
  if not g or c.perfil is null then raise exception 'Configurá tu agenda antes de bloquear horarios'; end if;
  i:=(datos->>'inicio')::timestamp at time zone 'America/Argentina/Cordoba'; f:=(datos->>'fin')::timestamp at time zone 'America/Argentina/Cordoba';
  if i is null or f is null or i<=now() or f<=i or f>i+interval '90 days' or exists(select 1 from mimo_turnos_privado.turnos x where x.perfil=p and x.tipo=t and x.estado='reservado' and x.inicio<f and x.fin>i) then raise exception 'Bloqueo inválido o existen reservas'; end if;
  insert into mimo_turnos_privado.vet_bloqueos(perfil,tipo,inicio,fin) values(p,t,i,f);
 elsif accion='desbloquear' then
  if not g then raise exception 'Solo el titular desbloquea horarios'; end if;
  update mimo_turnos_privado.vet_bloqueos x set activo=false where x.id=(datos->>'id')::uuid and x.perfil=p and x.tipo=t;
  if not found then raise exception 'Bloqueo no disponible'; end if;
 elsif accion='reservar' then
  if not habil or not vis then raise exception 'Agenda no habilitada'; end if;
  i:=(datos->>'inicio')::timestamptz;f:=i+make_interval(mins=>c.minutos);servicio_v:=datos->>'servicio';mascota_v:=btrim(coalesce(datos->>'mascota',''));
  if i is null or (i at time zone 'America/Argentina/Cordoba')::date<>d or char_length(mascota_v) not between 1 and 80 then raise exception 'Reserva inválida'; end if;
  insert into mimo_turnos_privado.turnos(perfil,tipo,usuario_id,inicio,fin,mascota,servicio) values(p,t,u,i,f,mascota_v,servicio_v) returning id into tid;
  return jsonb_build_object('id',tid,'inicio',i,'fin',f);
 elsif accion='reprogramar' then
  if not g then raise exception 'Solo el titular reprograma'; end if;
  tid:=(datos->>'id')::uuid;i:=(datos->>'inicio')::timestamp at time zone 'America/Argentina/Cordoba';f:=i+make_interval(mins=>c.minutos);
  if i is null or (i at time zone 'America/Argentina/Cordoba')::date>(now() at time zone 'America/Argentina/Cordoba')::date+90 then raise exception 'Fecha inválida'; end if;
  update mimo_turnos_privado.turnos x set inicio=i,fin=f where x.id=tid and x.perfil=p and x.tipo=t and x.estado='reservado' and x.inicio>now();
  if not found then raise exception 'Reserva no disponible'; end if;
 elsif accion in ('cancelar','atender') then
  update mimo_turnos_privado.turnos x set estado=case when accion='cancelar' then 'cancelado' else 'atendido' end where x.id=(datos->>'id')::uuid and x.perfil=p and x.tipo=t and x.estado='reservado' and (g or (accion='cancelar' and x.usuario_id=u and x.inicio>now())) and (accion='cancelar' or x.inicio<=now());
  if not found then raise exception 'Reserva no disponible'; end if;
 else raise exception 'Operación inválida';end if;
 return jsonb_build_object('ok',true);
end $$;
create or replace function public.mimo_turnos(accion text,datos jsonb default '{}'::jsonb)
returns jsonb language sql set search_path='' as $$ select mimo_turnos_privado.vet_dispatch(accion,datos) $$;
revoke all on function mimo_turnos_privado.vet_visible(text,text),mimo_turnos_privado.vet_validar(text,text,timestamptz,timestamptz,text,uuid),mimo_turnos_privado.vet_proteger_turno(),mimo_turnos_privado.vet_dispatch(text,jsonb),public.mimo_turnos(text,jsonb) from public,anon,authenticated;
grant execute on function mimo_turnos_privado.vet_dispatch(text,jsonb),public.mimo_turnos(text,jsonb) to authenticated;
revoke execute on function mimo_turnos_privado.operar(text,jsonb) from public,anon,authenticated;
commit;
