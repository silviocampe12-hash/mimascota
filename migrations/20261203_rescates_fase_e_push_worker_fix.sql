-- Función de cola corregida, sin tocar suscripciones.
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
