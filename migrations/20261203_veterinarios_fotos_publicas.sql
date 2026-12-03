-- Fotos profesionales públicas: bucket separado del privado de mascotas.
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
 values('mimo-veterinarios-publico-v1','mimo-veterinarios-publico-v1',true,300000,array['image/jpeg'])
 on conflict(id) do nothing;
create or replace function public.mimo_vet_foto_autorizada(ruta text)
returns boolean language sql security definer set search_path='' stable as $photo$
  select auth.uid() is not null
    and split_part(ruta,'/',1)=auth.uid()::text
    and exists(select 1 from mimo_v12_privado.vet_registros v
      where v.titular=auth.uid()
        and ruta=auth.uid()::text||'/'||v.perfil_id::text||'.jpg'
        and v.estado<>'verificado')
$photo$;
revoke all on function public.mimo_vet_foto_autorizada(text) from public,anon,authenticated;
grant execute on function public.mimo_vet_foto_autorizada(text) to authenticated;
create policy mimo_vet_foto_leer on storage.objects for select to authenticated
 using(bucket_id='mimo-veterinarios-publico-v1');
create policy mimo_vet_foto_subir on storage.objects for insert to authenticated
 with check(bucket_id='mimo-veterinarios-publico-v1'
  and public.mimo_vet_foto_autorizada(name));
create policy mimo_vet_foto_actualizar on storage.objects for update to authenticated
 using(bucket_id='mimo-veterinarios-publico-v1' and public.mimo_vet_foto_autorizada(name))
 with check(bucket_id='mimo-veterinarios-publico-v1' and public.mimo_vet_foto_autorizada(name));
create policy mimo_vet_foto_borrar on storage.objects for delete to authenticated
 using(bucket_id='mimo-veterinarios-publico-v1' and public.mimo_vet_foto_autorizada(name));
