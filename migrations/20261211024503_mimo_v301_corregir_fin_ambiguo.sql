CREATE OR REPLACE FUNCTION mimo_v301_privado.agenda(accion text, datos jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare u uuid:=auth.uid(); o public.mimo_ofertas_v301%rowtype; f public.mimo_franjas_v301%rowtype; r public.mimo_reservas_v301%rowtype; i timestamptz; v_fin timestamptz; nombre text; destino text; c integer:=0; item jsonb;
begin
 if u is null then raise exception 'Iniciá sesión'; end if;
 if accion='publicar' then
   select * into o from public.mimo_ofertas_v301 where id=(datos->>'oferta')::uuid and titular=u and tipo<>'comercio';
   if not found then raise exception 'Servicio no autorizado'; end if;
   if not exists(select 1 from public.mimo_habilitaciones_v301 h where h.establecimiento=o.establecimiento and h.tipo=o.tipo and h.estado='aprobado') then raise exception 'El servicio debe estar aprobado'; end if;
   if jsonb_typeof(datos->'horas')<>'array' or jsonb_array_length(datos->'horas')>96 then raise exception 'Lista de horarios inválida'; end if;
   perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(u::text,301));
   for item in select value from jsonb_array_elements(datos->'horas') loop
     i:=(item#>>'{}')::timestamptz; v_fin:=i+make_interval(mins=>o.duracion);
     if i<=now() or i>now()+interval '90 days' then raise exception 'Horario fuera de los próximos 90 días'; end if;
     if exists(select 1 from public.mimo_franjas_v301 x where x.titular=u and ((x.activa and x.inicio<v_fin and x.fin>i) or x.inicio=i)) then continue; end if;
     insert into public.mimo_franjas_v301(oferta,establecimiento,tipo,titular,inicio,fin,cupo) values(o.id,o.establecimiento,o.tipo,u,i,v_fin,o.cupo);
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
end $function$
