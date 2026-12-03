-- Corregir moderación y permitir restauración auditada.
-- Rescates Fases C/D: consultas de mapa, bandejas y continuidad del caso.
create or replace function public.mimo_rescates_extra_v1(accion text, datos jsonb default '{}'::jsonb)
returns jsonb language plpgsql security definer set search_path='' as $res$
declare
  u uuid:=auth.uid();
  admin boolean;
  caso_actual mimo_rescates_privado.casos%rowtype;
  cid uuid;
  target uuid;
  nota text;
  total integer;
begin
  if u is null or not exists(select 1 from auth.users x where x.id=u
    and x.email_confirmed_at is not null and x.deleted_at is null and not coalesce(x.is_anonymous,false))
    then raise exception 'Necesitás una cuenta Mimos confirmada.';end if;
  if datos is null or jsonb_typeof(datos)<>'object' or length(datos::text)>4000 then
    raise exception 'Datos inválidos.';end if;
  admin:=exists(select 1 from public.permisos p where p.usuario_id=u and p.rol in ('administrador','superadministrador'));

  if accion='mapa' then
    return coalesce((select jsonb_agg(to_jsonb(q)) from (
      select s.id,s.caso_id,c.especie,c.tipo,c.estado as estado_caso,
        s.observado_en,s.informado_en,s.localidad_publica,
        case when c.ubicacion_sensible then '' else s.zona_publica end as zona_publica,
        s.notas,s.revision,s.precision_publica,
        exists(select 1 from mimo_rescates_privado.medios m where m.avistamiento_id=s.id and m.estado='publico') as tiene_foto,
        -- La API pública nunca entrega coordenadas privadas: los mapas usan centro municipal marcado como orientativo.
        null::numeric as latitud, null::numeric as longitud
      from mimo_rescates_privado.avistamientos s
      join mimo_rescates_privado.casos c on c.id=s.caso_id
      where s.visible and s.revision<>'descartado' and c.visible and c.publicado_en is not null
        and not exists(select 1 from mimo_v13_privado.bloqueos b
          where (b.origen=u and b.destino=c.creador_id)
             or (b.origen=c.creador_id and b.destino=u)
             or (b.origen=u and b.destino=s.informante_id)
             or (b.origen=s.informante_id and b.destino=u))
      order by s.observado_en desc,s.id desc
      limit least(80,greatest(1,coalesce((datos->>'limite')::integer,50)))
      offset least(5000,greatest(0,coalesce((datos->>'desde')::integer,0)))
    )q),'[]'::jsonb);
  end if;

  if accion='mis_seguimientos' then
    return coalesce((select jsonb_agg(to_jsonb(q)) from (
      select g.caso_id,c.especie,c.localidad_publica,c.estado,g.notificacion_interna,
        g.push_autorizado,g.silenciado_en,g.creado_en
      from mimo_rescates_privado.seguidores g
      join mimo_rescates_privado.casos c on c.id=g.caso_id
      where g.usuario_id=u and c.visible
      order by g.creado_en desc limit 100
    )q),'[]'::jsonb);
  end if;
  if accion='mis_invitaciones' then
    return coalesce((select jsonb_agg(to_jsonb(q)) from (
      select col.caso_id,col.alcances,col.invitado_en,c.especie,c.localidad_publica,c.necesidad
      from mimo_rescates_privado.colaboradores col
      join mimo_rescates_privado.casos c on c.id=col.caso_id
      where col.usuario_id=u and col.aceptado_en is null and col.revocado_en is null
        and c.visible and c.publicado_en is not null
      order by col.invitado_en desc limit 50
    )q),'[]'::jsonb);
  end if;

  if accion='casos_ocultos' then
    if not admin then raise exception 'Acceso reservado a moderación.';end if;
    return coalesce((select jsonb_agg(to_jsonb(q)) from (
      select x.id,x.especie,x.localidad_publica,x.creador_id,x.actualizado_en
      from mimo_rescates_privado.casos x where not x.visible
      order by x.actualizado_en desc limit 100
    )q),'[]'::jsonb);
  end if;

    cid:=nullif(datos->>'caso_id','')::uuid;
  if accion in ('colaboradores','reabrir') then
    select * into caso_actual from mimo_rescates_privado.casos where id=cid;
    if not found then raise exception 'Caso inexistente.';end if;
    if u<>caso_actual.creador_id and not admin then raise exception 'No tenés permiso sobre este caso.';end if;
    if accion='colaboradores' then
      return coalesce((select jsonb_agg(jsonb_build_object(
        'usuario_id',x.usuario_id,'alcances',x.alcances,'invitado_en',x.invitado_en,
        'aceptado_en',x.aceptado_en,'revocado_en',x.revocado_en))
        from mimo_rescates_privado.colaboradores x where x.caso_id=cid),'[]'::jsonb);
    end if;
    if caso_actual.estado<>'cerrado' then raise exception 'El caso ya se encuentra activo.';end if;
    nota:=btrim(coalesce(datos->>'motivo',''));
    if length(nota)<5 or length(nota)>1200 then raise exception 'Explicá brevemente por qué reabrís el caso.';end if;
    update mimo_rescates_privado.casos set estado='necesita_ayuda',
      cierre_tipo=null,cerrado_en=null,actualizado_en=now() where id=cid;
    insert into mimo_rescates_privado.novedades(caso_id,autor_id,contenido,estado_anterior,estado_nuevo)
     values(cid,u,nota,'cerrado','necesita_ayuda');
    insert into mimo_rescates_privado.auditoria(caso_id,actor_id,evento,objetivo_id,antes,despues)
     values(cid,u,'caso_reabierto',cid,jsonb_build_object('cierre',caso_actual.cierre_tipo),
       jsonb_build_object('estado','necesita_ayuda','motivo',nota));
    return jsonb_build_object('estado','necesita_ayuda');
  end if;

  if accion='restaurar_caso' then
    if not admin then raise exception 'Acceso reservado a moderación.';end if;
    select * into caso_actual from mimo_rescates_privado.casos where id=cid for update;
    if not found or caso_actual.visible then raise exception 'Ese caso no está oculto.';end if;
    nota:=btrim(coalesce(datos->>'motivo',''));
    if length(nota)<5 or length(nota)>800 then raise exception 'Explicá por qué restaurás el caso.';end if;
    update mimo_rescates_privado.casos
      set visible=true,actualizado_en=now() where id=cid;
    insert into mimo_rescates_privado.auditoria(caso_id,actor_id,evento,objetivo_id,despues)
     values(cid,u,'caso_restaurado',cid,jsonb_build_object('motivo',nota));
    return jsonb_build_object('id',cid,'visible',true);
  end if;

    if accion='denuncias_moderacion' then
    if not admin then raise exception 'Acceso reservado a moderación.';end if;
    return coalesce((select jsonb_agg(to_jsonb(q)) from (
      select d.id,d.caso_id,d.avistamiento_id,d.denunciante_id,d.motivo,d.detalle,d.estado,d.creado_en,
        c.especie,c.localidad_publica
      from mimo_rescates_privado.denuncias d
      join mimo_rescates_privado.casos c on c.id=d.caso_id
      where d.estado='pendiente'
      order by d.creado_en desc limit 100
    )q),'[]'::jsonb);
  end if;
  if accion='resolver_denuncia' then
    if not admin then raise exception 'Acceso reservado a moderación.';end if;
    if coalesce(datos->>'decision','') not in ('revisada','descartada') then
      raise exception 'Decisión inválida.';end if;
    target:=(datos->>'denuncia_id')::uuid;
    select caso_id into cid from mimo_rescates_privado.denuncias
      where id=target and estado='pendiente' for update;
    if not found then raise exception 'No se encontró una denuncia pendiente.';end if;
    update mimo_rescates_privado.denuncias set estado=datos->>'decision' where id=target;
    insert into mimo_rescates_privado.auditoria(caso_id,actor_id,evento,objetivo_id,despues)
      values(cid,u,'denuncia_resuelta',target,jsonb_build_object('decision',datos->>'decision'));
    return jsonb_build_object('id',target,'estado',datos->>'decision');
  end if;
  raise exception 'Acción de búsqueda desconocida.';
end $res$;
revoke all on function public.mimo_rescates_extra_v1(text,jsonb) from public,anon,authenticated;
grant execute on function public.mimo_rescates_extra_v1(text,jsonb) to authenticated;
