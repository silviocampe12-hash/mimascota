-- La foto profesional es una decisión de publicación explícita.
-- Bucket separado porque el almacenamiento privado de Mimos NO permite lectura pública.
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
 values('mimo-veterinarios-publico-v1','mimo-veterinarios-publico-v1',true,300000,array['image/jpeg'])
 on conflict(id) do nothing;
create policy mimo_vet_foto_leer on storage.objects for select to authenticated
 using(bucket_id='mimo-veterinarios-publico-v1');
create policy mimo_vet_foto_subir on storage.objects for insert to authenticated
 with check(
  bucket_id='mimo-veterinarios-publico-v1'
  and (storage.foldername(name))[1]=(select auth.uid())::text
  and array_length(storage.foldername(name),1)=1
  and exists(select 1 from mimo_v12_privado.vet_registros v
    where v.titular=auth.uid() and storage.filename(name)=v.perfil_id::text||'.jpg'
      and v.estado<>'verificado')
 );
create policy mimo_vet_foto_actualizar on storage.objects for update to authenticated
 using(bucket_id='mimo-veterinarios-publico-v1'
  and (storage.foldername(name))[1]=(select auth.uid())::text
  and exists(select 1 from mimo_v12_privado.vet_registros v
    where v.titular=auth.uid() and storage.filename(name)=v.perfil_id::text||'.jpg' and v.estado<>'verificado'))
 with check(bucket_id='mimo-veterinarios-publico-v1'
  and (storage.foldername(name))[1]=(select auth.uid())::text
  and exists(select 1 from mimo_v12_privado.vet_registros v
    where v.titular=auth.uid() and storage.filename(name)=v.perfil_id::text||'.jpg' and v.estado<>'verificado'));
create policy mimo_vet_foto_borrar on storage.objects for delete to authenticated
 using(bucket_id='mimo-veterinarios-publico-v1'
  and (storage.foldername(name))[1]=(select auth.uid())::text
  and exists(select 1 from mimo_v12_privado.vet_registros v
    where v.titular=auth.uid() and storage.filename(name)=v.perfil_id::text||'.jpg' and v.estado<>'verificado'));
