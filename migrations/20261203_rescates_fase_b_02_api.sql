-- MIMOS · Rescates Fase B · API transaccional, autenticada y restringida
-- Las tablas están en mimo_rescates_privado, nunca se conceden a anon/authenticated.
create or replace function public.mimo_rescates_v1(accion text, datos jsonb default '{}'::jsonb)
returns jsonb language plpgsql security definer set search_path='' as $rescate$
declare
 u uuid:=auth.uid();
 ad boolean:=false;
 c mimo_rescates_privado.casos%rowtype;
 s mimo_rescates_privado.avistamientos%rowtype;
 co mimo_rescates_privado.colaboradores%rowtype;
 med mimo_rescates_privado.medios%rowtype;
 cid uuid;
 sid uuid;
 oid uuid;
 otro uuid;
 tipo text;
 nota text;
 motivo text;
 nuevo_estado text;
 cierre text;
 scopes text[];
 r jsonb;
 clave text;
 cant integer;
begin
 if u is null or not exists(select 1 from auth.users au where au.id=u
   and au.email_confirmed_at is not null and au.deleted_at is null and not coalesce(au.is_anonymous,false)) then
   raise exception 'Necesitás iniciar sesión con una cuenta confirmada.';
 end if;
 ad:=exists(select 1 from public.permisos p where p.usuario_id=u
      and p.rol in ('administrador','superadministrador'));
 if datos is null or jsonb_typeof(datos)<>'object' or length(datos::text)>40000 then
   raise exception 'La información enviada no tiene un formato válido.';
 end if;

 if accion='crear_caso' then
   -- Contador conservador, serializado por cuenta para evitar envíos simultáneos abusivos.
   perform pg_advisory_xact_lock(hashtextextended(u::text,701));
   if (select count(*) from mimo_rescates_privado.casos x
       where x.creador_id=u and x.creado_en>now()-interval '1 hour')>=5 then
     raise exception 'Alcanzaste el límite temporal de avisos. Intentá más tarde.';
   end if;
   tipo:=datos->>'tipo';
   if tipo not in ('rescate','perdido','encontrado') then raise exception 'Elegí el tipo de aviso.'; end if;
   if coalesce(datos->>'situacion','') not in ('peligro','perdido_abandonado','a_salvo_necesita_ayuda','no_se')
      or coalesce(datos->>'custodia','') not in ('en_el_lugar','conmigo','con_tercero','desconocida') then
     raise exception 'Indicá qué sucede y dónde está el animal, si lo sabés.';
   end if;
   if length(btrim(coalesce(datos->>'especie','')))<2
      or length(btrim(coalesce(datos->>'especie','')))>90
      or length(btrim(coalesce(datos->>'necesidad','')))<2
      or length(btrim(coalesce(datos->>'necesidad','')))>160
      or length(btrim(coalesce(datos->>'localidad','')))<2
      or length(btrim(coalesce(datos->>'localidad','')))>120 then
     raise exception 'Completá especie, ayuda necesaria y localidad (o ubicación desconocida).';
   end if;
   if jsonb_typeof(coalesce(datos->'descripcion','{}'::jsonb))<>'object'
      or length(coalesce(datos->'descripcion','{}'::jsonb)::text)>4000 then
     raise exception 'La descripción contiene datos inválidos.';
   end if;
   if length(coalesce(datos->>'zona',''))>160 or length(coalesce(datos->>'ubicacion_privada',''))>800 then
     raise exception 'La ubicación es demasiado extensa.';
   end if;
   if coalesce(datos->>'confirmar_publicacion','')<>'true' then
     raise exception 'Revisá y confirmá la información antes de publicar.';
   end if;
   if nullif(datos->>'mascota_id','') is not null then
     if (datos->>'mascota_id') !~ '^[0-9a-fA-F-]{36}situacion,custodia,especie,descripcion,necesidad,localidad_publica,
     zona_publica,ubicacion_privada,precision_publica,ubicacion_sensible,apodo_contacto,publicado_en
   )values(
     u,nullif(datos->>'mascota_id','')::uuid,tipo,datos->>'situacion',datos->>'custodia',btrim(datos->>'especie'),
     coalesce(datos->'descripcion','{}'::jsonb),btrim(datos->>'necesidad'),
     btrim(datos->>'localidad'),btrim(coalesce(datos->>'zona','')),
     btrim(coalesce(datos->>'ubicacion_privada','')),'textual',
     true,left(btrim(coalesce(datos->>'apodo','')),80),now()
   ) returning * into c;
   insert into mimo_rescates_privado.auditoria(caso_id,actor_id,evento,objetivo_id,despues)
     values(c.id,u,'caso_creado',c.id,jsonb_build_object('tipo',c.tipo,'situacion',c.situacion,'estado',c.estado));
   return jsonb_build_object('id',c.id,'estado',c.estado,'publicado_en',c.publicado_en);
 end if;

 if accion='listar_casos' then
   return coalesce((select jsonb_agg(to_jsonb(t)) from (
     select x.id,x.creador_id as autor,x.tipo,x.situacion,x.custodia,x.especie,
       x.necesidad,x.descripcion,x.localidad_publica,
       case when x.ubicacion_sensible then '' else x.zona_publica end as zona_publica,
       x.estado,x.cierre_tipo,x.creado_en,x.actualizado_en,
       x.apodo_contacto, x.publicado_en
     from mimo_rescates_privado.casos x
     where x.publicado_en is not null and x.visible
       and not exists(select 1 from mimo_v13_privado.bloqueos b
         where (b.origen=u and b.destino=x.creador_id) or (b.origen=x.creador_id and b.destino=u))
     order by x.publicado_en desc,x.id desc
     limit least(60,greatest(1,coalesce(nullif(datos->>'limite','')::integer,30)))
     offset least(10000,greatest(0,coalesce(nullif(datos->>'desde','')::integer,0)))
   ) t),'[]'::jsonb);
 end if;

 if accion='mis_casos' then
   return coalesce((select jsonb_agg(to_jsonb(t)) from (
      select x.id,x.creador_id as autor,x.tipo,x.especie,x.necesidad,x.localidad_publica,
        x.estado,x.cierre_tipo,x.creado_en,x.publicado_en,x.visible
      from mimo_rescates_privado.casos x where x.creador_id=u
      order by x.creado_en desc limit 100
   ) t),'[]'::jsonb);
 end if;

 if accion='mis_notificaciones' then
   return coalesce((select jsonb_agg(to_jsonb(t)) from (
     select n.id,n.caso_id,n.avistamiento_id,n.tipo,n.contenido,n.creado_en,n.leido_en
     from mimo_rescates_privado.notificaciones n
     where n.receptor_id=u order by n.creado_en desc limit 100
   ) t),'[]'::jsonb);
 end if;
 if accion='leer_notificacion' then
   update mimo_rescates_privado.notificaciones set leido_en=coalesce(leido_en,now())
   where id=(datos->>'id')::uuid and receptor_id=u;
   if not found then raise exception 'Esa notificación no está disponible.'; end if;
   return jsonb_build_object('ok',true);
 end if;

 cid:=nullif(datos->>'caso_id','')::uuid;
 if cid is null then raise exception 'Indicá el caso correspondiente.'; end if;
 select * into c from mimo_rescates_privado.casos where id=cid;
 if not found then raise exception 'No encontramos el caso.'; end if;

 select * into co from mimo_rescates_privado.colaboradores
    where caso_id=cid and usuario_id=u and aceptado_en is not null and revocado_en is null;
 if not c.visible and not (ad or c.creador_id=u or co.usuario_id=u) then
   raise exception 'El caso está oculto.';
 end if;
 if c.publicado_en is null and not (ad or c.creador_id=u or co.usuario_id=u) then
   raise exception 'El caso no está publicado.';
 end if;
 if c.creador_id<>u and not ad and not exists(
   select 1 from mimo_rescates_privado.colaboradores x
     where x.caso_id=cid and x.usuario_id=u and x.aceptado_en is not null and x.revocado_en is null
   ) and exists(select 1 from mimo_v13_privado.bloqueos b
     where (b.origen=u and b.destino=c.creador_id) or (b.origen=c.creador_id and b.destino=u)) then
     raise exception 'No podés acceder al caso de este perfil.';
 end if;

 if accion='ver_caso' then
   return (select jsonb_build_object(
     'id',x.id,'autor',x.creador_id,'tipo',x.tipo,'situacion',x.situacion,
     'custodia',x.custodia,'especie',x.especie,'descripcion',x.descripcion,
     'necesidad',x.necesidad,'localidad',x.localidad_publica,
     'zona',case when x.ubicacion_sensible then '' else x.zona_publica end,
     'estado',x.estado,'cierre_tipo',x.cierre_tipo,'creado_en',x.creado_en,
     'publicado_en',x.publicado_en,'cerrado_en',x.cerrado_en,
     'apodo',x.apodo_contacto,'mascota_propia',case when x.creador_id=u then x.mascota_id else null end,'es_autor',x.creador_id=u,
     'puede_editar',(x.creador_id=u or ad or coalesce((co.usuario_id=u and 'editar'=any(co.alcances)),false)),
     'puede_novedades',(x.creador_id=u or ad or coalesce((co.usuario_id=u and 'novedades'=any(co.alcances)),false)),
     'puede_cerrar',(x.creador_id=u or ad or (co.usuario_id=u and 'cerrar'=any(co.alcances))),
     'sigo',exists(select 1 from mimo_rescates_privado.seguidores g where g.caso_id=cid and g.usuario_id=u)
   ) from mimo_rescates_privado.casos x where x.id=cid);
 end if;

 if accion='mis_datos_privados' then
   if c.creador_id<>u and not ad then raise exception 'Solo el responsable puede consultar la ubicación restringida.'; end if;
   return jsonb_build_object('ubicacion_privada',c.ubicacion_privada,
      'latitud',c.latitud_privada,'longitud',c.longitud_privada,'ubicacion_sensible',c.ubicacion_sensible,
      'zona',c.zona_publica);
 end if;

 if accion='actualizar_caso' then
   if c.creador_id<>u and not ad and not coalesce((co.usuario_id=u and 'editar'=any(co.alcances)),false)
     then raise exception 'No tenés permiso para editar este caso.'; end if;
   if length(btrim(coalesce(datos->>'necesidad',c.necesidad)))<2
      or length(coalesce(datos->>'necesidad',c.necesidad))>160
      or length(coalesce(datos->>'zona',c.zona_publica))>160
      or length(coalesce(datos->>'ubicacion_privada',c.ubicacion_privada))>800 then
     raise exception 'Revisá la longitud de los datos.';
   end if;
   if datos ? 'descripcion' and
       (jsonb_typeof(datos->'descripcion')<>'object' or length((datos->'descripcion')::text)>4000)
     then raise exception 'La descripción no es válida.'; end if;
   update mimo_rescates_privado.casos x
     set necesidad=coalesce(datos->>'necesidad',x.necesidad),
       descripcion=coalesce(datos->'descripcion',x.descripcion),
       zona_publica=coalesce(datos->>'zona',x.zona_publica),
       ubicacion_privada=coalesce(datos->>'ubicacion_privada',x.ubicacion_privada),
       actualizado_en=now() where x.id=cid;
   insert into mimo_rescates_privado.auditoria(caso_id,actor_id,evento,objetivo_id)
    values(cid,u,'caso_editado',cid);
   return jsonb_build_object('ok',true);
 end if;

 if accion='agregar_novedad' then
   if c.estado='cerrado' then raise exception 'Reabrí el caso antes de agregar novedades.'; end if;
   if c.creador_id<>u and not ad and not coalesce((co.usuario_id=u and 'novedades'=any(co.alcances)),false)
     then raise exception 'No tenés permiso para publicar novedades.'; end if;
   nota:=btrim(coalesce(datos->>'texto',''));
   if length(nota) not between 2 and 2000 then raise exception 'La novedad debe tener entre 2 y 2000 caracteres.'; end if;
   insert into mimo_rescates_privado.novedades(caso_id,autor_id,contenido) values(cid,u,nota) returning id into oid;
   insert into mimo_rescates_privado.auditoria(caso_id,actor_id,evento,objetivo_id)
     values(cid,u,'novedad_creada',oid);
   insert into mimo_rescates_privado.notificaciones(receptor_id,caso_id,tipo,contenido)
    select distinct receptor,cid,'novedad','Hay una novedad en una búsqueda que seguís'
    from (
      select c.creador_id as receptor union
      select x.usuario_id from mimo_rescates_privado.colaboradores x
       where x.caso_id=cid and x.revocado_en is null and x.aceptado_en is not null union
      select x.usuario_id from mimo_rescates_privado.seguidores x
       where x.caso_id=cid and x.notificacion_interna and x.silenciado_en is null
    ) t where receptor<>u;
   return jsonb_build_object('id',oid);
 end if;
 if accion='listar_novedades' then
   return coalesce((select jsonb_agg(to_jsonb(t)) from (
     select id,autor_id,contenido,estado_anterior,estado_nuevo,creado_en
     from mimo_rescates_privado.novedades
     where caso_id=cid order by creado_en desc limit 100
   ) t),'[]'::jsonb);
 end if;

 if accion='invitar_colaborador' then
   if c.creador_id<>u and not ad then raise exception 'Solo el responsable puede invitar colaboradores.'; end if;
   otro:=(datos->>'usuario_id')::uuid;
   if otro=u or otro is null or not exists(select 1 from auth.users where id=otro and email_confirmed_at is not null)
     then raise exception 'Elegí una cuenta Mimos válida distinta de la tuya.'; end if;
   if exists(select 1 from mimo_v13_privado.bloqueos b
     where (b.origen=u and b.destino=otro) or (b.origen=otro and b.destino=u)) then
     raise exception 'No se puede invitar a esta cuenta.';
   end if;
   scopes:=array(select jsonb_array_elements_text(coalesce(datos->'alcances','[]'::jsonb)));
   if cardinality(scopes)=0 or scopes <@ array['novedades','editar','avistamientos','revisar','estado','cerrar']::text[] is not true
     then raise exception 'Elegí permisos de colaboración válidos.'; end if;
   insert into mimo_rescates_privado.colaboradores(caso_id,usuario_id,invitado_por,alcances)
     values(cid,otro,u,scopes)
   on conflict(caso_id,usuario_id) do update set
     invitado_por=excluded.invitado_por,alcances=excluded.alcances,
     aceptado_en=null,revocado_en=null,invitado_en=now();
   insert into mimo_rescates_privado.auditoria(caso_id,actor_id,evento,objetivo_id,despues)
     values(cid,u,'colaborador_invitado',otro,jsonb_build_object('alcances',scopes));
   insert into mimo_rescates_privado.notificaciones(receptor_id,caso_id,tipo,contenido)
     values(otro,cid,'colaboracion','Te invitaron a colaborar en un caso');
   return jsonb_build_object('ok',true);
 end if;

 if accion='responder_colaboracion' then
   if co.usuario_id=u then raise exception 'La invitación ya fue aceptada.'; end if;
   tipo:=datos->>'respuesta';
   if tipo not in ('aceptar','rechazar') then raise exception 'Respuesta desconocida.'; end if;
   update mimo_rescates_privado.colaboradores x set
      aceptado_en=case when tipo='aceptar' then now() else null end,
      revocado_en=case when tipo='rechazar' then now() else null end
     where x.caso_id=cid and x.usuario_id=u
       and x.aceptado_en is null and x.revocado_en is null;
   if not found then raise exception 'No tenés una invitación pendiente.'; end if;
   insert into mimo_rescates_privado.auditoria(caso_id,actor_id,evento,objetivo_id)
     values(cid,u,'colaboracion_'||tipo,u);
   return jsonb_build_object('ok',true);
 end if;
 if accion='revocar_colaborador' then
   if c.creador_id<>u and not ad then raise exception 'Solo el responsable puede revocar permisos.'; end if;
   otro:=(datos->>'usuario_id')::uuid;
   update mimo_rescates_privado.colaboradores set revocado_en=now()
     where caso_id=cid and usuario_id=otro and revocado_en is null;
   if not found then raise exception 'El colaborador no tiene permisos activos.'; end if;
   insert into mimo_rescates_privado.auditoria(caso_id,actor_id,evento,objetivo_id)
    values(cid,u,'colaborador_revocado',otro);
   return jsonb_build_object('ok',true);
 end if;

 if accion='seguir' then
   if c.publicado_en is null or not c.visible then raise exception 'No se puede seguir este caso.'; end if;
   insert into mimo_rescates_privado.seguidores(caso_id,usuario_id,notificacion_interna,push_autorizado)
     values(cid,u,true,false)
   on conflict(caso_id,usuario_id) do update set silenciado_en=null,
     notificacion_interna=true;
   return jsonb_build_object('siguiendo',true);
 end if;
 if accion='preferencias_seguimiento' then
   update mimo_rescates_privado.seguidores set
     notificacion_interna=coalesce((datos->>'internas')::boolean,notificacion_interna),
     push_autorizado=coalesce((datos->>'push')::boolean,push_autorizado),
     silenciado_en=case when coalesce((datos->>'silenciar')::boolean,false) then now() else null end
     where caso_id=cid and usuario_id=u;
   if not found then raise exception 'Primero elegí seguir la búsqueda.'; end if;
   return jsonb_build_object('ok',true);
 end if;
 if accion='dejar_seguir' then
   delete from mimo_rescates_privado.seguidores where caso_id=cid and usuario_id=u;
   return jsonb_build_object('siguiendo',false);
 end if;

 if accion='agregar_avistamiento' then
   if c.estado='cerrado' or not c.visible or c.publicado_en is null then
     raise exception 'La búsqueda no admite nuevos avistamientos.';
   end if;
   perform pg_advisory_xact_lock(hashtextextended(u::text,702));
   if (select count(*) from mimo_rescates_privado.avistamientos x
     where x.informante_id=u and x.informado_en>now()-interval '1 hour')>=12 then
      raise exception 'Alcanzaste el límite temporal de avistamientos.';
   end if;
   if length(btrim(coalesce(datos->>'localidad','')))<2
      or length(btrim(coalesce(datos->>'localidad','')))>120
      or length(coalesce(datos->>'zona',''))>160
      or length(coalesce(datos->>'notas',''))>1200
      or length(coalesce(datos->>'ubicacion_privada',''))>800 then
     raise exception 'Revisá la localidad o la descripción del avistamiento.';
   end if;
   if nullif(datos->>'observado_en','') is null then raise exception 'Indicá cuándo lo viste.'; end if;
   if (datos->>'observado_en')::timestamptz>now()+interval '5 minutes'
      or (datos->>'observado_en')::timestamptz<now()-interval '5 years' then
     raise exception 'La fecha del avistamiento no es válida.';
   end if;
   if coalesce(datos->>'confirmar','')<>'true' then
     raise exception 'Confirmá que informás un avistamiento sin garantizar su veracidad.';
   end if;
   insert into mimo_rescates_privado.avistamientos(
     caso_id,informante_id,observado_en,localidad_publica,zona_publica,
     ubicacion_privada,precision_publica,notas,consentir_exacta
   ) values(
     cid,u,(datos->>'observado_en')::timestamptz,btrim(datos->>'localidad'),
     btrim(coalesce(datos->>'zona','')),btrim(coalesce(datos->>'ubicacion_privada','')),
     'textual',btrim(coalesce(datos->>'notas','')),false
   ) returning * into s;
   insert into mimo_rescates_privado.auditoria(caso_id,actor_id,evento,objetivo_id,despues)
     values(cid,u,'avistamiento_creado',s.id,jsonb_build_object('revision','sin_verificar'));
   insert into mimo_rescates_privado.notificaciones(receptor_id,caso_id,avistamiento_id,tipo,contenido)
     select distinct receptor,cid,s.id,'avistamiento','Nuevo avistamiento sin verificar'
     from (
       select c.creador_id as receptor union
       select x.usuario_id from mimo_rescates_privado.colaboradores x
         where x.caso_id=cid and x.revocado_en is null and x.aceptado_en is not null union
       select x.usuario_id from mimo_rescates_privado.seguidores x
         where x.caso_id=cid and x.notificacion_interna and x.silenciado_en is null
     ) t where receptor<>u and not exists(select 1 from mimo_v13_privado.bloqueos b
       where (b.origen=receptor and b.destino=u) or (b.origen=u and b.destino=receptor));
   return jsonb_build_object('id',s.id,'revision',s.revision,'observado_en',s.observado_en,'informado_en',s.informado_en);
 end if;

 if accion='listar_avistamientos' then
   return coalesce((select jsonb_agg(to_jsonb(t)) from (
     select x.id,x.caso_id,x.informante_id as autor,x.observado_en,
       x.informado_en,x.localidad_publica,
       case when c.ubicacion_sensible then '' else x.zona_publica end as zona_publica,
       'textual'::text as precision_publica,x.notas,x.revision,
       exists(select 1 from mimo_rescates_privado.medios m where m.avistamiento_id=x.id and m.estado='publico') as tiene_foto_publica
     from mimo_rescates_privado.avistamientos x
     where x.caso_id=cid and x.visible and x.revision<>'descartado'
     order by x.observado_en desc,x.informado_en desc,x.id
     limit 100
   ) t),'[]'::jsonb);
 end if;
 if accion='revisar_avistamiento' then
   if c.creador_id<>u and not ad and not coalesce((co.usuario_id=u and 'revisar'=any(co.alcances)),false)
     then raise exception 'No tenés permiso para revisar avistamientos.'; end if;
   sid:=(datos->>'avistamiento_id')::uuid;
   tipo:=datos->>'revision';
   if tipo not in ('confirmado','descartado','sin_verificar') then raise exception 'Estado de revisión inválido.'; end if;
   motivo:=btrim(coalesce(datos->>'motivo',''));
   if tipo='descartado' and length(motivo)<5 then raise exception 'Explicá por qué descartás el reporte.'; end if;
   if length(motivo)>800 then raise exception 'El motivo es demasiado extenso.'; end if;
   update mimo_rescates_privado.avistamientos x set
      revision=tipo,revisado_por=u,revisado_en=now(),motivo_revision=motivo
     where x.id=sid and x.caso_id=cid returning * into s;
   if not found then raise exception 'No encontramos ese avistamiento.'; end if;
   insert into mimo_rescates_privado.auditoria(caso_id,actor_id,evento,objetivo_id,despues)
     values(cid,u,'avistamiento_revisado',sid,jsonb_build_object('revision',tipo,'motivo',motivo));
   return jsonb_build_object('id',sid,'revision',tipo);
 end if;

 if accion='cambiar_estado' then
   if c.creador_id<>u and not ad and not coalesce((co.usuario_id=u and 'estado'=any(co.alcances)),false)
     then raise exception 'No tenés permiso para cambiar el estado.'; end if;
   nuevo_estado:=datos->>'estado';
   if nuevo_estado not in ('necesita_ayuda','ayuda_en_camino','a_salvo')
     then raise exception 'Seleccioná un estado permitido; el cierre se hace por separado.'; end if;
   update mimo_rescates_privado.casos x set estado=nuevo_estado,
      cierre_tipo=null,cerrado_en=null,actualizado_en=now() where x.id=cid;
   insert into mimo_rescates_privado.novedades(caso_id,autor_id,contenido,estado_anterior,estado_nuevo)
    values(cid,u,'Estado actualizado',c.estado,nuevo_estado) returning id into oid;
   insert into mimo_rescates_privado.auditoria(caso_id,actor_id,evento,objetivo_id,antes,despues)
    values(cid,u,'estado_cambiado',cid,jsonb_build_object('estado',c.estado),jsonb_build_object('estado',nuevo_estado));
   return jsonb_build_object('estado',nuevo_estado);
 end if;
 if accion='cerrar' then
   if c.creador_id<>u and not ad and not coalesce((co.usuario_id=u and 'cerrar'=any(co.alcances)),false)
     then raise exception 'No tenés permiso para cerrar el caso.'; end if;
   cierre:=datos->>'desenlace';
   if cierre not in ('familia_recuperada','resguardado','derivado','final_no_feliz') then
     raise exception 'Seleccioná un desenlace válido.';
   end if;
   if cierre='final_no_feliz' and coalesce(datos->>'confirmacion_reforzada','false')<>'true' then
     raise exception 'Confirmá expresamente el cierre «Final no feliz».';
   end if;
   if cierre in ('resguardado','derivado') and coalesce((datos->>'mantener_activo')::boolean,false) then
     nuevo_estado:='a_salvo';
     update mimo_rescates_privado.casos x set estado='a_salvo',cierre_tipo=null,
       cerrado_en=null,actualizado_en=now() where x.id=cid;
   else
     nuevo_estado:='cerrado';
     update mimo_rescates_privado.casos x set estado='cerrado',cierre_tipo=cierre,
       cerrado_en=now(),actualizado_en=now() where x.id=cid;
   end if;
   insert into mimo_rescates_privado.auditoria(caso_id,actor_id,evento,objetivo_id,despues)
     values(cid,u,'desenlace',cid,jsonb_build_object('desenlace',cierre,'estado',nuevo_estado));
   return jsonb_build_object('estado',nuevo_estado,'desenlace',cierre);
 end if;
 if accion='denunciar' then
   if c.creador_id=u then raise exception 'No es posible denunciar tu propio caso por esta vía.'; end if;
   motivo:=datos->>'motivo';
   if motivo not in ('privacidad','falso','maltrato','spam','otro') then raise exception 'Elegí un motivo de denuncia.'; end if;
   sid:=nullif(datos->>'avistamiento_id','')::uuid;
   if sid is not null and not exists(select 1 from mimo_rescates_privado.avistamientos where id=sid and caso_id=cid)
     then raise exception 'El avistamiento no pertenece al caso.'; end if;
   if exists(select 1 from mimo_rescates_privado.denuncias d where d.caso_id=cid
     and d.denunciante_id=u and d.avistamiento_id is not distinct from sid) then
     raise exception 'Ya recibimos tu denuncia sobre este contenido.';
   end if;
   insert into mimo_rescates_privado.denuncias(caso_id,avistamiento_id,denunciante_id,motivo,detalle)
     values(cid,sid,u,motivo,left(coalesce(datos->>'detalle',''),1200)) returning id into oid;
   insert into mimo_rescates_privado.auditoria(caso_id,actor_id,evento,objetivo_id)
     values(cid,u,'denuncia_creada',oid);
   return jsonb_build_object('id',oid,'estado','pendiente');
 end if;
 if accion='moderar_ocultar' then
   if not ad then raise exception 'Solo moderación puede ocultar un caso.'; end if;
   motivo:=btrim(coalesce(datos->>'motivo',''));
   if length(motivo)<5 or length(motivo)>800 then raise exception 'Indicá el motivo de moderación.'; end if;
   update mimo_rescates_privado.casos set visible=false,actualizado_en=now() where id=cid;
   insert into mimo_rescates_privado.auditoria(caso_id,actor_id,evento,objetivo_id,despues)
     values(cid,u,'caso_ocultado',cid,jsonb_build_object('motivo',motivo));
   return jsonb_build_object('visible',false);
 end if;

 if accion='reservar_foto' then
   sid:=nullif(datos->>'avistamiento_id','')::uuid;
   if sid is null then
      if c.creador_id<>u and not ad and not coalesce((co.usuario_id=u and 'novedades'=any(co.alcances)),false)
        then raise exception 'No tenés permiso para agregar fotos al caso.'; end if;
   else
      if not exists(select 1 from mimo_rescates_privado.avistamientos x
          where x.id=sid and x.caso_id=cid and x.informante_id=u)
        and c.creador_id<>u and not ad then
          raise exception 'No podés agregar fotos a ese avistamiento.'; end if;
   end if;
   if (select count(*) from mimo_rescates_privado.medios m where m.caso_id=cid and m.avistamiento_id is not distinct from sid and m.estado<>'oculto')
      >= (case when sid is null then 5 else 3 end)
     then raise exception 'Alcanzaste el máximo de fotos previsto para este registro.'; end if;
   oid:=gen_random_uuid();
   clave:=u::text||'/'||cid::text||'/'||oid::text||'.jpg';
   insert into mimo_rescates_privado.medios(id,caso_id,avistamiento_id,autor_id,ruta,autoriza_publicacion)
    values(oid,cid,sid,u,clave,coalesce((datos->>'autoriza_publicacion')::boolean,false));
   return jsonb_build_object('id',oid,'ruta',clave,'bucket','mimo-rescates-v1','max_bytes',500000);
 end if;
 if accion='confirmar_foto' then
   oid:=(datos->>'id')::uuid;
   select * into med from mimo_rescates_privado.medios m
     where m.id=oid and m.caso_id=cid and m.autor_id=u and m.estado='reservado';
   if not found then raise exception 'La fotografía no está reservada por tu cuenta.'; end if;
   if not exists(select 1 from storage.objects x where x.bucket_id='mimo-rescates-v1'
     and x.name=med.ruta and x.metadata->>'mimetype'='image/jpeg') then
      raise exception 'Todavía no se cargó correctamente la fotografía.';
   end if;
   update mimo_rescates_privado.medios set estado='privado',confirmado_en=now() where id=oid;
   insert into mimo_rescates_privado.auditoria(caso_id,actor_id,evento,objetivo_id)
     values(cid,u,'foto_confirmada',oid);
   return jsonb_build_object('id',oid,'estado','privado');
 end if;
 if accion='publicar_foto' then
   if c.creador_id<>u and not ad then raise exception 'El responsable debe revisar la imagen antes de publicarla.'; end if;
   oid:=(datos->>'id')::uuid;
   if coalesce(datos->>'confirmar_publicacion','false')<>'true' then
     raise exception 'Revisá que la imagen no muestre personas, matrículas, domicilios o información sensible.';
   end if;
   update mimo_rescates_privado.medios m set estado='publico'
     where m.id=oid and m.caso_id=cid and m.estado='privado' and m.autoriza_publicacion
       and (m.avistamiento_id is null or exists(select 1 from mimo_rescates_privado.avistamientos v
          where v.id=m.avistamiento_id and v.revision='confirmado' and v.visible));
   if not found then raise exception 'La foto no está confirmada, su autor no autorizó la publicación o el avistamiento sigue sin verificar.'; end if;
   insert into mimo_rescates_privado.auditoria(caso_id,actor_id,evento,objetivo_id)
     values(cid,u,'foto_publicada',oid);
   return jsonb_build_object('id',oid,'estado','publico');
 end if;
 if accion='listar_fotos' then
   return coalesce((select jsonb_agg(to_jsonb(t)) from (
     select m.id,m.caso_id,m.avistamiento_id,m.ruta,m.estado,m.creado_en,m.autor_id,
       m.autoriza_publicacion, m.saneada_en is not null as saneada
     from mimo_rescates_privado.medios m
     where m.caso_id=cid and (
        (m.estado='publico' and c.visible and c.publicado_en is not null)
        or m.autor_id=u or c.creador_id=u or ad or co.usuario_id=u
     )
     order by m.creado_en desc limit 80
   ) t),'[]'::jsonb);
 end if;

 raise exception 'Acción de rescate no reconocida.';
end
$rescate$;
revoke all on function public.mimo_rescates_v1(text,jsonb) from public,anon,authenticated;
grant execute on function public.mimo_rescates_v1(text,jsonb) to authenticated;
 then
       raise exception 'La mascota seleccionada no es válida.';end if;
     if not exists(
       select 1 from public.mimo_cuenta_datos d
       where d.propietario=u and d.clave='mimo_mascotas'
         and jsonb_typeof(d.contenido)='array'
         and exists(select 1 from jsonb_array_elements(d.contenido) pet
           where pet->>'id'=datos->>'mascota_id'
           and coalesce(pet->>'demo','false')<>'true')
     ) then raise exception 'Solo podés vincular una mascota registrada en tu cuenta.';end if;
   end if;
   insert into mimo_rescates_privado.casos(
     creador_id,mascota_id,tipo,situacion,custodia,especie,descripcion,necesidad,localidad_publica,
     zona_publica,ubicacion_privada,precision_publica,ubicacion_sensible,apodo_contacto,publicado_en
   )values(
     u,tipo,datos->>'situacion',datos->>'custodia',btrim(datos->>'especie'),
     coalesce(datos->'descripcion','{}'::jsonb),btrim(datos->>'necesidad'),
     btrim(datos->>'localidad'),btrim(coalesce(datos->>'zona','')),
     btrim(coalesce(datos->>'ubicacion_privada','')),'textual',
     true,left(btrim(coalesce(datos->>'apodo','')),80),now()
   ) returning * into c;
   insert into mimo_rescates_privado.auditoria(caso_id,actor_id,evento,objetivo_id,despues)
     values(c.id,u,'caso_creado',c.id,jsonb_build_object('tipo',c.tipo,'situacion',c.situacion,'estado',c.estado));
   return jsonb_build_object('id',c.id,'estado',c.estado,'publicado_en',c.publicado_en);
 end if;

 if accion='listar_casos' then
   return coalesce((select jsonb_agg(to_jsonb(t)) from (
     select x.id,x.creador_id as autor,x.tipo,x.situacion,x.custodia,x.especie,
       x.necesidad,x.descripcion,x.localidad_publica,
       case when x.ubicacion_sensible then '' else x.zona_publica end as zona_publica,
       x.estado,x.cierre_tipo,x.creado_en,x.actualizado_en,
       x.apodo_contacto, x.publicado_en
     from mimo_rescates_privado.casos x
     where x.publicado_en is not null and x.visible
       and not exists(select 1 from mimo_v13_privado.bloqueos b
         where (b.origen=u and b.destino=x.creador_id) or (b.origen=x.creador_id and b.destino=u))
     order by x.publicado_en desc,x.id desc
     limit least(60,greatest(1,coalesce(nullif(datos->>'limite','')::integer,30)))
     offset least(10000,greatest(0,coalesce(nullif(datos->>'desde','')::integer,0)))
   ) t),'[]'::jsonb);
 end if;

 if accion='mis_casos' then
   return coalesce((select jsonb_agg(to_jsonb(t)) from (
      select x.id,x.creador_id as autor,x.tipo,x.especie,x.necesidad,x.localidad_publica,
        x.estado,x.cierre_tipo,x.creado_en,x.publicado_en,x.visible
      from mimo_rescates_privado.casos x where x.creador_id=u
      order by x.creado_en desc limit 100
   ) t),'[]'::jsonb);
 end if;

 if accion='mis_notificaciones' then
   return coalesce((select jsonb_agg(to_jsonb(t)) from (
     select n.id,n.caso_id,n.avistamiento_id,n.tipo,n.contenido,n.creado_en,n.leido_en
     from mimo_rescates_privado.notificaciones n
     where n.receptor_id=u order by n.creado_en desc limit 100
   ) t),'[]'::jsonb);
 end if;
 if accion='leer_notificacion' then
   update mimo_rescates_privado.notificaciones set leido_en=coalesce(leido_en,now())
   where id=(datos->>'id')::uuid and receptor_id=u;
   if not found then raise exception 'Esa notificación no está disponible.'; end if;
   return jsonb_build_object('ok',true);
 end if;

 cid:=nullif(datos->>'caso_id','')::uuid;
 if cid is null then raise exception 'Indicá el caso correspondiente.'; end if;
 select * into c from mimo_rescates_privado.casos where id=cid;
 if not found then raise exception 'No encontramos el caso.'; end if;

 select * into co from mimo_rescates_privado.colaboradores
    where caso_id=cid and usuario_id=u and aceptado_en is not null and revocado_en is null;
 if not c.visible and not (ad or c.creador_id=u or co.usuario_id=u) then
   raise exception 'El caso está oculto.';
 end if;
 if c.publicado_en is null and not (ad or c.creador_id=u or co.usuario_id=u) then
   raise exception 'El caso no está publicado.';
 end if;
 if c.creador_id<>u and not ad and not exists(
   select 1 from mimo_rescates_privado.colaboradores x
     where x.caso_id=cid and x.usuario_id=u and x.aceptado_en is not null and x.revocado_en is null
   ) and exists(select 1 from mimo_v13_privado.bloqueos b
     where (b.origen=u and b.destino=c.creador_id) or (b.origen=c.creador_id and b.destino=u)) then
     raise exception 'No podés acceder al caso de este perfil.';
 end if;

 if accion='ver_caso' then
   return (select jsonb_build_object(
     'id',x.id,'autor',x.creador_id,'tipo',x.tipo,'situacion',x.situacion,
     'custodia',x.custodia,'especie',x.especie,'descripcion',x.descripcion,
     'necesidad',x.necesidad,'localidad',x.localidad_publica,
     'zona',case when x.ubicacion_sensible then '' else x.zona_publica end,
     'estado',x.estado,'cierre_tipo',x.cierre_tipo,'creado_en',x.creado_en,
     'publicado_en',x.publicado_en,'cerrado_en',x.cerrado_en,
     'apodo',x.apodo_contacto,'es_autor',x.creador_id=u,
     'puede_editar',(x.creador_id=u or ad or coalesce((co.usuario_id=u and 'editar'=any(co.alcances)),false)),
     'puede_novedades',(x.creador_id=u or ad or coalesce((co.usuario_id=u and 'novedades'=any(co.alcances)),false)),
     'puede_cerrar',(x.creador_id=u or ad or (co.usuario_id=u and 'cerrar'=any(co.alcances))),
     'sigo',exists(select 1 from mimo_rescates_privado.seguidores g where g.caso_id=cid and g.usuario_id=u)
   ) from mimo_rescates_privado.casos x where x.id=cid);
 end if;

 if accion='mis_datos_privados' then
   if c.creador_id<>u and not ad then raise exception 'Solo el responsable puede consultar la ubicación restringida.'; end if;
   return jsonb_build_object('ubicacion_privada',c.ubicacion_privada,
      'latitud',c.latitud_privada,'longitud',c.longitud_privada,'ubicacion_sensible',c.ubicacion_sensible,
      'zona',c.zona_publica);
 end if;

 if accion='actualizar_caso' then
   if c.creador_id<>u and not ad and not coalesce((co.usuario_id=u and 'editar'=any(co.alcances)),false)
     then raise exception 'No tenés permiso para editar este caso.'; end if;
   if length(btrim(coalesce(datos->>'necesidad',c.necesidad)))<2
      or length(coalesce(datos->>'necesidad',c.necesidad))>160
      or length(coalesce(datos->>'zona',c.zona_publica))>160
      or length(coalesce(datos->>'ubicacion_privada',c.ubicacion_privada))>800 then
     raise exception 'Revisá la longitud de los datos.';
   end if;
   if datos ? 'descripcion' and
       (jsonb_typeof(datos->'descripcion')<>'object' or length((datos->'descripcion')::text)>4000)
     then raise exception 'La descripción no es válida.'; end if;
   update mimo_rescates_privado.casos x
     set necesidad=coalesce(datos->>'necesidad',x.necesidad),
       descripcion=coalesce(datos->'descripcion',x.descripcion),
       zona_publica=coalesce(datos->>'zona',x.zona_publica),
       ubicacion_privada=coalesce(datos->>'ubicacion_privada',x.ubicacion_privada),
       actualizado_en=now() where x.id=cid;
   insert into mimo_rescates_privado.auditoria(caso_id,actor_id,evento,objetivo_id)
    values(cid,u,'caso_editado',cid);
   return jsonb_build_object('ok',true);
 end if;

 if accion='agregar_novedad' then
   if c.estado='cerrado' then raise exception 'Reabrí el caso antes de agregar novedades.'; end if;
   if c.creador_id<>u and not ad and not coalesce((co.usuario_id=u and 'novedades'=any(co.alcances)),false)
     then raise exception 'No tenés permiso para publicar novedades.'; end if;
   nota:=btrim(coalesce(datos->>'texto',''));
   if length(nota) not between 2 and 2000 then raise exception 'La novedad debe tener entre 2 y 2000 caracteres.'; end if;
   insert into mimo_rescates_privado.novedades(caso_id,autor_id,contenido) values(cid,u,nota) returning id into oid;
   insert into mimo_rescates_privado.auditoria(caso_id,actor_id,evento,objetivo_id)
     values(cid,u,'novedad_creada',oid);
   insert into mimo_rescates_privado.notificaciones(receptor_id,caso_id,tipo,contenido)
    select distinct receptor,cid,'novedad','Hay una novedad en una búsqueda que seguís'
    from (
      select c.creador_id as receptor union
      select x.usuario_id from mimo_rescates_privado.colaboradores x
       where x.caso_id=cid and x.revocado_en is null and x.aceptado_en is not null union
      select x.usuario_id from mimo_rescates_privado.seguidores x
       where x.caso_id=cid and x.notificacion_interna and x.silenciado_en is null
    ) t where receptor<>u;
   return jsonb_build_object('id',oid);
 end if;
 if accion='listar_novedades' then
   return coalesce((select jsonb_agg(to_jsonb(t)) from (
     select id,autor_id,contenido,estado_anterior,estado_nuevo,creado_en
     from mimo_rescates_privado.novedades
     where caso_id=cid order by creado_en desc limit 100
   ) t),'[]'::jsonb);
 end if;

 if accion='invitar_colaborador' then
   if c.creador_id<>u and not ad then raise exception 'Solo el responsable puede invitar colaboradores.'; end if;
   otro:=(datos->>'usuario_id')::uuid;
   if otro=u or otro is null or not exists(select 1 from auth.users where id=otro and email_confirmed_at is not null)
     then raise exception 'Elegí una cuenta Mimos válida distinta de la tuya.'; end if;
   if exists(select 1 from mimo_v13_privado.bloqueos b
     where (b.origen=u and b.destino=otro) or (b.origen=otro and b.destino=u)) then
     raise exception 'No se puede invitar a esta cuenta.';
   end if;
   scopes:=array(select jsonb_array_elements_text(coalesce(datos->'alcances','[]'::jsonb)));
   if cardinality(scopes)=0 or scopes <@ array['novedades','editar','avistamientos','revisar','estado','cerrar']::text[] is not true
     then raise exception 'Elegí permisos de colaboración válidos.'; end if;
   insert into mimo_rescates_privado.colaboradores(caso_id,usuario_id,invitado_por,alcances)
     values(cid,otro,u,scopes)
   on conflict(caso_id,usuario_id) do update set
     invitado_por=excluded.invitado_por,alcances=excluded.alcances,
     aceptado_en=null,revocado_en=null,invitado_en=now();
   insert into mimo_rescates_privado.auditoria(caso_id,actor_id,evento,objetivo_id,despues)
     values(cid,u,'colaborador_invitado',otro,jsonb_build_object('alcances',scopes));
   insert into mimo_rescates_privado.notificaciones(receptor_id,caso_id,tipo,contenido)
     values(otro,cid,'colaboracion','Te invitaron a colaborar en un caso');
   return jsonb_build_object('ok',true);
 end if;

 if accion='responder_colaboracion' then
   if co.usuario_id=u then raise exception 'La invitación ya fue aceptada.'; end if;
   tipo:=datos->>'respuesta';
   if tipo not in ('aceptar','rechazar') then raise exception 'Respuesta desconocida.'; end if;
   update mimo_rescates_privado.colaboradores x set
      aceptado_en=case when tipo='aceptar' then now() else null end,
      revocado_en=case when tipo='rechazar' then now() else null end
     where x.caso_id=cid and x.usuario_id=u
       and x.aceptado_en is null and x.revocado_en is null;
   if not found then raise exception 'No tenés una invitación pendiente.'; end if;
   insert into mimo_rescates_privado.auditoria(caso_id,actor_id,evento,objetivo_id)
     values(cid,u,'colaboracion_'||tipo,u);
   return jsonb_build_object('ok',true);
 end if;
 if accion='revocar_colaborador' then
   if c.creador_id<>u and not ad then raise exception 'Solo el responsable puede revocar permisos.'; end if;
   otro:=(datos->>'usuario_id')::uuid;
   update mimo_rescates_privado.colaboradores set revocado_en=now()
     where caso_id=cid and usuario_id=otro and revocado_en is null;
   if not found then raise exception 'El colaborador no tiene permisos activos.'; end if;
   insert into mimo_rescates_privado.auditoria(caso_id,actor_id,evento,objetivo_id)
    values(cid,u,'colaborador_revocado',otro);
   return jsonb_build_object('ok',true);
 end if;

 if accion='seguir' then
   if c.publicado_en is null or not c.visible then raise exception 'No se puede seguir este caso.'; end if;
   insert into mimo_rescates_privado.seguidores(caso_id,usuario_id,notificacion_interna,push_autorizado)
     values(cid,u,true,false)
   on conflict(caso_id,usuario_id) do update set silenciado_en=null,
     notificacion_interna=true;
   return jsonb_build_object('siguiendo',true);
 end if;
 if accion='preferencias_seguimiento' then
   update mimo_rescates_privado.seguidores set
     notificacion_interna=coalesce((datos->>'internas')::boolean,notificacion_interna),
     push_autorizado=coalesce((datos->>'push')::boolean,push_autorizado),
     silenciado_en=case when coalesce((datos->>'silenciar')::boolean,false) then now() else null end
     where caso_id=cid and usuario_id=u;
   if not found then raise exception 'Primero elegí seguir la búsqueda.'; end if;
   return jsonb_build_object('ok',true);
 end if;
 if accion='dejar_seguir' then
   delete from mimo_rescates_privado.seguidores where caso_id=cid and usuario_id=u;
   return jsonb_build_object('siguiendo',false);
 end if;

 if accion='agregar_avistamiento' then
   if c.estado='cerrado' or not c.visible or c.publicado_en is null then
     raise exception 'La búsqueda no admite nuevos avistamientos.';
   end if;
   perform pg_advisory_xact_lock(hashtextextended(u::text,702));
   if (select count(*) from mimo_rescates_privado.avistamientos x
     where x.informante_id=u and x.informado_en>now()-interval '1 hour')>=12 then
      raise exception 'Alcanzaste el límite temporal de avistamientos.';
   end if;
   if length(btrim(coalesce(datos->>'localidad','')))<2
      or length(btrim(coalesce(datos->>'localidad','')))>120
      or length(coalesce(datos->>'zona',''))>160
      or length(coalesce(datos->>'notas',''))>1200
      or length(coalesce(datos->>'ubicacion_privada',''))>800 then
     raise exception 'Revisá la localidad o la descripción del avistamiento.';
   end if;
   if nullif(datos->>'observado_en','') is null then raise exception 'Indicá cuándo lo viste.'; end if;
   if (datos->>'observado_en')::timestamptz>now()+interval '5 minutes'
      or (datos->>'observado_en')::timestamptz<now()-interval '5 years' then
     raise exception 'La fecha del avistamiento no es válida.';
   end if;
   if coalesce(datos->>'confirmar','')<>'true' then
     raise exception 'Confirmá que informás un avistamiento sin garantizar su veracidad.';
   end if;
   insert into mimo_rescates_privado.avistamientos(
     caso_id,informante_id,observado_en,localidad_publica,zona_publica,
     ubicacion_privada,precision_publica,notas,consentir_exacta
   ) values(
     cid,u,(datos->>'observado_en')::timestamptz,btrim(datos->>'localidad'),
     btrim(coalesce(datos->>'zona','')),btrim(coalesce(datos->>'ubicacion_privada','')),
     'textual',btrim(coalesce(datos->>'notas','')),false
   ) returning * into s;
   insert into mimo_rescates_privado.auditoria(caso_id,actor_id,evento,objetivo_id,despues)
     values(cid,u,'avistamiento_creado',s.id,jsonb_build_object('revision','sin_verificar'));
   insert into mimo_rescates_privado.notificaciones(receptor_id,caso_id,avistamiento_id,tipo,contenido)
     select distinct receptor,cid,s.id,'avistamiento','Nuevo avistamiento sin verificar'
     from (
       select c.creador_id as receptor union
       select x.usuario_id from mimo_rescates_privado.colaboradores x
         where x.caso_id=cid and x.revocado_en is null and x.aceptado_en is not null union
       select x.usuario_id from mimo_rescates_privado.seguidores x
         where x.caso_id=cid and x.notificacion_interna and x.silenciado_en is null
     ) t where receptor<>u and not exists(select 1 from mimo_v13_privado.bloqueos b
       where (b.origen=receptor and b.destino=u) or (b.origen=u and b.destino=receptor));
   return jsonb_build_object('id',s.id,'revision',s.revision,'observado_en',s.observado_en,'informado_en',s.informado_en);
 end if;

 if accion='listar_avistamientos' then
   return coalesce((select jsonb_agg(to_jsonb(t)) from (
     select x.id,x.caso_id,x.informante_id as autor,x.observado_en,
       x.informado_en,x.localidad_publica,
       case when c.ubicacion_sensible then '' else x.zona_publica end as zona_publica,
       'textual'::text as precision_publica,x.notas,x.revision,
       exists(select 1 from mimo_rescates_privado.medios m where m.avistamiento_id=x.id and m.estado='publico') as tiene_foto_publica
     from mimo_rescates_privado.avistamientos x
     where x.caso_id=cid and x.visible and x.revision<>'descartado'
     order by x.observado_en desc,x.informado_en desc,x.id
     limit 100
   ) t),'[]'::jsonb);
 end if;
 if accion='revisar_avistamiento' then
   if c.creador_id<>u and not ad and not coalesce((co.usuario_id=u and 'revisar'=any(co.alcances)),false)
     then raise exception 'No tenés permiso para revisar avistamientos.'; end if;
   sid:=(datos->>'avistamiento_id')::uuid;
   tipo:=datos->>'revision';
   if tipo not in ('confirmado','descartado','sin_verificar') then raise exception 'Estado de revisión inválido.'; end if;
   motivo:=btrim(coalesce(datos->>'motivo',''));
   if tipo='descartado' and length(motivo)<5 then raise exception 'Explicá por qué descartás el reporte.'; end if;
   if length(motivo)>800 then raise exception 'El motivo es demasiado extenso.'; end if;
   update mimo_rescates_privado.avistamientos x set
      revision=tipo,revisado_por=u,revisado_en=now(),motivo_revision=motivo
     where x.id=sid and x.caso_id=cid returning * into s;
   if not found then raise exception 'No encontramos ese avistamiento.'; end if;
   insert into mimo_rescates_privado.auditoria(caso_id,actor_id,evento,objetivo_id,despues)
     values(cid,u,'avistamiento_revisado',sid,jsonb_build_object('revision',tipo,'motivo',motivo));
   return jsonb_build_object('id',sid,'revision',tipo);
 end if;

 if accion='cambiar_estado' then
   if c.creador_id<>u and not ad and not coalesce((co.usuario_id=u and 'estado'=any(co.alcances)),false)
     then raise exception 'No tenés permiso para cambiar el estado.'; end if;
   nuevo_estado:=datos->>'estado';
   if nuevo_estado not in ('necesita_ayuda','ayuda_en_camino','a_salvo')
     then raise exception 'Seleccioná un estado permitido; el cierre se hace por separado.'; end if;
   update mimo_rescates_privado.casos x set estado=nuevo_estado,
      cierre_tipo=null,cerrado_en=null,actualizado_en=now() where x.id=cid;
   insert into mimo_rescates_privado.novedades(caso_id,autor_id,contenido,estado_anterior,estado_nuevo)
    values(cid,u,'Estado actualizado',c.estado,nuevo_estado) returning id into oid;
   insert into mimo_rescates_privado.auditoria(caso_id,actor_id,evento,objetivo_id,antes,despues)
    values(cid,u,'estado_cambiado',cid,jsonb_build_object('estado',c.estado),jsonb_build_object('estado',nuevo_estado));
   return jsonb_build_object('estado',nuevo_estado);
 end if;
 if accion='cerrar' then
   if c.creador_id<>u and not ad and not coalesce((co.usuario_id=u and 'cerrar'=any(co.alcances)),false)
     then raise exception 'No tenés permiso para cerrar el caso.'; end if;
   cierre:=datos->>'desenlace';
   if cierre not in ('familia_recuperada','resguardado','derivado','final_no_feliz') then
     raise exception 'Seleccioná un desenlace válido.';
   end if;
   if cierre='final_no_feliz' and coalesce(datos->>'confirmacion_reforzada','false')<>'true' then
     raise exception 'Confirmá expresamente el cierre «Final no feliz».';
   end if;
   if cierre in ('resguardado','derivado') and coalesce((datos->>'mantener_activo')::boolean,false) then
     nuevo_estado:='a_salvo';
     update mimo_rescates_privado.casos x set estado='a_salvo',cierre_tipo=null,
       cerrado_en=null,actualizado_en=now() where x.id=cid;
   else
     nuevo_estado:='cerrado';
     update mimo_rescates_privado.casos x set estado='cerrado',cierre_tipo=cierre,
       cerrado_en=now(),actualizado_en=now() where x.id=cid;
   end if;
   insert into mimo_rescates_privado.auditoria(caso_id,actor_id,evento,objetivo_id,despues)
     values(cid,u,'desenlace',cid,jsonb_build_object('desenlace',cierre,'estado',nuevo_estado));
   return jsonb_build_object('estado',nuevo_estado,'desenlace',cierre);
 end if;
 if accion='denunciar' then
   if c.creador_id=u then raise exception 'No es posible denunciar tu propio caso por esta vía.'; end if;
   motivo:=datos->>'motivo';
   if motivo not in ('privacidad','falso','maltrato','spam','otro') then raise exception 'Elegí un motivo de denuncia.'; end if;
   sid:=nullif(datos->>'avistamiento_id','')::uuid;
   if sid is not null and not exists(select 1 from mimo_rescates_privado.avistamientos where id=sid and caso_id=cid)
     then raise exception 'El avistamiento no pertenece al caso.'; end if;
   if exists(select 1 from mimo_rescates_privado.denuncias d where d.caso_id=cid
     and d.denunciante_id=u and d.avistamiento_id is not distinct from sid) then
     raise exception 'Ya recibimos tu denuncia sobre este contenido.';
   end if;
   insert into mimo_rescates_privado.denuncias(caso_id,avistamiento_id,denunciante_id,motivo,detalle)
     values(cid,sid,u,motivo,left(coalesce(datos->>'detalle',''),1200)) returning id into oid;
   insert into mimo_rescates_privado.auditoria(caso_id,actor_id,evento,objetivo_id)
     values(cid,u,'denuncia_creada',oid);
   return jsonb_build_object('id',oid,'estado','pendiente');
 end if;
 if accion='moderar_ocultar' then
   if not ad then raise exception 'Solo moderación puede ocultar un caso.'; end if;
   motivo:=btrim(coalesce(datos->>'motivo',''));
   if length(motivo)<5 or length(motivo)>800 then raise exception 'Indicá el motivo de moderación.'; end if;
   update mimo_rescates_privado.casos set visible=false,actualizado_en=now() where id=cid;
   insert into mimo_rescates_privado.auditoria(caso_id,actor_id,evento,objetivo_id,despues)
     values(cid,u,'caso_ocultado',cid,jsonb_build_object('motivo',motivo));
   return jsonb_build_object('visible',false);
 end if;

 if accion='reservar_foto' then
   sid:=nullif(datos->>'avistamiento_id','')::uuid;
   if sid is null then
      if c.creador_id<>u and not ad and not coalesce((co.usuario_id=u and 'novedades'=any(co.alcances)),false)
        then raise exception 'No tenés permiso para agregar fotos al caso.'; end if;
   else
      if not exists(select 1 from mimo_rescates_privado.avistamientos x
          where x.id=sid and x.caso_id=cid and x.informante_id=u)
        and c.creador_id<>u and not ad then
          raise exception 'No podés agregar fotos a ese avistamiento.'; end if;
   end if;
   if (select count(*) from mimo_rescates_privado.medios m where m.caso_id=cid and m.avistamiento_id is not distinct from sid and m.estado<>'oculto')
      >= (case when sid is null then 5 else 3 end)
     then raise exception 'Alcanzaste el máximo de fotos previsto para este registro.'; end if;
   oid:=gen_random_uuid();
   clave:=u::text||'/'||cid::text||'/'||oid::text||'.jpg';
   insert into mimo_rescates_privado.medios(id,caso_id,avistamiento_id,autor_id,ruta,autoriza_publicacion)
    values(oid,cid,sid,u,clave,coalesce((datos->>'autoriza_publicacion')::boolean,false));
   return jsonb_build_object('id',oid,'ruta',clave,'bucket','mimo-rescates-v1','max_bytes',500000);
 end if;
 if accion='confirmar_foto' then
   oid:=(datos->>'id')::uuid;
   select * into med from mimo_rescates_privado.medios m
     where m.id=oid and m.caso_id=cid and m.autor_id=u and m.estado='reservado';
   if not found then raise exception 'La fotografía no está reservada por tu cuenta.'; end if;
   if not exists(select 1 from storage.objects x where x.bucket_id='mimo-rescates-v1'
     and x.name=med.ruta and x.metadata->>'mimetype'='image/jpeg') then
      raise exception 'Todavía no se cargó correctamente la fotografía.';
   end if;
   update mimo_rescates_privado.medios set estado='privado',confirmado_en=now() where id=oid;
   insert into mimo_rescates_privado.auditoria(caso_id,actor_id,evento,objetivo_id)
     values(cid,u,'foto_confirmada',oid);
   return jsonb_build_object('id',oid,'estado','privado');
 end if;
 if accion='publicar_foto' then
   if c.creador_id<>u and not ad then raise exception 'El responsable debe revisar la imagen antes de publicarla.'; end if;
   oid:=(datos->>'id')::uuid;
   if coalesce(datos->>'confirmar_publicacion','false')<>'true' then
     raise exception 'Revisá que la imagen no muestre personas, matrículas, domicilios o información sensible.';
   end if;
   update mimo_rescates_privado.medios m set estado='publico'
     where m.id=oid and m.caso_id=cid and m.estado='privado' and m.autoriza_publicacion
       and (m.avistamiento_id is null or exists(select 1 from mimo_rescates_privado.avistamientos v
          where v.id=m.avistamiento_id and v.revision='confirmado' and v.visible));
   if not found then raise exception 'La foto no está confirmada, su autor no autorizó la publicación o el avistamiento sigue sin verificar.'; end if;
   insert into mimo_rescates_privado.auditoria(caso_id,actor_id,evento,objetivo_id)
     values(cid,u,'foto_publicada',oid);
   return jsonb_build_object('id',oid,'estado','publico');
 end if;
 if accion='listar_fotos' then
   return coalesce((select jsonb_agg(to_jsonb(t)) from (
     select m.id,m.caso_id,m.avistamiento_id,m.ruta,m.estado,m.creado_en,m.autor_id,
       m.autoriza_publicacion, m.saneada_en is not null as saneada
     from mimo_rescates_privado.medios m
     where m.caso_id=cid and (
        (m.estado='publico' and c.visible and c.publicado_en is not null)
        or m.autor_id=u or c.creador_id=u or ad or co.usuario_id=u
     )
     order by m.creado_en desc limit 80
   ) t),'[]'::jsonb);
 end if;

 raise exception 'Acción de rescate no reconocida.';
end
$rescate$;
revoke all on function public.mimo_rescates_v1(text,jsonb) from public,anon,authenticated;
grant execute on function public.mimo_rescates_v1(text,jsonb) to authenticated;
