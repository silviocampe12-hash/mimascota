-- MIMOS · Rescates Fase B · almacenamiento privado y RLS (JPG optimizado, sin EXIF)
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values ('mimo-rescates-v1','mimo-rescates-v1',false,500000,array['image/jpeg'])
on conflict (id) do nothing;

-- La API reserva cada ruta ANTES de subir el archivo. Nadie puede crear rutas libres.
create or replace function public.mimo_rescates_archivo_acceso(ruta text, accion text)
returns boolean language sql security definer set search_path='' stable as $access$
 select auth.uid() is not null and exists (
   select 1 from mimo_rescates_privado.medios m
   join mimo_rescates_privado.casos c on c.id=m.caso_id
   where m.ruta=ruta
     and ruta = m.autor_id::text||'/'||m.caso_id::text||'/'||m.id::text||'.jpg'
     and (
       (accion='escribir' and m.autor_id=auth.uid() and m.estado='reservado')
       or
       (accion='borrar' and m.autor_id=auth.uid() and m.estado in ('reservado','privado','oculto'))
       or
       (accion='leer' and (
         m.autor_id=auth.uid()
         or c.creador_id=auth.uid()
         or exists(select 1 from public.permisos a
           where a.usuario_id=auth.uid() and a.rol in ('administrador','superadministrador'))
         or exists(select 1 from mimo_rescates_privado.colaboradores a
           where a.caso_id=c.id and a.usuario_id=auth.uid()
             and a.aceptado_en is not null and a.revocado_en is null)
         or (m.estado='publico' and c.visible and c.publicado_en is not null
           and (m.avistamiento_id is null or exists(
             select 1 from mimo_rescates_privado.avistamientos s
             where s.id=m.avistamiento_id and s.visible and s.revision<>'descartado'))
           and not exists(select 1 from mimo_v13_privado.bloqueos b
             where (b.origen=auth.uid() and b.destino=c.creador_id)
                or (b.origen=c.creador_id and b.destino=auth.uid())))
       ))
     )
 );
$access$;
revoke all on function public.mimo_rescates_archivo_acceso(text,text) from public,anon,authenticated;
grant execute on function public.mimo_rescates_archivo_acceso(text,text) to authenticated;

create policy mimo_rescates_v1_subida on storage.objects
  for insert to authenticated
  with check(bucket_id='mimo-rescates-v1' and public.mimo_rescates_archivo_acceso(name,'escribir'));

create policy mimo_rescates_v1_lectura on storage.objects
  for select to authenticated
  using(bucket_id='mimo-rescates-v1' and public.mimo_rescates_archivo_acceso(name,'leer'));

create policy mimo_rescates_v1_borrado on storage.objects
  for delete to authenticated
  using(bucket_id='mimo-rescates-v1' and public.mimo_rescates_archivo_acceso(name,'borrar'));

-- Sin UPDATE/UPSERT: foto nueva implica identificador nuevo. Las retiradas se auditan en RPC.
