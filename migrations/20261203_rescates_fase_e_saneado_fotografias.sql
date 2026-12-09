-- MIMOS Fase E: contrato seguro con procesador de imágenes Edge.
-- Solo service_role puede autorizar el saneado, nunca authenticated/anon.
create or replace function public.mimo_rescates_foto_sanear_v1(
 accion text,p_caso uuid,p_medio uuid,p_usuario uuid)
returns jsonb language plpgsql security definer set search_path='' as $sanear$
declare m mimo_rescates_privado.medios%rowtype;
begin
 select * into m from mimo_rescates_privado.medios
  where id=p_medio and caso_id=p_caso for update;
 if not found then raise exception 'Foto no encontrada.';end if;
 if m.autor_id<>p_usuario or m.estado<>'privado' or m.confirmado_en is null
    then raise exception 'La cuenta no puede revisar esta foto.';end if;
 if accion='consultar' then
   return jsonb_build_object('ruta',m.ruta,'caso_id',m.caso_id,'id',m.id,
     'publicacion_autorizada',m.autoriza_publicacion,'saneada',m.saneada_en is not null);
 end if;
 if accion='confirmar' then
   if not exists(select 1 from storage.objects o where o.bucket_id='mimo-rescates-v1'
     and o.name=m.ruta and o.metadata->>'mimetype'='image/jpeg') then
      raise exception 'El archivo JPEG no está disponible.';end if;
   update mimo_rescates_privado.medios set saneada_en=now()
    where id=p_medio and caso_id=p_caso and autor_id=p_usuario;
   insert into mimo_rescates_privado.auditoria(caso_id,actor_id,evento,objetivo_id)
    values(p_caso,p_usuario,'foto_saneada_servidor',p_medio);
   return jsonb_build_object('saneada',true);
 end if;
 raise exception 'Operación de imagen desconocida.';
end $sanear$;
revoke all on function public.mimo_rescates_foto_sanear_v1(text,uuid,uuid,uuid)
 from public,anon,authenticated;
grant execute on function public.mimo_rescates_foto_sanear_v1(text,uuid,uuid,uuid)
 to service_role;
