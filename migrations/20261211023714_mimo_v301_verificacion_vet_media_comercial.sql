
-- Protección adicional de altas veterinarias y archivos comerciales de publicación voluntaria.
create function mimo_v301_privado.verificar_aprobacion() returns trigger language plpgsql security definer set search_path='' as $$
begin
 if new.estado='aprobado' and old.estado is distinct from new.estado and new.tipo='veterinaria' then
   if not exists(select 1 from mimo_v12_privado.vet_registros v where v.titular=new.titular and v.estado='verificado') then
      raise exception 'Primero debe verificarse la matrícula en el registro veterinario existente';
   end if;
 end if;
 return new;
end $$;
revoke all on function mimo_v301_privado.verificar_aprobacion() from public,anon,authenticated;
create trigger mimo_v301_verificar_veterinario before update of estado on public.mimo_habilitaciones_v301 for each row execute function mimo_v301_privado.verificar_aprobacion();
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types) values('mimo-comercios-v301','mimo-comercios-v301',true,350000,array['image/jpeg','image/webp','image/png'])
on conflict(id) do nothing;
create policy mimo_comercios_v301_subir on storage.objects for insert to authenticated with check(bucket_id='mimo-comercios-v301' and (storage.foldername(name))[1]=(select auth.uid())::text and (storage.foldername(name))[2] in ('logos','productos') and lower(storage.extension(name)) in ('jpg','webp','png'));
create policy mimo_comercios_v301_leer on storage.objects for select to authenticated using(bucket_id='mimo-comercios-v301' and (storage.foldername(name))[1]=(select auth.uid())::text);
create policy mimo_comercios_v301_borrar on storage.objects for delete to authenticated using(bucket_id='mimo-comercios-v301' and (storage.foldername(name))[1]=(select auth.uid())::text);
