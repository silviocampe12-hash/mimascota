-- Web Push: tres cuentas reales de prueba; no persiste dispositivos ni mensajes.
update mimo_rescates_privado.push_config set habilitado=true where id=true;
select set_config('test.pa',(select id::text from auth.users where email_confirmed_at is not null order by created_at limit 1 offset 0),true);
select set_config('test.pb',(select id::text from auth.users where email_confirmed_at is not null order by created_at limit 1 offset 1),true);
select set_config('test.pc',(select id::text from auth.users where email_confirmed_at is not null order by created_at limit 1 offset 2),true);
set local role authenticated;
select set_config('request.jwt.claim.sub',current_setting('test.pb'),true);
DO $subscriber$
declare r jsonb;
begin
 r:=public.mimo_rescates_push_v1('suscribir',jsonb_build_object(
  'endpoint','https://fcm.googleapis.com/fcm/send/mimos-transaccional',
  'p256dh',repeat('A',87),'auth',repeat('B',23)));
 if r->>'activado'<>'true' then raise exception 'FAIL registro push';end if;
end $subscriber$;
select set_config('request.jwt.claim.sub',current_setting('test.pa'),true);
select set_config('test.case',(public.mimo_rescates_v1('crear_caso',jsonb_build_object(
 'tipo','perdido','situacion','no_se','custodia','desconocida',
 'especie','Perro','necesidad','Ayuda para buscar','localidad','Marcos Juárez',
 'confirmar_publicacion',true))->>'id'),true);
select set_config('request.jwt.claim.sub',current_setting('test.pb'),true);
select public.mimo_rescates_v1('seguir',jsonb_build_object('caso_id',current_setting('test.case')::uuid));
select public.mimo_rescates_v1('preferencias_seguimiento',jsonb_build_object('caso_id',current_setting('test.case')::uuid,'push',true));
select set_config('request.jwt.claim.sub',current_setting('test.pc'),true);
select public.mimo_rescates_v1('agregar_avistamiento',jsonb_build_object(
 'caso_id',current_setting('test.case')::uuid,'localidad','Marcos Juárez',
 'observado_en',now()-interval '4 hours','confirmar',true));
reset role;
DO $queued$
begin
 if (select count(*) from mimo_rescates_privado.push_entregas where caso_id=current_setting('test.case')::uuid)<>1 then
  raise exception 'FAIL cola con una notificación por dispositivo';end if;
end $queued$;
set local role service_role;
DO $worker$
declare envios jsonb;
begin
 envios:=public.mimo_rescates_push_worker_v1('lote');
 if jsonb_array_length(envios)<>1 then raise exception 'FAIL worker no reclamó envío';end if;
 perform public.mimo_rescates_push_worker_v1('resultado',jsonb_build_object('id',envios->0->>'id','estado','enviado'));
end $worker$;
reset role;
DO $finish$
begin
 if (select count(*) from mimo_rescates_privado.push_entregas
   where caso_id=current_setting('test.case')::uuid and estado='enviado')<>1 then
  raise exception 'FAIL entrega sin confirmación';end if;
end $finish$;