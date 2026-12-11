
-- v30.1: entidades compartidas. No modificar tablas ni registros anteriores.
create table public.mimo_establecimientos_v301 (
 id uuid primary key default gen_random_uuid(),
 titular uuid not null default auth.uid() references auth.users(id) on delete cascade,
 nombre text not null check (length(btrim(nombre)) between 2 and 100),
 ciudad text not null check (length(btrim(ciudad)) between 2 and 100),
 direccion text not null default '' check(length(direccion)<=180),
 contacto text not null default '' check(length(contacto)<=100),
 descripcion text not null default '' check(length(descripcion)<=500),
 fachada jsonb not null default '{"cartel":"madera","toldo":"crema","color":"terracota"}' check(jsonb_typeof(fachada)='object' and octet_length(fachada::text)<=4096),
 creado_en timestamptz not null default now(),
 unique(id,titular)
);
create table public.mimo_habilitaciones_v301 (
 establecimiento uuid not null,
 titular uuid not null default auth.uid(),
 tipo text not null check(tipo in ('veterinaria','peluqueria','paseador','comercio','adiestramiento','guarderia','traslado')),
 estado text not null default 'pendiente' check(estado in ('pendiente','aprobado','rechazado','suspendido')),
 creado_en timestamptz not null default now(),
 primary key(establecimiento,tipo),
 unique(establecimiento,tipo,titular),
 foreign key(establecimiento,titular) references public.mimo_establecimientos_v301(id,titular) on delete cascade
);
create table public.mimo_ofertas_v301 (
 id uuid primary key default gen_random_uuid(),
 establecimiento uuid not null,
 titular uuid not null default auth.uid(),
 tipo text not null,
 nombre text not null check(length(btrim(nombre)) between 2 and 100),
 descripcion text not null default '' check(length(descripcion)<=500),
 precio numeric(12,2) check(precio>=0),
 duracion integer not null default 30 check(duracion between 15 and 180),
 cupo integer not null default 1 check(cupo between 1 and 6),
 visible boolean not null default true,
 destacado boolean not null default false,
 categoria text not null default 'otros' check(length(categoria)<=60),
 stock integer check(stock>=0),
 foto text not null default '' check(length(foto)<=250 and (foto='' or foto like titular::text||'/%')),
 creado_en timestamptz not null default now(),
 unique(id,establecimiento,tipo,titular),
 foreign key(establecimiento,tipo,titular) references public.mimo_habilitaciones_v301(establecimiento,tipo,titular) on delete cascade,
 check(tipo='paseador' or cupo=1)
);
create table public.mimo_franjas_v301 (
 id uuid primary key default gen_random_uuid(),
 oferta uuid not null,
 establecimiento uuid not null,
 tipo text not null check(tipo<>'comercio'),
 titular uuid not null default auth.uid(),
 inicio timestamptz not null,
 fin timestamptz not null,
 cupo integer not null check(cupo between 1 and 6),
 ocupados integer not null default 0 check(ocupados between 0 and cupo),
 activa boolean not null default true,
 unique(titular,inicio),
 foreign key(oferta,establecimiento,tipo,titular) references public.mimo_ofertas_v301(id,establecimiento,tipo,titular) on delete restrict,
 check(fin>inicio and fin<=inicio+interval '180 minutes')
);
create table public.mimo_reservas_v301 (
 id uuid primary key default gen_random_uuid(),
 franja uuid not null references public.mimo_franjas_v301(id) on delete restrict,
 cliente uuid not null references auth.users(id) on delete restrict,
 mascota_id text not null check(length(mascota_id)<=100),
 mascota_nombre text not null check(length(mascota_nombre) between 1 and 100),
 estado text not null default 'pendiente' check(estado in ('pendiente','confirmado','cancelado','rechazado','completado')),
 creado_en timestamptz not null default now()
);
create unique index mimo_reserva_activa_v301 on public.mimo_reservas_v301(franja,cliente,mascota_id) where estado in ('pendiente','confirmado');
create index mimo_est_titular_v301 on public.mimo_establecimientos_v301(titular);
create index mimo_hab_titular_v301 on public.mimo_habilitaciones_v301(titular,estado);
create index mimo_ofertas_est_v301 on public.mimo_ofertas_v301(establecimiento,tipo);
create index mimo_franja_oferta_v301 on public.mimo_franjas_v301(oferta,inicio);
create index mimo_reserva_cliente_v301 on public.mimo_reservas_v301(cliente);
alter table public.mimo_establecimientos_v301 enable row level security;
alter table public.mimo_habilitaciones_v301 enable row level security;
alter table public.mimo_ofertas_v301 enable row level security;
alter table public.mimo_franjas_v301 enable row level security;
alter table public.mimo_reservas_v301 enable row level security;
revoke all on public.mimo_establecimientos_v301,public.mimo_habilitaciones_v301,public.mimo_ofertas_v301,public.mimo_franjas_v301,public.mimo_reservas_v301 from public,anon,authenticated;
grant select on public.mimo_establecimientos_v301,public.mimo_habilitaciones_v301,public.mimo_ofertas_v301,public.mimo_franjas_v301,public.mimo_reservas_v301 to authenticated;
grant insert(nombre,ciudad,direccion,contacto,descripcion,fachada),update(nombre,ciudad,direccion,contacto,descripcion,fachada) on public.mimo_establecimientos_v301 to authenticated;
grant insert(establecimiento,tipo),update(estado) on public.mimo_habilitaciones_v301 to authenticated;
grant insert(establecimiento,tipo,nombre,descripcion,precio,duracion,cupo,visible,destacado,categoria,stock,foto),update(nombre,descripcion,precio,duracion,cupo,visible,destacado,categoria,stock,foto) on public.mimo_ofertas_v301 to authenticated;

create policy est_leer_v301 on public.mimo_establecimientos_v301 for select to authenticated using (
 titular=(select auth.uid()) or exists(select 1 from public.permisos p where p.usuario_id=(select auth.uid()) and p.rol in ('administrador','superadministrador')) or exists(select 1 from public.mimo_habilitaciones_v301 h where h.establecimiento=mimo_establecimientos_v301.id and h.estado='aprobado')
);
create policy est_crear_v301 on public.mimo_establecimientos_v301 for insert to authenticated with check(titular=(select auth.uid()));
create policy est_editar_v301 on public.mimo_establecimientos_v301 for update to authenticated using(titular=(select auth.uid())) with check(titular=(select auth.uid()));
create policy hab_leer_v301 on public.mimo_habilitaciones_v301 for select to authenticated using(estado='aprobado' or titular=(select auth.uid()) or exists(select 1 from public.permisos p where p.usuario_id=(select auth.uid()) and p.rol in ('administrador','superadministrador')));
create policy hab_solicitar_v301 on public.mimo_habilitaciones_v301 for insert to authenticated with check(titular=(select auth.uid()) and estado='pendiente');
create policy hab_revisar_v301 on public.mimo_habilitaciones_v301 for update to authenticated using(exists(select 1 from public.permisos p where p.usuario_id=(select auth.uid()) and p.rol in ('administrador','superadministrador'))) with check(exists(select 1 from public.permisos p where p.usuario_id=(select auth.uid()) and p.rol in ('administrador','superadministrador')));
create policy oferta_leer_v301 on public.mimo_ofertas_v301 for select to authenticated using(titular=(select auth.uid()) or (visible and exists(select 1 from public.mimo_habilitaciones_v301 h where h.establecimiento=mimo_ofertas_v301.establecimiento and h.tipo=mimo_ofertas_v301.tipo and h.estado='aprobado')));
create policy oferta_crear_v301 on public.mimo_ofertas_v301 for insert to authenticated with check(titular=(select auth.uid()));
create policy oferta_editar_v301 on public.mimo_ofertas_v301 for update to authenticated using(titular=(select auth.uid())) with check(titular=(select auth.uid()));
create policy franja_leer_v301 on public.mimo_franjas_v301 for select to authenticated using(titular=(select auth.uid()) or (activa and exists(select 1 from public.mimo_ofertas_v301 o where o.id=oferta and o.visible) and exists(select 1 from public.mimo_habilitaciones_v301 h where h.establecimiento=mimo_franjas_v301.establecimiento and h.tipo=mimo_franjas_v301.tipo and h.estado='aprobado')) or exists(select 1 from public.mimo_reservas_v301 r where r.franja=mimo_franjas_v301.id and r.cliente=(select auth.uid())));
-- La política de reservas no consulta franjas por RLS (evita recursión); titular se guarda como referencia controlada.
alter table public.mimo_reservas_v301 add column titular uuid not null references auth.users(id) on delete restrict;
create policy reserva_leer_v301 on public.mimo_reservas_v301 for select to authenticated using(cliente=(select auth.uid()) or titular=(select auth.uid()));

-- Las operaciones de agenda se ejecutan bajo bloqueo de propietario/turno.
create schema if not exists mimo_v301_privado;
revoke all on schema mimo_v301_privado from public,anon,authenticated;
grant usage on schema mimo_v301_privado to authenticated;
create or replace function mimo_v301_privado.agenda(accion text, datos jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid(); o public.mimo_ofertas_v301%rowtype; f public.mimo_franjas_v301%rowtype; r public.mimo_reservas_v301%rowtype; i timestamptz; fin timestamptz; nombre text; destino text; c integer:=0; item jsonb;
begin
 if u is null then raise exception 'Iniciá sesión'; end if;
 if accion='publicar' then
   select * into o from public.mimo_ofertas_v301 where id=(datos->>'oferta')::uuid and titular=u and tipo<>'comercio';
   if not found then raise exception 'Servicio no autorizado'; end if;
   if not exists(select 1 from public.mimo_habilitaciones_v301 h where h.establecimiento=o.establecimiento and h.tipo=o.tipo and h.estado='aprobado') then raise exception 'El servicio debe estar aprobado'; end if;
   if jsonb_typeof(datos->'horas')<>'array' or jsonb_array_length(datos->'horas')>96 then raise exception 'Lista de horarios inválida'; end if;
   perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(u::text,301));
   for item in select value from jsonb_array_elements(datos->'horas') loop
     i:=(item#>>'{}')::timestamptz; fin:=i+make_interval(mins=>o.duracion);
     if i<=now() or i>now()+interval '90 days' then raise exception 'Horario fuera de los próximos 90 días'; end if;
     if exists(select 1 from public.mimo_franjas_v301 x where x.titular=u and ((x.activa and x.inicio<fin and x.fin>i) or x.inicio=i)) then continue; end if;
     insert into public.mimo_franjas_v301(oferta,establecimiento,tipo,titular,inicio,fin,cupo) values(o.id,o.establecimiento,o.tipo,u,i,fin,o.cupo);
     c:=c+1;
   end loop;
   return jsonb_build_object('creados',c);
 elsif accion='reservar' then
   select * into f from public.mimo_franjas_v301 where id=(datos->>'franja')::uuid for update;
   if not found or not f.activa or f.inicio<=now() or f.ocupados>=f.cupo then raise exception 'Horario no disponible'; end if;
   if not exists(select 1 from public.mimo_habilitaciones_v301 h join public.mimo_ofertas_v301 a on a.establecimiento=h.establecimiento and a.tipo=h.tipo where a.id=f.oferta and a.visible and h.estado='aprobado') then raise exception 'Servicio no disponible'; end if;
   select m->>'nombre' into nombre from public.mimo_cuenta_datos d cross join lateral jsonb_array_elements(case when jsonb_typeof(d.contenido)='array' then d.contenido else '[]'::jsonb end) m where d.propietario=u and d.clave='mimo_mascotas' and m->>'id'=datos->>'mascota';
   if nombre is null or length(nombre)>100 then raise exception 'Elegí una mascota de tu cuenta'; end if;
   insert into public.mimo_reservas_v301(franja,cliente,titular,mascota_id,mascota_nombre) values(f.id,u,f.titular,datos->>'mascota',nombre) returning * into r;
   update public.mimo_franjas_v301 set ocupados=ocupados+1 where id=f.id;
   return jsonb_build_object('id',r.id,'estado',r.estado);
 elsif accion='estado' then
   select * into r from public.mimo_reservas_v301 where id=(datos->>'id')::uuid and (cliente=u or titular=u) for update;
   if not found then raise exception 'Reserva no autorizada'; end if;
   select * into f from public.mimo_franjas_v301 where id=r.franja for update;
   destino:=datos->>'estado';
   if destino='cancelado' and r.estado in ('pendiente','confirmado') and f.inicio>now() then null;
   elsif u=r.titular and destino in ('confirmado','rechazado') and r.estado='pendiente' and f.inicio>now() then null;
   elsif u=r.titular and destino='completado' and r.estado='confirmado' and f.inicio<=now() then null;
   else raise exception 'Cambio de estado no permitido'; end if;
   update public.mimo_reservas_v301 set estado=destino where id=r.id;
   if destino in ('cancelado','rechazado') then update public.mimo_franjas_v301 set ocupados=ocupados-1 where id=f.id; end if;
   return jsonb_build_object('estado',destino);
 elsif accion='bloquear' then
   select * into f from public.mimo_franjas_v301 where id=(datos->>'franja')::uuid and titular=u for update;
   if not found or f.ocupados<>0 or f.inicio<=now() then raise exception 'No podés bloquear un horario con reservas o vencido'; end if;
   update public.mimo_franjas_v301 set activa=false where id=f.id;
   return jsonb_build_object('bloqueado',true);
 end if;
 raise exception 'Acción inválida';
end $$;
revoke all on function mimo_v301_privado.agenda(text,jsonb) from public,anon,authenticated;
grant execute on function mimo_v301_privado.agenda(text,jsonb) to authenticated;
create function public.mimo_agenda_v301(accion text,datos jsonb) returns jsonb language sql security invoker set search_path='' as $$ select mimo_v301_privado.agenda(accion,datos) $$;
revoke all on function public.mimo_agenda_v301(text,jsonb) from public,anon,authenticated;
grant execute on function public.mimo_agenda_v301(text,jsonb) to authenticated;
