-- El propietario verificado puede reemplazar voluntariamente la foto pública.
create or replace function public.mimo_vet_foto_autorizada(ruta text)
returns boolean language sql security definer set search_path='' stable as $photo$
  select auth.uid() is not null
    and split_part(ruta,'/',1)=auth.uid()::text
    and exists(select 1 from mimo_v12_privado.vet_registros v
      where v.titular=auth.uid()
        and ruta=auth.uid()::text||'/'||v.perfil_id::text||'.jpg')
$photo$;
revoke all on function public.mimo_vet_foto_autorizada(text) from public,anon,authenticated;
grant execute on function public.mimo_vet_foto_autorizada(text) to authenticated;
