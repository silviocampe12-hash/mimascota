-- Fase B: ajuste aditivo y compatible de retirada de medios.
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



-- Permitir retirada individual aun después de ocultar una foto.
create or replace function public.mimo_rescates_foto_retirar_v1(p_caso uuid,p_medio uuid)
returns jsonb language plpgsql security definer set search_path='' as $retirar$
declare
  u uuid:=auth.uid();
  m mimo_rescates_privado.medios%rowtype;
  dueno uuid;
  admin boolean;
begin
  if u is null or not exists(select 1 from auth.users a where a.id=u
    and a.email_confirmed_at is not null and a.deleted_at is null and not coalesce(a.is_anonymous,false))
    then raise exception 'Iniciá sesión para continuar.'; end if;
  select * into m from mimo_rescates_privado.medios
    where id=p_medio and caso_id=p_caso for update;
  if not found then raise exception 'Fotografía no encontrada.'; end if;
  select creador_id into dueno from mimo_rescates_privado.casos where id=p_caso;
  admin:=exists(select 1 from public.permisos a where a.usuario_id=u
    and a.rol in ('administrador','superadministrador'));
  if m.autor_id<>u and dueno<>u and not admin then
    raise exception 'No tenés permiso para retirar esta fotografía.';
  end if;
  if m.estado<>'oculto' then
    update mimo_rescates_privado.medios set estado='oculto' where id=p_medio;
    insert into mimo_rescates_privado.auditoria(caso_id,actor_id,evento,objetivo_id)
      values(p_caso,u,'foto_retirada',p_medio);
  end if;
  return jsonb_build_object('id',m.id,'estado','oculto',
    'puede_borrar_archivo',m.autor_id=u,'ruta',case when m.autor_id=u then m.ruta else null end);
end $retirar$;
revoke all on function public.mimo_rescates_foto_retirar_v1(uuid,uuid) from public,anon,authenticated;
grant execute on function public.mimo_rescates_foto_retirar_v1(uuid,uuid) to authenticated;
