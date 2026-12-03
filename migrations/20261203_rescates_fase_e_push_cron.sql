-- MIMOS Fase E: ejecución periódica de push; sin tokens en el repositorio.
create extension if not exists pg_cron with schema pg_catalog;
create extension if not exists pg_net;
-- pg_cron ejecuta una vez por minuto. El token se lee en Vault en el momento de uso.
select cron.schedule('mimo_rescates_push_cada_minuto','* * * * *',
$$
select net.http_post(
 url:='https://okdyvneokhdmbvytnoin.supabase.co/functions/v1/rescate-push',
 headers:=jsonb_build_object(
  'Content-Type','application/json',
  'x-mimos-cron',(select decrypted_secret from vault.decrypted_secrets
    where name='mimos_rescates_cron_token' limit 1)),
 body:='{}'::jsonb,
 timeout_milliseconds:=12000
);
$$);
