-- Perfil veterinario integrado. REQUIERE autorización antes de aplicar a Supabase.
-- Basado en perfiles_especiales, mimo_v12_privado.invitaciones y responsables existentes.
begin;
-- Identifica las nuevas invitaciones sin alterar las existentes.
alter table mimo_v12_privado.invitaciones add column if not exists finalidad text not null default 'responsable' check(finalidad in ('responsable','veterinario'));
create table if not exists mimo_v12_privado.vet_alta (
 perfil_id uuid primary key references public.perfiles_especiales(id),
 titular uuid unique references auth.users(id),
 correo_invitado text not null unique,
 profesional jsonb not null default '{}'::jsonb,
 estado text not null default 'borrador' check(estado in ('borrador','pendiente','aprobado','rechazado','suspendido')),
 solicita boolean not null default false,
 verificado_en timestamptz,
 actualizado_en timestamptz not null default now()
);
create table if not exists mimo_v12_privado.vet_personal (
 perfil_id uuid primary key references mimo_v12_privado.vet_alta(perfil_id),
 datos jsonb not null default '{}'::jsonb
);
create table if not exists mimo_v12_privado.vet_clinicas (
 id uuid primary key default gen_random_uuid(),
 perfil_id uuid unique not null references mimo_v12_privado.vet_alta(perfil_id),
 datos jsonb not null default '{}'::jsonb,
 activa boolean not null default false, solicita boolean not null default false,
 estado text not null default 'borrador' check(estado in ('borrador','pendiente','aprobado','rechazado','suspendido'))
);
create table if not exists mimo_v12_privado.vet_esteticas (
 id uuid primary key default gen_random_uuid(),
 clinica_id uuid unique not null references mimo_v12_privado.vet_clinicas(id),
 datos jsonb not null default '{}'::jsonb,
 activa boolean not null default false, solicita boolean not null default false,
 estado text not null default 'borrador' check(estado in ('borrador','pendiente','aprobado','rechazado','suspendido'))
);
create table if not exists mimo_v12_privado.vet_auditoria (
 id bigint generated always as identity primary key, perfil_id uuid not null references mimo_v12_privado.vet_alta(perfil_id),
 actor uuid not null, accion text not null, nota text not null default '', fecha timestamptz not null default now()
);
alter table mimo_v12_privado.vet_alta enable row level security;
alter table mimo_v12_privado.vet_personal enable row level security;
alter table mimo_v12_privado.vet_clinicas enable row level security;
alter table mimo_v12_privado.vet_esteticas enable row level security;
alter table mimo_v12_privado.vet_auditoria enable row level security;
revoke all on mimo_v12_privado.vet_alta,mimo_v12_privado.vet_personal,mimo_v12_privado.vet_clinicas,mimo_v12_privado.vet_esteticas,mimo_v12_privado.vet_auditoria from public,anon,authenticated;
create or replace function mimo_v12_privado.vet_confirmado()
returns text language sql stable security definer set search_path='' as $$
 select lower(a.email) from auth.users a where a.id=auth.uid() and a.email_confirmed_at is not null and a.deleted_at is null and not coalesce(a.is_anonymous,false)
$$;
create or replace function mimo_v12_privado.vet_admin()
returns boolean language sql stable security definer set search_path='' as $$
 select mimo_v12_privado.vet_confirmado() is not null and exists(select 1 from public.permisos p where p.usuario_id=auth.uid() and p.rol in ('administrador','superadministrador'))
$$;
create or replace function mimo_v12_privado.vet_titular(p uuid)
returns boolean language sql stable security definer set search_path='' as $$
 select mimo_v12_privado.vet_confirmado() is not null and exists(select 1 from mimo_v12_privado.vet_alta v join mimo_v12_privado.responsables r on r.perfil_id=v.perfil_id and r.usuario_id=v.titular where v.perfil_id=$1 and v.titular=auth.uid())
$$;
create or replace function mimo_v12_privado.vet_aprobado(p uuid)
returns boolean language sql stable security definer set search_path='' as $$
 select exists(select 1 from mimo_v12_privado.vet_alta v join mimo_v12_privado.responsables r on r.perfil_id=v.perfil_id and r.usuario_id=v.titular join auth.users u on u.id=v.titular and u.deleted_at is null and u.email_confirmed_at is not null and not coalesce(u.is_anonymous,false) where v.perfil_id=$1 and v.estado='aprobado' and v.verificado_en is not null and exists(select 1 from auth.users a where a.id=v.titular and a.email_confirmed_at is not null and a.deleted_at is null and not coalesce(a.is_anonymous,false)))
$$;
-- Solo claves permitidas; evita que campos privados o de administración ingresen al directorio.
create or replace function mimo_v12_privado.vet_campos(d jsonb, claves text[])
returns jsonb language plpgsql immutable set search_path='' as $$
declare salida jsonb;
begin
 if jsonb_typeof(d) is distinct from 'object' or octet_length(d::text)>240000 then raise exception 'Datos inválidos o demasiado extensos'; end if;
 if exists(select 1 from jsonb_each(d) e where not(e.key=any(claves)) or jsonb_typeof(e.value)<>'string') then raise exception 'Campo inválido'; end if;
 if exists(select 1 from jsonb_each_text(d) e where (e.key not in ('foto','logo','trabajo1','trabajo2') and char_length(e.value)>1200) or (e.key in ('foto','logo','trabajo1','trabajo2') and e.value<>'' and (char_length(e.value)>180000 or e.value !~ '^data:image/jpeg;base64,[A-Za-z0-9+/]+={0,2}$'))) then raise exception 'Campo o imagen inválidos'; end if;
 select coalesce(jsonb_object_agg(e.key,btrim(e.value)),'{}'::jsonb) into salida from jsonb_each_text(d) e;
 return salida;
end $$;
create or replace function mimo_v12_privado.vet_completo(d jsonb, claves text[])
returns boolean language sql immutable set search_path='' as $$
 select not exists(select 1 from unnest(claves) k where nullif(btrim(d->>k),'') is null)
$$;
create or replace function mimo_v12_privado.vet_datos(p uuid)
returns jsonb language sql stable security definer set search_path='' as $$
 select jsonb_build_object('id',v.perfil_id,'estado',v.estado,'solicita',v.solicita,'verificado_en',v.verificado_en,'personal',coalesce(t.datos,'{}'),'profesional',v.profesional,'clinica',coalesce(c.datos,'{}'),'clinica_id',c.id,'tiene_clinica',coalesce(c.activa,false),'publicar_clinica',coalesce(c.solicita,false),'estado_clinica',c.estado,'estetica',coalesce(e.datos,'{}'),'estetica_id',e.id,'tiene_estetica',coalesce(e.activa,false),'publicar_estetica',coalesce(e.solicita,false),'estado_estetica',e.estado)
 from mimo_v12_privado.vet_alta v left join mimo_v12_privado.vet_personal t on t.perfil_id=v.perfil_id left join mimo_v12_privado.vet_clinicas c on c.perfil_id=v.perfil_id left join mimo_v12_privado.vet_esteticas e on e.clinica_id=c.id where v.perfil_id=$1
$$;
create or replace function mimo_v12_privado.vet_operar(accion text, datos jsonb)
returns jsonb language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid(); correo text:=mimo_v12_privado.vet_confirmado(); admin boolean:=mimo_v12_privado.vet_admin();
 p uuid; inv mimo_v12_privado.invitaciones%rowtype; v mimo_v12_privado.vet_alta%rowtype;
 personal jsonb; prof jsonb; clin jsonb; est jsonb; cid uuid; n integer; destino text; decision text; nota text;
 tc boolean; te boolean; pc boolean; pe boolean; pp boolean; enviar boolean; v_huella bytea;
begin
 if correo is null then raise exception 'Iniciá sesión con correo confirmado'; end if;
 if accion in ('invitar','admin','revocar','revisar') and not admin then raise exception 'Acceso administrativo requerido'; end if;
 if accion='invitar' then
  destino:=lower(btrim(datos->>'correo'));
  if destino is null or char_length(destino)>254 or destino !~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+$' or coalesce(datos->>'huella','') !~ '^[0-9a-f]{64}$' then raise exception 'Invitación inválida'; end if;
  v_huella:=sha256(decode(datos->>'huella','hex'));
  perform pg_advisory_xact_lock(hashtextextended(destino,51));
  select a.perfil_id into p from mimo_v12_privado.vet_alta a where a.correo_invitado=destino order by a.actualizado_en desc limit 1;
  if p is not null and exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=p and a.titular is not null) then raise exception 'Este profesional ya tiene alta; debe ingresar con su cuenta'; end if;
  if p is null then
   select count(*),(array_agg(f.id))[1] into n,p from public.perfiles_especiales f join mimo_v12_privado.responsables r on r.perfil_id=f.id join auth.users a on a.id=r.usuario_id where f.tipo='veterinario' and f.estado<>'Archivado' and lower(a.email)=destino;
   if n>1 then raise exception 'Hay varias fichas existentes: resolver la vinculación antes de invitar'; end if;
   if p is not null and exists(select 1 from public.perfiles_especiales f where f.id=p and f.estado='Publicado local') then raise exception 'Ya hay ficha publicada: requiere revisión de transición sin interrumpir reservas'; end if;
   if p is not null and (exists(select 1 from mimo_v12_privado.responsables r join auth.users a on a.id=r.usuario_id where r.perfil_id=p and lower(a.email)<>destino) or exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=p)) then raise exception 'Ficha con otros responsables: requiere revisión'; end if;
   if p is null then
    insert into public.perfiles_especiales(tipo,nombre,pais,provincia,ciudad) values('veterinario','Alta veterinaria pendiente','AR','Pendiente','Pendiente') returning id into p;
    insert into public.perfiles_especiales_privados(id,contacto,notas) values(p,'','');
   end if;
   insert into mimo_v12_privado.vet_alta(perfil_id,correo_invitado) values(p,destino);
  end if;
  perform 1 from public.perfiles_especiales f where f.id=p and f.estado<>'Archivado' for update;
  if not found then raise exception 'Ficha archivada'; end if;
  update mimo_v12_privado.invitaciones i set revocado_en=now() where i.perfil_id=p and i.correo=destino and i.usado_en is null and i.revocado_en is null;
  insert into mimo_v12_privado.invitaciones(perfil_id,correo,huella,creado_por,finalidad) values(p,destino,v_huella,u,'veterinario') returning * into inv;
  insert into mimo_v12_privado.vet_auditoria(perfil_id,actor,accion) values(p,u,'invitar');
  return jsonb_build_object('id',inv.id,'vence_en',inv.vence_en);
 elsif accion='aceptar' then
  if coalesce(datos->>'huella','') !~ '^[0-9a-f]{64}$' then raise exception 'Invitación inválida'; end if;
  v_huella:=sha256(decode(datos->>'huella','hex'));
  select i.perfil_id into p from mimo_v12_privado.invitaciones i join mimo_v12_privado.vet_alta a on a.perfil_id=i.perfil_id where i.huella=v_huella and i.finalidad='veterinario';
  perform 1 from public.perfiles_especiales f where f.id=p and f.estado<>'Archivado' for update;
  if not found then raise exception 'Invitación no disponible'; end if;
  select * into v from mimo_v12_privado.vet_alta a where a.perfil_id=p for update;
  if v.titular is not null or v.correo_invitado<>correo or exists(select 1 from mimo_v12_privado.vet_alta a where a.titular=u) then raise exception 'Invitación no disponible para esta cuenta'; end if;
  update mimo_v12_privado.invitaciones i set usado_en=now(),usado_por=u where i.perfil_id=p and i.huella=v_huella and i.finalidad='veterinario' and i.correo=vet_operar.correo and i.usado_en is null and i.revocado_en is null and i.vence_en>now() returning * into inv;
  if not found then raise exception 'Invitación inválida, vencida, usada, revocada o destinada a otro correo'; end if;
  insert into mimo_v12_privado.responsables(perfil_id,usuario_id) values(p,u) on conflict do nothing;
  update mimo_v12_privado.vet_alta a set titular=u,actualizado_en=now() where a.perfil_id=p;
  insert into mimo_v12_privado.vet_auditoria(perfil_id,actor,accion) values(p,u,'aceptar');
  return jsonb_build_object('id',p);
 elsif accion='mi' then
  select a.perfil_id into p from mimo_v12_privado.vet_alta a where a.titular=u and mimo_v12_privado.vet_titular(a.perfil_id);
  return case when p is null then 'null'::jsonb else mimo_v12_privado.vet_datos(p)||jsonb_build_object('correo',correo) end;
 elsif accion='admin' then
  return jsonb_build_object('perfiles',coalesce((select jsonb_agg(mimo_v12_privado.vet_datos(a.perfil_id)||jsonb_build_object('correo',a.correo_invitado,'titular',a.titular) order by a.actualizado_en desc) from mimo_v12_privado.vet_alta a),'[]'::jsonb),
   'invitaciones',coalesce((select jsonb_agg(jsonb_build_object('id',i.id,'correo',i.correo,'vence_en',i.vence_en,'estado',case when i.usado_en is not null then 'Usada' when i.revocado_en is not null then 'Revocada' when i.vence_en<=now() then 'Vencida' else 'Pendiente' end) order by i.creado_en desc) from mimo_v12_privado.invitaciones i join mimo_v12_privado.vet_alta a on a.perfil_id=i.perfil_id where i.finalidad='veterinario'),'[]'::jsonb),
   'auditoria',coalesce((select jsonb_agg(to_jsonb(z) order by z.fecha desc) from (select * from mimo_v12_privado.vet_auditoria order by fecha desc limit 100) z),'[]'::jsonb));
 elsif accion='revocar' then
  update mimo_v12_privado.invitaciones i set revocado_en=now() where i.id=(datos->>'id')::uuid and i.finalidad='veterinario' and i.usado_en is null and i.revocado_en is null and exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=i.perfil_id) returning * into inv;
  if not found then raise exception 'Invitación no pendiente'; end if;
  insert into mimo_v12_privado.vet_auditoria(perfil_id,actor,accion) values(inv.perfil_id,u,'revocar');
  return jsonb_build_object('ok',true);
 elsif accion='publico' then
  -- El directorio no devuelve información de contacto personal, correos o auditoría.
  return coalesce((select jsonb_agg(jsonb_build_object('id',a.perfil_id,'profesional',case when a.solicita and f.estado='Publicado local' and f.autorizado then a.profesional else null end,'verificado_en',a.verificado_en,
   'clinica',case when c.activa and c.solicita and c.estado='aprobado' then jsonb_build_object('id',c.id,'datos',c.datos) else null end,
   'estetica',case when c.activa and e.activa and e.solicita and e.estado='aprobado' then jsonb_build_object('id',e.id,'datos',e.datos,'establecimiento',c.datos->>'nombre','pais',c.datos->>'pais','localidad',c.datos->>'localidad','provincia',c.datos->>'provincia') else null end) order by f.nombre)
   from mimo_v12_privado.vet_alta a join public.perfiles_especiales f on f.id=a.perfil_id left join mimo_v12_privado.vet_clinicas c on c.perfil_id=a.perfil_id left join mimo_v12_privado.vet_esteticas e on e.clinica_id=c.id
   where mimo_v12_privado.vet_aprobado(a.perfil_id) and f.estado<>'Archivado' and ((a.solicita and f.estado='Publicado local' and f.autorizado) or (c.activa and c.solicita and c.estado='aprobado') or (c.activa and e.activa and e.solicita and e.estado='aprobado'))),'[]'::jsonb);
 end if;
 p:=(datos->>'id')::uuid;
 perform 1 from public.perfiles_especiales f where f.id=p and f.estado<>'Archivado' for update;
 if not found then raise exception 'Ficha no disponible'; end if;
 select * into v from mimo_v12_privado.vet_alta a where a.perfil_id=p for update;
 if not found then raise exception 'Alta no disponible'; end if;
 if accion='guardar' then
  if not mimo_v12_privado.vet_titular(p) or v.estado='suspendido' then raise exception 'No podés editar esta ficha'; end if;
  personal:=mimo_v12_privado.vet_campos(coalesce(datos->'personal','{}'),array['nombre','apellido','telefono','telefono2','contacto','pais','provincia','localidad','foto']);
  prof:=mimo_v12_privado.vet_campos(coalesce(datos->'profesional','{}'),array['nombre','matricula','jurisdiccion','entidad','pais','provincia','localidad','especies','atencion','cobertura','telefono','whatsapp','servicios','modalidad','especialidades','titulos','experiencia','descripcion','horarios','redes','web','foto']);
  clin:=mimo_v12_privado.vet_campos(coalesce(datos->'clinica','{}'),array['nombre','direccion','pais','provincia','localidad','lat','lng','telefono','whatsapp','horarios','servicios','urgencias','logo','descripcion','web','redes']);
  est:=mimo_v12_privado.vet_campos(coalesce(datos->'estetica','{}'),array['servicios','especies','tamanos','horarios','contacto','responsable','tarifas','trabajo1','trabajo2','modalidad']);
  tc:=coalesce((datos->>'tiene_clinica')::boolean,false);te:=tc and coalesce((datos->>'tiene_estetica')::boolean,false);
  pp:=coalesce((datos->>'solicita')::boolean,false);pc:=tc and coalesce((datos->>'publicar_clinica')::boolean,false);pe:=te and coalesce((datos->>'publicar_estetica')::boolean,false);enviar:=coalesce((datos->>'enviar')::boolean,false);
  if enviar then
   if not mimo_v12_privado.vet_completo(personal,array['nombre','apellido','telefono','pais','provincia','localidad']) or not mimo_v12_privado.vet_completo(prof,array['nombre','matricula','jurisdiccion','entidad','pais','provincia','localidad','especies','atencion','servicios','modalidad']) then raise exception 'Completá los datos personales y profesionales obligatorios'; end if;
   if personal->>'telefono' !~ '^[+0-9() .-]{6,30}$' or (coalesce(prof->>'telefono','') !~ '^[+0-9() .-]{6,30}$' and coalesce(prof->>'whatsapp','') !~ '^\+?[0-9]{8,15}$') then raise exception 'Contacto telefónico inválido'; end if;
   if prof->>'atencion' not in ('Consultorio','Domicilio','Ambas') or prof->>'modalidad' not in ('Turnos programados','Consulta previa','Ambas') or (prof->>'atencion'<>'Consultorio' and nullif(prof->>'cobertura','') is null) then raise exception 'Completá modalidad y cobertura'; end if;
   if personal->>'pais' !~ '^[A-Z]{2} or char_length(prof->>'nombre')>100 or char_length(prof->>'matricula')>80 or char_length((prof->>'jurisdiccion')||' · '||(prof->>'entidad'))>180 or char_length(prof->>'provincia')>100 or char_length(prof->>'localidad')>100 or char_length(coalesce(prof->>'cobertura',''))>300 or char_length(prof->>'especies')>300 or char_length(coalesce(prof->>'especialidades',''))>300 then raise exception 'Revisá la extensión de los campos profesionales'; end if;
   if pc and (not mimo_v12_privado.vet_completo(clin,array['nombre','direccion','pais','provincia','localidad','servicios']) or clin->>'pais' !~ '^[A-Z]{2} raise exception 'Completá la clínica si solicitás publicarla'; end if;
   if pe and (not mimo_v12_privado.vet_completo(est,array['servicios','especies','tamanos','modalidad']) or not mimo_v12_privado.vet_completo(clin,array['nombre','direccion','pais','provincia','localidad']) or clin->>'pais' !~ '^[A-Z]{2} raise exception 'Completá la estética y su establecimiento si solicitás publicarla'; end if;
  end if;
  if coalesce(clin->>'lat','')<>'' or coalesce(clin->>'lng','')<>'' then
   if coalesce(clin->>'lat','') !~ '^-?[0-9]+(\.[0-9]+)?$' or coalesce(clin->>'lng','') !~ '^-?[0-9]+(\.[0-9]+)?$' then raise exception 'Coordenadas inválidas'; end if;
   if abs((clin->>'lat')::numeric)>90 or abs((clin->>'lng')::numeric)>180 then raise exception 'Coordenadas inválidas'; end if;
  end if;
  insert into mimo_v12_privado.vet_personal(perfil_id,datos) values(p,personal) on conflict on constraint vet_personal_pkey do update set datos=excluded.datos;
  update mimo_v12_privado.vet_alta a set profesional=prof,solicita=pp,estado=case when enviar then 'pendiente' else 'borrador' end,verificado_en=null,actualizado_en=now() where a.perfil_id=p;
  -- Solo la ficha gestionada por este flujo pasa a revisión. No borra reservas ni datos históricos.
  update public.perfiles_especiales f set estado='Borrador',autorizado=false,actualizado_en=now() where f.id=p;
  insert into mimo_v12_privado.vet_clinicas(perfil_id,datos,activa,solicita,estado) values(p,clin,tc,pc,case when enviar and pc then 'pendiente' else 'borrador' end) on conflict on constraint vet_clinicas_perfil_id_key do update set datos=excluded.datos,activa=excluded.activa,solicita=excluded.solicita,estado=excluded.estado returning id into cid;
  insert into mimo_v12_privado.vet_esteticas(clinica_id,datos,activa,solicita,estado) values(cid,est,te,pe,case when enviar and pe then 'pendiente' else 'borrador' end) on conflict on constraint vet_esteticas_clinica_id_key do update set datos=excluded.datos,activa=excluded.activa,solicita=excluded.solicita,estado=excluded.estado;
  return mimo_v12_privado.vet_datos(p)||jsonb_build_object('correo',correo);
 elsif accion='revisar' then
  destino:=datos->>'entidad';decision:=datos->>'decision';nota:=btrim(coalesce(datos->>'nota',''));
  if destino is null or decision is null or destino not in ('profesional','clinica','estetica') or decision not in ('aprobado','rechazado','suspendido') or char_length(nota) not between 1 and 1200 then raise exception 'Decisión inválida o sin motivo'; end if;
  if v.titular is null or not exists(select 1 from mimo_v12_privado.responsables r where r.perfil_id=p and r.usuario_id=v.titular) or v.titular=u then raise exception 'No se puede revisar esta ficha'; end if;
  if destino='profesional' then
   if decision='aprobado' and (v.estado<>'pendiente' or coalesce((datos->>'matricula_comprobada')::boolean,false) is not true) then raise exception 'Requiere matrícula comprobada y ficha pendiente'; end if;
   prof:=v.profesional;
   update mimo_v12_privado.vet_alta a set estado=decision,verificado_en=case when decision='aprobado' then now() else null end,actualizado_en=now() where a.perfil_id=p;
   if decision='aprobado' then
    update public.perfiles_especiales f set nombre=prof->>'nombre',pais=prof->>'pais',provincia=prof->>'provincia',ciudad=prof->>'localidad',zona=coalesce(prof->>'cobertura',''),especies=prof->>'especies',matricula=prof->>'matricula',autoridad=(prof->>'jurisdiccion')||' · '||(prof->>'entidad'),especialidad=coalesce(prof->>'especialidades',''),descripcion=coalesce(prof->>'descripcion',''),estado=case when v.solicita then 'Publicado local' else 'Borrador' end,autorizado=v.solicita,actualizado_en=now() where f.id=p;
   else update public.perfiles_especiales f set estado='Borrador',autorizado=false,actualizado_en=now() where f.id=p; end if;
  elsif destino='clinica' then
   update mimo_v12_privado.vet_clinicas c set estado=decision where c.perfil_id=p and (decision<>'aprobado' or (c.estado='pendiente' and c.activa and c.solicita and mimo_v12_privado.vet_aprobado(p)));
   if not found then raise exception 'Clínica no pendiente o profesional no aprobado'; end if;
  else
   update mimo_v12_privado.vet_esteticas e set estado=decision from mimo_v12_privado.vet_clinicas c where c.perfil_id=p and e.clinica_id=c.id and (decision<>'aprobado' or (e.estado='pendiente' and e.activa and e.solicita and c.activa and mimo_v12_privado.vet_aprobado(p)));
   if not found then raise exception 'Estética no pendiente o profesional no aprobado'; end if;
  end if;
  insert into mimo_v12_privado.vet_auditoria(perfil_id,actor,accion,nota) values(p,u,destino||':'||decision,nota);
  return jsonb_build_object('ok',true);
 end if;
 raise exception 'Operación inválida';
end $$;
-- Evita publicación por el editor institucional anterior mientras no exista aprobación.
create or replace function mimo_v12_privado.vet_proteger_publicacion()
returns trigger language plpgsql security definer set search_path='' as $$
begin
 if new.estado='Publicado local' and exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=new.id) and not exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=new.id and a.solicita and mimo_v12_privado.vet_aprobado(new.id) and new.tipo='veterinario' and new.autorizado and a.profesional->>'matricula'=new.matricula and a.profesional->>'nombre'=new.nombre and ((a.profesional->>'jurisdiccion')||' · '||(a.profesional->>'entidad'))=new.autoridad and a.profesional->>'pais'=new.pais and a.profesional->>'provincia'=new.provincia and a.profesional->>'localidad'=new.ciudad and a.profesional->>'especies'=new.especies and coalesce(a.profesional->>'cobertura','')=new.zona and coalesce(a.profesional->>'especialidades','')=new.especialidad and coalesce(a.profesional->>'descripcion','')=new.descripcion) then raise exception 'La ficha veterinaria requiere revisión y consentimiento'; end if;
 return new;
end $$;
create trigger vet_proteger_publicacion before update on public.perfiles_especiales for each row execute function mimo_v12_privado.vet_proteger_publicacion();
-- Si se retira un responsable, retirar la ficha del directorio sin borrar sus datos.
create or replace function mimo_v12_privado.vet_retira_responsable()
returns trigger language plpgsql security definer set search_path='' as $
begin
 if exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=old.perfil_id and a.titular=old.usuario_id) then
  update mimo_v12_privado.vet_alta a set estado='suspendido',verificado_en=null,actualizado_en=now() where a.perfil_id=old.perfil_id;
  update public.perfiles_especiales f set estado='Borrador',autorizado=false where f.id=old.perfil_id and f.estado<>'Archivado';
  insert into mimo_v12_privado.vet_auditoria(perfil_id,actor,accion) select old.perfil_id,coalesce(auth.uid(),old.usuario_id),'retirar_responsable';
 end if;
 return old;
end $;
create trigger vet_retira_responsable after delete on mimo_v12_privado.responsables for each row execute function mimo_v12_privado.vet_retira_responsable();
revoke all on function mimo_v12_privado.vet_retira_responsable() from public,anon,authenticated;
create or replace function public.mimo_vet_v1(accion text,datos jsonb default '{}'::jsonb)
returns jsonb language sql set search_path='' as $$ select mimo_v12_privado.vet_operar(accion,datos) $$;
revoke all on function mimo_v12_privado.vet_confirmado(),mimo_v12_privado.vet_admin(),mimo_v12_privado.vet_titular(uuid),mimo_v12_privado.vet_aprobado(uuid),mimo_v12_privado.vet_campos(jsonb,text[]),mimo_v12_privado.vet_completo(jsonb,text[]),mimo_v12_privado.vet_datos(uuid),mimo_v12_privado.vet_operar(text,jsonb),mimo_v12_privado.vet_proteger_publicacion() from public,anon,authenticated;
revoke all on function public.mimo_vet_v1(text,jsonb) from public,anon;
grant execute on function mimo_v12_privado.vet_operar(text,jsonb),public.mimo_vet_v1(text,jsonb) to authenticated;
-- Conserva la API institucional y excluye el circuito veterinario de las operaciones antiguas.
CREATE OR REPLACE FUNCTION mimo_v12_privado.operar(accion text, datos jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
 u uuid := auth.uid();
 correo_actual text;
 admin boolean;
 perfil uuid;
 v_correo text;
 token text;
 inv mimo_v12_privado.invitaciones%rowtype;
 prop mimo_v12_privado.propuestas%rowtype;
 salida jsonb;
begin
 select lower(a.email) into correo_actual from auth.users a
 where a.id=u and a.email_confirmed_at is not null and a.deleted_at is null and a.is_anonymous is not true;
 if u is null or correo_actual is null then raise exception 'Necesitás una cuenta con correo confirmado.'; end if;
 select exists(select 1 from public.permisos p where p.usuario_id=u and p.rol in ('administrador','superadministrador')) into admin;
 if accion in ('crear','listar_admin','revocar','quitar','revisar','crear_ficha') and not admin then raise exception 'Acceso administrativo requerido.'; end if;
 if accion='crear_ficha' then
   insert into public.perfiles_especiales(tipo,nombre,pais,provincia,ciudad,organizacion)
   values(datos->>'tipo',trim(datos->>'nombre'),upper(trim(datos->>'pais')),trim(datos->>'provincia'),trim(datos->>'ciudad'),case when datos->>'tipo'='rescatista' then datos->>'organizacion' else '' end)
   returning id into perfil;
   insert into public.perfiles_especiales_privados(id,contacto,notas) values(perfil,'','');
   return jsonb_build_object('perfil_id',perfil);
 elsif accion='crear' then
   perfil := (datos->>'perfil_id')::uuid; v_correo := lower(trim(datos->>'correo')); token := datos->>'token';
   if v_correo is null or char_length(v_correo)>254 or v_correo !~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+ or token is null or token !~ '^[0-9a-f]{64} then raise exception 'Correo o invitación inválidos.'; end if;
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found then raise exception 'Ficha inexistente o archivada.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Usá el alta veterinaria'; end if;
   update mimo_v12_privado.invitaciones i set revocado_en=now() where i.perfil_id=perfil and i.correo=v_correo and i.usado_en is null and i.revocado_en is null;
   insert into mimo_v12_privado.invitaciones(perfil_id,correo,huella,creado_por) values(perfil,v_correo,sha256(convert_to(token,'UTF8')),u) returning * into inv;
   return jsonb_build_object('id',inv.id,'vence_en',inv.vence_en);
 elsif accion='aceptar' then
   token := datos->>'token';
   if token is null or token !~ '^[0-9a-f]{64} then raise exception 'Invitación inválida.'; end if;
   -- Bloqueo en el mismo orden que crear: primero ficha, luego invitación.
   select i.perfil_id into perfil from mimo_v12_privado.invitaciones i where i.huella=sha256(convert_to(token,'UTF8')) and i.finalidad='responsable';
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found then raise exception 'Invitación inválida, vencida o revocada.'; end if;
   update mimo_v12_privado.invitaciones i set usado_en=now(),usado_por=u
    where i.huella=sha256(convert_to(token,'UTF8')) and i.finalidad='responsable' and i.correo=correo_actual and i.usado_en is null and i.revocado_en is null and i.vence_en>now() returning * into inv;
   if not found then raise exception 'Invitación inválida, vencida, usada, revocada o destinada a otro correo.'; end if;
   insert into mimo_v12_privado.responsables(perfil_id,usuario_id) values(inv.perfil_id,u) on conflict do nothing;
   return jsonb_build_object('perfil_id',inv.perfil_id);
 elsif accion='mis_perfiles' then
   select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'nombre',p.nombre,'tipo',p.tipo,'estado',p.estado,'zona',p.zona,'especies',p.especies,'descripcion',p.descripcion) order by p.nombre),'[]'::jsonb) into salida
   from public.perfiles_especiales p join mimo_v12_privado.responsables r on r.perfil_id=p.id where r.usuario_id=u and p.estado<>'Archivado';
   return salida;
 elsif accion='proponer' then
   perfil := (datos->>'perfil_id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found or not exists(select 1 from mimo_v12_privado.responsables r where r.perfil_id=perfil and r.usuario_id=u) then raise exception 'No administrás esta ficha.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Editá la ficha desde el alta veterinaria'; end if;
   insert into mimo_v12_privado.propuestas(perfil_id,autor_id,zona,especies,descripcion) values(perfil,u,coalesce(datos->>'zona',''),coalesce(datos->>'especies',''),coalesce(datos->>'descripcion',''));
   return jsonb_build_object('ok',true);
 elsif accion='listar_admin' then
   return jsonb_build_object(
    'fichas',(select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'nombre',p.nombre,'tipo',p.tipo,'estado',p.estado) order by p.nombre),'[]'::jsonb) from public.perfiles_especiales p),
    'invitaciones',(select coalesce(jsonb_agg(jsonb_build_object('id',i.id,'perfil_id',i.perfil_id,'nombre',p.nombre,'correo',i.correo,'vence_en',i.vence_en,'estado',case when i.usado_en is not null then 'Usada' when i.revocado_en is not null then 'Revocada' when i.vence_en<=now() then 'Vencida' else 'Pendiente' end) order by i.creado_en desc),'[]'::jsonb) from mimo_v12_privado.invitaciones i join public.perfiles_especiales p on p.id=i.perfil_id where i.finalidad='responsable'),
    'responsables',(select coalesce(jsonb_agg(jsonb_build_object('perfil_id',r.perfil_id,'usuario_id',r.usuario_id,'nombre',p.nombre,'correo',a.email)),'[]'::jsonb) from mimo_v12_privado.responsables r join public.perfiles_especiales p on p.id=r.perfil_id join auth.users a on a.id=r.usuario_id),
    'propuestas',(select coalesce(jsonb_agg(jsonb_build_object('id',s.id,'nombre',p.nombre,'zona',s.zona,'especies',s.especies,'descripcion',s.descripcion,'estado',s.estado) order by s.creado_en desc),'[]'::jsonb) from mimo_v12_privado.propuestas s join public.perfiles_especiales p on p.id=s.perfil_id where s.estado='Pendiente'));
 elsif accion='revocar' then
   update mimo_v12_privado.invitaciones set revocado_en=now() where id=(datos->>'id')::uuid and finalidad='responsable' and usado_en is null and revocado_en is null;
   if not found then raise exception 'La invitación ya no está pendiente.'; end if;
 elsif accion='quitar' then
   perfil := (datos->>'perfil_id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil for update;
   delete from mimo_v12_privado.responsables r where r.perfil_id=perfil and r.usuario_id=(datos->>'usuario_id')::uuid;
   update mimo_v12_privado.invitaciones i set revocado_en=now() where i.perfil_id=perfil and i.usado_en is null and i.revocado_en is null and i.correo=(select lower(a.email) from auth.users a where a.id=(datos->>'usuario_id')::uuid);
   update mimo_v12_privado.propuestas s set estado='Rechazada',revisado_en=now() where s.perfil_id=perfil and s.autor_id=(datos->>'usuario_id')::uuid and s.estado='Pendiente';
 elsif accion='revisar' then
   select s.perfil_id into perfil from mimo_v12_privado.propuestas s where s.id=(datos->>'id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil for update;
   select * into prop from mimo_v12_privado.propuestas s where s.id=(datos->>'id')::uuid and s.estado='Pendiente' for update;
   if not found then raise exception 'Propuesta ya revisada o inexistente.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Revisá la ficha desde el alta veterinaria'; end if;
   if datos->>'decision'='Aprobada' then
     update public.perfiles_especiales p set zona=prop.zona,especies=prop.especies,descripcion=prop.descripcion,actualizado_en=now() where p.id=prop.perfil_id and p.estado<>'Archivado';
     if not found then raise exception 'La ficha está archivada.'; end if;
   elsif datos->>'decision' is distinct from 'Rechazada' then raise exception 'Decisión inválida.'; end if;
   update mimo_v12_privado.propuestas set estado=datos->>'decision',revisado_en=now() where id=prop.id;
 else raise exception 'Operación inválida.';
 end if;
 return jsonb_build_object('ok',true);
end; $function$;
commit;
 or prof->>'pais' !~ '^[A-Z]{2} or char_length(prof->>'nombre')>100 or char_length(prof->>'matricula')>80 or char_length((prof->>'jurisdiccion')||' · '||(prof->>'entidad'))>180 or char_length(prof->>'provincia')>100 or char_length(prof->>'localidad')>100 or char_length(coalesce(prof->>'cobertura',''))>300 or char_length(prof->>'especies')>300 or char_length(coalesce(prof->>'especialidades',''))>300 then raise exception 'Revisá la extensión de los campos profesionales'; end if;
   if pc and (not mimo_v12_privado.vet_completo(clin,array['nombre','direccion','pais','provincia','localidad','servicios']) or clin->>'pais' !~ '^[A-Z]{2} raise exception 'Completá la clínica si solicitás publicarla'; end if;
   if pe and (not mimo_v12_privado.vet_completo(est,array['servicios','especies','tamanos','modalidad']) or not mimo_v12_privado.vet_completo(clin,array['nombre','direccion','pais','provincia','localidad']) or est->>'modalidad' not in ('Presencial','A domicilio','Ambas') or clin->>'pais' !~ '^[A-Z]{2} raise exception 'Completá la estética y su establecimiento si solicitás publicarla'; end if;
  end if;
  if coalesce(clin->>'lat','')<>'' or coalesce(clin->>'lng','')<>'' then
   if coalesce(clin->>'lat','') !~ '^-?[0-9]+(\.[0-9]+)?$' or coalesce(clin->>'lng','') !~ '^-?[0-9]+(\.[0-9]+)?$' then raise exception 'Coordenadas inválidas'; end if;
   if abs((clin->>'lat')::numeric)>90 or abs((clin->>'lng')::numeric)>180 then raise exception 'Coordenadas inválidas'; end if;
  end if;
  insert into mimo_v12_privado.vet_personal(perfil_id,datos) values(p,personal) on conflict on constraint vet_personal_pkey do update set datos=excluded.datos;
  update mimo_v12_privado.vet_alta a set profesional=prof,solicita=pp,estado=case when enviar then 'pendiente' else 'borrador' end,verificado_en=null,actualizado_en=now() where a.perfil_id=p;
  -- Solo la ficha gestionada por este flujo pasa a revisión. No borra reservas ni datos históricos.
  update public.perfiles_especiales f set estado='Borrador',autorizado=false,actualizado_en=now() where f.id=p;
  insert into mimo_v12_privado.vet_clinicas(perfil_id,datos,activa,solicita,estado) values(p,clin,tc,pc,case when enviar and pc then 'pendiente' else 'borrador' end) on conflict on constraint vet_clinicas_perfil_id_key do update set datos=excluded.datos,activa=excluded.activa,solicita=excluded.solicita,estado=excluded.estado returning id into cid;
  insert into mimo_v12_privado.vet_esteticas(clinica_id,datos,activa,solicita,estado) values(cid,est,te,pe,case when enviar and pe then 'pendiente' else 'borrador' end) on conflict on constraint vet_esteticas_clinica_id_key do update set datos=excluded.datos,activa=excluded.activa,solicita=excluded.solicita,estado=excluded.estado;
  return mimo_v12_privado.vet_datos(p)||jsonb_build_object('correo',correo);
 elsif accion='revisar' then
  destino:=datos->>'entidad';decision:=datos->>'decision';nota:=btrim(coalesce(datos->>'nota',''));
  if destino is null or decision is null or destino not in ('profesional','clinica','estetica') or decision not in ('aprobado','rechazado','suspendido') or char_length(nota) not between 1 and 1200 then raise exception 'Decisión inválida o sin motivo'; end if;
  if v.titular is null or not exists(select 1 from mimo_v12_privado.responsables r where r.perfil_id=p and r.usuario_id=v.titular) or v.titular=u then raise exception 'No se puede revisar esta ficha'; end if;
  if destino='profesional' then
   if decision='aprobado' and (v.estado<>'pendiente' or coalesce((datos->>'matricula_comprobada')::boolean,false) is not true) then raise exception 'Requiere matrícula comprobada y ficha pendiente'; end if;
   prof:=v.profesional;
   update mimo_v12_privado.vet_alta a set estado=decision,verificado_en=case when decision='aprobado' then now() else null end,actualizado_en=now() where a.perfil_id=p;
   if decision='aprobado' then
    update public.perfiles_especiales f set nombre=prof->>'nombre',pais=prof->>'pais',provincia=prof->>'provincia',ciudad=prof->>'localidad',zona=coalesce(prof->>'cobertura',''),especies=prof->>'especies',matricula=prof->>'matricula',autoridad=(prof->>'jurisdiccion')||' · '||(prof->>'entidad'),especialidad=coalesce(prof->>'especialidades',''),descripcion=coalesce(prof->>'descripcion',''),estado=case when v.solicita then 'Publicado local' else 'Borrador' end,autorizado=v.solicita,actualizado_en=now() where f.id=p;
   else update public.perfiles_especiales f set estado='Borrador',autorizado=false,actualizado_en=now() where f.id=p; end if;
  elsif destino='clinica' then
   update mimo_v12_privado.vet_clinicas c set estado=decision where c.perfil_id=p and (decision<>'aprobado' or (c.estado='pendiente' and c.activa and c.solicita and mimo_v12_privado.vet_aprobado(p)));
   if not found then raise exception 'Clínica no pendiente o profesional no aprobado'; end if;
  else
   update mimo_v12_privado.vet_esteticas e set estado=decision from mimo_v12_privado.vet_clinicas c where c.perfil_id=p and e.clinica_id=c.id and (decision<>'aprobado' or (e.estado='pendiente' and e.activa and e.solicita and c.activa and mimo_v12_privado.vet_aprobado(p)));
   if not found then raise exception 'Estética no pendiente o profesional no aprobado'; end if;
  end if;
  insert into mimo_v12_privado.vet_auditoria(perfil_id,actor,accion,nota) values(p,u,destino||':'||decision,nota);
  return jsonb_build_object('ok',true);
 end if;
 raise exception 'Operación inválida';
end $$;
-- Evita publicación por el editor institucional anterior mientras no exista aprobación.
create or replace function mimo_v12_privado.vet_proteger_publicacion()
returns trigger language plpgsql security definer set search_path='' as $$
begin
 if new.estado='Publicado local' and exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=new.id) and not exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=new.id and a.solicita and mimo_v12_privado.vet_aprobado(new.id) and new.tipo='veterinario' and new.autorizado and a.profesional->>'matricula'=new.matricula and a.profesional->>'nombre'=new.nombre and ((a.profesional->>'jurisdiccion')||' · '||(a.profesional->>'entidad'))=new.autoridad and a.profesional->>'pais'=new.pais and a.profesional->>'provincia'=new.provincia and a.profesional->>'localidad'=new.ciudad and a.profesional->>'especies'=new.especies and coalesce(a.profesional->>'cobertura','')=new.zona and coalesce(a.profesional->>'especialidades','')=new.especialidad and coalesce(a.profesional->>'descripcion','')=new.descripcion) then raise exception 'La ficha veterinaria requiere revisión y consentimiento'; end if;
 return new;
end $$;
create trigger vet_proteger_publicacion before update on public.perfiles_especiales for each row execute function mimo_v12_privado.vet_proteger_publicacion();
-- Si se retira un responsable, retirar la ficha del directorio sin borrar sus datos.
create or replace function mimo_v12_privado.vet_retira_responsable()
returns trigger language plpgsql security definer set search_path='' as $
begin
 if exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=old.perfil_id and a.titular=old.usuario_id) then
  update mimo_v12_privado.vet_alta a set estado='suspendido',verificado_en=null,actualizado_en=now() where a.perfil_id=old.perfil_id;
  update public.perfiles_especiales f set estado='Borrador',autorizado=false where f.id=old.perfil_id and f.estado<>'Archivado';
  insert into mimo_v12_privado.vet_auditoria(perfil_id,actor,accion) select old.perfil_id,coalesce(auth.uid(),old.usuario_id),'retirar_responsable';
 end if;
 return old;
end $;
create trigger vet_retira_responsable after delete on mimo_v12_privado.responsables for each row execute function mimo_v12_privado.vet_retira_responsable();
revoke all on function mimo_v12_privado.vet_retira_responsable() from public,anon,authenticated;
create or replace function public.mimo_vet_v1(accion text,datos jsonb default '{}'::jsonb)
returns jsonb language sql set search_path='' as $$ select mimo_v12_privado.vet_operar(accion,datos) $$;
revoke all on function mimo_v12_privado.vet_confirmado(),mimo_v12_privado.vet_admin(),mimo_v12_privado.vet_titular(uuid),mimo_v12_privado.vet_aprobado(uuid),mimo_v12_privado.vet_campos(jsonb,text[]),mimo_v12_privado.vet_completo(jsonb,text[]),mimo_v12_privado.vet_datos(uuid),mimo_v12_privado.vet_operar(text,jsonb),mimo_v12_privado.vet_proteger_publicacion() from public,anon,authenticated;
revoke all on function public.mimo_vet_v1(text,jsonb) from public,anon;
grant execute on function mimo_v12_privado.vet_operar(text,jsonb),public.mimo_vet_v1(text,jsonb) to authenticated;
-- Conserva la API institucional y excluye el circuito veterinario de las operaciones antiguas.
CREATE OR REPLACE FUNCTION mimo_v12_privado.operar(accion text, datos jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
 u uuid := auth.uid();
 correo_actual text;
 admin boolean;
 perfil uuid;
 v_correo text;
 token text;
 inv mimo_v12_privado.invitaciones%rowtype;
 prop mimo_v12_privado.propuestas%rowtype;
 salida jsonb;
begin
 select lower(a.email) into correo_actual from auth.users a
 where a.id=u and a.email_confirmed_at is not null and a.deleted_at is null and a.is_anonymous is not true;
 if u is null or correo_actual is null then raise exception 'Necesitás una cuenta con correo confirmado.'; end if;
 select exists(select 1 from public.permisos p where p.usuario_id=u and p.rol in ('administrador','superadministrador')) into admin;
 if accion in ('crear','listar_admin','revocar','quitar','revisar','crear_ficha') and not admin then raise exception 'Acceso administrativo requerido.'; end if;
 if accion='crear_ficha' then
   insert into public.perfiles_especiales(tipo,nombre,pais,provincia,ciudad,organizacion)
   values(datos->>'tipo',trim(datos->>'nombre'),upper(trim(datos->>'pais')),trim(datos->>'provincia'),trim(datos->>'ciudad'),case when datos->>'tipo'='rescatista' then datos->>'organizacion' else '' end)
   returning id into perfil;
   insert into public.perfiles_especiales_privados(id,contacto,notas) values(perfil,'','');
   return jsonb_build_object('perfil_id',perfil);
 elsif accion='crear' then
   perfil := (datos->>'perfil_id')::uuid; v_correo := lower(trim(datos->>'correo')); token := datos->>'token';
   if v_correo is null or char_length(v_correo)>254 or v_correo !~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+ or token is null or token !~ '^[0-9a-f]{64} then raise exception 'Correo o invitación inválidos.'; end if;
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found then raise exception 'Ficha inexistente o archivada.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Usá el alta veterinaria'; end if;
   update mimo_v12_privado.invitaciones i set revocado_en=now() where i.perfil_id=perfil and i.correo=v_correo and i.usado_en is null and i.revocado_en is null;
   insert into mimo_v12_privado.invitaciones(perfil_id,correo,huella,creado_por) values(perfil,v_correo,sha256(convert_to(token,'UTF8')),u) returning * into inv;
   return jsonb_build_object('id',inv.id,'vence_en',inv.vence_en);
 elsif accion='aceptar' then
   token := datos->>'token';
   if token is null or token !~ '^[0-9a-f]{64} then raise exception 'Invitación inválida.'; end if;
   -- Bloqueo en el mismo orden que crear: primero ficha, luego invitación.
   select i.perfil_id into perfil from mimo_v12_privado.invitaciones i where i.huella=sha256(convert_to(token,'UTF8')) and i.finalidad='responsable';
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found then raise exception 'Invitación inválida, vencida o revocada.'; end if;
   update mimo_v12_privado.invitaciones i set usado_en=now(),usado_por=u
    where i.huella=sha256(convert_to(token,'UTF8')) and i.finalidad='responsable' and i.correo=correo_actual and i.usado_en is null and i.revocado_en is null and i.vence_en>now() returning * into inv;
   if not found then raise exception 'Invitación inválida, vencida, usada, revocada o destinada a otro correo.'; end if;
   insert into mimo_v12_privado.responsables(perfil_id,usuario_id) values(inv.perfil_id,u) on conflict do nothing;
   return jsonb_build_object('perfil_id',inv.perfil_id);
 elsif accion='mis_perfiles' then
   select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'nombre',p.nombre,'tipo',p.tipo,'estado',p.estado,'zona',p.zona,'especies',p.especies,'descripcion',p.descripcion) order by p.nombre),'[]'::jsonb) into salida
   from public.perfiles_especiales p join mimo_v12_privado.responsables r on r.perfil_id=p.id where r.usuario_id=u and p.estado<>'Archivado';
   return salida;
 elsif accion='proponer' then
   perfil := (datos->>'perfil_id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found or not exists(select 1 from mimo_v12_privado.responsables r where r.perfil_id=perfil and r.usuario_id=u) then raise exception 'No administrás esta ficha.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Editá la ficha desde el alta veterinaria'; end if;
   insert into mimo_v12_privado.propuestas(perfil_id,autor_id,zona,especies,descripcion) values(perfil,u,coalesce(datos->>'zona',''),coalesce(datos->>'especies',''),coalesce(datos->>'descripcion',''));
   return jsonb_build_object('ok',true);
 elsif accion='listar_admin' then
   return jsonb_build_object(
    'fichas',(select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'nombre',p.nombre,'tipo',p.tipo,'estado',p.estado) order by p.nombre),'[]'::jsonb) from public.perfiles_especiales p),
    'invitaciones',(select coalesce(jsonb_agg(jsonb_build_object('id',i.id,'perfil_id',i.perfil_id,'nombre',p.nombre,'correo',i.correo,'vence_en',i.vence_en,'estado',case when i.usado_en is not null then 'Usada' when i.revocado_en is not null then 'Revocada' when i.vence_en<=now() then 'Vencida' else 'Pendiente' end) order by i.creado_en desc),'[]'::jsonb) from mimo_v12_privado.invitaciones i join public.perfiles_especiales p on p.id=i.perfil_id where i.finalidad='responsable'),
    'responsables',(select coalesce(jsonb_agg(jsonb_build_object('perfil_id',r.perfil_id,'usuario_id',r.usuario_id,'nombre',p.nombre,'correo',a.email)),'[]'::jsonb) from mimo_v12_privado.responsables r join public.perfiles_especiales p on p.id=r.perfil_id join auth.users a on a.id=r.usuario_id),
    'propuestas',(select coalesce(jsonb_agg(jsonb_build_object('id',s.id,'nombre',p.nombre,'zona',s.zona,'especies',s.especies,'descripcion',s.descripcion,'estado',s.estado) order by s.creado_en desc),'[]'::jsonb) from mimo_v12_privado.propuestas s join public.perfiles_especiales p on p.id=s.perfil_id where s.estado='Pendiente'));
 elsif accion='revocar' then
   update mimo_v12_privado.invitaciones set revocado_en=now() where id=(datos->>'id')::uuid and finalidad='responsable' and usado_en is null and revocado_en is null;
   if not found then raise exception 'La invitación ya no está pendiente.'; end if;
 elsif accion='quitar' then
   perfil := (datos->>'perfil_id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil for update;
   delete from mimo_v12_privado.responsables r where r.perfil_id=perfil and r.usuario_id=(datos->>'usuario_id')::uuid;
   update mimo_v12_privado.invitaciones i set revocado_en=now() where i.perfil_id=perfil and i.usado_en is null and i.revocado_en is null and i.correo=(select lower(a.email) from auth.users a where a.id=(datos->>'usuario_id')::uuid);
   update mimo_v12_privado.propuestas s set estado='Rechazada',revisado_en=now() where s.perfil_id=perfil and s.autor_id=(datos->>'usuario_id')::uuid and s.estado='Pendiente';
 elsif accion='revisar' then
   select s.perfil_id into perfil from mimo_v12_privado.propuestas s where s.id=(datos->>'id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil for update;
   select * into prop from mimo_v12_privado.propuestas s where s.id=(datos->>'id')::uuid and s.estado='Pendiente' for update;
   if not found then raise exception 'Propuesta ya revisada o inexistente.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Revisá la ficha desde el alta veterinaria'; end if;
   if datos->>'decision'='Aprobada' then
     update public.perfiles_especiales p set zona=prop.zona,especies=prop.especies,descripcion=prop.descripcion,actualizado_en=now() where p.id=prop.perfil_id and p.estado<>'Archivado';
     if not found then raise exception 'La ficha está archivada.'; end if;
   elsif datos->>'decision' is distinct from 'Rechazada' then raise exception 'Decisión inválida.'; end if;
   update mimo_v12_privado.propuestas set estado=datos->>'decision',revisado_en=now() where id=prop.id;
 else raise exception 'Operación inválida.';
 end if;
 return jsonb_build_object('ok',true);
end; $function$;
commit;
 or char_length(prof->>'nombre')>100 or char_length(prof->>'matricula')>80 or char_length((prof->>'jurisdiccion')||' · '||(prof->>'entidad'))>180 or char_length(prof->>'provincia')>100 or char_length(prof->>'localidad')>100 or char_length(coalesce(prof->>'cobertura',''))>300 or char_length(prof->>'especies')>300 or char_length(coalesce(prof->>'especialidades',''))>300 then raise exception 'Revisá la extensión de los campos profesionales'; end if;
   if pc and not mimo_v12_privado.vet_completo(clin,array['nombre','direccion','pais','provincia','localidad','servicios']) then raise exception 'Completá la clínica si solicitás publicarla'; end if;
   if pe and (not mimo_v12_privado.vet_completo(est,array['servicios','especies','tamanos','modalidad']) or not mimo_v12_privado.vet_completo(clin,array['nombre','direccion','pais','provincia','localidad'])) then raise exception 'Completá la estética y su establecimiento si solicitás publicarla'; end if;
  end if;
  if coalesce(clin->>'lat','')<>'' or coalesce(clin->>'lng','')<>'' then
   if coalesce(clin->>'lat','') !~ '^-?[0-9]+(\.[0-9]+)?$' or coalesce(clin->>'lng','') !~ '^-?[0-9]+(\.[0-9]+)?$' then raise exception 'Coordenadas inválidas'; end if;
   if abs((clin->>'lat')::numeric)>90 or abs((clin->>'lng')::numeric)>180 then raise exception 'Coordenadas inválidas'; end if;
  end if;
  insert into mimo_v12_privado.vet_personal(perfil_id,datos) values(p,personal) on conflict on constraint vet_personal_pkey do update set datos=excluded.datos;
  update mimo_v12_privado.vet_alta a set profesional=prof,solicita=pp,estado=case when enviar then 'pendiente' else 'borrador' end,verificado_en=null,actualizado_en=now() where a.perfil_id=p;
  -- Solo la ficha gestionada por este flujo pasa a revisión. No borra reservas ni datos históricos.
  update public.perfiles_especiales f set estado='Borrador',autorizado=false,actualizado_en=now() where f.id=p;
  insert into mimo_v12_privado.vet_clinicas(perfil_id,datos,activa,solicita,estado) values(p,clin,tc,pc,case when enviar and pc then 'pendiente' else 'borrador' end) on conflict on constraint vet_clinicas_perfil_id_key do update set datos=excluded.datos,activa=excluded.activa,solicita=excluded.solicita,estado=excluded.estado returning id into cid;
  insert into mimo_v12_privado.vet_esteticas(clinica_id,datos,activa,solicita,estado) values(cid,est,te,pe,case when enviar and pe then 'pendiente' else 'borrador' end) on conflict on constraint vet_esteticas_clinica_id_key do update set datos=excluded.datos,activa=excluded.activa,solicita=excluded.solicita,estado=excluded.estado;
  return mimo_v12_privado.vet_datos(p)||jsonb_build_object('correo',correo);
 elsif accion='revisar' then
  destino:=datos->>'entidad';decision:=datos->>'decision';nota:=btrim(coalesce(datos->>'nota',''));
  if destino not in ('profesional','clinica','estetica') or decision not in ('aprobado','rechazado','suspendido') or char_length(nota) not between 1 and 1200 then raise exception 'Decisión inválida o sin motivo'; end if;
  if v.titular is null or not exists(select 1 from mimo_v12_privado.responsables r where r.perfil_id=p and r.usuario_id=v.titular) or v.titular=u then raise exception 'No se puede revisar esta ficha'; end if;
  if destino='profesional' then
   if decision='aprobado' and (v.estado<>'pendiente' or coalesce((datos->>'matricula_comprobada')::boolean,false) is not true) then raise exception 'Requiere matrícula comprobada y ficha pendiente'; end if;
   prof:=v.profesional;
   update mimo_v12_privado.vet_alta a set estado=decision,verificado_en=case when decision='aprobado' then now() else null end,actualizado_en=now() where a.perfil_id=p;
   if decision='aprobado' then
    update public.perfiles_especiales f set nombre=prof->>'nombre',pais=prof->>'pais',provincia=prof->>'provincia',ciudad=prof->>'localidad',zona=coalesce(prof->>'cobertura',''),especies=prof->>'especies',matricula=prof->>'matricula',autoridad=(prof->>'jurisdiccion')||' · '||(prof->>'entidad'),especialidad=coalesce(prof->>'especialidades',''),descripcion=coalesce(prof->>'descripcion',''),estado=case when v.solicita then 'Publicado local' else 'Borrador' end,autorizado=v.solicita,actualizado_en=now() where f.id=p;
   else update public.perfiles_especiales f set estado='Borrador',autorizado=false,actualizado_en=now() where f.id=p; end if;
  elsif destino='clinica' then
   update mimo_v12_privado.vet_clinicas c set estado=decision where c.perfil_id=p and (decision<>'aprobado' or (c.estado='pendiente' and c.activa and c.solicita and mimo_v12_privado.vet_aprobado(p)));
   if not found then raise exception 'Clínica no pendiente o profesional no aprobado'; end if;
  else
   update mimo_v12_privado.vet_esteticas e set estado=decision from mimo_v12_privado.vet_clinicas c where c.perfil_id=p and e.clinica_id=c.id and (decision<>'aprobado' or (e.estado='pendiente' and e.activa and e.solicita and c.activa and mimo_v12_privado.vet_aprobado(p)));
   if not found then raise exception 'Estética no pendiente o profesional no aprobado'; end if;
  end if;
  insert into mimo_v12_privado.vet_auditoria(perfil_id,actor,accion,nota) values(p,u,destino||':'||decision,nota);
  return jsonb_build_object('ok',true);
 end if;
 raise exception 'Operación inválida';
end $$;
-- Evita publicación por el editor institucional anterior mientras no exista aprobación.
create or replace function mimo_v12_privado.vet_proteger_publicacion()
returns trigger language plpgsql security definer set search_path='' as $$
begin
 if new.estado='Publicado local' and exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=new.id) and not exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=new.id and a.solicita and mimo_v12_privado.vet_aprobado(new.id) and new.tipo='veterinario' and new.autorizado and a.profesional->>'matricula'=new.matricula and a.profesional->>'nombre'=new.nombre and ((a.profesional->>'jurisdiccion')||' · '||(a.profesional->>'entidad'))=new.autoridad and a.profesional->>'pais'=new.pais and a.profesional->>'provincia'=new.provincia and a.profesional->>'localidad'=new.ciudad and a.profesional->>'especies'=new.especies and coalesce(a.profesional->>'cobertura','')=new.zona and coalesce(a.profesional->>'especialidades','')=new.especialidad and coalesce(a.profesional->>'descripcion','')=new.descripcion) then raise exception 'La ficha veterinaria requiere revisión y consentimiento'; end if;
 return new;
end $$;
create trigger vet_proteger_publicacion before update on public.perfiles_especiales for each row execute function mimo_v12_privado.vet_proteger_publicacion();
-- Si se retira un responsable, retirar la ficha del directorio sin borrar sus datos.
create or replace function mimo_v12_privado.vet_retira_responsable()
returns trigger language plpgsql security definer set search_path='' as $
begin
 if exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=old.perfil_id and a.titular=old.usuario_id) then
  update mimo_v12_privado.vet_alta a set estado='suspendido',verificado_en=null,actualizado_en=now() where a.perfil_id=old.perfil_id;
  update public.perfiles_especiales f set estado='Borrador',autorizado=false where f.id=old.perfil_id and f.estado<>'Archivado';
  insert into mimo_v12_privado.vet_auditoria(perfil_id,actor,accion) select old.perfil_id,coalesce(auth.uid(),old.usuario_id),'retirar_responsable';
 end if;
 return old;
end $;
create trigger vet_retira_responsable after delete on mimo_v12_privado.responsables for each row execute function mimo_v12_privado.vet_retira_responsable();
revoke all on function mimo_v12_privado.vet_retira_responsable() from public,anon,authenticated;
create or replace function public.mimo_vet_v1(accion text,datos jsonb default '{}'::jsonb)
returns jsonb language sql set search_path='' as $$ select mimo_v12_privado.vet_operar(accion,datos) $$;
revoke all on function mimo_v12_privado.vet_confirmado(),mimo_v12_privado.vet_admin(),mimo_v12_privado.vet_titular(uuid),mimo_v12_privado.vet_aprobado(uuid),mimo_v12_privado.vet_campos(jsonb,text[]),mimo_v12_privado.vet_completo(jsonb,text[]),mimo_v12_privado.vet_datos(uuid),mimo_v12_privado.vet_operar(text,jsonb),mimo_v12_privado.vet_proteger_publicacion() from public,anon,authenticated;
revoke all on function public.mimo_vet_v1(text,jsonb) from public,anon;
grant execute on function mimo_v12_privado.vet_operar(text,jsonb),public.mimo_vet_v1(text,jsonb) to authenticated;
-- Conserva la API institucional y excluye el circuito veterinario de las operaciones antiguas.
CREATE OR REPLACE FUNCTION mimo_v12_privado.operar(accion text, datos jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
 u uuid := auth.uid();
 correo_actual text;
 admin boolean;
 perfil uuid;
 v_correo text;
 token text;
 inv mimo_v12_privado.invitaciones%rowtype;
 prop mimo_v12_privado.propuestas%rowtype;
 salida jsonb;
begin
 select lower(a.email) into correo_actual from auth.users a
 where a.id=u and a.email_confirmed_at is not null and a.deleted_at is null and a.is_anonymous is not true;
 if u is null or correo_actual is null then raise exception 'Necesitás una cuenta con correo confirmado.'; end if;
 select exists(select 1 from public.permisos p where p.usuario_id=u and p.rol in ('administrador','superadministrador')) into admin;
 if accion in ('crear','listar_admin','revocar','quitar','revisar','crear_ficha') and not admin then raise exception 'Acceso administrativo requerido.'; end if;
 if accion='crear_ficha' then
   insert into public.perfiles_especiales(tipo,nombre,pais,provincia,ciudad,organizacion)
   values(datos->>'tipo',trim(datos->>'nombre'),upper(trim(datos->>'pais')),trim(datos->>'provincia'),trim(datos->>'ciudad'),case when datos->>'tipo'='rescatista' then datos->>'organizacion' else '' end)
   returning id into perfil;
   insert into public.perfiles_especiales_privados(id,contacto,notas) values(perfil,'','');
   return jsonb_build_object('perfil_id',perfil);
 elsif accion='crear' then
   perfil := (datos->>'perfil_id')::uuid; v_correo := lower(trim(datos->>'correo')); token := datos->>'token';
   if v_correo is null or char_length(v_correo)>254 or v_correo !~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+ or token is null or token !~ '^[0-9a-f]{64} then raise exception 'Correo o invitación inválidos.'; end if;
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found then raise exception 'Ficha inexistente o archivada.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Usá el alta veterinaria'; end if;
   update mimo_v12_privado.invitaciones i set revocado_en=now() where i.perfil_id=perfil and i.correo=v_correo and i.usado_en is null and i.revocado_en is null;
   insert into mimo_v12_privado.invitaciones(perfil_id,correo,huella,creado_por) values(perfil,v_correo,sha256(convert_to(token,'UTF8')),u) returning * into inv;
   return jsonb_build_object('id',inv.id,'vence_en',inv.vence_en);
 elsif accion='aceptar' then
   token := datos->>'token';
   if token is null or token !~ '^[0-9a-f]{64} then raise exception 'Invitación inválida.'; end if;
   -- Bloqueo en el mismo orden que crear: primero ficha, luego invitación.
   select i.perfil_id into perfil from mimo_v12_privado.invitaciones i where i.huella=sha256(convert_to(token,'UTF8')) and i.finalidad='responsable';
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found then raise exception 'Invitación inválida, vencida o revocada.'; end if;
   update mimo_v12_privado.invitaciones i set usado_en=now(),usado_por=u
    where i.huella=sha256(convert_to(token,'UTF8')) and i.finalidad='responsable' and i.correo=correo_actual and i.usado_en is null and i.revocado_en is null and i.vence_en>now() returning * into inv;
   if not found then raise exception 'Invitación inválida, vencida, usada, revocada o destinada a otro correo.'; end if;
   insert into mimo_v12_privado.responsables(perfil_id,usuario_id) values(inv.perfil_id,u) on conflict do nothing;
   return jsonb_build_object('perfil_id',inv.perfil_id);
 elsif accion='mis_perfiles' then
   select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'nombre',p.nombre,'tipo',p.tipo,'estado',p.estado,'zona',p.zona,'especies',p.especies,'descripcion',p.descripcion) order by p.nombre),'[]'::jsonb) into salida
   from public.perfiles_especiales p join mimo_v12_privado.responsables r on r.perfil_id=p.id where r.usuario_id=u and p.estado<>'Archivado';
   return salida;
 elsif accion='proponer' then
   perfil := (datos->>'perfil_id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found or not exists(select 1 from mimo_v12_privado.responsables r where r.perfil_id=perfil and r.usuario_id=u) then raise exception 'No administrás esta ficha.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Editá la ficha desde el alta veterinaria'; end if;
   insert into mimo_v12_privado.propuestas(perfil_id,autor_id,zona,especies,descripcion) values(perfil,u,coalesce(datos->>'zona',''),coalesce(datos->>'especies',''),coalesce(datos->>'descripcion',''));
   return jsonb_build_object('ok',true);
 elsif accion='listar_admin' then
   return jsonb_build_object(
    'fichas',(select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'nombre',p.nombre,'tipo',p.tipo,'estado',p.estado) order by p.nombre),'[]'::jsonb) from public.perfiles_especiales p),
    'invitaciones',(select coalesce(jsonb_agg(jsonb_build_object('id',i.id,'perfil_id',i.perfil_id,'nombre',p.nombre,'correo',i.correo,'vence_en',i.vence_en,'estado',case when i.usado_en is not null then 'Usada' when i.revocado_en is not null then 'Revocada' when i.vence_en<=now() then 'Vencida' else 'Pendiente' end) order by i.creado_en desc),'[]'::jsonb) from mimo_v12_privado.invitaciones i join public.perfiles_especiales p on p.id=i.perfil_id where i.finalidad='responsable'),
    'responsables',(select coalesce(jsonb_agg(jsonb_build_object('perfil_id',r.perfil_id,'usuario_id',r.usuario_id,'nombre',p.nombre,'correo',a.email)),'[]'::jsonb) from mimo_v12_privado.responsables r join public.perfiles_especiales p on p.id=r.perfil_id join auth.users a on a.id=r.usuario_id),
    'propuestas',(select coalesce(jsonb_agg(jsonb_build_object('id',s.id,'nombre',p.nombre,'zona',s.zona,'especies',s.especies,'descripcion',s.descripcion,'estado',s.estado) order by s.creado_en desc),'[]'::jsonb) from mimo_v12_privado.propuestas s join public.perfiles_especiales p on p.id=s.perfil_id where s.estado='Pendiente'));
 elsif accion='revocar' then
   update mimo_v12_privado.invitaciones set revocado_en=now() where id=(datos->>'id')::uuid and finalidad='responsable' and usado_en is null and revocado_en is null;
   if not found then raise exception 'La invitación ya no está pendiente.'; end if;
 elsif accion='quitar' then
   perfil := (datos->>'perfil_id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil for update;
   delete from mimo_v12_privado.responsables r where r.perfil_id=perfil and r.usuario_id=(datos->>'usuario_id')::uuid;
   update mimo_v12_privado.invitaciones i set revocado_en=now() where i.perfil_id=perfil and i.usado_en is null and i.revocado_en is null and i.correo=(select lower(a.email) from auth.users a where a.id=(datos->>'usuario_id')::uuid);
   update mimo_v12_privado.propuestas s set estado='Rechazada',revisado_en=now() where s.perfil_id=perfil and s.autor_id=(datos->>'usuario_id')::uuid and s.estado='Pendiente';
 elsif accion='revisar' then
   select s.perfil_id into perfil from mimo_v12_privado.propuestas s where s.id=(datos->>'id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil for update;
   select * into prop from mimo_v12_privado.propuestas s where s.id=(datos->>'id')::uuid and s.estado='Pendiente' for update;
   if not found then raise exception 'Propuesta ya revisada o inexistente.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Revisá la ficha desde el alta veterinaria'; end if;
   if datos->>'decision'='Aprobada' then
     update public.perfiles_especiales p set zona=prop.zona,especies=prop.especies,descripcion=prop.descripcion,actualizado_en=now() where p.id=prop.perfil_id and p.estado<>'Archivado';
     if not found then raise exception 'La ficha está archivada.'; end if;
   elsif datos->>'decision' is distinct from 'Rechazada' then raise exception 'Decisión inválida.'; end if;
   update mimo_v12_privado.propuestas set estado=datos->>'decision',revisado_en=now() where id=prop.id;
 else raise exception 'Operación inválida.';
 end if;
 return jsonb_build_object('ok',true);
end; $function$;
commit;
) then raise exception 'Completá la clínica si solicitás publicarla'; end if;
   if pe and (not mimo_v12_privado.vet_completo(est,array['servicios','especies','tamanos','modalidad']) or not mimo_v12_privado.vet_completo(clin,array['nombre','direccion','pais','provincia','localidad'])) then raise exception 'Completá la estética y su establecimiento si solicitás publicarla'; end if;
  end if;
  if coalesce(clin->>'lat','')<>'' or coalesce(clin->>'lng','')<>'' then
   if coalesce(clin->>'lat','') !~ '^-?[0-9]+(\.[0-9]+)?$' or coalesce(clin->>'lng','') !~ '^-?[0-9]+(\.[0-9]+)?$' then raise exception 'Coordenadas inválidas'; end if;
   if abs((clin->>'lat')::numeric)>90 or abs((clin->>'lng')::numeric)>180 then raise exception 'Coordenadas inválidas'; end if;
  end if;
  insert into mimo_v12_privado.vet_personal(perfil_id,datos) values(p,personal) on conflict on constraint vet_personal_pkey do update set datos=excluded.datos;
  update mimo_v12_privado.vet_alta a set profesional=prof,solicita=pp,estado=case when enviar then 'pendiente' else 'borrador' end,verificado_en=null,actualizado_en=now() where a.perfil_id=p;
  -- Solo la ficha gestionada por este flujo pasa a revisión. No borra reservas ni datos históricos.
  update public.perfiles_especiales f set estado='Borrador',autorizado=false,actualizado_en=now() where f.id=p;
  insert into mimo_v12_privado.vet_clinicas(perfil_id,datos,activa,solicita,estado) values(p,clin,tc,pc,case when enviar and pc then 'pendiente' else 'borrador' end) on conflict on constraint vet_clinicas_perfil_id_key do update set datos=excluded.datos,activa=excluded.activa,solicita=excluded.solicita,estado=excluded.estado returning id into cid;
  insert into mimo_v12_privado.vet_esteticas(clinica_id,datos,activa,solicita,estado) values(cid,est,te,pe,case when enviar and pe then 'pendiente' else 'borrador' end) on conflict on constraint vet_esteticas_clinica_id_key do update set datos=excluded.datos,activa=excluded.activa,solicita=excluded.solicita,estado=excluded.estado;
  return mimo_v12_privado.vet_datos(p)||jsonb_build_object('correo',correo);
 elsif accion='revisar' then
  destino:=datos->>'entidad';decision:=datos->>'decision';nota:=btrim(coalesce(datos->>'nota',''));
  if destino not in ('profesional','clinica','estetica') or decision not in ('aprobado','rechazado','suspendido') or char_length(nota) not between 1 and 1200 then raise exception 'Decisión inválida o sin motivo'; end if;
  if v.titular is null or not exists(select 1 from mimo_v12_privado.responsables r where r.perfil_id=p and r.usuario_id=v.titular) or v.titular=u then raise exception 'No se puede revisar esta ficha'; end if;
  if destino='profesional' then
   if decision='aprobado' and (v.estado<>'pendiente' or coalesce((datos->>'matricula_comprobada')::boolean,false) is not true) then raise exception 'Requiere matrícula comprobada y ficha pendiente'; end if;
   prof:=v.profesional;
   update mimo_v12_privado.vet_alta a set estado=decision,verificado_en=case when decision='aprobado' then now() else null end,actualizado_en=now() where a.perfil_id=p;
   if decision='aprobado' then
    update public.perfiles_especiales f set nombre=prof->>'nombre',pais=prof->>'pais',provincia=prof->>'provincia',ciudad=prof->>'localidad',zona=coalesce(prof->>'cobertura',''),especies=prof->>'especies',matricula=prof->>'matricula',autoridad=(prof->>'jurisdiccion')||' · '||(prof->>'entidad'),especialidad=coalesce(prof->>'especialidades',''),descripcion=coalesce(prof->>'descripcion',''),estado=case when v.solicita then 'Publicado local' else 'Borrador' end,autorizado=v.solicita,actualizado_en=now() where f.id=p;
   else update public.perfiles_especiales f set estado='Borrador',autorizado=false,actualizado_en=now() where f.id=p; end if;
  elsif destino='clinica' then
   update mimo_v12_privado.vet_clinicas c set estado=decision where c.perfil_id=p and (decision<>'aprobado' or (c.estado='pendiente' and c.activa and c.solicita and mimo_v12_privado.vet_aprobado(p)));
   if not found then raise exception 'Clínica no pendiente o profesional no aprobado'; end if;
  else
   update mimo_v12_privado.vet_esteticas e set estado=decision from mimo_v12_privado.vet_clinicas c where c.perfil_id=p and e.clinica_id=c.id and (decision<>'aprobado' or (e.estado='pendiente' and e.activa and e.solicita and c.activa and mimo_v12_privado.vet_aprobado(p)));
   if not found then raise exception 'Estética no pendiente o profesional no aprobado'; end if;
  end if;
  insert into mimo_v12_privado.vet_auditoria(perfil_id,actor,accion,nota) values(p,u,destino||':'||decision,nota);
  return jsonb_build_object('ok',true);
 end if;
 raise exception 'Operación inválida';
end $$;
-- Evita publicación por el editor institucional anterior mientras no exista aprobación.
create or replace function mimo_v12_privado.vet_proteger_publicacion()
returns trigger language plpgsql security definer set search_path='' as $$
begin
 if new.estado='Publicado local' and exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=new.id) and not exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=new.id and a.solicita and mimo_v12_privado.vet_aprobado(new.id) and new.tipo='veterinario' and new.autorizado and a.profesional->>'matricula'=new.matricula and a.profesional->>'nombre'=new.nombre and ((a.profesional->>'jurisdiccion')||' · '||(a.profesional->>'entidad'))=new.autoridad and a.profesional->>'pais'=new.pais and a.profesional->>'provincia'=new.provincia and a.profesional->>'localidad'=new.ciudad and a.profesional->>'especies'=new.especies and coalesce(a.profesional->>'cobertura','')=new.zona and coalesce(a.profesional->>'especialidades','')=new.especialidad and coalesce(a.profesional->>'descripcion','')=new.descripcion) then raise exception 'La ficha veterinaria requiere revisión y consentimiento'; end if;
 return new;
end $$;
create trigger vet_proteger_publicacion before update on public.perfiles_especiales for each row execute function mimo_v12_privado.vet_proteger_publicacion();
-- Si se retira un responsable, retirar la ficha del directorio sin borrar sus datos.
create or replace function mimo_v12_privado.vet_retira_responsable()
returns trigger language plpgsql security definer set search_path='' as $
begin
 if exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=old.perfil_id and a.titular=old.usuario_id) then
  update mimo_v12_privado.vet_alta a set estado='suspendido',verificado_en=null,actualizado_en=now() where a.perfil_id=old.perfil_id;
  update public.perfiles_especiales f set estado='Borrador',autorizado=false where f.id=old.perfil_id and f.estado<>'Archivado';
  insert into mimo_v12_privado.vet_auditoria(perfil_id,actor,accion) select old.perfil_id,coalesce(auth.uid(),old.usuario_id),'retirar_responsable';
 end if;
 return old;
end $;
create trigger vet_retira_responsable after delete on mimo_v12_privado.responsables for each row execute function mimo_v12_privado.vet_retira_responsable();
revoke all on function mimo_v12_privado.vet_retira_responsable() from public,anon,authenticated;
create or replace function public.mimo_vet_v1(accion text,datos jsonb default '{}'::jsonb)
returns jsonb language sql set search_path='' as $$ select mimo_v12_privado.vet_operar(accion,datos) $$;
revoke all on function mimo_v12_privado.vet_confirmado(),mimo_v12_privado.vet_admin(),mimo_v12_privado.vet_titular(uuid),mimo_v12_privado.vet_aprobado(uuid),mimo_v12_privado.vet_campos(jsonb,text[]),mimo_v12_privado.vet_completo(jsonb,text[]),mimo_v12_privado.vet_datos(uuid),mimo_v12_privado.vet_operar(text,jsonb),mimo_v12_privado.vet_proteger_publicacion() from public,anon,authenticated;
revoke all on function public.mimo_vet_v1(text,jsonb) from public,anon;
grant execute on function mimo_v12_privado.vet_operar(text,jsonb),public.mimo_vet_v1(text,jsonb) to authenticated;
-- Conserva la API institucional y excluye el circuito veterinario de las operaciones antiguas.
CREATE OR REPLACE FUNCTION mimo_v12_privado.operar(accion text, datos jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
 u uuid := auth.uid();
 correo_actual text;
 admin boolean;
 perfil uuid;
 v_correo text;
 token text;
 inv mimo_v12_privado.invitaciones%rowtype;
 prop mimo_v12_privado.propuestas%rowtype;
 salida jsonb;
begin
 select lower(a.email) into correo_actual from auth.users a
 where a.id=u and a.email_confirmed_at is not null and a.deleted_at is null and a.is_anonymous is not true;
 if u is null or correo_actual is null then raise exception 'Necesitás una cuenta con correo confirmado.'; end if;
 select exists(select 1 from public.permisos p where p.usuario_id=u and p.rol in ('administrador','superadministrador')) into admin;
 if accion in ('crear','listar_admin','revocar','quitar','revisar','crear_ficha') and not admin then raise exception 'Acceso administrativo requerido.'; end if;
 if accion='crear_ficha' then
   insert into public.perfiles_especiales(tipo,nombre,pais,provincia,ciudad,organizacion)
   values(datos->>'tipo',trim(datos->>'nombre'),upper(trim(datos->>'pais')),trim(datos->>'provincia'),trim(datos->>'ciudad'),case when datos->>'tipo'='rescatista' then datos->>'organizacion' else '' end)
   returning id into perfil;
   insert into public.perfiles_especiales_privados(id,contacto,notas) values(perfil,'','');
   return jsonb_build_object('perfil_id',perfil);
 elsif accion='crear' then
   perfil := (datos->>'perfil_id')::uuid; v_correo := lower(trim(datos->>'correo')); token := datos->>'token';
   if v_correo is null or char_length(v_correo)>254 or v_correo !~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+ or token is null or token !~ '^[0-9a-f]{64} then raise exception 'Correo o invitación inválidos.'; end if;
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found then raise exception 'Ficha inexistente o archivada.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Usá el alta veterinaria'; end if;
   update mimo_v12_privado.invitaciones i set revocado_en=now() where i.perfil_id=perfil and i.correo=v_correo and i.usado_en is null and i.revocado_en is null;
   insert into mimo_v12_privado.invitaciones(perfil_id,correo,huella,creado_por) values(perfil,v_correo,sha256(convert_to(token,'UTF8')),u) returning * into inv;
   return jsonb_build_object('id',inv.id,'vence_en',inv.vence_en);
 elsif accion='aceptar' then
   token := datos->>'token';
   if token is null or token !~ '^[0-9a-f]{64} then raise exception 'Invitación inválida.'; end if;
   -- Bloqueo en el mismo orden que crear: primero ficha, luego invitación.
   select i.perfil_id into perfil from mimo_v12_privado.invitaciones i where i.huella=sha256(convert_to(token,'UTF8')) and i.finalidad='responsable';
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found then raise exception 'Invitación inválida, vencida o revocada.'; end if;
   update mimo_v12_privado.invitaciones i set usado_en=now(),usado_por=u
    where i.huella=sha256(convert_to(token,'UTF8')) and i.finalidad='responsable' and i.correo=correo_actual and i.usado_en is null and i.revocado_en is null and i.vence_en>now() returning * into inv;
   if not found then raise exception 'Invitación inválida, vencida, usada, revocada o destinada a otro correo.'; end if;
   insert into mimo_v12_privado.responsables(perfil_id,usuario_id) values(inv.perfil_id,u) on conflict do nothing;
   return jsonb_build_object('perfil_id',inv.perfil_id);
 elsif accion='mis_perfiles' then
   select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'nombre',p.nombre,'tipo',p.tipo,'estado',p.estado,'zona',p.zona,'especies',p.especies,'descripcion',p.descripcion) order by p.nombre),'[]'::jsonb) into salida
   from public.perfiles_especiales p join mimo_v12_privado.responsables r on r.perfil_id=p.id where r.usuario_id=u and p.estado<>'Archivado';
   return salida;
 elsif accion='proponer' then
   perfil := (datos->>'perfil_id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found or not exists(select 1 from mimo_v12_privado.responsables r where r.perfil_id=perfil and r.usuario_id=u) then raise exception 'No administrás esta ficha.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Editá la ficha desde el alta veterinaria'; end if;
   insert into mimo_v12_privado.propuestas(perfil_id,autor_id,zona,especies,descripcion) values(perfil,u,coalesce(datos->>'zona',''),coalesce(datos->>'especies',''),coalesce(datos->>'descripcion',''));
   return jsonb_build_object('ok',true);
 elsif accion='listar_admin' then
   return jsonb_build_object(
    'fichas',(select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'nombre',p.nombre,'tipo',p.tipo,'estado',p.estado) order by p.nombre),'[]'::jsonb) from public.perfiles_especiales p),
    'invitaciones',(select coalesce(jsonb_agg(jsonb_build_object('id',i.id,'perfil_id',i.perfil_id,'nombre',p.nombre,'correo',i.correo,'vence_en',i.vence_en,'estado',case when i.usado_en is not null then 'Usada' when i.revocado_en is not null then 'Revocada' when i.vence_en<=now() then 'Vencida' else 'Pendiente' end) order by i.creado_en desc),'[]'::jsonb) from mimo_v12_privado.invitaciones i join public.perfiles_especiales p on p.id=i.perfil_id where i.finalidad='responsable'),
    'responsables',(select coalesce(jsonb_agg(jsonb_build_object('perfil_id',r.perfil_id,'usuario_id',r.usuario_id,'nombre',p.nombre,'correo',a.email)),'[]'::jsonb) from mimo_v12_privado.responsables r join public.perfiles_especiales p on p.id=r.perfil_id join auth.users a on a.id=r.usuario_id),
    'propuestas',(select coalesce(jsonb_agg(jsonb_build_object('id',s.id,'nombre',p.nombre,'zona',s.zona,'especies',s.especies,'descripcion',s.descripcion,'estado',s.estado) order by s.creado_en desc),'[]'::jsonb) from mimo_v12_privado.propuestas s join public.perfiles_especiales p on p.id=s.perfil_id where s.estado='Pendiente'));
 elsif accion='revocar' then
   update mimo_v12_privado.invitaciones set revocado_en=now() where id=(datos->>'id')::uuid and finalidad='responsable' and usado_en is null and revocado_en is null;
   if not found then raise exception 'La invitación ya no está pendiente.'; end if;
 elsif accion='quitar' then
   perfil := (datos->>'perfil_id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil for update;
   delete from mimo_v12_privado.responsables r where r.perfil_id=perfil and r.usuario_id=(datos->>'usuario_id')::uuid;
   update mimo_v12_privado.invitaciones i set revocado_en=now() where i.perfil_id=perfil and i.usado_en is null and i.revocado_en is null and i.correo=(select lower(a.email) from auth.users a where a.id=(datos->>'usuario_id')::uuid);
   update mimo_v12_privado.propuestas s set estado='Rechazada',revisado_en=now() where s.perfil_id=perfil and s.autor_id=(datos->>'usuario_id')::uuid and s.estado='Pendiente';
 elsif accion='revisar' then
   select s.perfil_id into perfil from mimo_v12_privado.propuestas s where s.id=(datos->>'id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil for update;
   select * into prop from mimo_v12_privado.propuestas s where s.id=(datos->>'id')::uuid and s.estado='Pendiente' for update;
   if not found then raise exception 'Propuesta ya revisada o inexistente.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Revisá la ficha desde el alta veterinaria'; end if;
   if datos->>'decision'='Aprobada' then
     update public.perfiles_especiales p set zona=prop.zona,especies=prop.especies,descripcion=prop.descripcion,actualizado_en=now() where p.id=prop.perfil_id and p.estado<>'Archivado';
     if not found then raise exception 'La ficha está archivada.'; end if;
   elsif datos->>'decision' is distinct from 'Rechazada' then raise exception 'Decisión inválida.'; end if;
   update mimo_v12_privado.propuestas set estado=datos->>'decision',revisado_en=now() where id=prop.id;
 else raise exception 'Operación inválida.';
 end if;
 return jsonb_build_object('ok',true);
end; $function$;
commit;
 or prof->>'pais' !~ '^[A-Z]{2} or char_length(prof->>'nombre')>100 or char_length(prof->>'matricula')>80 or char_length((prof->>'jurisdiccion')||' · '||(prof->>'entidad'))>180 or char_length(prof->>'provincia')>100 or char_length(prof->>'localidad')>100 or char_length(coalesce(prof->>'cobertura',''))>300 or char_length(prof->>'especies')>300 or char_length(coalesce(prof->>'especialidades',''))>300 then raise exception 'Revisá la extensión de los campos profesionales'; end if;
   if pc and not mimo_v12_privado.vet_completo(clin,array['nombre','direccion','pais','provincia','localidad','servicios']) then raise exception 'Completá la clínica si solicitás publicarla'; end if;
   if pe and (not mimo_v12_privado.vet_completo(est,array['servicios','especies','tamanos','modalidad']) or not mimo_v12_privado.vet_completo(clin,array['nombre','direccion','pais','provincia','localidad'])) then raise exception 'Completá la estética y su establecimiento si solicitás publicarla'; end if;
  end if;
  if coalesce(clin->>'lat','')<>'' or coalesce(clin->>'lng','')<>'' then
   if coalesce(clin->>'lat','') !~ '^-?[0-9]+(\.[0-9]+)?$' or coalesce(clin->>'lng','') !~ '^-?[0-9]+(\.[0-9]+)?$' then raise exception 'Coordenadas inválidas'; end if;
   if abs((clin->>'lat')::numeric)>90 or abs((clin->>'lng')::numeric)>180 then raise exception 'Coordenadas inválidas'; end if;
  end if;
  insert into mimo_v12_privado.vet_personal(perfil_id,datos) values(p,personal) on conflict on constraint vet_personal_pkey do update set datos=excluded.datos;
  update mimo_v12_privado.vet_alta a set profesional=prof,solicita=pp,estado=case when enviar then 'pendiente' else 'borrador' end,verificado_en=null,actualizado_en=now() where a.perfil_id=p;
  -- Solo la ficha gestionada por este flujo pasa a revisión. No borra reservas ni datos históricos.
  update public.perfiles_especiales f set estado='Borrador',autorizado=false,actualizado_en=now() where f.id=p;
  insert into mimo_v12_privado.vet_clinicas(perfil_id,datos,activa,solicita,estado) values(p,clin,tc,pc,case when enviar and pc then 'pendiente' else 'borrador' end) on conflict on constraint vet_clinicas_perfil_id_key do update set datos=excluded.datos,activa=excluded.activa,solicita=excluded.solicita,estado=excluded.estado returning id into cid;
  insert into mimo_v12_privado.vet_esteticas(clinica_id,datos,activa,solicita,estado) values(cid,est,te,pe,case when enviar and pe then 'pendiente' else 'borrador' end) on conflict on constraint vet_esteticas_clinica_id_key do update set datos=excluded.datos,activa=excluded.activa,solicita=excluded.solicita,estado=excluded.estado;
  return mimo_v12_privado.vet_datos(p)||jsonb_build_object('correo',correo);
 elsif accion='revisar' then
  destino:=datos->>'entidad';decision:=datos->>'decision';nota:=btrim(coalesce(datos->>'nota',''));
  if destino not in ('profesional','clinica','estetica') or decision not in ('aprobado','rechazado','suspendido') or char_length(nota) not between 1 and 1200 then raise exception 'Decisión inválida o sin motivo'; end if;
  if v.titular is null or not exists(select 1 from mimo_v12_privado.responsables r where r.perfil_id=p and r.usuario_id=v.titular) or v.titular=u then raise exception 'No se puede revisar esta ficha'; end if;
  if destino='profesional' then
   if decision='aprobado' and (v.estado<>'pendiente' or coalesce((datos->>'matricula_comprobada')::boolean,false) is not true) then raise exception 'Requiere matrícula comprobada y ficha pendiente'; end if;
   prof:=v.profesional;
   update mimo_v12_privado.vet_alta a set estado=decision,verificado_en=case when decision='aprobado' then now() else null end,actualizado_en=now() where a.perfil_id=p;
   if decision='aprobado' then
    update public.perfiles_especiales f set nombre=prof->>'nombre',pais=prof->>'pais',provincia=prof->>'provincia',ciudad=prof->>'localidad',zona=coalesce(prof->>'cobertura',''),especies=prof->>'especies',matricula=prof->>'matricula',autoridad=(prof->>'jurisdiccion')||' · '||(prof->>'entidad'),especialidad=coalesce(prof->>'especialidades',''),descripcion=coalesce(prof->>'descripcion',''),estado=case when v.solicita then 'Publicado local' else 'Borrador' end,autorizado=v.solicita,actualizado_en=now() where f.id=p;
   else update public.perfiles_especiales f set estado='Borrador',autorizado=false,actualizado_en=now() where f.id=p; end if;
  elsif destino='clinica' then
   update mimo_v12_privado.vet_clinicas c set estado=decision where c.perfil_id=p and (decision<>'aprobado' or (c.estado='pendiente' and c.activa and c.solicita and mimo_v12_privado.vet_aprobado(p)));
   if not found then raise exception 'Clínica no pendiente o profesional no aprobado'; end if;
  else
   update mimo_v12_privado.vet_esteticas e set estado=decision from mimo_v12_privado.vet_clinicas c where c.perfil_id=p and e.clinica_id=c.id and (decision<>'aprobado' or (e.estado='pendiente' and e.activa and e.solicita and c.activa and mimo_v12_privado.vet_aprobado(p)));
   if not found then raise exception 'Estética no pendiente o profesional no aprobado'; end if;
  end if;
  insert into mimo_v12_privado.vet_auditoria(perfil_id,actor,accion,nota) values(p,u,destino||':'||decision,nota);
  return jsonb_build_object('ok',true);
 end if;
 raise exception 'Operación inválida';
end $$;
-- Evita publicación por el editor institucional anterior mientras no exista aprobación.
create or replace function mimo_v12_privado.vet_proteger_publicacion()
returns trigger language plpgsql security definer set search_path='' as $$
begin
 if new.estado='Publicado local' and exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=new.id) and not exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=new.id and a.solicita and mimo_v12_privado.vet_aprobado(new.id) and new.tipo='veterinario' and new.autorizado and a.profesional->>'matricula'=new.matricula and a.profesional->>'nombre'=new.nombre and ((a.profesional->>'jurisdiccion')||' · '||(a.profesional->>'entidad'))=new.autoridad and a.profesional->>'pais'=new.pais and a.profesional->>'provincia'=new.provincia and a.profesional->>'localidad'=new.ciudad and a.profesional->>'especies'=new.especies and coalesce(a.profesional->>'cobertura','')=new.zona and coalesce(a.profesional->>'especialidades','')=new.especialidad and coalesce(a.profesional->>'descripcion','')=new.descripcion) then raise exception 'La ficha veterinaria requiere revisión y consentimiento'; end if;
 return new;
end $$;
create trigger vet_proteger_publicacion before update on public.perfiles_especiales for each row execute function mimo_v12_privado.vet_proteger_publicacion();
-- Si se retira un responsable, retirar la ficha del directorio sin borrar sus datos.
create or replace function mimo_v12_privado.vet_retira_responsable()
returns trigger language plpgsql security definer set search_path='' as $
begin
 if exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=old.perfil_id and a.titular=old.usuario_id) then
  update mimo_v12_privado.vet_alta a set estado='suspendido',verificado_en=null,actualizado_en=now() where a.perfil_id=old.perfil_id;
  update public.perfiles_especiales f set estado='Borrador',autorizado=false where f.id=old.perfil_id and f.estado<>'Archivado';
  insert into mimo_v12_privado.vet_auditoria(perfil_id,actor,accion) select old.perfil_id,coalesce(auth.uid(),old.usuario_id),'retirar_responsable';
 end if;
 return old;
end $;
create trigger vet_retira_responsable after delete on mimo_v12_privado.responsables for each row execute function mimo_v12_privado.vet_retira_responsable();
revoke all on function mimo_v12_privado.vet_retira_responsable() from public,anon,authenticated;
create or replace function public.mimo_vet_v1(accion text,datos jsonb default '{}'::jsonb)
returns jsonb language sql set search_path='' as $$ select mimo_v12_privado.vet_operar(accion,datos) $$;
revoke all on function mimo_v12_privado.vet_confirmado(),mimo_v12_privado.vet_admin(),mimo_v12_privado.vet_titular(uuid),mimo_v12_privado.vet_aprobado(uuid),mimo_v12_privado.vet_campos(jsonb,text[]),mimo_v12_privado.vet_completo(jsonb,text[]),mimo_v12_privado.vet_datos(uuid),mimo_v12_privado.vet_operar(text,jsonb),mimo_v12_privado.vet_proteger_publicacion() from public,anon,authenticated;
revoke all on function public.mimo_vet_v1(text,jsonb) from public,anon;
grant execute on function mimo_v12_privado.vet_operar(text,jsonb),public.mimo_vet_v1(text,jsonb) to authenticated;
-- Conserva la API institucional y excluye el circuito veterinario de las operaciones antiguas.
CREATE OR REPLACE FUNCTION mimo_v12_privado.operar(accion text, datos jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
 u uuid := auth.uid();
 correo_actual text;
 admin boolean;
 perfil uuid;
 v_correo text;
 token text;
 inv mimo_v12_privado.invitaciones%rowtype;
 prop mimo_v12_privado.propuestas%rowtype;
 salida jsonb;
begin
 select lower(a.email) into correo_actual from auth.users a
 where a.id=u and a.email_confirmed_at is not null and a.deleted_at is null and a.is_anonymous is not true;
 if u is null or correo_actual is null then raise exception 'Necesitás una cuenta con correo confirmado.'; end if;
 select exists(select 1 from public.permisos p where p.usuario_id=u and p.rol in ('administrador','superadministrador')) into admin;
 if accion in ('crear','listar_admin','revocar','quitar','revisar','crear_ficha') and not admin then raise exception 'Acceso administrativo requerido.'; end if;
 if accion='crear_ficha' then
   insert into public.perfiles_especiales(tipo,nombre,pais,provincia,ciudad,organizacion)
   values(datos->>'tipo',trim(datos->>'nombre'),upper(trim(datos->>'pais')),trim(datos->>'provincia'),trim(datos->>'ciudad'),case when datos->>'tipo'='rescatista' then datos->>'organizacion' else '' end)
   returning id into perfil;
   insert into public.perfiles_especiales_privados(id,contacto,notas) values(perfil,'','');
   return jsonb_build_object('perfil_id',perfil);
 elsif accion='crear' then
   perfil := (datos->>'perfil_id')::uuid; v_correo := lower(trim(datos->>'correo')); token := datos->>'token';
   if v_correo is null or char_length(v_correo)>254 or v_correo !~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+ or token is null or token !~ '^[0-9a-f]{64} then raise exception 'Correo o invitación inválidos.'; end if;
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found then raise exception 'Ficha inexistente o archivada.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Usá el alta veterinaria'; end if;
   update mimo_v12_privado.invitaciones i set revocado_en=now() where i.perfil_id=perfil and i.correo=v_correo and i.usado_en is null and i.revocado_en is null;
   insert into mimo_v12_privado.invitaciones(perfil_id,correo,huella,creado_por) values(perfil,v_correo,sha256(convert_to(token,'UTF8')),u) returning * into inv;
   return jsonb_build_object('id',inv.id,'vence_en',inv.vence_en);
 elsif accion='aceptar' then
   token := datos->>'token';
   if token is null or token !~ '^[0-9a-f]{64} then raise exception 'Invitación inválida.'; end if;
   -- Bloqueo en el mismo orden que crear: primero ficha, luego invitación.
   select i.perfil_id into perfil from mimo_v12_privado.invitaciones i where i.huella=sha256(convert_to(token,'UTF8')) and i.finalidad='responsable';
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found then raise exception 'Invitación inválida, vencida o revocada.'; end if;
   update mimo_v12_privado.invitaciones i set usado_en=now(),usado_por=u
    where i.huella=sha256(convert_to(token,'UTF8')) and i.finalidad='responsable' and i.correo=correo_actual and i.usado_en is null and i.revocado_en is null and i.vence_en>now() returning * into inv;
   if not found then raise exception 'Invitación inválida, vencida, usada, revocada o destinada a otro correo.'; end if;
   insert into mimo_v12_privado.responsables(perfil_id,usuario_id) values(inv.perfil_id,u) on conflict do nothing;
   return jsonb_build_object('perfil_id',inv.perfil_id);
 elsif accion='mis_perfiles' then
   select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'nombre',p.nombre,'tipo',p.tipo,'estado',p.estado,'zona',p.zona,'especies',p.especies,'descripcion',p.descripcion) order by p.nombre),'[]'::jsonb) into salida
   from public.perfiles_especiales p join mimo_v12_privado.responsables r on r.perfil_id=p.id where r.usuario_id=u and p.estado<>'Archivado';
   return salida;
 elsif accion='proponer' then
   perfil := (datos->>'perfil_id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found or not exists(select 1 from mimo_v12_privado.responsables r where r.perfil_id=perfil and r.usuario_id=u) then raise exception 'No administrás esta ficha.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Editá la ficha desde el alta veterinaria'; end if;
   insert into mimo_v12_privado.propuestas(perfil_id,autor_id,zona,especies,descripcion) values(perfil,u,coalesce(datos->>'zona',''),coalesce(datos->>'especies',''),coalesce(datos->>'descripcion',''));
   return jsonb_build_object('ok',true);
 elsif accion='listar_admin' then
   return jsonb_build_object(
    'fichas',(select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'nombre',p.nombre,'tipo',p.tipo,'estado',p.estado) order by p.nombre),'[]'::jsonb) from public.perfiles_especiales p),
    'invitaciones',(select coalesce(jsonb_agg(jsonb_build_object('id',i.id,'perfil_id',i.perfil_id,'nombre',p.nombre,'correo',i.correo,'vence_en',i.vence_en,'estado',case when i.usado_en is not null then 'Usada' when i.revocado_en is not null then 'Revocada' when i.vence_en<=now() then 'Vencida' else 'Pendiente' end) order by i.creado_en desc),'[]'::jsonb) from mimo_v12_privado.invitaciones i join public.perfiles_especiales p on p.id=i.perfil_id where i.finalidad='responsable'),
    'responsables',(select coalesce(jsonb_agg(jsonb_build_object('perfil_id',r.perfil_id,'usuario_id',r.usuario_id,'nombre',p.nombre,'correo',a.email)),'[]'::jsonb) from mimo_v12_privado.responsables r join public.perfiles_especiales p on p.id=r.perfil_id join auth.users a on a.id=r.usuario_id),
    'propuestas',(select coalesce(jsonb_agg(jsonb_build_object('id',s.id,'nombre',p.nombre,'zona',s.zona,'especies',s.especies,'descripcion',s.descripcion,'estado',s.estado) order by s.creado_en desc),'[]'::jsonb) from mimo_v12_privado.propuestas s join public.perfiles_especiales p on p.id=s.perfil_id where s.estado='Pendiente'));
 elsif accion='revocar' then
   update mimo_v12_privado.invitaciones set revocado_en=now() where id=(datos->>'id')::uuid and finalidad='responsable' and usado_en is null and revocado_en is null;
   if not found then raise exception 'La invitación ya no está pendiente.'; end if;
 elsif accion='quitar' then
   perfil := (datos->>'perfil_id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil for update;
   delete from mimo_v12_privado.responsables r where r.perfil_id=perfil and r.usuario_id=(datos->>'usuario_id')::uuid;
   update mimo_v12_privado.invitaciones i set revocado_en=now() where i.perfil_id=perfil and i.usado_en is null and i.revocado_en is null and i.correo=(select lower(a.email) from auth.users a where a.id=(datos->>'usuario_id')::uuid);
   update mimo_v12_privado.propuestas s set estado='Rechazada',revisado_en=now() where s.perfil_id=perfil and s.autor_id=(datos->>'usuario_id')::uuid and s.estado='Pendiente';
 elsif accion='revisar' then
   select s.perfil_id into perfil from mimo_v12_privado.propuestas s where s.id=(datos->>'id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil for update;
   select * into prop from mimo_v12_privado.propuestas s where s.id=(datos->>'id')::uuid and s.estado='Pendiente' for update;
   if not found then raise exception 'Propuesta ya revisada o inexistente.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Revisá la ficha desde el alta veterinaria'; end if;
   if datos->>'decision'='Aprobada' then
     update public.perfiles_especiales p set zona=prop.zona,especies=prop.especies,descripcion=prop.descripcion,actualizado_en=now() where p.id=prop.perfil_id and p.estado<>'Archivado';
     if not found then raise exception 'La ficha está archivada.'; end if;
   elsif datos->>'decision' is distinct from 'Rechazada' then raise exception 'Decisión inválida.'; end if;
   update mimo_v12_privado.propuestas set estado=datos->>'decision',revisado_en=now() where id=prop.id;
 else raise exception 'Operación inválida.';
 end if;
 return jsonb_build_object('ok',true);
end; $function$;
commit;
 or char_length(prof->>'nombre')>100 or char_length(prof->>'matricula')>80 or char_length((prof->>'jurisdiccion')||' · '||(prof->>'entidad'))>180 or char_length(prof->>'provincia')>100 or char_length(prof->>'localidad')>100 or char_length(coalesce(prof->>'cobertura',''))>300 or char_length(prof->>'especies')>300 or char_length(coalesce(prof->>'especialidades',''))>300 then raise exception 'Revisá la extensión de los campos profesionales'; end if;
   if pc and not mimo_v12_privado.vet_completo(clin,array['nombre','direccion','pais','provincia','localidad','servicios']) then raise exception 'Completá la clínica si solicitás publicarla'; end if;
   if pe and (not mimo_v12_privado.vet_completo(est,array['servicios','especies','tamanos','modalidad']) or not mimo_v12_privado.vet_completo(clin,array['nombre','direccion','pais','provincia','localidad'])) then raise exception 'Completá la estética y su establecimiento si solicitás publicarla'; end if;
  end if;
  if coalesce(clin->>'lat','')<>'' or coalesce(clin->>'lng','')<>'' then
   if coalesce(clin->>'lat','') !~ '^-?[0-9]+(\.[0-9]+)?$' or coalesce(clin->>'lng','') !~ '^-?[0-9]+(\.[0-9]+)?$' then raise exception 'Coordenadas inválidas'; end if;
   if abs((clin->>'lat')::numeric)>90 or abs((clin->>'lng')::numeric)>180 then raise exception 'Coordenadas inválidas'; end if;
  end if;
  insert into mimo_v12_privado.vet_personal(perfil_id,datos) values(p,personal) on conflict on constraint vet_personal_pkey do update set datos=excluded.datos;
  update mimo_v12_privado.vet_alta a set profesional=prof,solicita=pp,estado=case when enviar then 'pendiente' else 'borrador' end,verificado_en=null,actualizado_en=now() where a.perfil_id=p;
  -- Solo la ficha gestionada por este flujo pasa a revisión. No borra reservas ni datos históricos.
  update public.perfiles_especiales f set estado='Borrador',autorizado=false,actualizado_en=now() where f.id=p;
  insert into mimo_v12_privado.vet_clinicas(perfil_id,datos,activa,solicita,estado) values(p,clin,tc,pc,case when enviar and pc then 'pendiente' else 'borrador' end) on conflict on constraint vet_clinicas_perfil_id_key do update set datos=excluded.datos,activa=excluded.activa,solicita=excluded.solicita,estado=excluded.estado returning id into cid;
  insert into mimo_v12_privado.vet_esteticas(clinica_id,datos,activa,solicita,estado) values(cid,est,te,pe,case when enviar and pe then 'pendiente' else 'borrador' end) on conflict on constraint vet_esteticas_clinica_id_key do update set datos=excluded.datos,activa=excluded.activa,solicita=excluded.solicita,estado=excluded.estado;
  return mimo_v12_privado.vet_datos(p)||jsonb_build_object('correo',correo);
 elsif accion='revisar' then
  destino:=datos->>'entidad';decision:=datos->>'decision';nota:=btrim(coalesce(datos->>'nota',''));
  if destino not in ('profesional','clinica','estetica') or decision not in ('aprobado','rechazado','suspendido') or char_length(nota) not between 1 and 1200 then raise exception 'Decisión inválida o sin motivo'; end if;
  if v.titular is null or not exists(select 1 from mimo_v12_privado.responsables r where r.perfil_id=p and r.usuario_id=v.titular) or v.titular=u then raise exception 'No se puede revisar esta ficha'; end if;
  if destino='profesional' then
   if decision='aprobado' and (v.estado<>'pendiente' or coalesce((datos->>'matricula_comprobada')::boolean,false) is not true) then raise exception 'Requiere matrícula comprobada y ficha pendiente'; end if;
   prof:=v.profesional;
   update mimo_v12_privado.vet_alta a set estado=decision,verificado_en=case when decision='aprobado' then now() else null end,actualizado_en=now() where a.perfil_id=p;
   if decision='aprobado' then
    update public.perfiles_especiales f set nombre=prof->>'nombre',pais=prof->>'pais',provincia=prof->>'provincia',ciudad=prof->>'localidad',zona=coalesce(prof->>'cobertura',''),especies=prof->>'especies',matricula=prof->>'matricula',autoridad=(prof->>'jurisdiccion')||' · '||(prof->>'entidad'),especialidad=coalesce(prof->>'especialidades',''),descripcion=coalesce(prof->>'descripcion',''),estado=case when v.solicita then 'Publicado local' else 'Borrador' end,autorizado=v.solicita,actualizado_en=now() where f.id=p;
   else update public.perfiles_especiales f set estado='Borrador',autorizado=false,actualizado_en=now() where f.id=p; end if;
  elsif destino='clinica' then
   update mimo_v12_privado.vet_clinicas c set estado=decision where c.perfil_id=p and (decision<>'aprobado' or (c.estado='pendiente' and c.activa and c.solicita and mimo_v12_privado.vet_aprobado(p)));
   if not found then raise exception 'Clínica no pendiente o profesional no aprobado'; end if;
  else
   update mimo_v12_privado.vet_esteticas e set estado=decision from mimo_v12_privado.vet_clinicas c where c.perfil_id=p and e.clinica_id=c.id and (decision<>'aprobado' or (e.estado='pendiente' and e.activa and e.solicita and c.activa and mimo_v12_privado.vet_aprobado(p)));
   if not found then raise exception 'Estética no pendiente o profesional no aprobado'; end if;
  end if;
  insert into mimo_v12_privado.vet_auditoria(perfil_id,actor,accion,nota) values(p,u,destino||':'||decision,nota);
  return jsonb_build_object('ok',true);
 end if;
 raise exception 'Operación inválida';
end $$;
-- Evita publicación por el editor institucional anterior mientras no exista aprobación.
create or replace function mimo_v12_privado.vet_proteger_publicacion()
returns trigger language plpgsql security definer set search_path='' as $$
begin
 if new.estado='Publicado local' and exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=new.id) and not exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=new.id and a.solicita and mimo_v12_privado.vet_aprobado(new.id) and new.tipo='veterinario' and new.autorizado and a.profesional->>'matricula'=new.matricula and a.profesional->>'nombre'=new.nombre and ((a.profesional->>'jurisdiccion')||' · '||(a.profesional->>'entidad'))=new.autoridad and a.profesional->>'pais'=new.pais and a.profesional->>'provincia'=new.provincia and a.profesional->>'localidad'=new.ciudad and a.profesional->>'especies'=new.especies and coalesce(a.profesional->>'cobertura','')=new.zona and coalesce(a.profesional->>'especialidades','')=new.especialidad and coalesce(a.profesional->>'descripcion','')=new.descripcion) then raise exception 'La ficha veterinaria requiere revisión y consentimiento'; end if;
 return new;
end $$;
create trigger vet_proteger_publicacion before update on public.perfiles_especiales for each row execute function mimo_v12_privado.vet_proteger_publicacion();
-- Si se retira un responsable, retirar la ficha del directorio sin borrar sus datos.
create or replace function mimo_v12_privado.vet_retira_responsable()
returns trigger language plpgsql security definer set search_path='' as $
begin
 if exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=old.perfil_id and a.titular=old.usuario_id) then
  update mimo_v12_privado.vet_alta a set estado='suspendido',verificado_en=null,actualizado_en=now() where a.perfil_id=old.perfil_id;
  update public.perfiles_especiales f set estado='Borrador',autorizado=false where f.id=old.perfil_id and f.estado<>'Archivado';
  insert into mimo_v12_privado.vet_auditoria(perfil_id,actor,accion) select old.perfil_id,coalesce(auth.uid(),old.usuario_id),'retirar_responsable';
 end if;
 return old;
end $;
create trigger vet_retira_responsable after delete on mimo_v12_privado.responsables for each row execute function mimo_v12_privado.vet_retira_responsable();
revoke all on function mimo_v12_privado.vet_retira_responsable() from public,anon,authenticated;
create or replace function public.mimo_vet_v1(accion text,datos jsonb default '{}'::jsonb)
returns jsonb language sql set search_path='' as $$ select mimo_v12_privado.vet_operar(accion,datos) $$;
revoke all on function mimo_v12_privado.vet_confirmado(),mimo_v12_privado.vet_admin(),mimo_v12_privado.vet_titular(uuid),mimo_v12_privado.vet_aprobado(uuid),mimo_v12_privado.vet_campos(jsonb,text[]),mimo_v12_privado.vet_completo(jsonb,text[]),mimo_v12_privado.vet_datos(uuid),mimo_v12_privado.vet_operar(text,jsonb),mimo_v12_privado.vet_proteger_publicacion() from public,anon,authenticated;
revoke all on function public.mimo_vet_v1(text,jsonb) from public,anon;
grant execute on function mimo_v12_privado.vet_operar(text,jsonb),public.mimo_vet_v1(text,jsonb) to authenticated;
-- Conserva la API institucional y excluye el circuito veterinario de las operaciones antiguas.
CREATE OR REPLACE FUNCTION mimo_v12_privado.operar(accion text, datos jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
 u uuid := auth.uid();
 correo_actual text;
 admin boolean;
 perfil uuid;
 v_correo text;
 token text;
 inv mimo_v12_privado.invitaciones%rowtype;
 prop mimo_v12_privado.propuestas%rowtype;
 salida jsonb;
begin
 select lower(a.email) into correo_actual from auth.users a
 where a.id=u and a.email_confirmed_at is not null and a.deleted_at is null and a.is_anonymous is not true;
 if u is null or correo_actual is null then raise exception 'Necesitás una cuenta con correo confirmado.'; end if;
 select exists(select 1 from public.permisos p where p.usuario_id=u and p.rol in ('administrador','superadministrador')) into admin;
 if accion in ('crear','listar_admin','revocar','quitar','revisar','crear_ficha') and not admin then raise exception 'Acceso administrativo requerido.'; end if;
 if accion='crear_ficha' then
   insert into public.perfiles_especiales(tipo,nombre,pais,provincia,ciudad,organizacion)
   values(datos->>'tipo',trim(datos->>'nombre'),upper(trim(datos->>'pais')),trim(datos->>'provincia'),trim(datos->>'ciudad'),case when datos->>'tipo'='rescatista' then datos->>'organizacion' else '' end)
   returning id into perfil;
   insert into public.perfiles_especiales_privados(id,contacto,notas) values(perfil,'','');
   return jsonb_build_object('perfil_id',perfil);
 elsif accion='crear' then
   perfil := (datos->>'perfil_id')::uuid; v_correo := lower(trim(datos->>'correo')); token := datos->>'token';
   if v_correo is null or char_length(v_correo)>254 or v_correo !~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+ or token is null or token !~ '^[0-9a-f]{64} then raise exception 'Correo o invitación inválidos.'; end if;
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found then raise exception 'Ficha inexistente o archivada.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Usá el alta veterinaria'; end if;
   update mimo_v12_privado.invitaciones i set revocado_en=now() where i.perfil_id=perfil and i.correo=v_correo and i.usado_en is null and i.revocado_en is null;
   insert into mimo_v12_privado.invitaciones(perfil_id,correo,huella,creado_por) values(perfil,v_correo,sha256(convert_to(token,'UTF8')),u) returning * into inv;
   return jsonb_build_object('id',inv.id,'vence_en',inv.vence_en);
 elsif accion='aceptar' then
   token := datos->>'token';
   if token is null or token !~ '^[0-9a-f]{64} then raise exception 'Invitación inválida.'; end if;
   -- Bloqueo en el mismo orden que crear: primero ficha, luego invitación.
   select i.perfil_id into perfil from mimo_v12_privado.invitaciones i where i.huella=sha256(convert_to(token,'UTF8')) and i.finalidad='responsable';
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found then raise exception 'Invitación inválida, vencida o revocada.'; end if;
   update mimo_v12_privado.invitaciones i set usado_en=now(),usado_por=u
    where i.huella=sha256(convert_to(token,'UTF8')) and i.finalidad='responsable' and i.correo=correo_actual and i.usado_en is null and i.revocado_en is null and i.vence_en>now() returning * into inv;
   if not found then raise exception 'Invitación inválida, vencida, usada, revocada o destinada a otro correo.'; end if;
   insert into mimo_v12_privado.responsables(perfil_id,usuario_id) values(inv.perfil_id,u) on conflict do nothing;
   return jsonb_build_object('perfil_id',inv.perfil_id);
 elsif accion='mis_perfiles' then
   select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'nombre',p.nombre,'tipo',p.tipo,'estado',p.estado,'zona',p.zona,'especies',p.especies,'descripcion',p.descripcion) order by p.nombre),'[]'::jsonb) into salida
   from public.perfiles_especiales p join mimo_v12_privado.responsables r on r.perfil_id=p.id where r.usuario_id=u and p.estado<>'Archivado';
   return salida;
 elsif accion='proponer' then
   perfil := (datos->>'perfil_id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found or not exists(select 1 from mimo_v12_privado.responsables r where r.perfil_id=perfil and r.usuario_id=u) then raise exception 'No administrás esta ficha.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Editá la ficha desde el alta veterinaria'; end if;
   insert into mimo_v12_privado.propuestas(perfil_id,autor_id,zona,especies,descripcion) values(perfil,u,coalesce(datos->>'zona',''),coalesce(datos->>'especies',''),coalesce(datos->>'descripcion',''));
   return jsonb_build_object('ok',true);
 elsif accion='listar_admin' then
   return jsonb_build_object(
    'fichas',(select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'nombre',p.nombre,'tipo',p.tipo,'estado',p.estado) order by p.nombre),'[]'::jsonb) from public.perfiles_especiales p),
    'invitaciones',(select coalesce(jsonb_agg(jsonb_build_object('id',i.id,'perfil_id',i.perfil_id,'nombre',p.nombre,'correo',i.correo,'vence_en',i.vence_en,'estado',case when i.usado_en is not null then 'Usada' when i.revocado_en is not null then 'Revocada' when i.vence_en<=now() then 'Vencida' else 'Pendiente' end) order by i.creado_en desc),'[]'::jsonb) from mimo_v12_privado.invitaciones i join public.perfiles_especiales p on p.id=i.perfil_id where i.finalidad='responsable'),
    'responsables',(select coalesce(jsonb_agg(jsonb_build_object('perfil_id',r.perfil_id,'usuario_id',r.usuario_id,'nombre',p.nombre,'correo',a.email)),'[]'::jsonb) from mimo_v12_privado.responsables r join public.perfiles_especiales p on p.id=r.perfil_id join auth.users a on a.id=r.usuario_id),
    'propuestas',(select coalesce(jsonb_agg(jsonb_build_object('id',s.id,'nombre',p.nombre,'zona',s.zona,'especies',s.especies,'descripcion',s.descripcion,'estado',s.estado) order by s.creado_en desc),'[]'::jsonb) from mimo_v12_privado.propuestas s join public.perfiles_especiales p on p.id=s.perfil_id where s.estado='Pendiente'));
 elsif accion='revocar' then
   update mimo_v12_privado.invitaciones set revocado_en=now() where id=(datos->>'id')::uuid and finalidad='responsable' and usado_en is null and revocado_en is null;
   if not found then raise exception 'La invitación ya no está pendiente.'; end if;
 elsif accion='quitar' then
   perfil := (datos->>'perfil_id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil for update;
   delete from mimo_v12_privado.responsables r where r.perfil_id=perfil and r.usuario_id=(datos->>'usuario_id')::uuid;
   update mimo_v12_privado.invitaciones i set revocado_en=now() where i.perfil_id=perfil and i.usado_en is null and i.revocado_en is null and i.correo=(select lower(a.email) from auth.users a where a.id=(datos->>'usuario_id')::uuid);
   update mimo_v12_privado.propuestas s set estado='Rechazada',revisado_en=now() where s.perfil_id=perfil and s.autor_id=(datos->>'usuario_id')::uuid and s.estado='Pendiente';
 elsif accion='revisar' then
   select s.perfil_id into perfil from mimo_v12_privado.propuestas s where s.id=(datos->>'id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil for update;
   select * into prop from mimo_v12_privado.propuestas s where s.id=(datos->>'id')::uuid and s.estado='Pendiente' for update;
   if not found then raise exception 'Propuesta ya revisada o inexistente.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Revisá la ficha desde el alta veterinaria'; end if;
   if datos->>'decision'='Aprobada' then
     update public.perfiles_especiales p set zona=prop.zona,especies=prop.especies,descripcion=prop.descripcion,actualizado_en=now() where p.id=prop.perfil_id and p.estado<>'Archivado';
     if not found then raise exception 'La ficha está archivada.'; end if;
   elsif datos->>'decision' is distinct from 'Rechazada' then raise exception 'Decisión inválida.'; end if;
   update mimo_v12_privado.propuestas set estado=datos->>'decision',revisado_en=now() where id=prop.id;
 else raise exception 'Operación inválida.';
 end if;
 return jsonb_build_object('ok',true);
end; $function$;
commit;
) then raise exception 'Completá la estética y su establecimiento si solicitás publicarla'; end if;
  end if;
  if coalesce(clin->>'lat','')<>'' or coalesce(clin->>'lng','')<>'' then
   if coalesce(clin->>'lat','') !~ '^-?[0-9]+(\.[0-9]+)?$' or coalesce(clin->>'lng','') !~ '^-?[0-9]+(\.[0-9]+)?$' then raise exception 'Coordenadas inválidas'; end if;
   if abs((clin->>'lat')::numeric)>90 or abs((clin->>'lng')::numeric)>180 then raise exception 'Coordenadas inválidas'; end if;
  end if;
  insert into mimo_v12_privado.vet_personal(perfil_id,datos) values(p,personal) on conflict on constraint vet_personal_pkey do update set datos=excluded.datos;
  update mimo_v12_privado.vet_alta a set profesional=prof,solicita=pp,estado=case when enviar then 'pendiente' else 'borrador' end,verificado_en=null,actualizado_en=now() where a.perfil_id=p;
  -- Solo la ficha gestionada por este flujo pasa a revisión. No borra reservas ni datos históricos.
  update public.perfiles_especiales f set estado='Borrador',autorizado=false,actualizado_en=now() where f.id=p;
  insert into mimo_v12_privado.vet_clinicas(perfil_id,datos,activa,solicita,estado) values(p,clin,tc,pc,case when enviar and pc then 'pendiente' else 'borrador' end) on conflict on constraint vet_clinicas_perfil_id_key do update set datos=excluded.datos,activa=excluded.activa,solicita=excluded.solicita,estado=excluded.estado returning id into cid;
  insert into mimo_v12_privado.vet_esteticas(clinica_id,datos,activa,solicita,estado) values(cid,est,te,pe,case when enviar and pe then 'pendiente' else 'borrador' end) on conflict on constraint vet_esteticas_clinica_id_key do update set datos=excluded.datos,activa=excluded.activa,solicita=excluded.solicita,estado=excluded.estado;
  return mimo_v12_privado.vet_datos(p)||jsonb_build_object('correo',correo);
 elsif accion='revisar' then
  destino:=datos->>'entidad';decision:=datos->>'decision';nota:=btrim(coalesce(datos->>'nota',''));
  if destino not in ('profesional','clinica','estetica') or decision not in ('aprobado','rechazado','suspendido') or char_length(nota) not between 1 and 1200 then raise exception 'Decisión inválida o sin motivo'; end if;
  if v.titular is null or not exists(select 1 from mimo_v12_privado.responsables r where r.perfil_id=p and r.usuario_id=v.titular) or v.titular=u then raise exception 'No se puede revisar esta ficha'; end if;
  if destino='profesional' then
   if decision='aprobado' and (v.estado<>'pendiente' or coalesce((datos->>'matricula_comprobada')::boolean,false) is not true) then raise exception 'Requiere matrícula comprobada y ficha pendiente'; end if;
   prof:=v.profesional;
   update mimo_v12_privado.vet_alta a set estado=decision,verificado_en=case when decision='aprobado' then now() else null end,actualizado_en=now() where a.perfil_id=p;
   if decision='aprobado' then
    update public.perfiles_especiales f set nombre=prof->>'nombre',pais=prof->>'pais',provincia=prof->>'provincia',ciudad=prof->>'localidad',zona=coalesce(prof->>'cobertura',''),especies=prof->>'especies',matricula=prof->>'matricula',autoridad=(prof->>'jurisdiccion')||' · '||(prof->>'entidad'),especialidad=coalesce(prof->>'especialidades',''),descripcion=coalesce(prof->>'descripcion',''),estado=case when v.solicita then 'Publicado local' else 'Borrador' end,autorizado=v.solicita,actualizado_en=now() where f.id=p;
   else update public.perfiles_especiales f set estado='Borrador',autorizado=false,actualizado_en=now() where f.id=p; end if;
  elsif destino='clinica' then
   update mimo_v12_privado.vet_clinicas c set estado=decision where c.perfil_id=p and (decision<>'aprobado' or (c.estado='pendiente' and c.activa and c.solicita and mimo_v12_privado.vet_aprobado(p)));
   if not found then raise exception 'Clínica no pendiente o profesional no aprobado'; end if;
  else
   update mimo_v12_privado.vet_esteticas e set estado=decision from mimo_v12_privado.vet_clinicas c where c.perfil_id=p and e.clinica_id=c.id and (decision<>'aprobado' or (e.estado='pendiente' and e.activa and e.solicita and c.activa and mimo_v12_privado.vet_aprobado(p)));
   if not found then raise exception 'Estética no pendiente o profesional no aprobado'; end if;
  end if;
  insert into mimo_v12_privado.vet_auditoria(perfil_id,actor,accion,nota) values(p,u,destino||':'||decision,nota);
  return jsonb_build_object('ok',true);
 end if;
 raise exception 'Operación inválida';
end $$;
-- Evita publicación por el editor institucional anterior mientras no exista aprobación.
create or replace function mimo_v12_privado.vet_proteger_publicacion()
returns trigger language plpgsql security definer set search_path='' as $$
begin
 if new.estado='Publicado local' and exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=new.id) and not exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=new.id and a.solicita and mimo_v12_privado.vet_aprobado(new.id) and new.tipo='veterinario' and new.autorizado and a.profesional->>'matricula'=new.matricula and a.profesional->>'nombre'=new.nombre and ((a.profesional->>'jurisdiccion')||' · '||(a.profesional->>'entidad'))=new.autoridad and a.profesional->>'pais'=new.pais and a.profesional->>'provincia'=new.provincia and a.profesional->>'localidad'=new.ciudad and a.profesional->>'especies'=new.especies and coalesce(a.profesional->>'cobertura','')=new.zona and coalesce(a.profesional->>'especialidades','')=new.especialidad and coalesce(a.profesional->>'descripcion','')=new.descripcion) then raise exception 'La ficha veterinaria requiere revisión y consentimiento'; end if;
 return new;
end $$;
create trigger vet_proteger_publicacion before update on public.perfiles_especiales for each row execute function mimo_v12_privado.vet_proteger_publicacion();
-- Si se retira un responsable, retirar la ficha del directorio sin borrar sus datos.
create or replace function mimo_v12_privado.vet_retira_responsable()
returns trigger language plpgsql security definer set search_path='' as $
begin
 if exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=old.perfil_id and a.titular=old.usuario_id) then
  update mimo_v12_privado.vet_alta a set estado='suspendido',verificado_en=null,actualizado_en=now() where a.perfil_id=old.perfil_id;
  update public.perfiles_especiales f set estado='Borrador',autorizado=false where f.id=old.perfil_id and f.estado<>'Archivado';
  insert into mimo_v12_privado.vet_auditoria(perfil_id,actor,accion) select old.perfil_id,coalesce(auth.uid(),old.usuario_id),'retirar_responsable';
 end if;
 return old;
end $;
create trigger vet_retira_responsable after delete on mimo_v12_privado.responsables for each row execute function mimo_v12_privado.vet_retira_responsable();
revoke all on function mimo_v12_privado.vet_retira_responsable() from public,anon,authenticated;
create or replace function public.mimo_vet_v1(accion text,datos jsonb default '{}'::jsonb)
returns jsonb language sql set search_path='' as $$ select mimo_v12_privado.vet_operar(accion,datos) $$;
revoke all on function mimo_v12_privado.vet_confirmado(),mimo_v12_privado.vet_admin(),mimo_v12_privado.vet_titular(uuid),mimo_v12_privado.vet_aprobado(uuid),mimo_v12_privado.vet_campos(jsonb,text[]),mimo_v12_privado.vet_completo(jsonb,text[]),mimo_v12_privado.vet_datos(uuid),mimo_v12_privado.vet_operar(text,jsonb),mimo_v12_privado.vet_proteger_publicacion() from public,anon,authenticated;
revoke all on function public.mimo_vet_v1(text,jsonb) from public,anon;
grant execute on function mimo_v12_privado.vet_operar(text,jsonb),public.mimo_vet_v1(text,jsonb) to authenticated;
-- Conserva la API institucional y excluye el circuito veterinario de las operaciones antiguas.
CREATE OR REPLACE FUNCTION mimo_v12_privado.operar(accion text, datos jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
 u uuid := auth.uid();
 correo_actual text;
 admin boolean;
 perfil uuid;
 v_correo text;
 token text;
 inv mimo_v12_privado.invitaciones%rowtype;
 prop mimo_v12_privado.propuestas%rowtype;
 salida jsonb;
begin
 select lower(a.email) into correo_actual from auth.users a
 where a.id=u and a.email_confirmed_at is not null and a.deleted_at is null and a.is_anonymous is not true;
 if u is null or correo_actual is null then raise exception 'Necesitás una cuenta con correo confirmado.'; end if;
 select exists(select 1 from public.permisos p where p.usuario_id=u and p.rol in ('administrador','superadministrador')) into admin;
 if accion in ('crear','listar_admin','revocar','quitar','revisar','crear_ficha') and not admin then raise exception 'Acceso administrativo requerido.'; end if;
 if accion='crear_ficha' then
   insert into public.perfiles_especiales(tipo,nombre,pais,provincia,ciudad,organizacion)
   values(datos->>'tipo',trim(datos->>'nombre'),upper(trim(datos->>'pais')),trim(datos->>'provincia'),trim(datos->>'ciudad'),case when datos->>'tipo'='rescatista' then datos->>'organizacion' else '' end)
   returning id into perfil;
   insert into public.perfiles_especiales_privados(id,contacto,notas) values(perfil,'','');
   return jsonb_build_object('perfil_id',perfil);
 elsif accion='crear' then
   perfil := (datos->>'perfil_id')::uuid; v_correo := lower(trim(datos->>'correo')); token := datos->>'token';
   if v_correo is null or char_length(v_correo)>254 or v_correo !~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+ or token is null or token !~ '^[0-9a-f]{64} then raise exception 'Correo o invitación inválidos.'; end if;
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found then raise exception 'Ficha inexistente o archivada.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Usá el alta veterinaria'; end if;
   update mimo_v12_privado.invitaciones i set revocado_en=now() where i.perfil_id=perfil and i.correo=v_correo and i.usado_en is null and i.revocado_en is null;
   insert into mimo_v12_privado.invitaciones(perfil_id,correo,huella,creado_por) values(perfil,v_correo,sha256(convert_to(token,'UTF8')),u) returning * into inv;
   return jsonb_build_object('id',inv.id,'vence_en',inv.vence_en);
 elsif accion='aceptar' then
   token := datos->>'token';
   if token is null or token !~ '^[0-9a-f]{64} then raise exception 'Invitación inválida.'; end if;
   -- Bloqueo en el mismo orden que crear: primero ficha, luego invitación.
   select i.perfil_id into perfil from mimo_v12_privado.invitaciones i where i.huella=sha256(convert_to(token,'UTF8')) and i.finalidad='responsable';
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found then raise exception 'Invitación inválida, vencida o revocada.'; end if;
   update mimo_v12_privado.invitaciones i set usado_en=now(),usado_por=u
    where i.huella=sha256(convert_to(token,'UTF8')) and i.finalidad='responsable' and i.correo=correo_actual and i.usado_en is null and i.revocado_en is null and i.vence_en>now() returning * into inv;
   if not found then raise exception 'Invitación inválida, vencida, usada, revocada o destinada a otro correo.'; end if;
   insert into mimo_v12_privado.responsables(perfil_id,usuario_id) values(inv.perfil_id,u) on conflict do nothing;
   return jsonb_build_object('perfil_id',inv.perfil_id);
 elsif accion='mis_perfiles' then
   select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'nombre',p.nombre,'tipo',p.tipo,'estado',p.estado,'zona',p.zona,'especies',p.especies,'descripcion',p.descripcion) order by p.nombre),'[]'::jsonb) into salida
   from public.perfiles_especiales p join mimo_v12_privado.responsables r on r.perfil_id=p.id where r.usuario_id=u and p.estado<>'Archivado';
   return salida;
 elsif accion='proponer' then
   perfil := (datos->>'perfil_id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found or not exists(select 1 from mimo_v12_privado.responsables r where r.perfil_id=perfil and r.usuario_id=u) then raise exception 'No administrás esta ficha.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Editá la ficha desde el alta veterinaria'; end if;
   insert into mimo_v12_privado.propuestas(perfil_id,autor_id,zona,especies,descripcion) values(perfil,u,coalesce(datos->>'zona',''),coalesce(datos->>'especies',''),coalesce(datos->>'descripcion',''));
   return jsonb_build_object('ok',true);
 elsif accion='listar_admin' then
   return jsonb_build_object(
    'fichas',(select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'nombre',p.nombre,'tipo',p.tipo,'estado',p.estado) order by p.nombre),'[]'::jsonb) from public.perfiles_especiales p),
    'invitaciones',(select coalesce(jsonb_agg(jsonb_build_object('id',i.id,'perfil_id',i.perfil_id,'nombre',p.nombre,'correo',i.correo,'vence_en',i.vence_en,'estado',case when i.usado_en is not null then 'Usada' when i.revocado_en is not null then 'Revocada' when i.vence_en<=now() then 'Vencida' else 'Pendiente' end) order by i.creado_en desc),'[]'::jsonb) from mimo_v12_privado.invitaciones i join public.perfiles_especiales p on p.id=i.perfil_id where i.finalidad='responsable'),
    'responsables',(select coalesce(jsonb_agg(jsonb_build_object('perfil_id',r.perfil_id,'usuario_id',r.usuario_id,'nombre',p.nombre,'correo',a.email)),'[]'::jsonb) from mimo_v12_privado.responsables r join public.perfiles_especiales p on p.id=r.perfil_id join auth.users a on a.id=r.usuario_id),
    'propuestas',(select coalesce(jsonb_agg(jsonb_build_object('id',s.id,'nombre',p.nombre,'zona',s.zona,'especies',s.especies,'descripcion',s.descripcion,'estado',s.estado) order by s.creado_en desc),'[]'::jsonb) from mimo_v12_privado.propuestas s join public.perfiles_especiales p on p.id=s.perfil_id where s.estado='Pendiente'));
 elsif accion='revocar' then
   update mimo_v12_privado.invitaciones set revocado_en=now() where id=(datos->>'id')::uuid and finalidad='responsable' and usado_en is null and revocado_en is null;
   if not found then raise exception 'La invitación ya no está pendiente.'; end if;
 elsif accion='quitar' then
   perfil := (datos->>'perfil_id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil for update;
   delete from mimo_v12_privado.responsables r where r.perfil_id=perfil and r.usuario_id=(datos->>'usuario_id')::uuid;
   update mimo_v12_privado.invitaciones i set revocado_en=now() where i.perfil_id=perfil and i.usado_en is null and i.revocado_en is null and i.correo=(select lower(a.email) from auth.users a where a.id=(datos->>'usuario_id')::uuid);
   update mimo_v12_privado.propuestas s set estado='Rechazada',revisado_en=now() where s.perfil_id=perfil and s.autor_id=(datos->>'usuario_id')::uuid and s.estado='Pendiente';
 elsif accion='revisar' then
   select s.perfil_id into perfil from mimo_v12_privado.propuestas s where s.id=(datos->>'id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil for update;
   select * into prop from mimo_v12_privado.propuestas s where s.id=(datos->>'id')::uuid and s.estado='Pendiente' for update;
   if not found then raise exception 'Propuesta ya revisada o inexistente.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Revisá la ficha desde el alta veterinaria'; end if;
   if datos->>'decision'='Aprobada' then
     update public.perfiles_especiales p set zona=prop.zona,especies=prop.especies,descripcion=prop.descripcion,actualizado_en=now() where p.id=prop.perfil_id and p.estado<>'Archivado';
     if not found then raise exception 'La ficha está archivada.'; end if;
   elsif datos->>'decision' is distinct from 'Rechazada' then raise exception 'Decisión inválida.'; end if;
   update mimo_v12_privado.propuestas set estado=datos->>'decision',revisado_en=now() where id=prop.id;
 else raise exception 'Operación inválida.';
 end if;
 return jsonb_build_object('ok',true);
end; $function$;
commit;
 or prof->>'pais' !~ '^[A-Z]{2} or char_length(prof->>'nombre')>100 or char_length(prof->>'matricula')>80 or char_length((prof->>'jurisdiccion')||' · '||(prof->>'entidad'))>180 or char_length(prof->>'provincia')>100 or char_length(prof->>'localidad')>100 or char_length(coalesce(prof->>'cobertura',''))>300 or char_length(prof->>'especies')>300 or char_length(coalesce(prof->>'especialidades',''))>300 then raise exception 'Revisá la extensión de los campos profesionales'; end if;
   if pc and not mimo_v12_privado.vet_completo(clin,array['nombre','direccion','pais','provincia','localidad','servicios']) then raise exception 'Completá la clínica si solicitás publicarla'; end if;
   if pe and (not mimo_v12_privado.vet_completo(est,array['servicios','especies','tamanos','modalidad']) or not mimo_v12_privado.vet_completo(clin,array['nombre','direccion','pais','provincia','localidad'])) then raise exception 'Completá la estética y su establecimiento si solicitás publicarla'; end if;
  end if;
  if coalesce(clin->>'lat','')<>'' or coalesce(clin->>'lng','')<>'' then
   if coalesce(clin->>'lat','') !~ '^-?[0-9]+(\.[0-9]+)?$' or coalesce(clin->>'lng','') !~ '^-?[0-9]+(\.[0-9]+)?$' then raise exception 'Coordenadas inválidas'; end if;
   if abs((clin->>'lat')::numeric)>90 or abs((clin->>'lng')::numeric)>180 then raise exception 'Coordenadas inválidas'; end if;
  end if;
  insert into mimo_v12_privado.vet_personal(perfil_id,datos) values(p,personal) on conflict on constraint vet_personal_pkey do update set datos=excluded.datos;
  update mimo_v12_privado.vet_alta a set profesional=prof,solicita=pp,estado=case when enviar then 'pendiente' else 'borrador' end,verificado_en=null,actualizado_en=now() where a.perfil_id=p;
  -- Solo la ficha gestionada por este flujo pasa a revisión. No borra reservas ni datos históricos.
  update public.perfiles_especiales f set estado='Borrador',autorizado=false,actualizado_en=now() where f.id=p;
  insert into mimo_v12_privado.vet_clinicas(perfil_id,datos,activa,solicita,estado) values(p,clin,tc,pc,case when enviar and pc then 'pendiente' else 'borrador' end) on conflict on constraint vet_clinicas_perfil_id_key do update set datos=excluded.datos,activa=excluded.activa,solicita=excluded.solicita,estado=excluded.estado returning id into cid;
  insert into mimo_v12_privado.vet_esteticas(clinica_id,datos,activa,solicita,estado) values(cid,est,te,pe,case when enviar and pe then 'pendiente' else 'borrador' end) on conflict on constraint vet_esteticas_clinica_id_key do update set datos=excluded.datos,activa=excluded.activa,solicita=excluded.solicita,estado=excluded.estado;
  return mimo_v12_privado.vet_datos(p)||jsonb_build_object('correo',correo);
 elsif accion='revisar' then
  destino:=datos->>'entidad';decision:=datos->>'decision';nota:=btrim(coalesce(datos->>'nota',''));
  if destino not in ('profesional','clinica','estetica') or decision not in ('aprobado','rechazado','suspendido') or char_length(nota) not between 1 and 1200 then raise exception 'Decisión inválida o sin motivo'; end if;
  if v.titular is null or not exists(select 1 from mimo_v12_privado.responsables r where r.perfil_id=p and r.usuario_id=v.titular) or v.titular=u then raise exception 'No se puede revisar esta ficha'; end if;
  if destino='profesional' then
   if decision='aprobado' and (v.estado<>'pendiente' or coalesce((datos->>'matricula_comprobada')::boolean,false) is not true) then raise exception 'Requiere matrícula comprobada y ficha pendiente'; end if;
   prof:=v.profesional;
   update mimo_v12_privado.vet_alta a set estado=decision,verificado_en=case when decision='aprobado' then now() else null end,actualizado_en=now() where a.perfil_id=p;
   if decision='aprobado' then
    update public.perfiles_especiales f set nombre=prof->>'nombre',pais=prof->>'pais',provincia=prof->>'provincia',ciudad=prof->>'localidad',zona=coalesce(prof->>'cobertura',''),especies=prof->>'especies',matricula=prof->>'matricula',autoridad=(prof->>'jurisdiccion')||' · '||(prof->>'entidad'),especialidad=coalesce(prof->>'especialidades',''),descripcion=coalesce(prof->>'descripcion',''),estado=case when v.solicita then 'Publicado local' else 'Borrador' end,autorizado=v.solicita,actualizado_en=now() where f.id=p;
   else update public.perfiles_especiales f set estado='Borrador',autorizado=false,actualizado_en=now() where f.id=p; end if;
  elsif destino='clinica' then
   update mimo_v12_privado.vet_clinicas c set estado=decision where c.perfil_id=p and (decision<>'aprobado' or (c.estado='pendiente' and c.activa and c.solicita and mimo_v12_privado.vet_aprobado(p)));
   if not found then raise exception 'Clínica no pendiente o profesional no aprobado'; end if;
  else
   update mimo_v12_privado.vet_esteticas e set estado=decision from mimo_v12_privado.vet_clinicas c where c.perfil_id=p and e.clinica_id=c.id and (decision<>'aprobado' or (e.estado='pendiente' and e.activa and e.solicita and c.activa and mimo_v12_privado.vet_aprobado(p)));
   if not found then raise exception 'Estética no pendiente o profesional no aprobado'; end if;
  end if;
  insert into mimo_v12_privado.vet_auditoria(perfil_id,actor,accion,nota) values(p,u,destino||':'||decision,nota);
  return jsonb_build_object('ok',true);
 end if;
 raise exception 'Operación inválida';
end $$;
-- Evita publicación por el editor institucional anterior mientras no exista aprobación.
create or replace function mimo_v12_privado.vet_proteger_publicacion()
returns trigger language plpgsql security definer set search_path='' as $$
begin
 if new.estado='Publicado local' and exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=new.id) and not exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=new.id and a.solicita and mimo_v12_privado.vet_aprobado(new.id) and new.tipo='veterinario' and new.autorizado and a.profesional->>'matricula'=new.matricula and a.profesional->>'nombre'=new.nombre and ((a.profesional->>'jurisdiccion')||' · '||(a.profesional->>'entidad'))=new.autoridad and a.profesional->>'pais'=new.pais and a.profesional->>'provincia'=new.provincia and a.profesional->>'localidad'=new.ciudad and a.profesional->>'especies'=new.especies and coalesce(a.profesional->>'cobertura','')=new.zona and coalesce(a.profesional->>'especialidades','')=new.especialidad and coalesce(a.profesional->>'descripcion','')=new.descripcion) then raise exception 'La ficha veterinaria requiere revisión y consentimiento'; end if;
 return new;
end $$;
create trigger vet_proteger_publicacion before update on public.perfiles_especiales for each row execute function mimo_v12_privado.vet_proteger_publicacion();
-- Si se retira un responsable, retirar la ficha del directorio sin borrar sus datos.
create or replace function mimo_v12_privado.vet_retira_responsable()
returns trigger language plpgsql security definer set search_path='' as $
begin
 if exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=old.perfil_id and a.titular=old.usuario_id) then
  update mimo_v12_privado.vet_alta a set estado='suspendido',verificado_en=null,actualizado_en=now() where a.perfil_id=old.perfil_id;
  update public.perfiles_especiales f set estado='Borrador',autorizado=false where f.id=old.perfil_id and f.estado<>'Archivado';
  insert into mimo_v12_privado.vet_auditoria(perfil_id,actor,accion) select old.perfil_id,coalesce(auth.uid(),old.usuario_id),'retirar_responsable';
 end if;
 return old;
end $;
create trigger vet_retira_responsable after delete on mimo_v12_privado.responsables for each row execute function mimo_v12_privado.vet_retira_responsable();
revoke all on function mimo_v12_privado.vet_retira_responsable() from public,anon,authenticated;
create or replace function public.mimo_vet_v1(accion text,datos jsonb default '{}'::jsonb)
returns jsonb language sql set search_path='' as $$ select mimo_v12_privado.vet_operar(accion,datos) $$;
revoke all on function mimo_v12_privado.vet_confirmado(),mimo_v12_privado.vet_admin(),mimo_v12_privado.vet_titular(uuid),mimo_v12_privado.vet_aprobado(uuid),mimo_v12_privado.vet_campos(jsonb,text[]),mimo_v12_privado.vet_completo(jsonb,text[]),mimo_v12_privado.vet_datos(uuid),mimo_v12_privado.vet_operar(text,jsonb),mimo_v12_privado.vet_proteger_publicacion() from public,anon,authenticated;
revoke all on function public.mimo_vet_v1(text,jsonb) from public,anon;
grant execute on function mimo_v12_privado.vet_operar(text,jsonb),public.mimo_vet_v1(text,jsonb) to authenticated;
-- Conserva la API institucional y excluye el circuito veterinario de las operaciones antiguas.
CREATE OR REPLACE FUNCTION mimo_v12_privado.operar(accion text, datos jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
 u uuid := auth.uid();
 correo_actual text;
 admin boolean;
 perfil uuid;
 v_correo text;
 token text;
 inv mimo_v12_privado.invitaciones%rowtype;
 prop mimo_v12_privado.propuestas%rowtype;
 salida jsonb;
begin
 select lower(a.email) into correo_actual from auth.users a
 where a.id=u and a.email_confirmed_at is not null and a.deleted_at is null and a.is_anonymous is not true;
 if u is null or correo_actual is null then raise exception 'Necesitás una cuenta con correo confirmado.'; end if;
 select exists(select 1 from public.permisos p where p.usuario_id=u and p.rol in ('administrador','superadministrador')) into admin;
 if accion in ('crear','listar_admin','revocar','quitar','revisar','crear_ficha') and not admin then raise exception 'Acceso administrativo requerido.'; end if;
 if accion='crear_ficha' then
   insert into public.perfiles_especiales(tipo,nombre,pais,provincia,ciudad,organizacion)
   values(datos->>'tipo',trim(datos->>'nombre'),upper(trim(datos->>'pais')),trim(datos->>'provincia'),trim(datos->>'ciudad'),case when datos->>'tipo'='rescatista' then datos->>'organizacion' else '' end)
   returning id into perfil;
   insert into public.perfiles_especiales_privados(id,contacto,notas) values(perfil,'','');
   return jsonb_build_object('perfil_id',perfil);
 elsif accion='crear' then
   perfil := (datos->>'perfil_id')::uuid; v_correo := lower(trim(datos->>'correo')); token := datos->>'token';
   if v_correo is null or char_length(v_correo)>254 or v_correo !~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+ or token is null or token !~ '^[0-9a-f]{64} then raise exception 'Correo o invitación inválidos.'; end if;
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found then raise exception 'Ficha inexistente o archivada.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Usá el alta veterinaria'; end if;
   update mimo_v12_privado.invitaciones i set revocado_en=now() where i.perfil_id=perfil and i.correo=v_correo and i.usado_en is null and i.revocado_en is null;
   insert into mimo_v12_privado.invitaciones(perfil_id,correo,huella,creado_por) values(perfil,v_correo,sha256(convert_to(token,'UTF8')),u) returning * into inv;
   return jsonb_build_object('id',inv.id,'vence_en',inv.vence_en);
 elsif accion='aceptar' then
   token := datos->>'token';
   if token is null or token !~ '^[0-9a-f]{64} then raise exception 'Invitación inválida.'; end if;
   -- Bloqueo en el mismo orden que crear: primero ficha, luego invitación.
   select i.perfil_id into perfil from mimo_v12_privado.invitaciones i where i.huella=sha256(convert_to(token,'UTF8')) and i.finalidad='responsable';
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found then raise exception 'Invitación inválida, vencida o revocada.'; end if;
   update mimo_v12_privado.invitaciones i set usado_en=now(),usado_por=u
    where i.huella=sha256(convert_to(token,'UTF8')) and i.finalidad='responsable' and i.correo=correo_actual and i.usado_en is null and i.revocado_en is null and i.vence_en>now() returning * into inv;
   if not found then raise exception 'Invitación inválida, vencida, usada, revocada o destinada a otro correo.'; end if;
   insert into mimo_v12_privado.responsables(perfil_id,usuario_id) values(inv.perfil_id,u) on conflict do nothing;
   return jsonb_build_object('perfil_id',inv.perfil_id);
 elsif accion='mis_perfiles' then
   select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'nombre',p.nombre,'tipo',p.tipo,'estado',p.estado,'zona',p.zona,'especies',p.especies,'descripcion',p.descripcion) order by p.nombre),'[]'::jsonb) into salida
   from public.perfiles_especiales p join mimo_v12_privado.responsables r on r.perfil_id=p.id where r.usuario_id=u and p.estado<>'Archivado';
   return salida;
 elsif accion='proponer' then
   perfil := (datos->>'perfil_id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found or not exists(select 1 from mimo_v12_privado.responsables r where r.perfil_id=perfil and r.usuario_id=u) then raise exception 'No administrás esta ficha.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Editá la ficha desde el alta veterinaria'; end if;
   insert into mimo_v12_privado.propuestas(perfil_id,autor_id,zona,especies,descripcion) values(perfil,u,coalesce(datos->>'zona',''),coalesce(datos->>'especies',''),coalesce(datos->>'descripcion',''));
   return jsonb_build_object('ok',true);
 elsif accion='listar_admin' then
   return jsonb_build_object(
    'fichas',(select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'nombre',p.nombre,'tipo',p.tipo,'estado',p.estado) order by p.nombre),'[]'::jsonb) from public.perfiles_especiales p),
    'invitaciones',(select coalesce(jsonb_agg(jsonb_build_object('id',i.id,'perfil_id',i.perfil_id,'nombre',p.nombre,'correo',i.correo,'vence_en',i.vence_en,'estado',case when i.usado_en is not null then 'Usada' when i.revocado_en is not null then 'Revocada' when i.vence_en<=now() then 'Vencida' else 'Pendiente' end) order by i.creado_en desc),'[]'::jsonb) from mimo_v12_privado.invitaciones i join public.perfiles_especiales p on p.id=i.perfil_id where i.finalidad='responsable'),
    'responsables',(select coalesce(jsonb_agg(jsonb_build_object('perfil_id',r.perfil_id,'usuario_id',r.usuario_id,'nombre',p.nombre,'correo',a.email)),'[]'::jsonb) from mimo_v12_privado.responsables r join public.perfiles_especiales p on p.id=r.perfil_id join auth.users a on a.id=r.usuario_id),
    'propuestas',(select coalesce(jsonb_agg(jsonb_build_object('id',s.id,'nombre',p.nombre,'zona',s.zona,'especies',s.especies,'descripcion',s.descripcion,'estado',s.estado) order by s.creado_en desc),'[]'::jsonb) from mimo_v12_privado.propuestas s join public.perfiles_especiales p on p.id=s.perfil_id where s.estado='Pendiente'));
 elsif accion='revocar' then
   update mimo_v12_privado.invitaciones set revocado_en=now() where id=(datos->>'id')::uuid and finalidad='responsable' and usado_en is null and revocado_en is null;
   if not found then raise exception 'La invitación ya no está pendiente.'; end if;
 elsif accion='quitar' then
   perfil := (datos->>'perfil_id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil for update;
   delete from mimo_v12_privado.responsables r where r.perfil_id=perfil and r.usuario_id=(datos->>'usuario_id')::uuid;
   update mimo_v12_privado.invitaciones i set revocado_en=now() where i.perfil_id=perfil and i.usado_en is null and i.revocado_en is null and i.correo=(select lower(a.email) from auth.users a where a.id=(datos->>'usuario_id')::uuid);
   update mimo_v12_privado.propuestas s set estado='Rechazada',revisado_en=now() where s.perfil_id=perfil and s.autor_id=(datos->>'usuario_id')::uuid and s.estado='Pendiente';
 elsif accion='revisar' then
   select s.perfil_id into perfil from mimo_v12_privado.propuestas s where s.id=(datos->>'id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil for update;
   select * into prop from mimo_v12_privado.propuestas s where s.id=(datos->>'id')::uuid and s.estado='Pendiente' for update;
   if not found then raise exception 'Propuesta ya revisada o inexistente.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Revisá la ficha desde el alta veterinaria'; end if;
   if datos->>'decision'='Aprobada' then
     update public.perfiles_especiales p set zona=prop.zona,especies=prop.especies,descripcion=prop.descripcion,actualizado_en=now() where p.id=prop.perfil_id and p.estado<>'Archivado';
     if not found then raise exception 'La ficha está archivada.'; end if;
   elsif datos->>'decision' is distinct from 'Rechazada' then raise exception 'Decisión inválida.'; end if;
   update mimo_v12_privado.propuestas set estado=datos->>'decision',revisado_en=now() where id=prop.id;
 else raise exception 'Operación inválida.';
 end if;
 return jsonb_build_object('ok',true);
end; $function$;
commit;
 or char_length(prof->>'nombre')>100 or char_length(prof->>'matricula')>80 or char_length((prof->>'jurisdiccion')||' · '||(prof->>'entidad'))>180 or char_length(prof->>'provincia')>100 or char_length(prof->>'localidad')>100 or char_length(coalesce(prof->>'cobertura',''))>300 or char_length(prof->>'especies')>300 or char_length(coalesce(prof->>'especialidades',''))>300 then raise exception 'Revisá la extensión de los campos profesionales'; end if;
   if pc and not mimo_v12_privado.vet_completo(clin,array['nombre','direccion','pais','provincia','localidad','servicios']) then raise exception 'Completá la clínica si solicitás publicarla'; end if;
   if pe and (not mimo_v12_privado.vet_completo(est,array['servicios','especies','tamanos','modalidad']) or not mimo_v12_privado.vet_completo(clin,array['nombre','direccion','pais','provincia','localidad'])) then raise exception 'Completá la estética y su establecimiento si solicitás publicarla'; end if;
  end if;
  if coalesce(clin->>'lat','')<>'' or coalesce(clin->>'lng','')<>'' then
   if coalesce(clin->>'lat','') !~ '^-?[0-9]+(\.[0-9]+)?$' or coalesce(clin->>'lng','') !~ '^-?[0-9]+(\.[0-9]+)?$' then raise exception 'Coordenadas inválidas'; end if;
   if abs((clin->>'lat')::numeric)>90 or abs((clin->>'lng')::numeric)>180 then raise exception 'Coordenadas inválidas'; end if;
  end if;
  insert into mimo_v12_privado.vet_personal(perfil_id,datos) values(p,personal) on conflict on constraint vet_personal_pkey do update set datos=excluded.datos;
  update mimo_v12_privado.vet_alta a set profesional=prof,solicita=pp,estado=case when enviar then 'pendiente' else 'borrador' end,verificado_en=null,actualizado_en=now() where a.perfil_id=p;
  -- Solo la ficha gestionada por este flujo pasa a revisión. No borra reservas ni datos históricos.
  update public.perfiles_especiales f set estado='Borrador',autorizado=false,actualizado_en=now() where f.id=p;
  insert into mimo_v12_privado.vet_clinicas(perfil_id,datos,activa,solicita,estado) values(p,clin,tc,pc,case when enviar and pc then 'pendiente' else 'borrador' end) on conflict on constraint vet_clinicas_perfil_id_key do update set datos=excluded.datos,activa=excluded.activa,solicita=excluded.solicita,estado=excluded.estado returning id into cid;
  insert into mimo_v12_privado.vet_esteticas(clinica_id,datos,activa,solicita,estado) values(cid,est,te,pe,case when enviar and pe then 'pendiente' else 'borrador' end) on conflict on constraint vet_esteticas_clinica_id_key do update set datos=excluded.datos,activa=excluded.activa,solicita=excluded.solicita,estado=excluded.estado;
  return mimo_v12_privado.vet_datos(p)||jsonb_build_object('correo',correo);
 elsif accion='revisar' then
  destino:=datos->>'entidad';decision:=datos->>'decision';nota:=btrim(coalesce(datos->>'nota',''));
  if destino not in ('profesional','clinica','estetica') or decision not in ('aprobado','rechazado','suspendido') or char_length(nota) not between 1 and 1200 then raise exception 'Decisión inválida o sin motivo'; end if;
  if v.titular is null or not exists(select 1 from mimo_v12_privado.responsables r where r.perfil_id=p and r.usuario_id=v.titular) or v.titular=u then raise exception 'No se puede revisar esta ficha'; end if;
  if destino='profesional' then
   if decision='aprobado' and (v.estado<>'pendiente' or coalesce((datos->>'matricula_comprobada')::boolean,false) is not true) then raise exception 'Requiere matrícula comprobada y ficha pendiente'; end if;
   prof:=v.profesional;
   update mimo_v12_privado.vet_alta a set estado=decision,verificado_en=case when decision='aprobado' then now() else null end,actualizado_en=now() where a.perfil_id=p;
   if decision='aprobado' then
    update public.perfiles_especiales f set nombre=prof->>'nombre',pais=prof->>'pais',provincia=prof->>'provincia',ciudad=prof->>'localidad',zona=coalesce(prof->>'cobertura',''),especies=prof->>'especies',matricula=prof->>'matricula',autoridad=(prof->>'jurisdiccion')||' · '||(prof->>'entidad'),especialidad=coalesce(prof->>'especialidades',''),descripcion=coalesce(prof->>'descripcion',''),estado=case when v.solicita then 'Publicado local' else 'Borrador' end,autorizado=v.solicita,actualizado_en=now() where f.id=p;
   else update public.perfiles_especiales f set estado='Borrador',autorizado=false,actualizado_en=now() where f.id=p; end if;
  elsif destino='clinica' then
   update mimo_v12_privado.vet_clinicas c set estado=decision where c.perfil_id=p and (decision<>'aprobado' or (c.estado='pendiente' and c.activa and c.solicita and mimo_v12_privado.vet_aprobado(p)));
   if not found then raise exception 'Clínica no pendiente o profesional no aprobado'; end if;
  else
   update mimo_v12_privado.vet_esteticas e set estado=decision from mimo_v12_privado.vet_clinicas c where c.perfil_id=p and e.clinica_id=c.id and (decision<>'aprobado' or (e.estado='pendiente' and e.activa and e.solicita and c.activa and mimo_v12_privado.vet_aprobado(p)));
   if not found then raise exception 'Estética no pendiente o profesional no aprobado'; end if;
  end if;
  insert into mimo_v12_privado.vet_auditoria(perfil_id,actor,accion,nota) values(p,u,destino||':'||decision,nota);
  return jsonb_build_object('ok',true);
 end if;
 raise exception 'Operación inválida';
end $$;
-- Evita publicación por el editor institucional anterior mientras no exista aprobación.
create or replace function mimo_v12_privado.vet_proteger_publicacion()
returns trigger language plpgsql security definer set search_path='' as $$
begin
 if new.estado='Publicado local' and exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=new.id) and not exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=new.id and a.solicita and mimo_v12_privado.vet_aprobado(new.id) and new.tipo='veterinario' and new.autorizado and a.profesional->>'matricula'=new.matricula and a.profesional->>'nombre'=new.nombre and ((a.profesional->>'jurisdiccion')||' · '||(a.profesional->>'entidad'))=new.autoridad and a.profesional->>'pais'=new.pais and a.profesional->>'provincia'=new.provincia and a.profesional->>'localidad'=new.ciudad and a.profesional->>'especies'=new.especies and coalesce(a.profesional->>'cobertura','')=new.zona and coalesce(a.profesional->>'especialidades','')=new.especialidad and coalesce(a.profesional->>'descripcion','')=new.descripcion) then raise exception 'La ficha veterinaria requiere revisión y consentimiento'; end if;
 return new;
end $$;
create trigger vet_proteger_publicacion before update on public.perfiles_especiales for each row execute function mimo_v12_privado.vet_proteger_publicacion();
-- Si se retira un responsable, retirar la ficha del directorio sin borrar sus datos.
create or replace function mimo_v12_privado.vet_retira_responsable()
returns trigger language plpgsql security definer set search_path='' as $
begin
 if exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=old.perfil_id and a.titular=old.usuario_id) then
  update mimo_v12_privado.vet_alta a set estado='suspendido',verificado_en=null,actualizado_en=now() where a.perfil_id=old.perfil_id;
  update public.perfiles_especiales f set estado='Borrador',autorizado=false where f.id=old.perfil_id and f.estado<>'Archivado';
  insert into mimo_v12_privado.vet_auditoria(perfil_id,actor,accion) select old.perfil_id,coalesce(auth.uid(),old.usuario_id),'retirar_responsable';
 end if;
 return old;
end $;
create trigger vet_retira_responsable after delete on mimo_v12_privado.responsables for each row execute function mimo_v12_privado.vet_retira_responsable();
revoke all on function mimo_v12_privado.vet_retira_responsable() from public,anon,authenticated;
create or replace function public.mimo_vet_v1(accion text,datos jsonb default '{}'::jsonb)
returns jsonb language sql set search_path='' as $$ select mimo_v12_privado.vet_operar(accion,datos) $$;
revoke all on function mimo_v12_privado.vet_confirmado(),mimo_v12_privado.vet_admin(),mimo_v12_privado.vet_titular(uuid),mimo_v12_privado.vet_aprobado(uuid),mimo_v12_privado.vet_campos(jsonb,text[]),mimo_v12_privado.vet_completo(jsonb,text[]),mimo_v12_privado.vet_datos(uuid),mimo_v12_privado.vet_operar(text,jsonb),mimo_v12_privado.vet_proteger_publicacion() from public,anon,authenticated;
revoke all on function public.mimo_vet_v1(text,jsonb) from public,anon;
grant execute on function mimo_v12_privado.vet_operar(text,jsonb),public.mimo_vet_v1(text,jsonb) to authenticated;
-- Conserva la API institucional y excluye el circuito veterinario de las operaciones antiguas.
CREATE OR REPLACE FUNCTION mimo_v12_privado.operar(accion text, datos jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
 u uuid := auth.uid();
 correo_actual text;
 admin boolean;
 perfil uuid;
 v_correo text;
 token text;
 inv mimo_v12_privado.invitaciones%rowtype;
 prop mimo_v12_privado.propuestas%rowtype;
 salida jsonb;
begin
 select lower(a.email) into correo_actual from auth.users a
 where a.id=u and a.email_confirmed_at is not null and a.deleted_at is null and a.is_anonymous is not true;
 if u is null or correo_actual is null then raise exception 'Necesitás una cuenta con correo confirmado.'; end if;
 select exists(select 1 from public.permisos p where p.usuario_id=u and p.rol in ('administrador','superadministrador')) into admin;
 if accion in ('crear','listar_admin','revocar','quitar','revisar','crear_ficha') and not admin then raise exception 'Acceso administrativo requerido.'; end if;
 if accion='crear_ficha' then
   insert into public.perfiles_especiales(tipo,nombre,pais,provincia,ciudad,organizacion)
   values(datos->>'tipo',trim(datos->>'nombre'),upper(trim(datos->>'pais')),trim(datos->>'provincia'),trim(datos->>'ciudad'),case when datos->>'tipo'='rescatista' then datos->>'organizacion' else '' end)
   returning id into perfil;
   insert into public.perfiles_especiales_privados(id,contacto,notas) values(perfil,'','');
   return jsonb_build_object('perfil_id',perfil);
 elsif accion='crear' then
   perfil := (datos->>'perfil_id')::uuid; v_correo := lower(trim(datos->>'correo')); token := datos->>'token';
   if v_correo is null or char_length(v_correo)>254 or v_correo !~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+ or token is null or token !~ '^[0-9a-f]{64} then raise exception 'Correo o invitación inválidos.'; end if;
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found then raise exception 'Ficha inexistente o archivada.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Usá el alta veterinaria'; end if;
   update mimo_v12_privado.invitaciones i set revocado_en=now() where i.perfil_id=perfil and i.correo=v_correo and i.usado_en is null and i.revocado_en is null;
   insert into mimo_v12_privado.invitaciones(perfil_id,correo,huella,creado_por) values(perfil,v_correo,sha256(convert_to(token,'UTF8')),u) returning * into inv;
   return jsonb_build_object('id',inv.id,'vence_en',inv.vence_en);
 elsif accion='aceptar' then
   token := datos->>'token';
   if token is null or token !~ '^[0-9a-f]{64} then raise exception 'Invitación inválida.'; end if;
   -- Bloqueo en el mismo orden que crear: primero ficha, luego invitación.
   select i.perfil_id into perfil from mimo_v12_privado.invitaciones i where i.huella=sha256(convert_to(token,'UTF8')) and i.finalidad='responsable';
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found then raise exception 'Invitación inválida, vencida o revocada.'; end if;
   update mimo_v12_privado.invitaciones i set usado_en=now(),usado_por=u
    where i.huella=sha256(convert_to(token,'UTF8')) and i.finalidad='responsable' and i.correo=correo_actual and i.usado_en is null and i.revocado_en is null and i.vence_en>now() returning * into inv;
   if not found then raise exception 'Invitación inválida, vencida, usada, revocada o destinada a otro correo.'; end if;
   insert into mimo_v12_privado.responsables(perfil_id,usuario_id) values(inv.perfil_id,u) on conflict do nothing;
   return jsonb_build_object('perfil_id',inv.perfil_id);
 elsif accion='mis_perfiles' then
   select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'nombre',p.nombre,'tipo',p.tipo,'estado',p.estado,'zona',p.zona,'especies',p.especies,'descripcion',p.descripcion) order by p.nombre),'[]'::jsonb) into salida
   from public.perfiles_especiales p join mimo_v12_privado.responsables r on r.perfil_id=p.id where r.usuario_id=u and p.estado<>'Archivado';
   return salida;
 elsif accion='proponer' then
   perfil := (datos->>'perfil_id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found or not exists(select 1 from mimo_v12_privado.responsables r where r.perfil_id=perfil and r.usuario_id=u) then raise exception 'No administrás esta ficha.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Editá la ficha desde el alta veterinaria'; end if;
   insert into mimo_v12_privado.propuestas(perfil_id,autor_id,zona,especies,descripcion) values(perfil,u,coalesce(datos->>'zona',''),coalesce(datos->>'especies',''),coalesce(datos->>'descripcion',''));
   return jsonb_build_object('ok',true);
 elsif accion='listar_admin' then
   return jsonb_build_object(
    'fichas',(select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'nombre',p.nombre,'tipo',p.tipo,'estado',p.estado) order by p.nombre),'[]'::jsonb) from public.perfiles_especiales p),
    'invitaciones',(select coalesce(jsonb_agg(jsonb_build_object('id',i.id,'perfil_id',i.perfil_id,'nombre',p.nombre,'correo',i.correo,'vence_en',i.vence_en,'estado',case when i.usado_en is not null then 'Usada' when i.revocado_en is not null then 'Revocada' when i.vence_en<=now() then 'Vencida' else 'Pendiente' end) order by i.creado_en desc),'[]'::jsonb) from mimo_v12_privado.invitaciones i join public.perfiles_especiales p on p.id=i.perfil_id where i.finalidad='responsable'),
    'responsables',(select coalesce(jsonb_agg(jsonb_build_object('perfil_id',r.perfil_id,'usuario_id',r.usuario_id,'nombre',p.nombre,'correo',a.email)),'[]'::jsonb) from mimo_v12_privado.responsables r join public.perfiles_especiales p on p.id=r.perfil_id join auth.users a on a.id=r.usuario_id),
    'propuestas',(select coalesce(jsonb_agg(jsonb_build_object('id',s.id,'nombre',p.nombre,'zona',s.zona,'especies',s.especies,'descripcion',s.descripcion,'estado',s.estado) order by s.creado_en desc),'[]'::jsonb) from mimo_v12_privado.propuestas s join public.perfiles_especiales p on p.id=s.perfil_id where s.estado='Pendiente'));
 elsif accion='revocar' then
   update mimo_v12_privado.invitaciones set revocado_en=now() where id=(datos->>'id')::uuid and finalidad='responsable' and usado_en is null and revocado_en is null;
   if not found then raise exception 'La invitación ya no está pendiente.'; end if;
 elsif accion='quitar' then
   perfil := (datos->>'perfil_id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil for update;
   delete from mimo_v12_privado.responsables r where r.perfil_id=perfil and r.usuario_id=(datos->>'usuario_id')::uuid;
   update mimo_v12_privado.invitaciones i set revocado_en=now() where i.perfil_id=perfil and i.usado_en is null and i.revocado_en is null and i.correo=(select lower(a.email) from auth.users a where a.id=(datos->>'usuario_id')::uuid);
   update mimo_v12_privado.propuestas s set estado='Rechazada',revisado_en=now() where s.perfil_id=perfil and s.autor_id=(datos->>'usuario_id')::uuid and s.estado='Pendiente';
 elsif accion='revisar' then
   select s.perfil_id into perfil from mimo_v12_privado.propuestas s where s.id=(datos->>'id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil for update;
   select * into prop from mimo_v12_privado.propuestas s where s.id=(datos->>'id')::uuid and s.estado='Pendiente' for update;
   if not found then raise exception 'Propuesta ya revisada o inexistente.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Revisá la ficha desde el alta veterinaria'; end if;
   if datos->>'decision'='Aprobada' then
     update public.perfiles_especiales p set zona=prop.zona,especies=prop.especies,descripcion=prop.descripcion,actualizado_en=now() where p.id=prop.perfil_id and p.estado<>'Archivado';
     if not found then raise exception 'La ficha está archivada.'; end if;
   elsif datos->>'decision' is distinct from 'Rechazada' then raise exception 'Decisión inválida.'; end if;
   update mimo_v12_privado.propuestas set estado=datos->>'decision',revisado_en=now() where id=prop.id;
 else raise exception 'Operación inválida.';
 end if;
 return jsonb_build_object('ok',true);
end; $function$;
commit;
) then raise exception 'Completá la clínica si solicitás publicarla'; end if;
   if pe and (not mimo_v12_privado.vet_completo(est,array['servicios','especies','tamanos','modalidad']) or not mimo_v12_privado.vet_completo(clin,array['nombre','direccion','pais','provincia','localidad'])) then raise exception 'Completá la estética y su establecimiento si solicitás publicarla'; end if;
  end if;
  if coalesce(clin->>'lat','')<>'' or coalesce(clin->>'lng','')<>'' then
   if coalesce(clin->>'lat','') !~ '^-?[0-9]+(\.[0-9]+)?$' or coalesce(clin->>'lng','') !~ '^-?[0-9]+(\.[0-9]+)?$' then raise exception 'Coordenadas inválidas'; end if;
   if abs((clin->>'lat')::numeric)>90 or abs((clin->>'lng')::numeric)>180 then raise exception 'Coordenadas inválidas'; end if;
  end if;
  insert into mimo_v12_privado.vet_personal(perfil_id,datos) values(p,personal) on conflict on constraint vet_personal_pkey do update set datos=excluded.datos;
  update mimo_v12_privado.vet_alta a set profesional=prof,solicita=pp,estado=case when enviar then 'pendiente' else 'borrador' end,verificado_en=null,actualizado_en=now() where a.perfil_id=p;
  -- Solo la ficha gestionada por este flujo pasa a revisión. No borra reservas ni datos históricos.
  update public.perfiles_especiales f set estado='Borrador',autorizado=false,actualizado_en=now() where f.id=p;
  insert into mimo_v12_privado.vet_clinicas(perfil_id,datos,activa,solicita,estado) values(p,clin,tc,pc,case when enviar and pc then 'pendiente' else 'borrador' end) on conflict on constraint vet_clinicas_perfil_id_key do update set datos=excluded.datos,activa=excluded.activa,solicita=excluded.solicita,estado=excluded.estado returning id into cid;
  insert into mimo_v12_privado.vet_esteticas(clinica_id,datos,activa,solicita,estado) values(cid,est,te,pe,case when enviar and pe then 'pendiente' else 'borrador' end) on conflict on constraint vet_esteticas_clinica_id_key do update set datos=excluded.datos,activa=excluded.activa,solicita=excluded.solicita,estado=excluded.estado;
  return mimo_v12_privado.vet_datos(p)||jsonb_build_object('correo',correo);
 elsif accion='revisar' then
  destino:=datos->>'entidad';decision:=datos->>'decision';nota:=btrim(coalesce(datos->>'nota',''));
  if destino not in ('profesional','clinica','estetica') or decision not in ('aprobado','rechazado','suspendido') or char_length(nota) not between 1 and 1200 then raise exception 'Decisión inválida o sin motivo'; end if;
  if v.titular is null or not exists(select 1 from mimo_v12_privado.responsables r where r.perfil_id=p and r.usuario_id=v.titular) or v.titular=u then raise exception 'No se puede revisar esta ficha'; end if;
  if destino='profesional' then
   if decision='aprobado' and (v.estado<>'pendiente' or coalesce((datos->>'matricula_comprobada')::boolean,false) is not true) then raise exception 'Requiere matrícula comprobada y ficha pendiente'; end if;
   prof:=v.profesional;
   update mimo_v12_privado.vet_alta a set estado=decision,verificado_en=case when decision='aprobado' then now() else null end,actualizado_en=now() where a.perfil_id=p;
   if decision='aprobado' then
    update public.perfiles_especiales f set nombre=prof->>'nombre',pais=prof->>'pais',provincia=prof->>'provincia',ciudad=prof->>'localidad',zona=coalesce(prof->>'cobertura',''),especies=prof->>'especies',matricula=prof->>'matricula',autoridad=(prof->>'jurisdiccion')||' · '||(prof->>'entidad'),especialidad=coalesce(prof->>'especialidades',''),descripcion=coalesce(prof->>'descripcion',''),estado=case when v.solicita then 'Publicado local' else 'Borrador' end,autorizado=v.solicita,actualizado_en=now() where f.id=p;
   else update public.perfiles_especiales f set estado='Borrador',autorizado=false,actualizado_en=now() where f.id=p; end if;
  elsif destino='clinica' then
   update mimo_v12_privado.vet_clinicas c set estado=decision where c.perfil_id=p and (decision<>'aprobado' or (c.estado='pendiente' and c.activa and c.solicita and mimo_v12_privado.vet_aprobado(p)));
   if not found then raise exception 'Clínica no pendiente o profesional no aprobado'; end if;
  else
   update mimo_v12_privado.vet_esteticas e set estado=decision from mimo_v12_privado.vet_clinicas c where c.perfil_id=p and e.clinica_id=c.id and (decision<>'aprobado' or (e.estado='pendiente' and e.activa and e.solicita and c.activa and mimo_v12_privado.vet_aprobado(p)));
   if not found then raise exception 'Estética no pendiente o profesional no aprobado'; end if;
  end if;
  insert into mimo_v12_privado.vet_auditoria(perfil_id,actor,accion,nota) values(p,u,destino||':'||decision,nota);
  return jsonb_build_object('ok',true);
 end if;
 raise exception 'Operación inválida';
end $$;
-- Evita publicación por el editor institucional anterior mientras no exista aprobación.
create or replace function mimo_v12_privado.vet_proteger_publicacion()
returns trigger language plpgsql security definer set search_path='' as $$
begin
 if new.estado='Publicado local' and exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=new.id) and not exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=new.id and a.solicita and mimo_v12_privado.vet_aprobado(new.id) and new.tipo='veterinario' and new.autorizado and a.profesional->>'matricula'=new.matricula and a.profesional->>'nombre'=new.nombre and ((a.profesional->>'jurisdiccion')||' · '||(a.profesional->>'entidad'))=new.autoridad and a.profesional->>'pais'=new.pais and a.profesional->>'provincia'=new.provincia and a.profesional->>'localidad'=new.ciudad and a.profesional->>'especies'=new.especies and coalesce(a.profesional->>'cobertura','')=new.zona and coalesce(a.profesional->>'especialidades','')=new.especialidad and coalesce(a.profesional->>'descripcion','')=new.descripcion) then raise exception 'La ficha veterinaria requiere revisión y consentimiento'; end if;
 return new;
end $$;
create trigger vet_proteger_publicacion before update on public.perfiles_especiales for each row execute function mimo_v12_privado.vet_proteger_publicacion();
-- Si se retira un responsable, retirar la ficha del directorio sin borrar sus datos.
create or replace function mimo_v12_privado.vet_retira_responsable()
returns trigger language plpgsql security definer set search_path='' as $
begin
 if exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=old.perfil_id and a.titular=old.usuario_id) then
  update mimo_v12_privado.vet_alta a set estado='suspendido',verificado_en=null,actualizado_en=now() where a.perfil_id=old.perfil_id;
  update public.perfiles_especiales f set estado='Borrador',autorizado=false where f.id=old.perfil_id and f.estado<>'Archivado';
  insert into mimo_v12_privado.vet_auditoria(perfil_id,actor,accion) select old.perfil_id,coalesce(auth.uid(),old.usuario_id),'retirar_responsable';
 end if;
 return old;
end $;
create trigger vet_retira_responsable after delete on mimo_v12_privado.responsables for each row execute function mimo_v12_privado.vet_retira_responsable();
revoke all on function mimo_v12_privado.vet_retira_responsable() from public,anon,authenticated;
create or replace function public.mimo_vet_v1(accion text,datos jsonb default '{}'::jsonb)
returns jsonb language sql set search_path='' as $$ select mimo_v12_privado.vet_operar(accion,datos) $$;
revoke all on function mimo_v12_privado.vet_confirmado(),mimo_v12_privado.vet_admin(),mimo_v12_privado.vet_titular(uuid),mimo_v12_privado.vet_aprobado(uuid),mimo_v12_privado.vet_campos(jsonb,text[]),mimo_v12_privado.vet_completo(jsonb,text[]),mimo_v12_privado.vet_datos(uuid),mimo_v12_privado.vet_operar(text,jsonb),mimo_v12_privado.vet_proteger_publicacion() from public,anon,authenticated;
revoke all on function public.mimo_vet_v1(text,jsonb) from public,anon;
grant execute on function mimo_v12_privado.vet_operar(text,jsonb),public.mimo_vet_v1(text,jsonb) to authenticated;
-- Conserva la API institucional y excluye el circuito veterinario de las operaciones antiguas.
CREATE OR REPLACE FUNCTION mimo_v12_privado.operar(accion text, datos jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
 u uuid := auth.uid();
 correo_actual text;
 admin boolean;
 perfil uuid;
 v_correo text;
 token text;
 inv mimo_v12_privado.invitaciones%rowtype;
 prop mimo_v12_privado.propuestas%rowtype;
 salida jsonb;
begin
 select lower(a.email) into correo_actual from auth.users a
 where a.id=u and a.email_confirmed_at is not null and a.deleted_at is null and a.is_anonymous is not true;
 if u is null or correo_actual is null then raise exception 'Necesitás una cuenta con correo confirmado.'; end if;
 select exists(select 1 from public.permisos p where p.usuario_id=u and p.rol in ('administrador','superadministrador')) into admin;
 if accion in ('crear','listar_admin','revocar','quitar','revisar','crear_ficha') and not admin then raise exception 'Acceso administrativo requerido.'; end if;
 if accion='crear_ficha' then
   insert into public.perfiles_especiales(tipo,nombre,pais,provincia,ciudad,organizacion)
   values(datos->>'tipo',trim(datos->>'nombre'),upper(trim(datos->>'pais')),trim(datos->>'provincia'),trim(datos->>'ciudad'),case when datos->>'tipo'='rescatista' then datos->>'organizacion' else '' end)
   returning id into perfil;
   insert into public.perfiles_especiales_privados(id,contacto,notas) values(perfil,'','');
   return jsonb_build_object('perfil_id',perfil);
 elsif accion='crear' then
   perfil := (datos->>'perfil_id')::uuid; v_correo := lower(trim(datos->>'correo')); token := datos->>'token';
   if v_correo is null or char_length(v_correo)>254 or v_correo !~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+ or token is null or token !~ '^[0-9a-f]{64} then raise exception 'Correo o invitación inválidos.'; end if;
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found then raise exception 'Ficha inexistente o archivada.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Usá el alta veterinaria'; end if;
   update mimo_v12_privado.invitaciones i set revocado_en=now() where i.perfil_id=perfil and i.correo=v_correo and i.usado_en is null and i.revocado_en is null;
   insert into mimo_v12_privado.invitaciones(perfil_id,correo,huella,creado_por) values(perfil,v_correo,sha256(convert_to(token,'UTF8')),u) returning * into inv;
   return jsonb_build_object('id',inv.id,'vence_en',inv.vence_en);
 elsif accion='aceptar' then
   token := datos->>'token';
   if token is null or token !~ '^[0-9a-f]{64} then raise exception 'Invitación inválida.'; end if;
   -- Bloqueo en el mismo orden que crear: primero ficha, luego invitación.
   select i.perfil_id into perfil from mimo_v12_privado.invitaciones i where i.huella=sha256(convert_to(token,'UTF8')) and i.finalidad='responsable';
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found then raise exception 'Invitación inválida, vencida o revocada.'; end if;
   update mimo_v12_privado.invitaciones i set usado_en=now(),usado_por=u
    where i.huella=sha256(convert_to(token,'UTF8')) and i.finalidad='responsable' and i.correo=correo_actual and i.usado_en is null and i.revocado_en is null and i.vence_en>now() returning * into inv;
   if not found then raise exception 'Invitación inválida, vencida, usada, revocada o destinada a otro correo.'; end if;
   insert into mimo_v12_privado.responsables(perfil_id,usuario_id) values(inv.perfil_id,u) on conflict do nothing;
   return jsonb_build_object('perfil_id',inv.perfil_id);
 elsif accion='mis_perfiles' then
   select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'nombre',p.nombre,'tipo',p.tipo,'estado',p.estado,'zona',p.zona,'especies',p.especies,'descripcion',p.descripcion) order by p.nombre),'[]'::jsonb) into salida
   from public.perfiles_especiales p join mimo_v12_privado.responsables r on r.perfil_id=p.id where r.usuario_id=u and p.estado<>'Archivado';
   return salida;
 elsif accion='proponer' then
   perfil := (datos->>'perfil_id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found or not exists(select 1 from mimo_v12_privado.responsables r where r.perfil_id=perfil and r.usuario_id=u) then raise exception 'No administrás esta ficha.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Editá la ficha desde el alta veterinaria'; end if;
   insert into mimo_v12_privado.propuestas(perfil_id,autor_id,zona,especies,descripcion) values(perfil,u,coalesce(datos->>'zona',''),coalesce(datos->>'especies',''),coalesce(datos->>'descripcion',''));
   return jsonb_build_object('ok',true);
 elsif accion='listar_admin' then
   return jsonb_build_object(
    'fichas',(select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'nombre',p.nombre,'tipo',p.tipo,'estado',p.estado) order by p.nombre),'[]'::jsonb) from public.perfiles_especiales p),
    'invitaciones',(select coalesce(jsonb_agg(jsonb_build_object('id',i.id,'perfil_id',i.perfil_id,'nombre',p.nombre,'correo',i.correo,'vence_en',i.vence_en,'estado',case when i.usado_en is not null then 'Usada' when i.revocado_en is not null then 'Revocada' when i.vence_en<=now() then 'Vencida' else 'Pendiente' end) order by i.creado_en desc),'[]'::jsonb) from mimo_v12_privado.invitaciones i join public.perfiles_especiales p on p.id=i.perfil_id where i.finalidad='responsable'),
    'responsables',(select coalesce(jsonb_agg(jsonb_build_object('perfil_id',r.perfil_id,'usuario_id',r.usuario_id,'nombre',p.nombre,'correo',a.email)),'[]'::jsonb) from mimo_v12_privado.responsables r join public.perfiles_especiales p on p.id=r.perfil_id join auth.users a on a.id=r.usuario_id),
    'propuestas',(select coalesce(jsonb_agg(jsonb_build_object('id',s.id,'nombre',p.nombre,'zona',s.zona,'especies',s.especies,'descripcion',s.descripcion,'estado',s.estado) order by s.creado_en desc),'[]'::jsonb) from mimo_v12_privado.propuestas s join public.perfiles_especiales p on p.id=s.perfil_id where s.estado='Pendiente'));
 elsif accion='revocar' then
   update mimo_v12_privado.invitaciones set revocado_en=now() where id=(datos->>'id')::uuid and finalidad='responsable' and usado_en is null and revocado_en is null;
   if not found then raise exception 'La invitación ya no está pendiente.'; end if;
 elsif accion='quitar' then
   perfil := (datos->>'perfil_id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil for update;
   delete from mimo_v12_privado.responsables r where r.perfil_id=perfil and r.usuario_id=(datos->>'usuario_id')::uuid;
   update mimo_v12_privado.invitaciones i set revocado_en=now() where i.perfil_id=perfil and i.usado_en is null and i.revocado_en is null and i.correo=(select lower(a.email) from auth.users a where a.id=(datos->>'usuario_id')::uuid);
   update mimo_v12_privado.propuestas s set estado='Rechazada',revisado_en=now() where s.perfil_id=perfil and s.autor_id=(datos->>'usuario_id')::uuid and s.estado='Pendiente';
 elsif accion='revisar' then
   select s.perfil_id into perfil from mimo_v12_privado.propuestas s where s.id=(datos->>'id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil for update;
   select * into prop from mimo_v12_privado.propuestas s where s.id=(datos->>'id')::uuid and s.estado='Pendiente' for update;
   if not found then raise exception 'Propuesta ya revisada o inexistente.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Revisá la ficha desde el alta veterinaria'; end if;
   if datos->>'decision'='Aprobada' then
     update public.perfiles_especiales p set zona=prop.zona,especies=prop.especies,descripcion=prop.descripcion,actualizado_en=now() where p.id=prop.perfil_id and p.estado<>'Archivado';
     if not found then raise exception 'La ficha está archivada.'; end if;
   elsif datos->>'decision' is distinct from 'Rechazada' then raise exception 'Decisión inválida.'; end if;
   update mimo_v12_privado.propuestas set estado=datos->>'decision',revisado_en=now() where id=prop.id;
 else raise exception 'Operación inválida.';
 end if;
 return jsonb_build_object('ok',true);
end; $function$;
commit;
 or prof->>'pais' !~ '^[A-Z]{2} or char_length(prof->>'nombre')>100 or char_length(prof->>'matricula')>80 or char_length((prof->>'jurisdiccion')||' · '||(prof->>'entidad'))>180 or char_length(prof->>'provincia')>100 or char_length(prof->>'localidad')>100 or char_length(coalesce(prof->>'cobertura',''))>300 or char_length(prof->>'especies')>300 or char_length(coalesce(prof->>'especialidades',''))>300 then raise exception 'Revisá la extensión de los campos profesionales'; end if;
   if pc and not mimo_v12_privado.vet_completo(clin,array['nombre','direccion','pais','provincia','localidad','servicios']) then raise exception 'Completá la clínica si solicitás publicarla'; end if;
   if pe and (not mimo_v12_privado.vet_completo(est,array['servicios','especies','tamanos','modalidad']) or not mimo_v12_privado.vet_completo(clin,array['nombre','direccion','pais','provincia','localidad'])) then raise exception 'Completá la estética y su establecimiento si solicitás publicarla'; end if;
  end if;
  if coalesce(clin->>'lat','')<>'' or coalesce(clin->>'lng','')<>'' then
   if coalesce(clin->>'lat','') !~ '^-?[0-9]+(\.[0-9]+)?$' or coalesce(clin->>'lng','') !~ '^-?[0-9]+(\.[0-9]+)?$' then raise exception 'Coordenadas inválidas'; end if;
   if abs((clin->>'lat')::numeric)>90 or abs((clin->>'lng')::numeric)>180 then raise exception 'Coordenadas inválidas'; end if;
  end if;
  insert into mimo_v12_privado.vet_personal(perfil_id,datos) values(p,personal) on conflict on constraint vet_personal_pkey do update set datos=excluded.datos;
  update mimo_v12_privado.vet_alta a set profesional=prof,solicita=pp,estado=case when enviar then 'pendiente' else 'borrador' end,verificado_en=null,actualizado_en=now() where a.perfil_id=p;
  -- Solo la ficha gestionada por este flujo pasa a revisión. No borra reservas ni datos históricos.
  update public.perfiles_especiales f set estado='Borrador',autorizado=false,actualizado_en=now() where f.id=p;
  insert into mimo_v12_privado.vet_clinicas(perfil_id,datos,activa,solicita,estado) values(p,clin,tc,pc,case when enviar and pc then 'pendiente' else 'borrador' end) on conflict on constraint vet_clinicas_perfil_id_key do update set datos=excluded.datos,activa=excluded.activa,solicita=excluded.solicita,estado=excluded.estado returning id into cid;
  insert into mimo_v12_privado.vet_esteticas(clinica_id,datos,activa,solicita,estado) values(cid,est,te,pe,case when enviar and pe then 'pendiente' else 'borrador' end) on conflict on constraint vet_esteticas_clinica_id_key do update set datos=excluded.datos,activa=excluded.activa,solicita=excluded.solicita,estado=excluded.estado;
  return mimo_v12_privado.vet_datos(p)||jsonb_build_object('correo',correo);
 elsif accion='revisar' then
  destino:=datos->>'entidad';decision:=datos->>'decision';nota:=btrim(coalesce(datos->>'nota',''));
  if destino not in ('profesional','clinica','estetica') or decision not in ('aprobado','rechazado','suspendido') or char_length(nota) not between 1 and 1200 then raise exception 'Decisión inválida o sin motivo'; end if;
  if v.titular is null or not exists(select 1 from mimo_v12_privado.responsables r where r.perfil_id=p and r.usuario_id=v.titular) or v.titular=u then raise exception 'No se puede revisar esta ficha'; end if;
  if destino='profesional' then
   if decision='aprobado' and (v.estado<>'pendiente' or coalesce((datos->>'matricula_comprobada')::boolean,false) is not true) then raise exception 'Requiere matrícula comprobada y ficha pendiente'; end if;
   prof:=v.profesional;
   update mimo_v12_privado.vet_alta a set estado=decision,verificado_en=case when decision='aprobado' then now() else null end,actualizado_en=now() where a.perfil_id=p;
   if decision='aprobado' then
    update public.perfiles_especiales f set nombre=prof->>'nombre',pais=prof->>'pais',provincia=prof->>'provincia',ciudad=prof->>'localidad',zona=coalesce(prof->>'cobertura',''),especies=prof->>'especies',matricula=prof->>'matricula',autoridad=(prof->>'jurisdiccion')||' · '||(prof->>'entidad'),especialidad=coalesce(prof->>'especialidades',''),descripcion=coalesce(prof->>'descripcion',''),estado=case when v.solicita then 'Publicado local' else 'Borrador' end,autorizado=v.solicita,actualizado_en=now() where f.id=p;
   else update public.perfiles_especiales f set estado='Borrador',autorizado=false,actualizado_en=now() where f.id=p; end if;
  elsif destino='clinica' then
   update mimo_v12_privado.vet_clinicas c set estado=decision where c.perfil_id=p and (decision<>'aprobado' or (c.estado='pendiente' and c.activa and c.solicita and mimo_v12_privado.vet_aprobado(p)));
   if not found then raise exception 'Clínica no pendiente o profesional no aprobado'; end if;
  else
   update mimo_v12_privado.vet_esteticas e set estado=decision from mimo_v12_privado.vet_clinicas c where c.perfil_id=p and e.clinica_id=c.id and (decision<>'aprobado' or (e.estado='pendiente' and e.activa and e.solicita and c.activa and mimo_v12_privado.vet_aprobado(p)));
   if not found then raise exception 'Estética no pendiente o profesional no aprobado'; end if;
  end if;
  insert into mimo_v12_privado.vet_auditoria(perfil_id,actor,accion,nota) values(p,u,destino||':'||decision,nota);
  return jsonb_build_object('ok',true);
 end if;
 raise exception 'Operación inválida';
end $$;
-- Evita publicación por el editor institucional anterior mientras no exista aprobación.
create or replace function mimo_v12_privado.vet_proteger_publicacion()
returns trigger language plpgsql security definer set search_path='' as $$
begin
 if new.estado='Publicado local' and exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=new.id) and not exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=new.id and a.solicita and mimo_v12_privado.vet_aprobado(new.id) and new.tipo='veterinario' and new.autorizado and a.profesional->>'matricula'=new.matricula and a.profesional->>'nombre'=new.nombre and ((a.profesional->>'jurisdiccion')||' · '||(a.profesional->>'entidad'))=new.autoridad and a.profesional->>'pais'=new.pais and a.profesional->>'provincia'=new.provincia and a.profesional->>'localidad'=new.ciudad and a.profesional->>'especies'=new.especies and coalesce(a.profesional->>'cobertura','')=new.zona and coalesce(a.profesional->>'especialidades','')=new.especialidad and coalesce(a.profesional->>'descripcion','')=new.descripcion) then raise exception 'La ficha veterinaria requiere revisión y consentimiento'; end if;
 return new;
end $$;
create trigger vet_proteger_publicacion before update on public.perfiles_especiales for each row execute function mimo_v12_privado.vet_proteger_publicacion();
-- Si se retira un responsable, retirar la ficha del directorio sin borrar sus datos.
create or replace function mimo_v12_privado.vet_retira_responsable()
returns trigger language plpgsql security definer set search_path='' as $
begin
 if exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=old.perfil_id and a.titular=old.usuario_id) then
  update mimo_v12_privado.vet_alta a set estado='suspendido',verificado_en=null,actualizado_en=now() where a.perfil_id=old.perfil_id;
  update public.perfiles_especiales f set estado='Borrador',autorizado=false where f.id=old.perfil_id and f.estado<>'Archivado';
  insert into mimo_v12_privado.vet_auditoria(perfil_id,actor,accion) select old.perfil_id,coalesce(auth.uid(),old.usuario_id),'retirar_responsable';
 end if;
 return old;
end $;
create trigger vet_retira_responsable after delete on mimo_v12_privado.responsables for each row execute function mimo_v12_privado.vet_retira_responsable();
revoke all on function mimo_v12_privado.vet_retira_responsable() from public,anon,authenticated;
create or replace function public.mimo_vet_v1(accion text,datos jsonb default '{}'::jsonb)
returns jsonb language sql set search_path='' as $$ select mimo_v12_privado.vet_operar(accion,datos) $$;
revoke all on function mimo_v12_privado.vet_confirmado(),mimo_v12_privado.vet_admin(),mimo_v12_privado.vet_titular(uuid),mimo_v12_privado.vet_aprobado(uuid),mimo_v12_privado.vet_campos(jsonb,text[]),mimo_v12_privado.vet_completo(jsonb,text[]),mimo_v12_privado.vet_datos(uuid),mimo_v12_privado.vet_operar(text,jsonb),mimo_v12_privado.vet_proteger_publicacion() from public,anon,authenticated;
revoke all on function public.mimo_vet_v1(text,jsonb) from public,anon;
grant execute on function mimo_v12_privado.vet_operar(text,jsonb),public.mimo_vet_v1(text,jsonb) to authenticated;
-- Conserva la API institucional y excluye el circuito veterinario de las operaciones antiguas.
CREATE OR REPLACE FUNCTION mimo_v12_privado.operar(accion text, datos jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
 u uuid := auth.uid();
 correo_actual text;
 admin boolean;
 perfil uuid;
 v_correo text;
 token text;
 inv mimo_v12_privado.invitaciones%rowtype;
 prop mimo_v12_privado.propuestas%rowtype;
 salida jsonb;
begin
 select lower(a.email) into correo_actual from auth.users a
 where a.id=u and a.email_confirmed_at is not null and a.deleted_at is null and a.is_anonymous is not true;
 if u is null or correo_actual is null then raise exception 'Necesitás una cuenta con correo confirmado.'; end if;
 select exists(select 1 from public.permisos p where p.usuario_id=u and p.rol in ('administrador','superadministrador')) into admin;
 if accion in ('crear','listar_admin','revocar','quitar','revisar','crear_ficha') and not admin then raise exception 'Acceso administrativo requerido.'; end if;
 if accion='crear_ficha' then
   insert into public.perfiles_especiales(tipo,nombre,pais,provincia,ciudad,organizacion)
   values(datos->>'tipo',trim(datos->>'nombre'),upper(trim(datos->>'pais')),trim(datos->>'provincia'),trim(datos->>'ciudad'),case when datos->>'tipo'='rescatista' then datos->>'organizacion' else '' end)
   returning id into perfil;
   insert into public.perfiles_especiales_privados(id,contacto,notas) values(perfil,'','');
   return jsonb_build_object('perfil_id',perfil);
 elsif accion='crear' then
   perfil := (datos->>'perfil_id')::uuid; v_correo := lower(trim(datos->>'correo')); token := datos->>'token';
   if v_correo is null or char_length(v_correo)>254 or v_correo !~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+ or token is null or token !~ '^[0-9a-f]{64} then raise exception 'Correo o invitación inválidos.'; end if;
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found then raise exception 'Ficha inexistente o archivada.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Usá el alta veterinaria'; end if;
   update mimo_v12_privado.invitaciones i set revocado_en=now() where i.perfil_id=perfil and i.correo=v_correo and i.usado_en is null and i.revocado_en is null;
   insert into mimo_v12_privado.invitaciones(perfil_id,correo,huella,creado_por) values(perfil,v_correo,sha256(convert_to(token,'UTF8')),u) returning * into inv;
   return jsonb_build_object('id',inv.id,'vence_en',inv.vence_en);
 elsif accion='aceptar' then
   token := datos->>'token';
   if token is null or token !~ '^[0-9a-f]{64} then raise exception 'Invitación inválida.'; end if;
   -- Bloqueo en el mismo orden que crear: primero ficha, luego invitación.
   select i.perfil_id into perfil from mimo_v12_privado.invitaciones i where i.huella=sha256(convert_to(token,'UTF8')) and i.finalidad='responsable';
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found then raise exception 'Invitación inválida, vencida o revocada.'; end if;
   update mimo_v12_privado.invitaciones i set usado_en=now(),usado_por=u
    where i.huella=sha256(convert_to(token,'UTF8')) and i.finalidad='responsable' and i.correo=correo_actual and i.usado_en is null and i.revocado_en is null and i.vence_en>now() returning * into inv;
   if not found then raise exception 'Invitación inválida, vencida, usada, revocada o destinada a otro correo.'; end if;
   insert into mimo_v12_privado.responsables(perfil_id,usuario_id) values(inv.perfil_id,u) on conflict do nothing;
   return jsonb_build_object('perfil_id',inv.perfil_id);
 elsif accion='mis_perfiles' then
   select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'nombre',p.nombre,'tipo',p.tipo,'estado',p.estado,'zona',p.zona,'especies',p.especies,'descripcion',p.descripcion) order by p.nombre),'[]'::jsonb) into salida
   from public.perfiles_especiales p join mimo_v12_privado.responsables r on r.perfil_id=p.id where r.usuario_id=u and p.estado<>'Archivado';
   return salida;
 elsif accion='proponer' then
   perfil := (datos->>'perfil_id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found or not exists(select 1 from mimo_v12_privado.responsables r where r.perfil_id=perfil and r.usuario_id=u) then raise exception 'No administrás esta ficha.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Editá la ficha desde el alta veterinaria'; end if;
   insert into mimo_v12_privado.propuestas(perfil_id,autor_id,zona,especies,descripcion) values(perfil,u,coalesce(datos->>'zona',''),coalesce(datos->>'especies',''),coalesce(datos->>'descripcion',''));
   return jsonb_build_object('ok',true);
 elsif accion='listar_admin' then
   return jsonb_build_object(
    'fichas',(select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'nombre',p.nombre,'tipo',p.tipo,'estado',p.estado) order by p.nombre),'[]'::jsonb) from public.perfiles_especiales p),
    'invitaciones',(select coalesce(jsonb_agg(jsonb_build_object('id',i.id,'perfil_id',i.perfil_id,'nombre',p.nombre,'correo',i.correo,'vence_en',i.vence_en,'estado',case when i.usado_en is not null then 'Usada' when i.revocado_en is not null then 'Revocada' when i.vence_en<=now() then 'Vencida' else 'Pendiente' end) order by i.creado_en desc),'[]'::jsonb) from mimo_v12_privado.invitaciones i join public.perfiles_especiales p on p.id=i.perfil_id where i.finalidad='responsable'),
    'responsables',(select coalesce(jsonb_agg(jsonb_build_object('perfil_id',r.perfil_id,'usuario_id',r.usuario_id,'nombre',p.nombre,'correo',a.email)),'[]'::jsonb) from mimo_v12_privado.responsables r join public.perfiles_especiales p on p.id=r.perfil_id join auth.users a on a.id=r.usuario_id),
    'propuestas',(select coalesce(jsonb_agg(jsonb_build_object('id',s.id,'nombre',p.nombre,'zona',s.zona,'especies',s.especies,'descripcion',s.descripcion,'estado',s.estado) order by s.creado_en desc),'[]'::jsonb) from mimo_v12_privado.propuestas s join public.perfiles_especiales p on p.id=s.perfil_id where s.estado='Pendiente'));
 elsif accion='revocar' then
   update mimo_v12_privado.invitaciones set revocado_en=now() where id=(datos->>'id')::uuid and finalidad='responsable' and usado_en is null and revocado_en is null;
   if not found then raise exception 'La invitación ya no está pendiente.'; end if;
 elsif accion='quitar' then
   perfil := (datos->>'perfil_id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil for update;
   delete from mimo_v12_privado.responsables r where r.perfil_id=perfil and r.usuario_id=(datos->>'usuario_id')::uuid;
   update mimo_v12_privado.invitaciones i set revocado_en=now() where i.perfil_id=perfil and i.usado_en is null and i.revocado_en is null and i.correo=(select lower(a.email) from auth.users a where a.id=(datos->>'usuario_id')::uuid);
   update mimo_v12_privado.propuestas s set estado='Rechazada',revisado_en=now() where s.perfil_id=perfil and s.autor_id=(datos->>'usuario_id')::uuid and s.estado='Pendiente';
 elsif accion='revisar' then
   select s.perfil_id into perfil from mimo_v12_privado.propuestas s where s.id=(datos->>'id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil for update;
   select * into prop from mimo_v12_privado.propuestas s where s.id=(datos->>'id')::uuid and s.estado='Pendiente' for update;
   if not found then raise exception 'Propuesta ya revisada o inexistente.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Revisá la ficha desde el alta veterinaria'; end if;
   if datos->>'decision'='Aprobada' then
     update public.perfiles_especiales p set zona=prop.zona,especies=prop.especies,descripcion=prop.descripcion,actualizado_en=now() where p.id=prop.perfil_id and p.estado<>'Archivado';
     if not found then raise exception 'La ficha está archivada.'; end if;
   elsif datos->>'decision' is distinct from 'Rechazada' then raise exception 'Decisión inválida.'; end if;
   update mimo_v12_privado.propuestas set estado=datos->>'decision',revisado_en=now() where id=prop.id;
 else raise exception 'Operación inválida.';
 end if;
 return jsonb_build_object('ok',true);
end; $function$;
commit;
 or char_length(prof->>'nombre')>100 or char_length(prof->>'matricula')>80 or char_length((prof->>'jurisdiccion')||' · '||(prof->>'entidad'))>180 or char_length(prof->>'provincia')>100 or char_length(prof->>'localidad')>100 or char_length(coalesce(prof->>'cobertura',''))>300 or char_length(prof->>'especies')>300 or char_length(coalesce(prof->>'especialidades',''))>300 then raise exception 'Revisá la extensión de los campos profesionales'; end if;
   if pc and not mimo_v12_privado.vet_completo(clin,array['nombre','direccion','pais','provincia','localidad','servicios']) then raise exception 'Completá la clínica si solicitás publicarla'; end if;
   if pe and (not mimo_v12_privado.vet_completo(est,array['servicios','especies','tamanos','modalidad']) or not mimo_v12_privado.vet_completo(clin,array['nombre','direccion','pais','provincia','localidad'])) then raise exception 'Completá la estética y su establecimiento si solicitás publicarla'; end if;
  end if;
  if coalesce(clin->>'lat','')<>'' or coalesce(clin->>'lng','')<>'' then
   if coalesce(clin->>'lat','') !~ '^-?[0-9]+(\.[0-9]+)?$' or coalesce(clin->>'lng','') !~ '^-?[0-9]+(\.[0-9]+)?$' then raise exception 'Coordenadas inválidas'; end if;
   if abs((clin->>'lat')::numeric)>90 or abs((clin->>'lng')::numeric)>180 then raise exception 'Coordenadas inválidas'; end if;
  end if;
  insert into mimo_v12_privado.vet_personal(perfil_id,datos) values(p,personal) on conflict on constraint vet_personal_pkey do update set datos=excluded.datos;
  update mimo_v12_privado.vet_alta a set profesional=prof,solicita=pp,estado=case when enviar then 'pendiente' else 'borrador' end,verificado_en=null,actualizado_en=now() where a.perfil_id=p;
  -- Solo la ficha gestionada por este flujo pasa a revisión. No borra reservas ni datos históricos.
  update public.perfiles_especiales f set estado='Borrador',autorizado=false,actualizado_en=now() where f.id=p;
  insert into mimo_v12_privado.vet_clinicas(perfil_id,datos,activa,solicita,estado) values(p,clin,tc,pc,case when enviar and pc then 'pendiente' else 'borrador' end) on conflict on constraint vet_clinicas_perfil_id_key do update set datos=excluded.datos,activa=excluded.activa,solicita=excluded.solicita,estado=excluded.estado returning id into cid;
  insert into mimo_v12_privado.vet_esteticas(clinica_id,datos,activa,solicita,estado) values(cid,est,te,pe,case when enviar and pe then 'pendiente' else 'borrador' end) on conflict on constraint vet_esteticas_clinica_id_key do update set datos=excluded.datos,activa=excluded.activa,solicita=excluded.solicita,estado=excluded.estado;
  return mimo_v12_privado.vet_datos(p)||jsonb_build_object('correo',correo);
 elsif accion='revisar' then
  destino:=datos->>'entidad';decision:=datos->>'decision';nota:=btrim(coalesce(datos->>'nota',''));
  if destino not in ('profesional','clinica','estetica') or decision not in ('aprobado','rechazado','suspendido') or char_length(nota) not between 1 and 1200 then raise exception 'Decisión inválida o sin motivo'; end if;
  if v.titular is null or not exists(select 1 from mimo_v12_privado.responsables r where r.perfil_id=p and r.usuario_id=v.titular) or v.titular=u then raise exception 'No se puede revisar esta ficha'; end if;
  if destino='profesional' then
   if decision='aprobado' and (v.estado<>'pendiente' or coalesce((datos->>'matricula_comprobada')::boolean,false) is not true) then raise exception 'Requiere matrícula comprobada y ficha pendiente'; end if;
   prof:=v.profesional;
   update mimo_v12_privado.vet_alta a set estado=decision,verificado_en=case when decision='aprobado' then now() else null end,actualizado_en=now() where a.perfil_id=p;
   if decision='aprobado' then
    update public.perfiles_especiales f set nombre=prof->>'nombre',pais=prof->>'pais',provincia=prof->>'provincia',ciudad=prof->>'localidad',zona=coalesce(prof->>'cobertura',''),especies=prof->>'especies',matricula=prof->>'matricula',autoridad=(prof->>'jurisdiccion')||' · '||(prof->>'entidad'),especialidad=coalesce(prof->>'especialidades',''),descripcion=coalesce(prof->>'descripcion',''),estado=case when v.solicita then 'Publicado local' else 'Borrador' end,autorizado=v.solicita,actualizado_en=now() where f.id=p;
   else update public.perfiles_especiales f set estado='Borrador',autorizado=false,actualizado_en=now() where f.id=p; end if;
  elsif destino='clinica' then
   update mimo_v12_privado.vet_clinicas c set estado=decision where c.perfil_id=p and (decision<>'aprobado' or (c.estado='pendiente' and c.activa and c.solicita and mimo_v12_privado.vet_aprobado(p)));
   if not found then raise exception 'Clínica no pendiente o profesional no aprobado'; end if;
  else
   update mimo_v12_privado.vet_esteticas e set estado=decision from mimo_v12_privado.vet_clinicas c where c.perfil_id=p and e.clinica_id=c.id and (decision<>'aprobado' or (e.estado='pendiente' and e.activa and e.solicita and c.activa and mimo_v12_privado.vet_aprobado(p)));
   if not found then raise exception 'Estética no pendiente o profesional no aprobado'; end if;
  end if;
  insert into mimo_v12_privado.vet_auditoria(perfil_id,actor,accion,nota) values(p,u,destino||':'||decision,nota);
  return jsonb_build_object('ok',true);
 end if;
 raise exception 'Operación inválida';
end $$;
-- Evita publicación por el editor institucional anterior mientras no exista aprobación.
create or replace function mimo_v12_privado.vet_proteger_publicacion()
returns trigger language plpgsql security definer set search_path='' as $$
begin
 if new.estado='Publicado local' and exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=new.id) and not exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=new.id and a.solicita and mimo_v12_privado.vet_aprobado(new.id) and new.tipo='veterinario' and new.autorizado and a.profesional->>'matricula'=new.matricula and a.profesional->>'nombre'=new.nombre and ((a.profesional->>'jurisdiccion')||' · '||(a.profesional->>'entidad'))=new.autoridad and a.profesional->>'pais'=new.pais and a.profesional->>'provincia'=new.provincia and a.profesional->>'localidad'=new.ciudad and a.profesional->>'especies'=new.especies and coalesce(a.profesional->>'cobertura','')=new.zona and coalesce(a.profesional->>'especialidades','')=new.especialidad and coalesce(a.profesional->>'descripcion','')=new.descripcion) then raise exception 'La ficha veterinaria requiere revisión y consentimiento'; end if;
 return new;
end $$;
create trigger vet_proteger_publicacion before update on public.perfiles_especiales for each row execute function mimo_v12_privado.vet_proteger_publicacion();
-- Si se retira un responsable, retirar la ficha del directorio sin borrar sus datos.
create or replace function mimo_v12_privado.vet_retira_responsable()
returns trigger language plpgsql security definer set search_path='' as $
begin
 if exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=old.perfil_id and a.titular=old.usuario_id) then
  update mimo_v12_privado.vet_alta a set estado='suspendido',verificado_en=null,actualizado_en=now() where a.perfil_id=old.perfil_id;
  update public.perfiles_especiales f set estado='Borrador',autorizado=false where f.id=old.perfil_id and f.estado<>'Archivado';
  insert into mimo_v12_privado.vet_auditoria(perfil_id,actor,accion) select old.perfil_id,coalesce(auth.uid(),old.usuario_id),'retirar_responsable';
 end if;
 return old;
end $;
create trigger vet_retira_responsable after delete on mimo_v12_privado.responsables for each row execute function mimo_v12_privado.vet_retira_responsable();
revoke all on function mimo_v12_privado.vet_retira_responsable() from public,anon,authenticated;
create or replace function public.mimo_vet_v1(accion text,datos jsonb default '{}'::jsonb)
returns jsonb language sql set search_path='' as $$ select mimo_v12_privado.vet_operar(accion,datos) $$;
revoke all on function mimo_v12_privado.vet_confirmado(),mimo_v12_privado.vet_admin(),mimo_v12_privado.vet_titular(uuid),mimo_v12_privado.vet_aprobado(uuid),mimo_v12_privado.vet_campos(jsonb,text[]),mimo_v12_privado.vet_completo(jsonb,text[]),mimo_v12_privado.vet_datos(uuid),mimo_v12_privado.vet_operar(text,jsonb),mimo_v12_privado.vet_proteger_publicacion() from public,anon,authenticated;
revoke all on function public.mimo_vet_v1(text,jsonb) from public,anon;
grant execute on function mimo_v12_privado.vet_operar(text,jsonb),public.mimo_vet_v1(text,jsonb) to authenticated;
-- Conserva la API institucional y excluye el circuito veterinario de las operaciones antiguas.
CREATE OR REPLACE FUNCTION mimo_v12_privado.operar(accion text, datos jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
 u uuid := auth.uid();
 correo_actual text;
 admin boolean;
 perfil uuid;
 v_correo text;
 token text;
 inv mimo_v12_privado.invitaciones%rowtype;
 prop mimo_v12_privado.propuestas%rowtype;
 salida jsonb;
begin
 select lower(a.email) into correo_actual from auth.users a
 where a.id=u and a.email_confirmed_at is not null and a.deleted_at is null and a.is_anonymous is not true;
 if u is null or correo_actual is null then raise exception 'Necesitás una cuenta con correo confirmado.'; end if;
 select exists(select 1 from public.permisos p where p.usuario_id=u and p.rol in ('administrador','superadministrador')) into admin;
 if accion in ('crear','listar_admin','revocar','quitar','revisar','crear_ficha') and not admin then raise exception 'Acceso administrativo requerido.'; end if;
 if accion='crear_ficha' then
   insert into public.perfiles_especiales(tipo,nombre,pais,provincia,ciudad,organizacion)
   values(datos->>'tipo',trim(datos->>'nombre'),upper(trim(datos->>'pais')),trim(datos->>'provincia'),trim(datos->>'ciudad'),case when datos->>'tipo'='rescatista' then datos->>'organizacion' else '' end)
   returning id into perfil;
   insert into public.perfiles_especiales_privados(id,contacto,notas) values(perfil,'','');
   return jsonb_build_object('perfil_id',perfil);
 elsif accion='crear' then
   perfil := (datos->>'perfil_id')::uuid; v_correo := lower(trim(datos->>'correo')); token := datos->>'token';
   if v_correo is null or char_length(v_correo)>254 or v_correo !~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+ or token is null or token !~ '^[0-9a-f]{64} then raise exception 'Correo o invitación inválidos.'; end if;
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found then raise exception 'Ficha inexistente o archivada.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Usá el alta veterinaria'; end if;
   update mimo_v12_privado.invitaciones i set revocado_en=now() where i.perfil_id=perfil and i.correo=v_correo and i.usado_en is null and i.revocado_en is null;
   insert into mimo_v12_privado.invitaciones(perfil_id,correo,huella,creado_por) values(perfil,v_correo,sha256(convert_to(token,'UTF8')),u) returning * into inv;
   return jsonb_build_object('id',inv.id,'vence_en',inv.vence_en);
 elsif accion='aceptar' then
   token := datos->>'token';
   if token is null or token !~ '^[0-9a-f]{64} then raise exception 'Invitación inválida.'; end if;
   -- Bloqueo en el mismo orden que crear: primero ficha, luego invitación.
   select i.perfil_id into perfil from mimo_v12_privado.invitaciones i where i.huella=sha256(convert_to(token,'UTF8')) and i.finalidad='responsable';
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found then raise exception 'Invitación inválida, vencida o revocada.'; end if;
   update mimo_v12_privado.invitaciones i set usado_en=now(),usado_por=u
    where i.huella=sha256(convert_to(token,'UTF8')) and i.finalidad='responsable' and i.correo=correo_actual and i.usado_en is null and i.revocado_en is null and i.vence_en>now() returning * into inv;
   if not found then raise exception 'Invitación inválida, vencida, usada, revocada o destinada a otro correo.'; end if;
   insert into mimo_v12_privado.responsables(perfil_id,usuario_id) values(inv.perfil_id,u) on conflict do nothing;
   return jsonb_build_object('perfil_id',inv.perfil_id);
 elsif accion='mis_perfiles' then
   select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'nombre',p.nombre,'tipo',p.tipo,'estado',p.estado,'zona',p.zona,'especies',p.especies,'descripcion',p.descripcion) order by p.nombre),'[]'::jsonb) into salida
   from public.perfiles_especiales p join mimo_v12_privado.responsables r on r.perfil_id=p.id where r.usuario_id=u and p.estado<>'Archivado';
   return salida;
 elsif accion='proponer' then
   perfil := (datos->>'perfil_id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found or not exists(select 1 from mimo_v12_privado.responsables r where r.perfil_id=perfil and r.usuario_id=u) then raise exception 'No administrás esta ficha.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Editá la ficha desde el alta veterinaria'; end if;
   insert into mimo_v12_privado.propuestas(perfil_id,autor_id,zona,especies,descripcion) values(perfil,u,coalesce(datos->>'zona',''),coalesce(datos->>'especies',''),coalesce(datos->>'descripcion',''));
   return jsonb_build_object('ok',true);
 elsif accion='listar_admin' then
   return jsonb_build_object(
    'fichas',(select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'nombre',p.nombre,'tipo',p.tipo,'estado',p.estado) order by p.nombre),'[]'::jsonb) from public.perfiles_especiales p),
    'invitaciones',(select coalesce(jsonb_agg(jsonb_build_object('id',i.id,'perfil_id',i.perfil_id,'nombre',p.nombre,'correo',i.correo,'vence_en',i.vence_en,'estado',case when i.usado_en is not null then 'Usada' when i.revocado_en is not null then 'Revocada' when i.vence_en<=now() then 'Vencida' else 'Pendiente' end) order by i.creado_en desc),'[]'::jsonb) from mimo_v12_privado.invitaciones i join public.perfiles_especiales p on p.id=i.perfil_id where i.finalidad='responsable'),
    'responsables',(select coalesce(jsonb_agg(jsonb_build_object('perfil_id',r.perfil_id,'usuario_id',r.usuario_id,'nombre',p.nombre,'correo',a.email)),'[]'::jsonb) from mimo_v12_privado.responsables r join public.perfiles_especiales p on p.id=r.perfil_id join auth.users a on a.id=r.usuario_id),
    'propuestas',(select coalesce(jsonb_agg(jsonb_build_object('id',s.id,'nombre',p.nombre,'zona',s.zona,'especies',s.especies,'descripcion',s.descripcion,'estado',s.estado) order by s.creado_en desc),'[]'::jsonb) from mimo_v12_privado.propuestas s join public.perfiles_especiales p on p.id=s.perfil_id where s.estado='Pendiente'));
 elsif accion='revocar' then
   update mimo_v12_privado.invitaciones set revocado_en=now() where id=(datos->>'id')::uuid and finalidad='responsable' and usado_en is null and revocado_en is null;
   if not found then raise exception 'La invitación ya no está pendiente.'; end if;
 elsif accion='quitar' then
   perfil := (datos->>'perfil_id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil for update;
   delete from mimo_v12_privado.responsables r where r.perfil_id=perfil and r.usuario_id=(datos->>'usuario_id')::uuid;
   update mimo_v12_privado.invitaciones i set revocado_en=now() where i.perfil_id=perfil and i.usado_en is null and i.revocado_en is null and i.correo=(select lower(a.email) from auth.users a where a.id=(datos->>'usuario_id')::uuid);
   update mimo_v12_privado.propuestas s set estado='Rechazada',revisado_en=now() where s.perfil_id=perfil and s.autor_id=(datos->>'usuario_id')::uuid and s.estado='Pendiente';
 elsif accion='revisar' then
   select s.perfil_id into perfil from mimo_v12_privado.propuestas s where s.id=(datos->>'id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil for update;
   select * into prop from mimo_v12_privado.propuestas s where s.id=(datos->>'id')::uuid and s.estado='Pendiente' for update;
   if not found then raise exception 'Propuesta ya revisada o inexistente.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Revisá la ficha desde el alta veterinaria'; end if;
   if datos->>'decision'='Aprobada' then
     update public.perfiles_especiales p set zona=prop.zona,especies=prop.especies,descripcion=prop.descripcion,actualizado_en=now() where p.id=prop.perfil_id and p.estado<>'Archivado';
     if not found then raise exception 'La ficha está archivada.'; end if;
   elsif datos->>'decision' is distinct from 'Rechazada' then raise exception 'Decisión inválida.'; end if;
   update mimo_v12_privado.propuestas set estado=datos->>'decision',revisado_en=now() where id=prop.id;
 else raise exception 'Operación inválida.';
 end if;
 return jsonb_build_object('ok',true);
end; $function$;
commit;
) then raise exception 'Completá la clínica si solicitás publicarla'; end if;
   if pe and (not mimo_v12_privado.vet_completo(est,array['servicios','especies','tamanos','modalidad']) or not mimo_v12_privado.vet_completo(clin,array['nombre','direccion','pais','provincia','localidad'])) then raise exception 'Completá la estética y su establecimiento si solicitás publicarla'; end if;
  end if;
  if coalesce(clin->>'lat','')<>'' or coalesce(clin->>'lng','')<>'' then
   if coalesce(clin->>'lat','') !~ '^-?[0-9]+(\.[0-9]+)?$' or coalesce(clin->>'lng','') !~ '^-?[0-9]+(\.[0-9]+)?$' then raise exception 'Coordenadas inválidas'; end if;
   if abs((clin->>'lat')::numeric)>90 or abs((clin->>'lng')::numeric)>180 then raise exception 'Coordenadas inválidas'; end if;
  end if;
  insert into mimo_v12_privado.vet_personal(perfil_id,datos) values(p,personal) on conflict on constraint vet_personal_pkey do update set datos=excluded.datos;
  update mimo_v12_privado.vet_alta a set profesional=prof,solicita=pp,estado=case when enviar then 'pendiente' else 'borrador' end,verificado_en=null,actualizado_en=now() where a.perfil_id=p;
  -- Solo la ficha gestionada por este flujo pasa a revisión. No borra reservas ni datos históricos.
  update public.perfiles_especiales f set estado='Borrador',autorizado=false,actualizado_en=now() where f.id=p;
  insert into mimo_v12_privado.vet_clinicas(perfil_id,datos,activa,solicita,estado) values(p,clin,tc,pc,case when enviar and pc then 'pendiente' else 'borrador' end) on conflict on constraint vet_clinicas_perfil_id_key do update set datos=excluded.datos,activa=excluded.activa,solicita=excluded.solicita,estado=excluded.estado returning id into cid;
  insert into mimo_v12_privado.vet_esteticas(clinica_id,datos,activa,solicita,estado) values(cid,est,te,pe,case when enviar and pe then 'pendiente' else 'borrador' end) on conflict on constraint vet_esteticas_clinica_id_key do update set datos=excluded.datos,activa=excluded.activa,solicita=excluded.solicita,estado=excluded.estado;
  return mimo_v12_privado.vet_datos(p)||jsonb_build_object('correo',correo);
 elsif accion='revisar' then
  destino:=datos->>'entidad';decision:=datos->>'decision';nota:=btrim(coalesce(datos->>'nota',''));
  if destino is null or decision is null or destino not in ('profesional','clinica','estetica') or decision not in ('aprobado','rechazado','suspendido') or char_length(nota) not between 1 and 1200 then raise exception 'Decisión inválida o sin motivo'; end if;
  if v.titular is null or not exists(select 1 from mimo_v12_privado.responsables r where r.perfil_id=p and r.usuario_id=v.titular) or v.titular=u then raise exception 'No se puede revisar esta ficha'; end if;
  if destino='profesional' then
   if decision='aprobado' and (v.estado<>'pendiente' or coalesce((datos->>'matricula_comprobada')::boolean,false) is not true) then raise exception 'Requiere matrícula comprobada y ficha pendiente'; end if;
   prof:=v.profesional;
   update mimo_v12_privado.vet_alta a set estado=decision,verificado_en=case when decision='aprobado' then now() else null end,actualizado_en=now() where a.perfil_id=p;
   if decision='aprobado' then
    update public.perfiles_especiales f set nombre=prof->>'nombre',pais=prof->>'pais',provincia=prof->>'provincia',ciudad=prof->>'localidad',zona=coalesce(prof->>'cobertura',''),especies=prof->>'especies',matricula=prof->>'matricula',autoridad=(prof->>'jurisdiccion')||' · '||(prof->>'entidad'),especialidad=coalesce(prof->>'especialidades',''),descripcion=coalesce(prof->>'descripcion',''),estado=case when v.solicita then 'Publicado local' else 'Borrador' end,autorizado=v.solicita,actualizado_en=now() where f.id=p;
   else update public.perfiles_especiales f set estado='Borrador',autorizado=false,actualizado_en=now() where f.id=p; end if;
  elsif destino='clinica' then
   update mimo_v12_privado.vet_clinicas c set estado=decision where c.perfil_id=p and (decision<>'aprobado' or (c.estado='pendiente' and c.activa and c.solicita and mimo_v12_privado.vet_aprobado(p)));
   if not found then raise exception 'Clínica no pendiente o profesional no aprobado'; end if;
  else
   update mimo_v12_privado.vet_esteticas e set estado=decision from mimo_v12_privado.vet_clinicas c where c.perfil_id=p and e.clinica_id=c.id and (decision<>'aprobado' or (e.estado='pendiente' and e.activa and e.solicita and c.activa and mimo_v12_privado.vet_aprobado(p)));
   if not found then raise exception 'Estética no pendiente o profesional no aprobado'; end if;
  end if;
  insert into mimo_v12_privado.vet_auditoria(perfil_id,actor,accion,nota) values(p,u,destino||':'||decision,nota);
  return jsonb_build_object('ok',true);
 end if;
 raise exception 'Operación inválida';
end $$;
-- Evita publicación por el editor institucional anterior mientras no exista aprobación.
create or replace function mimo_v12_privado.vet_proteger_publicacion()
returns trigger language plpgsql security definer set search_path='' as $$
begin
 if new.estado='Publicado local' and exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=new.id) and not exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=new.id and a.solicita and mimo_v12_privado.vet_aprobado(new.id) and new.tipo='veterinario' and new.autorizado and a.profesional->>'matricula'=new.matricula and a.profesional->>'nombre'=new.nombre and ((a.profesional->>'jurisdiccion')||' · '||(a.profesional->>'entidad'))=new.autoridad and a.profesional->>'pais'=new.pais and a.profesional->>'provincia'=new.provincia and a.profesional->>'localidad'=new.ciudad and a.profesional->>'especies'=new.especies and coalesce(a.profesional->>'cobertura','')=new.zona and coalesce(a.profesional->>'especialidades','')=new.especialidad and coalesce(a.profesional->>'descripcion','')=new.descripcion) then raise exception 'La ficha veterinaria requiere revisión y consentimiento'; end if;
 return new;
end $$;
create trigger vet_proteger_publicacion before update on public.perfiles_especiales for each row execute function mimo_v12_privado.vet_proteger_publicacion();
-- Si se retira un responsable, retirar la ficha del directorio sin borrar sus datos.
create or replace function mimo_v12_privado.vet_retira_responsable()
returns trigger language plpgsql security definer set search_path='' as $
begin
 if exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=old.perfil_id and a.titular=old.usuario_id) then
  update mimo_v12_privado.vet_alta a set estado='suspendido',verificado_en=null,actualizado_en=now() where a.perfil_id=old.perfil_id;
  update public.perfiles_especiales f set estado='Borrador',autorizado=false where f.id=old.perfil_id and f.estado<>'Archivado';
  insert into mimo_v12_privado.vet_auditoria(perfil_id,actor,accion) select old.perfil_id,coalesce(auth.uid(),old.usuario_id),'retirar_responsable';
 end if;
 return old;
end $;
create trigger vet_retira_responsable after delete on mimo_v12_privado.responsables for each row execute function mimo_v12_privado.vet_retira_responsable();
revoke all on function mimo_v12_privado.vet_retira_responsable() from public,anon,authenticated;
create or replace function public.mimo_vet_v1(accion text,datos jsonb default '{}'::jsonb)
returns jsonb language sql set search_path='' as $$ select mimo_v12_privado.vet_operar(accion,datos) $$;
revoke all on function mimo_v12_privado.vet_confirmado(),mimo_v12_privado.vet_admin(),mimo_v12_privado.vet_titular(uuid),mimo_v12_privado.vet_aprobado(uuid),mimo_v12_privado.vet_campos(jsonb,text[]),mimo_v12_privado.vet_completo(jsonb,text[]),mimo_v12_privado.vet_datos(uuid),mimo_v12_privado.vet_operar(text,jsonb),mimo_v12_privado.vet_proteger_publicacion() from public,anon,authenticated;
revoke all on function public.mimo_vet_v1(text,jsonb) from public,anon;
grant execute on function mimo_v12_privado.vet_operar(text,jsonb),public.mimo_vet_v1(text,jsonb) to authenticated;
-- Conserva la API institucional y excluye el circuito veterinario de las operaciones antiguas.
CREATE OR REPLACE FUNCTION mimo_v12_privado.operar(accion text, datos jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
 u uuid := auth.uid();
 correo_actual text;
 admin boolean;
 perfil uuid;
 v_correo text;
 token text;
 inv mimo_v12_privado.invitaciones%rowtype;
 prop mimo_v12_privado.propuestas%rowtype;
 salida jsonb;
begin
 select lower(a.email) into correo_actual from auth.users a
 where a.id=u and a.email_confirmed_at is not null and a.deleted_at is null and a.is_anonymous is not true;
 if u is null or correo_actual is null then raise exception 'Necesitás una cuenta con correo confirmado.'; end if;
 select exists(select 1 from public.permisos p where p.usuario_id=u and p.rol in ('administrador','superadministrador')) into admin;
 if accion in ('crear','listar_admin','revocar','quitar','revisar','crear_ficha') and not admin then raise exception 'Acceso administrativo requerido.'; end if;
 if accion='crear_ficha' then
   insert into public.perfiles_especiales(tipo,nombre,pais,provincia,ciudad,organizacion)
   values(datos->>'tipo',trim(datos->>'nombre'),upper(trim(datos->>'pais')),trim(datos->>'provincia'),trim(datos->>'ciudad'),case when datos->>'tipo'='rescatista' then datos->>'organizacion' else '' end)
   returning id into perfil;
   insert into public.perfiles_especiales_privados(id,contacto,notas) values(perfil,'','');
   return jsonb_build_object('perfil_id',perfil);
 elsif accion='crear' then
   perfil := (datos->>'perfil_id')::uuid; v_correo := lower(trim(datos->>'correo')); token := datos->>'token';
   if v_correo is null or char_length(v_correo)>254 or v_correo !~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+ or token is null or token !~ '^[0-9a-f]{64} then raise exception 'Correo o invitación inválidos.'; end if;
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found then raise exception 'Ficha inexistente o archivada.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Usá el alta veterinaria'; end if;
   update mimo_v12_privado.invitaciones i set revocado_en=now() where i.perfil_id=perfil and i.correo=v_correo and i.usado_en is null and i.revocado_en is null;
   insert into mimo_v12_privado.invitaciones(perfil_id,correo,huella,creado_por) values(perfil,v_correo,sha256(convert_to(token,'UTF8')),u) returning * into inv;
   return jsonb_build_object('id',inv.id,'vence_en',inv.vence_en);
 elsif accion='aceptar' then
   token := datos->>'token';
   if token is null or token !~ '^[0-9a-f]{64} then raise exception 'Invitación inválida.'; end if;
   -- Bloqueo en el mismo orden que crear: primero ficha, luego invitación.
   select i.perfil_id into perfil from mimo_v12_privado.invitaciones i where i.huella=sha256(convert_to(token,'UTF8')) and i.finalidad='responsable';
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found then raise exception 'Invitación inválida, vencida o revocada.'; end if;
   update mimo_v12_privado.invitaciones i set usado_en=now(),usado_por=u
    where i.huella=sha256(convert_to(token,'UTF8')) and i.finalidad='responsable' and i.correo=correo_actual and i.usado_en is null and i.revocado_en is null and i.vence_en>now() returning * into inv;
   if not found then raise exception 'Invitación inválida, vencida, usada, revocada o destinada a otro correo.'; end if;
   insert into mimo_v12_privado.responsables(perfil_id,usuario_id) values(inv.perfil_id,u) on conflict do nothing;
   return jsonb_build_object('perfil_id',inv.perfil_id);
 elsif accion='mis_perfiles' then
   select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'nombre',p.nombre,'tipo',p.tipo,'estado',p.estado,'zona',p.zona,'especies',p.especies,'descripcion',p.descripcion) order by p.nombre),'[]'::jsonb) into salida
   from public.perfiles_especiales p join mimo_v12_privado.responsables r on r.perfil_id=p.id where r.usuario_id=u and p.estado<>'Archivado';
   return salida;
 elsif accion='proponer' then
   perfil := (datos->>'perfil_id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found or not exists(select 1 from mimo_v12_privado.responsables r where r.perfil_id=perfil and r.usuario_id=u) then raise exception 'No administrás esta ficha.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Editá la ficha desde el alta veterinaria'; end if;
   insert into mimo_v12_privado.propuestas(perfil_id,autor_id,zona,especies,descripcion) values(perfil,u,coalesce(datos->>'zona',''),coalesce(datos->>'especies',''),coalesce(datos->>'descripcion',''));
   return jsonb_build_object('ok',true);
 elsif accion='listar_admin' then
   return jsonb_build_object(
    'fichas',(select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'nombre',p.nombre,'tipo',p.tipo,'estado',p.estado) order by p.nombre),'[]'::jsonb) from public.perfiles_especiales p),
    'invitaciones',(select coalesce(jsonb_agg(jsonb_build_object('id',i.id,'perfil_id',i.perfil_id,'nombre',p.nombre,'correo',i.correo,'vence_en',i.vence_en,'estado',case when i.usado_en is not null then 'Usada' when i.revocado_en is not null then 'Revocada' when i.vence_en<=now() then 'Vencida' else 'Pendiente' end) order by i.creado_en desc),'[]'::jsonb) from mimo_v12_privado.invitaciones i join public.perfiles_especiales p on p.id=i.perfil_id where i.finalidad='responsable'),
    'responsables',(select coalesce(jsonb_agg(jsonb_build_object('perfil_id',r.perfil_id,'usuario_id',r.usuario_id,'nombre',p.nombre,'correo',a.email)),'[]'::jsonb) from mimo_v12_privado.responsables r join public.perfiles_especiales p on p.id=r.perfil_id join auth.users a on a.id=r.usuario_id),
    'propuestas',(select coalesce(jsonb_agg(jsonb_build_object('id',s.id,'nombre',p.nombre,'zona',s.zona,'especies',s.especies,'descripcion',s.descripcion,'estado',s.estado) order by s.creado_en desc),'[]'::jsonb) from mimo_v12_privado.propuestas s join public.perfiles_especiales p on p.id=s.perfil_id where s.estado='Pendiente'));
 elsif accion='revocar' then
   update mimo_v12_privado.invitaciones set revocado_en=now() where id=(datos->>'id')::uuid and finalidad='responsable' and usado_en is null and revocado_en is null;
   if not found then raise exception 'La invitación ya no está pendiente.'; end if;
 elsif accion='quitar' then
   perfil := (datos->>'perfil_id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil for update;
   delete from mimo_v12_privado.responsables r where r.perfil_id=perfil and r.usuario_id=(datos->>'usuario_id')::uuid;
   update mimo_v12_privado.invitaciones i set revocado_en=now() where i.perfil_id=perfil and i.usado_en is null and i.revocado_en is null and i.correo=(select lower(a.email) from auth.users a where a.id=(datos->>'usuario_id')::uuid);
   update mimo_v12_privado.propuestas s set estado='Rechazada',revisado_en=now() where s.perfil_id=perfil and s.autor_id=(datos->>'usuario_id')::uuid and s.estado='Pendiente';
 elsif accion='revisar' then
   select s.perfil_id into perfil from mimo_v12_privado.propuestas s where s.id=(datos->>'id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil for update;
   select * into prop from mimo_v12_privado.propuestas s where s.id=(datos->>'id')::uuid and s.estado='Pendiente' for update;
   if not found then raise exception 'Propuesta ya revisada o inexistente.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Revisá la ficha desde el alta veterinaria'; end if;
   if datos->>'decision'='Aprobada' then
     update public.perfiles_especiales p set zona=prop.zona,especies=prop.especies,descripcion=prop.descripcion,actualizado_en=now() where p.id=prop.perfil_id and p.estado<>'Archivado';
     if not found then raise exception 'La ficha está archivada.'; end if;
   elsif datos->>'decision' is distinct from 'Rechazada' then raise exception 'Decisión inválida.'; end if;
   update mimo_v12_privado.propuestas set estado=datos->>'decision',revisado_en=now() where id=prop.id;
 else raise exception 'Operación inválida.';
 end if;
 return jsonb_build_object('ok',true);
end; $function$;
commit;
 or char_length(prof->>'nombre')>100 or char_length(prof->>'matricula')>80 or char_length((prof->>'jurisdiccion')||' · '||(prof->>'entidad'))>180 or char_length(prof->>'provincia')>100 or char_length(prof->>'localidad')>100 or char_length(coalesce(prof->>'cobertura',''))>300 or char_length(prof->>'especies')>300 or char_length(coalesce(prof->>'especialidades',''))>300 then raise exception 'Revisá la extensión de los campos profesionales'; end if;
   if pc and not mimo_v12_privado.vet_completo(clin,array['nombre','direccion','pais','provincia','localidad','servicios']) then raise exception 'Completá la clínica si solicitás publicarla'; end if;
   if pe and (not mimo_v12_privado.vet_completo(est,array['servicios','especies','tamanos','modalidad']) or not mimo_v12_privado.vet_completo(clin,array['nombre','direccion','pais','provincia','localidad'])) then raise exception 'Completá la estética y su establecimiento si solicitás publicarla'; end if;
  end if;
  if coalesce(clin->>'lat','')<>'' or coalesce(clin->>'lng','')<>'' then
   if coalesce(clin->>'lat','') !~ '^-?[0-9]+(\.[0-9]+)?$' or coalesce(clin->>'lng','') !~ '^-?[0-9]+(\.[0-9]+)?$' then raise exception 'Coordenadas inválidas'; end if;
   if abs((clin->>'lat')::numeric)>90 or abs((clin->>'lng')::numeric)>180 then raise exception 'Coordenadas inválidas'; end if;
  end if;
  insert into mimo_v12_privado.vet_personal(perfil_id,datos) values(p,personal) on conflict on constraint vet_personal_pkey do update set datos=excluded.datos;
  update mimo_v12_privado.vet_alta a set profesional=prof,solicita=pp,estado=case when enviar then 'pendiente' else 'borrador' end,verificado_en=null,actualizado_en=now() where a.perfil_id=p;
  -- Solo la ficha gestionada por este flujo pasa a revisión. No borra reservas ni datos históricos.
  update public.perfiles_especiales f set estado='Borrador',autorizado=false,actualizado_en=now() where f.id=p;
  insert into mimo_v12_privado.vet_clinicas(perfil_id,datos,activa,solicita,estado) values(p,clin,tc,pc,case when enviar and pc then 'pendiente' else 'borrador' end) on conflict on constraint vet_clinicas_perfil_id_key do update set datos=excluded.datos,activa=excluded.activa,solicita=excluded.solicita,estado=excluded.estado returning id into cid;
  insert into mimo_v12_privado.vet_esteticas(clinica_id,datos,activa,solicita,estado) values(cid,est,te,pe,case when enviar and pe then 'pendiente' else 'borrador' end) on conflict on constraint vet_esteticas_clinica_id_key do update set datos=excluded.datos,activa=excluded.activa,solicita=excluded.solicita,estado=excluded.estado;
  return mimo_v12_privado.vet_datos(p)||jsonb_build_object('correo',correo);
 elsif accion='revisar' then
  destino:=datos->>'entidad';decision:=datos->>'decision';nota:=btrim(coalesce(datos->>'nota',''));
  if destino not in ('profesional','clinica','estetica') or decision not in ('aprobado','rechazado','suspendido') or char_length(nota) not between 1 and 1200 then raise exception 'Decisión inválida o sin motivo'; end if;
  if v.titular is null or not exists(select 1 from mimo_v12_privado.responsables r where r.perfil_id=p and r.usuario_id=v.titular) or v.titular=u then raise exception 'No se puede revisar esta ficha'; end if;
  if destino='profesional' then
   if decision='aprobado' and (v.estado<>'pendiente' or coalesce((datos->>'matricula_comprobada')::boolean,false) is not true) then raise exception 'Requiere matrícula comprobada y ficha pendiente'; end if;
   prof:=v.profesional;
   update mimo_v12_privado.vet_alta a set estado=decision,verificado_en=case when decision='aprobado' then now() else null end,actualizado_en=now() where a.perfil_id=p;
   if decision='aprobado' then
    update public.perfiles_especiales f set nombre=prof->>'nombre',pais=prof->>'pais',provincia=prof->>'provincia',ciudad=prof->>'localidad',zona=coalesce(prof->>'cobertura',''),especies=prof->>'especies',matricula=prof->>'matricula',autoridad=(prof->>'jurisdiccion')||' · '||(prof->>'entidad'),especialidad=coalesce(prof->>'especialidades',''),descripcion=coalesce(prof->>'descripcion',''),estado=case when v.solicita then 'Publicado local' else 'Borrador' end,autorizado=v.solicita,actualizado_en=now() where f.id=p;
   else update public.perfiles_especiales f set estado='Borrador',autorizado=false,actualizado_en=now() where f.id=p; end if;
  elsif destino='clinica' then
   update mimo_v12_privado.vet_clinicas c set estado=decision where c.perfil_id=p and (decision<>'aprobado' or (c.estado='pendiente' and c.activa and c.solicita and mimo_v12_privado.vet_aprobado(p)));
   if not found then raise exception 'Clínica no pendiente o profesional no aprobado'; end if;
  else
   update mimo_v12_privado.vet_esteticas e set estado=decision from mimo_v12_privado.vet_clinicas c where c.perfil_id=p and e.clinica_id=c.id and (decision<>'aprobado' or (e.estado='pendiente' and e.activa and e.solicita and c.activa and mimo_v12_privado.vet_aprobado(p)));
   if not found then raise exception 'Estética no pendiente o profesional no aprobado'; end if;
  end if;
  insert into mimo_v12_privado.vet_auditoria(perfil_id,actor,accion,nota) values(p,u,destino||':'||decision,nota);
  return jsonb_build_object('ok',true);
 end if;
 raise exception 'Operación inválida';
end $$;
-- Evita publicación por el editor institucional anterior mientras no exista aprobación.
create or replace function mimo_v12_privado.vet_proteger_publicacion()
returns trigger language plpgsql security definer set search_path='' as $$
begin
 if new.estado='Publicado local' and exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=new.id) and not exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=new.id and a.solicita and mimo_v12_privado.vet_aprobado(new.id) and new.tipo='veterinario' and new.autorizado and a.profesional->>'matricula'=new.matricula and a.profesional->>'nombre'=new.nombre and ((a.profesional->>'jurisdiccion')||' · '||(a.profesional->>'entidad'))=new.autoridad and a.profesional->>'pais'=new.pais and a.profesional->>'provincia'=new.provincia and a.profesional->>'localidad'=new.ciudad and a.profesional->>'especies'=new.especies and coalesce(a.profesional->>'cobertura','')=new.zona and coalesce(a.profesional->>'especialidades','')=new.especialidad and coalesce(a.profesional->>'descripcion','')=new.descripcion) then raise exception 'La ficha veterinaria requiere revisión y consentimiento'; end if;
 return new;
end $$;
create trigger vet_proteger_publicacion before update on public.perfiles_especiales for each row execute function mimo_v12_privado.vet_proteger_publicacion();
-- Si se retira un responsable, retirar la ficha del directorio sin borrar sus datos.
create or replace function mimo_v12_privado.vet_retira_responsable()
returns trigger language plpgsql security definer set search_path='' as $
begin
 if exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=old.perfil_id and a.titular=old.usuario_id) then
  update mimo_v12_privado.vet_alta a set estado='suspendido',verificado_en=null,actualizado_en=now() where a.perfil_id=old.perfil_id;
  update public.perfiles_especiales f set estado='Borrador',autorizado=false where f.id=old.perfil_id and f.estado<>'Archivado';
  insert into mimo_v12_privado.vet_auditoria(perfil_id,actor,accion) select old.perfil_id,coalesce(auth.uid(),old.usuario_id),'retirar_responsable';
 end if;
 return old;
end $;
create trigger vet_retira_responsable after delete on mimo_v12_privado.responsables for each row execute function mimo_v12_privado.vet_retira_responsable();
revoke all on function mimo_v12_privado.vet_retira_responsable() from public,anon,authenticated;
create or replace function public.mimo_vet_v1(accion text,datos jsonb default '{}'::jsonb)
returns jsonb language sql set search_path='' as $$ select mimo_v12_privado.vet_operar(accion,datos) $$;
revoke all on function mimo_v12_privado.vet_confirmado(),mimo_v12_privado.vet_admin(),mimo_v12_privado.vet_titular(uuid),mimo_v12_privado.vet_aprobado(uuid),mimo_v12_privado.vet_campos(jsonb,text[]),mimo_v12_privado.vet_completo(jsonb,text[]),mimo_v12_privado.vet_datos(uuid),mimo_v12_privado.vet_operar(text,jsonb),mimo_v12_privado.vet_proteger_publicacion() from public,anon,authenticated;
revoke all on function public.mimo_vet_v1(text,jsonb) from public,anon;
grant execute on function mimo_v12_privado.vet_operar(text,jsonb),public.mimo_vet_v1(text,jsonb) to authenticated;
-- Conserva la API institucional y excluye el circuito veterinario de las operaciones antiguas.
CREATE OR REPLACE FUNCTION mimo_v12_privado.operar(accion text, datos jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
 u uuid := auth.uid();
 correo_actual text;
 admin boolean;
 perfil uuid;
 v_correo text;
 token text;
 inv mimo_v12_privado.invitaciones%rowtype;
 prop mimo_v12_privado.propuestas%rowtype;
 salida jsonb;
begin
 select lower(a.email) into correo_actual from auth.users a
 where a.id=u and a.email_confirmed_at is not null and a.deleted_at is null and a.is_anonymous is not true;
 if u is null or correo_actual is null then raise exception 'Necesitás una cuenta con correo confirmado.'; end if;
 select exists(select 1 from public.permisos p where p.usuario_id=u and p.rol in ('administrador','superadministrador')) into admin;
 if accion in ('crear','listar_admin','revocar','quitar','revisar','crear_ficha') and not admin then raise exception 'Acceso administrativo requerido.'; end if;
 if accion='crear_ficha' then
   insert into public.perfiles_especiales(tipo,nombre,pais,provincia,ciudad,organizacion)
   values(datos->>'tipo',trim(datos->>'nombre'),upper(trim(datos->>'pais')),trim(datos->>'provincia'),trim(datos->>'ciudad'),case when datos->>'tipo'='rescatista' then datos->>'organizacion' else '' end)
   returning id into perfil;
   insert into public.perfiles_especiales_privados(id,contacto,notas) values(perfil,'','');
   return jsonb_build_object('perfil_id',perfil);
 elsif accion='crear' then
   perfil := (datos->>'perfil_id')::uuid; v_correo := lower(trim(datos->>'correo')); token := datos->>'token';
   if v_correo is null or char_length(v_correo)>254 or v_correo !~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+ or token is null or token !~ '^[0-9a-f]{64} then raise exception 'Correo o invitación inválidos.'; end if;
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found then raise exception 'Ficha inexistente o archivada.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Usá el alta veterinaria'; end if;
   update mimo_v12_privado.invitaciones i set revocado_en=now() where i.perfil_id=perfil and i.correo=v_correo and i.usado_en is null and i.revocado_en is null;
   insert into mimo_v12_privado.invitaciones(perfil_id,correo,huella,creado_por) values(perfil,v_correo,sha256(convert_to(token,'UTF8')),u) returning * into inv;
   return jsonb_build_object('id',inv.id,'vence_en',inv.vence_en);
 elsif accion='aceptar' then
   token := datos->>'token';
   if token is null or token !~ '^[0-9a-f]{64} then raise exception 'Invitación inválida.'; end if;
   -- Bloqueo en el mismo orden que crear: primero ficha, luego invitación.
   select i.perfil_id into perfil from mimo_v12_privado.invitaciones i where i.huella=sha256(convert_to(token,'UTF8')) and i.finalidad='responsable';
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found then raise exception 'Invitación inválida, vencida o revocada.'; end if;
   update mimo_v12_privado.invitaciones i set usado_en=now(),usado_por=u
    where i.huella=sha256(convert_to(token,'UTF8')) and i.finalidad='responsable' and i.correo=correo_actual and i.usado_en is null and i.revocado_en is null and i.vence_en>now() returning * into inv;
   if not found then raise exception 'Invitación inválida, vencida, usada, revocada o destinada a otro correo.'; end if;
   insert into mimo_v12_privado.responsables(perfil_id,usuario_id) values(inv.perfil_id,u) on conflict do nothing;
   return jsonb_build_object('perfil_id',inv.perfil_id);
 elsif accion='mis_perfiles' then
   select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'nombre',p.nombre,'tipo',p.tipo,'estado',p.estado,'zona',p.zona,'especies',p.especies,'descripcion',p.descripcion) order by p.nombre),'[]'::jsonb) into salida
   from public.perfiles_especiales p join mimo_v12_privado.responsables r on r.perfil_id=p.id where r.usuario_id=u and p.estado<>'Archivado';
   return salida;
 elsif accion='proponer' then
   perfil := (datos->>'perfil_id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found or not exists(select 1 from mimo_v12_privado.responsables r where r.perfil_id=perfil and r.usuario_id=u) then raise exception 'No administrás esta ficha.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Editá la ficha desde el alta veterinaria'; end if;
   insert into mimo_v12_privado.propuestas(perfil_id,autor_id,zona,especies,descripcion) values(perfil,u,coalesce(datos->>'zona',''),coalesce(datos->>'especies',''),coalesce(datos->>'descripcion',''));
   return jsonb_build_object('ok',true);
 elsif accion='listar_admin' then
   return jsonb_build_object(
    'fichas',(select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'nombre',p.nombre,'tipo',p.tipo,'estado',p.estado) order by p.nombre),'[]'::jsonb) from public.perfiles_especiales p),
    'invitaciones',(select coalesce(jsonb_agg(jsonb_build_object('id',i.id,'perfil_id',i.perfil_id,'nombre',p.nombre,'correo',i.correo,'vence_en',i.vence_en,'estado',case when i.usado_en is not null then 'Usada' when i.revocado_en is not null then 'Revocada' when i.vence_en<=now() then 'Vencida' else 'Pendiente' end) order by i.creado_en desc),'[]'::jsonb) from mimo_v12_privado.invitaciones i join public.perfiles_especiales p on p.id=i.perfil_id where i.finalidad='responsable'),
    'responsables',(select coalesce(jsonb_agg(jsonb_build_object('perfil_id',r.perfil_id,'usuario_id',r.usuario_id,'nombre',p.nombre,'correo',a.email)),'[]'::jsonb) from mimo_v12_privado.responsables r join public.perfiles_especiales p on p.id=r.perfil_id join auth.users a on a.id=r.usuario_id),
    'propuestas',(select coalesce(jsonb_agg(jsonb_build_object('id',s.id,'nombre',p.nombre,'zona',s.zona,'especies',s.especies,'descripcion',s.descripcion,'estado',s.estado) order by s.creado_en desc),'[]'::jsonb) from mimo_v12_privado.propuestas s join public.perfiles_especiales p on p.id=s.perfil_id where s.estado='Pendiente'));
 elsif accion='revocar' then
   update mimo_v12_privado.invitaciones set revocado_en=now() where id=(datos->>'id')::uuid and finalidad='responsable' and usado_en is null and revocado_en is null;
   if not found then raise exception 'La invitación ya no está pendiente.'; end if;
 elsif accion='quitar' then
   perfil := (datos->>'perfil_id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil for update;
   delete from mimo_v12_privado.responsables r where r.perfil_id=perfil and r.usuario_id=(datos->>'usuario_id')::uuid;
   update mimo_v12_privado.invitaciones i set revocado_en=now() where i.perfil_id=perfil and i.usado_en is null and i.revocado_en is null and i.correo=(select lower(a.email) from auth.users a where a.id=(datos->>'usuario_id')::uuid);
   update mimo_v12_privado.propuestas s set estado='Rechazada',revisado_en=now() where s.perfil_id=perfil and s.autor_id=(datos->>'usuario_id')::uuid and s.estado='Pendiente';
 elsif accion='revisar' then
   select s.perfil_id into perfil from mimo_v12_privado.propuestas s where s.id=(datos->>'id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil for update;
   select * into prop from mimo_v12_privado.propuestas s where s.id=(datos->>'id')::uuid and s.estado='Pendiente' for update;
   if not found then raise exception 'Propuesta ya revisada o inexistente.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Revisá la ficha desde el alta veterinaria'; end if;
   if datos->>'decision'='Aprobada' then
     update public.perfiles_especiales p set zona=prop.zona,especies=prop.especies,descripcion=prop.descripcion,actualizado_en=now() where p.id=prop.perfil_id and p.estado<>'Archivado';
     if not found then raise exception 'La ficha está archivada.'; end if;
   elsif datos->>'decision' is distinct from 'Rechazada' then raise exception 'Decisión inválida.'; end if;
   update mimo_v12_privado.propuestas set estado=datos->>'decision',revisado_en=now() where id=prop.id;
 else raise exception 'Operación inválida.';
 end if;
 return jsonb_build_object('ok',true);
end; $function$;
commit;
) then raise exception 'Completá la clínica si solicitás publicarla'; end if;
   if pe and (not mimo_v12_privado.vet_completo(est,array['servicios','especies','tamanos','modalidad']) or not mimo_v12_privado.vet_completo(clin,array['nombre','direccion','pais','provincia','localidad'])) then raise exception 'Completá la estética y su establecimiento si solicitás publicarla'; end if;
  end if;
  if coalesce(clin->>'lat','')<>'' or coalesce(clin->>'lng','')<>'' then
   if coalesce(clin->>'lat','') !~ '^-?[0-9]+(\.[0-9]+)?$' or coalesce(clin->>'lng','') !~ '^-?[0-9]+(\.[0-9]+)?$' then raise exception 'Coordenadas inválidas'; end if;
   if abs((clin->>'lat')::numeric)>90 or abs((clin->>'lng')::numeric)>180 then raise exception 'Coordenadas inválidas'; end if;
  end if;
  insert into mimo_v12_privado.vet_personal(perfil_id,datos) values(p,personal) on conflict on constraint vet_personal_pkey do update set datos=excluded.datos;
  update mimo_v12_privado.vet_alta a set profesional=prof,solicita=pp,estado=case when enviar then 'pendiente' else 'borrador' end,verificado_en=null,actualizado_en=now() where a.perfil_id=p;
  -- Solo la ficha gestionada por este flujo pasa a revisión. No borra reservas ni datos históricos.
  update public.perfiles_especiales f set estado='Borrador',autorizado=false,actualizado_en=now() where f.id=p;
  insert into mimo_v12_privado.vet_clinicas(perfil_id,datos,activa,solicita,estado) values(p,clin,tc,pc,case when enviar and pc then 'pendiente' else 'borrador' end) on conflict on constraint vet_clinicas_perfil_id_key do update set datos=excluded.datos,activa=excluded.activa,solicita=excluded.solicita,estado=excluded.estado returning id into cid;
  insert into mimo_v12_privado.vet_esteticas(clinica_id,datos,activa,solicita,estado) values(cid,est,te,pe,case when enviar and pe then 'pendiente' else 'borrador' end) on conflict on constraint vet_esteticas_clinica_id_key do update set datos=excluded.datos,activa=excluded.activa,solicita=excluded.solicita,estado=excluded.estado;
  return mimo_v12_privado.vet_datos(p)||jsonb_build_object('correo',correo);
 elsif accion='revisar' then
  destino:=datos->>'entidad';decision:=datos->>'decision';nota:=btrim(coalesce(datos->>'nota',''));
  if destino not in ('profesional','clinica','estetica') or decision not in ('aprobado','rechazado','suspendido') or char_length(nota) not between 1 and 1200 then raise exception 'Decisión inválida o sin motivo'; end if;
  if v.titular is null or not exists(select 1 from mimo_v12_privado.responsables r where r.perfil_id=p and r.usuario_id=v.titular) or v.titular=u then raise exception 'No se puede revisar esta ficha'; end if;
  if destino='profesional' then
   if decision='aprobado' and (v.estado<>'pendiente' or coalesce((datos->>'matricula_comprobada')::boolean,false) is not true) then raise exception 'Requiere matrícula comprobada y ficha pendiente'; end if;
   prof:=v.profesional;
   update mimo_v12_privado.vet_alta a set estado=decision,verificado_en=case when decision='aprobado' then now() else null end,actualizado_en=now() where a.perfil_id=p;
   if decision='aprobado' then
    update public.perfiles_especiales f set nombre=prof->>'nombre',pais=prof->>'pais',provincia=prof->>'provincia',ciudad=prof->>'localidad',zona=coalesce(prof->>'cobertura',''),especies=prof->>'especies',matricula=prof->>'matricula',autoridad=(prof->>'jurisdiccion')||' · '||(prof->>'entidad'),especialidad=coalesce(prof->>'especialidades',''),descripcion=coalesce(prof->>'descripcion',''),estado=case when v.solicita then 'Publicado local' else 'Borrador' end,autorizado=v.solicita,actualizado_en=now() where f.id=p;
   else update public.perfiles_especiales f set estado='Borrador',autorizado=false,actualizado_en=now() where f.id=p; end if;
  elsif destino='clinica' then
   update mimo_v12_privado.vet_clinicas c set estado=decision where c.perfil_id=p and (decision<>'aprobado' or (c.estado='pendiente' and c.activa and c.solicita and mimo_v12_privado.vet_aprobado(p)));
   if not found then raise exception 'Clínica no pendiente o profesional no aprobado'; end if;
  else
   update mimo_v12_privado.vet_esteticas e set estado=decision from mimo_v12_privado.vet_clinicas c where c.perfil_id=p and e.clinica_id=c.id and (decision<>'aprobado' or (e.estado='pendiente' and e.activa and e.solicita and c.activa and mimo_v12_privado.vet_aprobado(p)));
   if not found then raise exception 'Estética no pendiente o profesional no aprobado'; end if;
  end if;
  insert into mimo_v12_privado.vet_auditoria(perfil_id,actor,accion,nota) values(p,u,destino||':'||decision,nota);
  return jsonb_build_object('ok',true);
 end if;
 raise exception 'Operación inválida';
end $$;
-- Evita publicación por el editor institucional anterior mientras no exista aprobación.
create or replace function mimo_v12_privado.vet_proteger_publicacion()
returns trigger language plpgsql security definer set search_path='' as $$
begin
 if new.estado='Publicado local' and exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=new.id) and not exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=new.id and a.solicita and mimo_v12_privado.vet_aprobado(new.id) and new.tipo='veterinario' and new.autorizado and a.profesional->>'matricula'=new.matricula and a.profesional->>'nombre'=new.nombre and ((a.profesional->>'jurisdiccion')||' · '||(a.profesional->>'entidad'))=new.autoridad and a.profesional->>'pais'=new.pais and a.profesional->>'provincia'=new.provincia and a.profesional->>'localidad'=new.ciudad and a.profesional->>'especies'=new.especies and coalesce(a.profesional->>'cobertura','')=new.zona and coalesce(a.profesional->>'especialidades','')=new.especialidad and coalesce(a.profesional->>'descripcion','')=new.descripcion) then raise exception 'La ficha veterinaria requiere revisión y consentimiento'; end if;
 return new;
end $$;
create trigger vet_proteger_publicacion before update on public.perfiles_especiales for each row execute function mimo_v12_privado.vet_proteger_publicacion();
-- Si se retira un responsable, retirar la ficha del directorio sin borrar sus datos.
create or replace function mimo_v12_privado.vet_retira_responsable()
returns trigger language plpgsql security definer set search_path='' as $
begin
 if exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=old.perfil_id and a.titular=old.usuario_id) then
  update mimo_v12_privado.vet_alta a set estado='suspendido',verificado_en=null,actualizado_en=now() where a.perfil_id=old.perfil_id;
  update public.perfiles_especiales f set estado='Borrador',autorizado=false where f.id=old.perfil_id and f.estado<>'Archivado';
  insert into mimo_v12_privado.vet_auditoria(perfil_id,actor,accion) select old.perfil_id,coalesce(auth.uid(),old.usuario_id),'retirar_responsable';
 end if;
 return old;
end $;
create trigger vet_retira_responsable after delete on mimo_v12_privado.responsables for each row execute function mimo_v12_privado.vet_retira_responsable();
revoke all on function mimo_v12_privado.vet_retira_responsable() from public,anon,authenticated;
create or replace function public.mimo_vet_v1(accion text,datos jsonb default '{}'::jsonb)
returns jsonb language sql set search_path='' as $$ select mimo_v12_privado.vet_operar(accion,datos) $$;
revoke all on function mimo_v12_privado.vet_confirmado(),mimo_v12_privado.vet_admin(),mimo_v12_privado.vet_titular(uuid),mimo_v12_privado.vet_aprobado(uuid),mimo_v12_privado.vet_campos(jsonb,text[]),mimo_v12_privado.vet_completo(jsonb,text[]),mimo_v12_privado.vet_datos(uuid),mimo_v12_privado.vet_operar(text,jsonb),mimo_v12_privado.vet_proteger_publicacion() from public,anon,authenticated;
revoke all on function public.mimo_vet_v1(text,jsonb) from public,anon;
grant execute on function mimo_v12_privado.vet_operar(text,jsonb),public.mimo_vet_v1(text,jsonb) to authenticated;
-- Conserva la API institucional y excluye el circuito veterinario de las operaciones antiguas.
CREATE OR REPLACE FUNCTION mimo_v12_privado.operar(accion text, datos jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
 u uuid := auth.uid();
 correo_actual text;
 admin boolean;
 perfil uuid;
 v_correo text;
 token text;
 inv mimo_v12_privado.invitaciones%rowtype;
 prop mimo_v12_privado.propuestas%rowtype;
 salida jsonb;
begin
 select lower(a.email) into correo_actual from auth.users a
 where a.id=u and a.email_confirmed_at is not null and a.deleted_at is null and a.is_anonymous is not true;
 if u is null or correo_actual is null then raise exception 'Necesitás una cuenta con correo confirmado.'; end if;
 select exists(select 1 from public.permisos p where p.usuario_id=u and p.rol in ('administrador','superadministrador')) into admin;
 if accion in ('crear','listar_admin','revocar','quitar','revisar','crear_ficha') and not admin then raise exception 'Acceso administrativo requerido.'; end if;
 if accion='crear_ficha' then
   insert into public.perfiles_especiales(tipo,nombre,pais,provincia,ciudad,organizacion)
   values(datos->>'tipo',trim(datos->>'nombre'),upper(trim(datos->>'pais')),trim(datos->>'provincia'),trim(datos->>'ciudad'),case when datos->>'tipo'='rescatista' then datos->>'organizacion' else '' end)
   returning id into perfil;
   insert into public.perfiles_especiales_privados(id,contacto,notas) values(perfil,'','');
   return jsonb_build_object('perfil_id',perfil);
 elsif accion='crear' then
   perfil := (datos->>'perfil_id')::uuid; v_correo := lower(trim(datos->>'correo')); token := datos->>'token';
   if v_correo is null or char_length(v_correo)>254 or v_correo !~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+ or token is null or token !~ '^[0-9a-f]{64} then raise exception 'Correo o invitación inválidos.'; end if;
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found then raise exception 'Ficha inexistente o archivada.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Usá el alta veterinaria'; end if;
   update mimo_v12_privado.invitaciones i set revocado_en=now() where i.perfil_id=perfil and i.correo=v_correo and i.usado_en is null and i.revocado_en is null;
   insert into mimo_v12_privado.invitaciones(perfil_id,correo,huella,creado_por) values(perfil,v_correo,sha256(convert_to(token,'UTF8')),u) returning * into inv;
   return jsonb_build_object('id',inv.id,'vence_en',inv.vence_en);
 elsif accion='aceptar' then
   token := datos->>'token';
   if token is null or token !~ '^[0-9a-f]{64} then raise exception 'Invitación inválida.'; end if;
   -- Bloqueo en el mismo orden que crear: primero ficha, luego invitación.
   select i.perfil_id into perfil from mimo_v12_privado.invitaciones i where i.huella=sha256(convert_to(token,'UTF8')) and i.finalidad='responsable';
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found then raise exception 'Invitación inválida, vencida o revocada.'; end if;
   update mimo_v12_privado.invitaciones i set usado_en=now(),usado_por=u
    where i.huella=sha256(convert_to(token,'UTF8')) and i.finalidad='responsable' and i.correo=correo_actual and i.usado_en is null and i.revocado_en is null and i.vence_en>now() returning * into inv;
   if not found then raise exception 'Invitación inválida, vencida, usada, revocada o destinada a otro correo.'; end if;
   insert into mimo_v12_privado.responsables(perfil_id,usuario_id) values(inv.perfil_id,u) on conflict do nothing;
   return jsonb_build_object('perfil_id',inv.perfil_id);
 elsif accion='mis_perfiles' then
   select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'nombre',p.nombre,'tipo',p.tipo,'estado',p.estado,'zona',p.zona,'especies',p.especies,'descripcion',p.descripcion) order by p.nombre),'[]'::jsonb) into salida
   from public.perfiles_especiales p join mimo_v12_privado.responsables r on r.perfil_id=p.id where r.usuario_id=u and p.estado<>'Archivado';
   return salida;
 elsif accion='proponer' then
   perfil := (datos->>'perfil_id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found or not exists(select 1 from mimo_v12_privado.responsables r where r.perfil_id=perfil and r.usuario_id=u) then raise exception 'No administrás esta ficha.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Editá la ficha desde el alta veterinaria'; end if;
   insert into mimo_v12_privado.propuestas(perfil_id,autor_id,zona,especies,descripcion) values(perfil,u,coalesce(datos->>'zona',''),coalesce(datos->>'especies',''),coalesce(datos->>'descripcion',''));
   return jsonb_build_object('ok',true);
 elsif accion='listar_admin' then
   return jsonb_build_object(
    'fichas',(select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'nombre',p.nombre,'tipo',p.tipo,'estado',p.estado) order by p.nombre),'[]'::jsonb) from public.perfiles_especiales p),
    'invitaciones',(select coalesce(jsonb_agg(jsonb_build_object('id',i.id,'perfil_id',i.perfil_id,'nombre',p.nombre,'correo',i.correo,'vence_en',i.vence_en,'estado',case when i.usado_en is not null then 'Usada' when i.revocado_en is not null then 'Revocada' when i.vence_en<=now() then 'Vencida' else 'Pendiente' end) order by i.creado_en desc),'[]'::jsonb) from mimo_v12_privado.invitaciones i join public.perfiles_especiales p on p.id=i.perfil_id where i.finalidad='responsable'),
    'responsables',(select coalesce(jsonb_agg(jsonb_build_object('perfil_id',r.perfil_id,'usuario_id',r.usuario_id,'nombre',p.nombre,'correo',a.email)),'[]'::jsonb) from mimo_v12_privado.responsables r join public.perfiles_especiales p on p.id=r.perfil_id join auth.users a on a.id=r.usuario_id),
    'propuestas',(select coalesce(jsonb_agg(jsonb_build_object('id',s.id,'nombre',p.nombre,'zona',s.zona,'especies',s.especies,'descripcion',s.descripcion,'estado',s.estado) order by s.creado_en desc),'[]'::jsonb) from mimo_v12_privado.propuestas s join public.perfiles_especiales p on p.id=s.perfil_id where s.estado='Pendiente'));
 elsif accion='revocar' then
   update mimo_v12_privado.invitaciones set revocado_en=now() where id=(datos->>'id')::uuid and finalidad='responsable' and usado_en is null and revocado_en is null;
   if not found then raise exception 'La invitación ya no está pendiente.'; end if;
 elsif accion='quitar' then
   perfil := (datos->>'perfil_id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil for update;
   delete from mimo_v12_privado.responsables r where r.perfil_id=perfil and r.usuario_id=(datos->>'usuario_id')::uuid;
   update mimo_v12_privado.invitaciones i set revocado_en=now() where i.perfil_id=perfil and i.usado_en is null and i.revocado_en is null and i.correo=(select lower(a.email) from auth.users a where a.id=(datos->>'usuario_id')::uuid);
   update mimo_v12_privado.propuestas s set estado='Rechazada',revisado_en=now() where s.perfil_id=perfil and s.autor_id=(datos->>'usuario_id')::uuid and s.estado='Pendiente';
 elsif accion='revisar' then
   select s.perfil_id into perfil from mimo_v12_privado.propuestas s where s.id=(datos->>'id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil for update;
   select * into prop from mimo_v12_privado.propuestas s where s.id=(datos->>'id')::uuid and s.estado='Pendiente' for update;
   if not found then raise exception 'Propuesta ya revisada o inexistente.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Revisá la ficha desde el alta veterinaria'; end if;
   if datos->>'decision'='Aprobada' then
     update public.perfiles_especiales p set zona=prop.zona,especies=prop.especies,descripcion=prop.descripcion,actualizado_en=now() where p.id=prop.perfil_id and p.estado<>'Archivado';
     if not found then raise exception 'La ficha está archivada.'; end if;
   elsif datos->>'decision' is distinct from 'Rechazada' then raise exception 'Decisión inválida.'; end if;
   update mimo_v12_privado.propuestas set estado=datos->>'decision',revisado_en=now() where id=prop.id;
 else raise exception 'Operación inválida.';
 end if;
 return jsonb_build_object('ok',true);
end; $function$;
commit;
 or prof->>'pais' !~ '^[A-Z]{2} or char_length(prof->>'nombre')>100 or char_length(prof->>'matricula')>80 or char_length((prof->>'jurisdiccion')||' · '||(prof->>'entidad'))>180 or char_length(prof->>'provincia')>100 or char_length(prof->>'localidad')>100 or char_length(coalesce(prof->>'cobertura',''))>300 or char_length(prof->>'especies')>300 or char_length(coalesce(prof->>'especialidades',''))>300 then raise exception 'Revisá la extensión de los campos profesionales'; end if;
   if pc and not mimo_v12_privado.vet_completo(clin,array['nombre','direccion','pais','provincia','localidad','servicios']) then raise exception 'Completá la clínica si solicitás publicarla'; end if;
   if pe and (not mimo_v12_privado.vet_completo(est,array['servicios','especies','tamanos','modalidad']) or not mimo_v12_privado.vet_completo(clin,array['nombre','direccion','pais','provincia','localidad'])) then raise exception 'Completá la estética y su establecimiento si solicitás publicarla'; end if;
  end if;
  if coalesce(clin->>'lat','')<>'' or coalesce(clin->>'lng','')<>'' then
   if coalesce(clin->>'lat','') !~ '^-?[0-9]+(\.[0-9]+)?$' or coalesce(clin->>'lng','') !~ '^-?[0-9]+(\.[0-9]+)?$' then raise exception 'Coordenadas inválidas'; end if;
   if abs((clin->>'lat')::numeric)>90 or abs((clin->>'lng')::numeric)>180 then raise exception 'Coordenadas inválidas'; end if;
  end if;
  insert into mimo_v12_privado.vet_personal(perfil_id,datos) values(p,personal) on conflict on constraint vet_personal_pkey do update set datos=excluded.datos;
  update mimo_v12_privado.vet_alta a set profesional=prof,solicita=pp,estado=case when enviar then 'pendiente' else 'borrador' end,verificado_en=null,actualizado_en=now() where a.perfil_id=p;
  -- Solo la ficha gestionada por este flujo pasa a revisión. No borra reservas ni datos históricos.
  update public.perfiles_especiales f set estado='Borrador',autorizado=false,actualizado_en=now() where f.id=p;
  insert into mimo_v12_privado.vet_clinicas(perfil_id,datos,activa,solicita,estado) values(p,clin,tc,pc,case when enviar and pc then 'pendiente' else 'borrador' end) on conflict on constraint vet_clinicas_perfil_id_key do update set datos=excluded.datos,activa=excluded.activa,solicita=excluded.solicita,estado=excluded.estado returning id into cid;
  insert into mimo_v12_privado.vet_esteticas(clinica_id,datos,activa,solicita,estado) values(cid,est,te,pe,case when enviar and pe then 'pendiente' else 'borrador' end) on conflict on constraint vet_esteticas_clinica_id_key do update set datos=excluded.datos,activa=excluded.activa,solicita=excluded.solicita,estado=excluded.estado;
  return mimo_v12_privado.vet_datos(p)||jsonb_build_object('correo',correo);
 elsif accion='revisar' then
  destino:=datos->>'entidad';decision:=datos->>'decision';nota:=btrim(coalesce(datos->>'nota',''));
  if destino not in ('profesional','clinica','estetica') or decision not in ('aprobado','rechazado','suspendido') or char_length(nota) not between 1 and 1200 then raise exception 'Decisión inválida o sin motivo'; end if;
  if v.titular is null or not exists(select 1 from mimo_v12_privado.responsables r where r.perfil_id=p and r.usuario_id=v.titular) or v.titular=u then raise exception 'No se puede revisar esta ficha'; end if;
  if destino='profesional' then
   if decision='aprobado' and (v.estado<>'pendiente' or coalesce((datos->>'matricula_comprobada')::boolean,false) is not true) then raise exception 'Requiere matrícula comprobada y ficha pendiente'; end if;
   prof:=v.profesional;
   update mimo_v12_privado.vet_alta a set estado=decision,verificado_en=case when decision='aprobado' then now() else null end,actualizado_en=now() where a.perfil_id=p;
   if decision='aprobado' then
    update public.perfiles_especiales f set nombre=prof->>'nombre',pais=prof->>'pais',provincia=prof->>'provincia',ciudad=prof->>'localidad',zona=coalesce(prof->>'cobertura',''),especies=prof->>'especies',matricula=prof->>'matricula',autoridad=(prof->>'jurisdiccion')||' · '||(prof->>'entidad'),especialidad=coalesce(prof->>'especialidades',''),descripcion=coalesce(prof->>'descripcion',''),estado=case when v.solicita then 'Publicado local' else 'Borrador' end,autorizado=v.solicita,actualizado_en=now() where f.id=p;
   else update public.perfiles_especiales f set estado='Borrador',autorizado=false,actualizado_en=now() where f.id=p; end if;
  elsif destino='clinica' then
   update mimo_v12_privado.vet_clinicas c set estado=decision where c.perfil_id=p and (decision<>'aprobado' or (c.estado='pendiente' and c.activa and c.solicita and mimo_v12_privado.vet_aprobado(p)));
   if not found then raise exception 'Clínica no pendiente o profesional no aprobado'; end if;
  else
   update mimo_v12_privado.vet_esteticas e set estado=decision from mimo_v12_privado.vet_clinicas c where c.perfil_id=p and e.clinica_id=c.id and (decision<>'aprobado' or (e.estado='pendiente' and e.activa and e.solicita and c.activa and mimo_v12_privado.vet_aprobado(p)));
   if not found then raise exception 'Estética no pendiente o profesional no aprobado'; end if;
  end if;
  insert into mimo_v12_privado.vet_auditoria(perfil_id,actor,accion,nota) values(p,u,destino||':'||decision,nota);
  return jsonb_build_object('ok',true);
 end if;
 raise exception 'Operación inválida';
end $$;
-- Evita publicación por el editor institucional anterior mientras no exista aprobación.
create or replace function mimo_v12_privado.vet_proteger_publicacion()
returns trigger language plpgsql security definer set search_path='' as $$
begin
 if new.estado='Publicado local' and exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=new.id) and not exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=new.id and a.solicita and mimo_v12_privado.vet_aprobado(new.id) and new.tipo='veterinario' and new.autorizado and a.profesional->>'matricula'=new.matricula and a.profesional->>'nombre'=new.nombre and ((a.profesional->>'jurisdiccion')||' · '||(a.profesional->>'entidad'))=new.autoridad and a.profesional->>'pais'=new.pais and a.profesional->>'provincia'=new.provincia and a.profesional->>'localidad'=new.ciudad and a.profesional->>'especies'=new.especies and coalesce(a.profesional->>'cobertura','')=new.zona and coalesce(a.profesional->>'especialidades','')=new.especialidad and coalesce(a.profesional->>'descripcion','')=new.descripcion) then raise exception 'La ficha veterinaria requiere revisión y consentimiento'; end if;
 return new;
end $$;
create trigger vet_proteger_publicacion before update on public.perfiles_especiales for each row execute function mimo_v12_privado.vet_proteger_publicacion();
-- Si se retira un responsable, retirar la ficha del directorio sin borrar sus datos.
create or replace function mimo_v12_privado.vet_retira_responsable()
returns trigger language plpgsql security definer set search_path='' as $
begin
 if exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=old.perfil_id and a.titular=old.usuario_id) then
  update mimo_v12_privado.vet_alta a set estado='suspendido',verificado_en=null,actualizado_en=now() where a.perfil_id=old.perfil_id;
  update public.perfiles_especiales f set estado='Borrador',autorizado=false where f.id=old.perfil_id and f.estado<>'Archivado';
  insert into mimo_v12_privado.vet_auditoria(perfil_id,actor,accion) select old.perfil_id,coalesce(auth.uid(),old.usuario_id),'retirar_responsable';
 end if;
 return old;
end $;
create trigger vet_retira_responsable after delete on mimo_v12_privado.responsables for each row execute function mimo_v12_privado.vet_retira_responsable();
revoke all on function mimo_v12_privado.vet_retira_responsable() from public,anon,authenticated;
create or replace function public.mimo_vet_v1(accion text,datos jsonb default '{}'::jsonb)
returns jsonb language sql set search_path='' as $$ select mimo_v12_privado.vet_operar(accion,datos) $$;
revoke all on function mimo_v12_privado.vet_confirmado(),mimo_v12_privado.vet_admin(),mimo_v12_privado.vet_titular(uuid),mimo_v12_privado.vet_aprobado(uuid),mimo_v12_privado.vet_campos(jsonb,text[]),mimo_v12_privado.vet_completo(jsonb,text[]),mimo_v12_privado.vet_datos(uuid),mimo_v12_privado.vet_operar(text,jsonb),mimo_v12_privado.vet_proteger_publicacion() from public,anon,authenticated;
revoke all on function public.mimo_vet_v1(text,jsonb) from public,anon;
grant execute on function mimo_v12_privado.vet_operar(text,jsonb),public.mimo_vet_v1(text,jsonb) to authenticated;
-- Conserva la API institucional y excluye el circuito veterinario de las operaciones antiguas.
CREATE OR REPLACE FUNCTION mimo_v12_privado.operar(accion text, datos jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
 u uuid := auth.uid();
 correo_actual text;
 admin boolean;
 perfil uuid;
 v_correo text;
 token text;
 inv mimo_v12_privado.invitaciones%rowtype;
 prop mimo_v12_privado.propuestas%rowtype;
 salida jsonb;
begin
 select lower(a.email) into correo_actual from auth.users a
 where a.id=u and a.email_confirmed_at is not null and a.deleted_at is null and a.is_anonymous is not true;
 if u is null or correo_actual is null then raise exception 'Necesitás una cuenta con correo confirmado.'; end if;
 select exists(select 1 from public.permisos p where p.usuario_id=u and p.rol in ('administrador','superadministrador')) into admin;
 if accion in ('crear','listar_admin','revocar','quitar','revisar','crear_ficha') and not admin then raise exception 'Acceso administrativo requerido.'; end if;
 if accion='crear_ficha' then
   insert into public.perfiles_especiales(tipo,nombre,pais,provincia,ciudad,organizacion)
   values(datos->>'tipo',trim(datos->>'nombre'),upper(trim(datos->>'pais')),trim(datos->>'provincia'),trim(datos->>'ciudad'),case when datos->>'tipo'='rescatista' then datos->>'organizacion' else '' end)
   returning id into perfil;
   insert into public.perfiles_especiales_privados(id,contacto,notas) values(perfil,'','');
   return jsonb_build_object('perfil_id',perfil);
 elsif accion='crear' then
   perfil := (datos->>'perfil_id')::uuid; v_correo := lower(trim(datos->>'correo')); token := datos->>'token';
   if v_correo is null or char_length(v_correo)>254 or v_correo !~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+ or token is null or token !~ '^[0-9a-f]{64} then raise exception 'Correo o invitación inválidos.'; end if;
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found then raise exception 'Ficha inexistente o archivada.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Usá el alta veterinaria'; end if;
   update mimo_v12_privado.invitaciones i set revocado_en=now() where i.perfil_id=perfil and i.correo=v_correo and i.usado_en is null and i.revocado_en is null;
   insert into mimo_v12_privado.invitaciones(perfil_id,correo,huella,creado_por) values(perfil,v_correo,sha256(convert_to(token,'UTF8')),u) returning * into inv;
   return jsonb_build_object('id',inv.id,'vence_en',inv.vence_en);
 elsif accion='aceptar' then
   token := datos->>'token';
   if token is null or token !~ '^[0-9a-f]{64} then raise exception 'Invitación inválida.'; end if;
   -- Bloqueo en el mismo orden que crear: primero ficha, luego invitación.
   select i.perfil_id into perfil from mimo_v12_privado.invitaciones i where i.huella=sha256(convert_to(token,'UTF8')) and i.finalidad='responsable';
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found then raise exception 'Invitación inválida, vencida o revocada.'; end if;
   update mimo_v12_privado.invitaciones i set usado_en=now(),usado_por=u
    where i.huella=sha256(convert_to(token,'UTF8')) and i.finalidad='responsable' and i.correo=correo_actual and i.usado_en is null and i.revocado_en is null and i.vence_en>now() returning * into inv;
   if not found then raise exception 'Invitación inválida, vencida, usada, revocada o destinada a otro correo.'; end if;
   insert into mimo_v12_privado.responsables(perfil_id,usuario_id) values(inv.perfil_id,u) on conflict do nothing;
   return jsonb_build_object('perfil_id',inv.perfil_id);
 elsif accion='mis_perfiles' then
   select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'nombre',p.nombre,'tipo',p.tipo,'estado',p.estado,'zona',p.zona,'especies',p.especies,'descripcion',p.descripcion) order by p.nombre),'[]'::jsonb) into salida
   from public.perfiles_especiales p join mimo_v12_privado.responsables r on r.perfil_id=p.id where r.usuario_id=u and p.estado<>'Archivado';
   return salida;
 elsif accion='proponer' then
   perfil := (datos->>'perfil_id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found or not exists(select 1 from mimo_v12_privado.responsables r where r.perfil_id=perfil and r.usuario_id=u) then raise exception 'No administrás esta ficha.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Editá la ficha desde el alta veterinaria'; end if;
   insert into mimo_v12_privado.propuestas(perfil_id,autor_id,zona,especies,descripcion) values(perfil,u,coalesce(datos->>'zona',''),coalesce(datos->>'especies',''),coalesce(datos->>'descripcion',''));
   return jsonb_build_object('ok',true);
 elsif accion='listar_admin' then
   return jsonb_build_object(
    'fichas',(select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'nombre',p.nombre,'tipo',p.tipo,'estado',p.estado) order by p.nombre),'[]'::jsonb) from public.perfiles_especiales p),
    'invitaciones',(select coalesce(jsonb_agg(jsonb_build_object('id',i.id,'perfil_id',i.perfil_id,'nombre',p.nombre,'correo',i.correo,'vence_en',i.vence_en,'estado',case when i.usado_en is not null then 'Usada' when i.revocado_en is not null then 'Revocada' when i.vence_en<=now() then 'Vencida' else 'Pendiente' end) order by i.creado_en desc),'[]'::jsonb) from mimo_v12_privado.invitaciones i join public.perfiles_especiales p on p.id=i.perfil_id where i.finalidad='responsable'),
    'responsables',(select coalesce(jsonb_agg(jsonb_build_object('perfil_id',r.perfil_id,'usuario_id',r.usuario_id,'nombre',p.nombre,'correo',a.email)),'[]'::jsonb) from mimo_v12_privado.responsables r join public.perfiles_especiales p on p.id=r.perfil_id join auth.users a on a.id=r.usuario_id),
    'propuestas',(select coalesce(jsonb_agg(jsonb_build_object('id',s.id,'nombre',p.nombre,'zona',s.zona,'especies',s.especies,'descripcion',s.descripcion,'estado',s.estado) order by s.creado_en desc),'[]'::jsonb) from mimo_v12_privado.propuestas s join public.perfiles_especiales p on p.id=s.perfil_id where s.estado='Pendiente'));
 elsif accion='revocar' then
   update mimo_v12_privado.invitaciones set revocado_en=now() where id=(datos->>'id')::uuid and finalidad='responsable' and usado_en is null and revocado_en is null;
   if not found then raise exception 'La invitación ya no está pendiente.'; end if;
 elsif accion='quitar' then
   perfil := (datos->>'perfil_id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil for update;
   delete from mimo_v12_privado.responsables r where r.perfil_id=perfil and r.usuario_id=(datos->>'usuario_id')::uuid;
   update mimo_v12_privado.invitaciones i set revocado_en=now() where i.perfil_id=perfil and i.usado_en is null and i.revocado_en is null and i.correo=(select lower(a.email) from auth.users a where a.id=(datos->>'usuario_id')::uuid);
   update mimo_v12_privado.propuestas s set estado='Rechazada',revisado_en=now() where s.perfil_id=perfil and s.autor_id=(datos->>'usuario_id')::uuid and s.estado='Pendiente';
 elsif accion='revisar' then
   select s.perfil_id into perfil from mimo_v12_privado.propuestas s where s.id=(datos->>'id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil for update;
   select * into prop from mimo_v12_privado.propuestas s where s.id=(datos->>'id')::uuid and s.estado='Pendiente' for update;
   if not found then raise exception 'Propuesta ya revisada o inexistente.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Revisá la ficha desde el alta veterinaria'; end if;
   if datos->>'decision'='Aprobada' then
     update public.perfiles_especiales p set zona=prop.zona,especies=prop.especies,descripcion=prop.descripcion,actualizado_en=now() where p.id=prop.perfil_id and p.estado<>'Archivado';
     if not found then raise exception 'La ficha está archivada.'; end if;
   elsif datos->>'decision' is distinct from 'Rechazada' then raise exception 'Decisión inválida.'; end if;
   update mimo_v12_privado.propuestas set estado=datos->>'decision',revisado_en=now() where id=prop.id;
 else raise exception 'Operación inválida.';
 end if;
 return jsonb_build_object('ok',true);
end; $function$;
commit;
 or char_length(prof->>'nombre')>100 or char_length(prof->>'matricula')>80 or char_length((prof->>'jurisdiccion')||' · '||(prof->>'entidad'))>180 or char_length(prof->>'provincia')>100 or char_length(prof->>'localidad')>100 or char_length(coalesce(prof->>'cobertura',''))>300 or char_length(prof->>'especies')>300 or char_length(coalesce(prof->>'especialidades',''))>300 then raise exception 'Revisá la extensión de los campos profesionales'; end if;
   if pc and not mimo_v12_privado.vet_completo(clin,array['nombre','direccion','pais','provincia','localidad','servicios']) then raise exception 'Completá la clínica si solicitás publicarla'; end if;
   if pe and (not mimo_v12_privado.vet_completo(est,array['servicios','especies','tamanos','modalidad']) or not mimo_v12_privado.vet_completo(clin,array['nombre','direccion','pais','provincia','localidad'])) then raise exception 'Completá la estética y su establecimiento si solicitás publicarla'; end if;
  end if;
  if coalesce(clin->>'lat','')<>'' or coalesce(clin->>'lng','')<>'' then
   if coalesce(clin->>'lat','') !~ '^-?[0-9]+(\.[0-9]+)?$' or coalesce(clin->>'lng','') !~ '^-?[0-9]+(\.[0-9]+)?$' then raise exception 'Coordenadas inválidas'; end if;
   if abs((clin->>'lat')::numeric)>90 or abs((clin->>'lng')::numeric)>180 then raise exception 'Coordenadas inválidas'; end if;
  end if;
  insert into mimo_v12_privado.vet_personal(perfil_id,datos) values(p,personal) on conflict on constraint vet_personal_pkey do update set datos=excluded.datos;
  update mimo_v12_privado.vet_alta a set profesional=prof,solicita=pp,estado=case when enviar then 'pendiente' else 'borrador' end,verificado_en=null,actualizado_en=now() where a.perfil_id=p;
  -- Solo la ficha gestionada por este flujo pasa a revisión. No borra reservas ni datos históricos.
  update public.perfiles_especiales f set estado='Borrador',autorizado=false,actualizado_en=now() where f.id=p;
  insert into mimo_v12_privado.vet_clinicas(perfil_id,datos,activa,solicita,estado) values(p,clin,tc,pc,case when enviar and pc then 'pendiente' else 'borrador' end) on conflict on constraint vet_clinicas_perfil_id_key do update set datos=excluded.datos,activa=excluded.activa,solicita=excluded.solicita,estado=excluded.estado returning id into cid;
  insert into mimo_v12_privado.vet_esteticas(clinica_id,datos,activa,solicita,estado) values(cid,est,te,pe,case when enviar and pe then 'pendiente' else 'borrador' end) on conflict on constraint vet_esteticas_clinica_id_key do update set datos=excluded.datos,activa=excluded.activa,solicita=excluded.solicita,estado=excluded.estado;
  return mimo_v12_privado.vet_datos(p)||jsonb_build_object('correo',correo);
 elsif accion='revisar' then
  destino:=datos->>'entidad';decision:=datos->>'decision';nota:=btrim(coalesce(datos->>'nota',''));
  if destino not in ('profesional','clinica','estetica') or decision not in ('aprobado','rechazado','suspendido') or char_length(nota) not between 1 and 1200 then raise exception 'Decisión inválida o sin motivo'; end if;
  if v.titular is null or not exists(select 1 from mimo_v12_privado.responsables r where r.perfil_id=p and r.usuario_id=v.titular) or v.titular=u then raise exception 'No se puede revisar esta ficha'; end if;
  if destino='profesional' then
   if decision='aprobado' and (v.estado<>'pendiente' or coalesce((datos->>'matricula_comprobada')::boolean,false) is not true) then raise exception 'Requiere matrícula comprobada y ficha pendiente'; end if;
   prof:=v.profesional;
   update mimo_v12_privado.vet_alta a set estado=decision,verificado_en=case when decision='aprobado' then now() else null end,actualizado_en=now() where a.perfil_id=p;
   if decision='aprobado' then
    update public.perfiles_especiales f set nombre=prof->>'nombre',pais=prof->>'pais',provincia=prof->>'provincia',ciudad=prof->>'localidad',zona=coalesce(prof->>'cobertura',''),especies=prof->>'especies',matricula=prof->>'matricula',autoridad=(prof->>'jurisdiccion')||' · '||(prof->>'entidad'),especialidad=coalesce(prof->>'especialidades',''),descripcion=coalesce(prof->>'descripcion',''),estado=case when v.solicita then 'Publicado local' else 'Borrador' end,autorizado=v.solicita,actualizado_en=now() where f.id=p;
   else update public.perfiles_especiales f set estado='Borrador',autorizado=false,actualizado_en=now() where f.id=p; end if;
  elsif destino='clinica' then
   update mimo_v12_privado.vet_clinicas c set estado=decision where c.perfil_id=p and (decision<>'aprobado' or (c.estado='pendiente' and c.activa and c.solicita and mimo_v12_privado.vet_aprobado(p)));
   if not found then raise exception 'Clínica no pendiente o profesional no aprobado'; end if;
  else
   update mimo_v12_privado.vet_esteticas e set estado=decision from mimo_v12_privado.vet_clinicas c where c.perfil_id=p and e.clinica_id=c.id and (decision<>'aprobado' or (e.estado='pendiente' and e.activa and e.solicita and c.activa and mimo_v12_privado.vet_aprobado(p)));
   if not found then raise exception 'Estética no pendiente o profesional no aprobado'; end if;
  end if;
  insert into mimo_v12_privado.vet_auditoria(perfil_id,actor,accion,nota) values(p,u,destino||':'||decision,nota);
  return jsonb_build_object('ok',true);
 end if;
 raise exception 'Operación inválida';
end $$;
-- Evita publicación por el editor institucional anterior mientras no exista aprobación.
create or replace function mimo_v12_privado.vet_proteger_publicacion()
returns trigger language plpgsql security definer set search_path='' as $$
begin
 if new.estado='Publicado local' and exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=new.id) and not exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=new.id and a.solicita and mimo_v12_privado.vet_aprobado(new.id) and new.tipo='veterinario' and new.autorizado and a.profesional->>'matricula'=new.matricula and a.profesional->>'nombre'=new.nombre and ((a.profesional->>'jurisdiccion')||' · '||(a.profesional->>'entidad'))=new.autoridad and a.profesional->>'pais'=new.pais and a.profesional->>'provincia'=new.provincia and a.profesional->>'localidad'=new.ciudad and a.profesional->>'especies'=new.especies and coalesce(a.profesional->>'cobertura','')=new.zona and coalesce(a.profesional->>'especialidades','')=new.especialidad and coalesce(a.profesional->>'descripcion','')=new.descripcion) then raise exception 'La ficha veterinaria requiere revisión y consentimiento'; end if;
 return new;
end $$;
create trigger vet_proteger_publicacion before update on public.perfiles_especiales for each row execute function mimo_v12_privado.vet_proteger_publicacion();
-- Si se retira un responsable, retirar la ficha del directorio sin borrar sus datos.
create or replace function mimo_v12_privado.vet_retira_responsable()
returns trigger language plpgsql security definer set search_path='' as $
begin
 if exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=old.perfil_id and a.titular=old.usuario_id) then
  update mimo_v12_privado.vet_alta a set estado='suspendido',verificado_en=null,actualizado_en=now() where a.perfil_id=old.perfil_id;
  update public.perfiles_especiales f set estado='Borrador',autorizado=false where f.id=old.perfil_id and f.estado<>'Archivado';
  insert into mimo_v12_privado.vet_auditoria(perfil_id,actor,accion) select old.perfil_id,coalesce(auth.uid(),old.usuario_id),'retirar_responsable';
 end if;
 return old;
end $;
create trigger vet_retira_responsable after delete on mimo_v12_privado.responsables for each row execute function mimo_v12_privado.vet_retira_responsable();
revoke all on function mimo_v12_privado.vet_retira_responsable() from public,anon,authenticated;
create or replace function public.mimo_vet_v1(accion text,datos jsonb default '{}'::jsonb)
returns jsonb language sql set search_path='' as $$ select mimo_v12_privado.vet_operar(accion,datos) $$;
revoke all on function mimo_v12_privado.vet_confirmado(),mimo_v12_privado.vet_admin(),mimo_v12_privado.vet_titular(uuid),mimo_v12_privado.vet_aprobado(uuid),mimo_v12_privado.vet_campos(jsonb,text[]),mimo_v12_privado.vet_completo(jsonb,text[]),mimo_v12_privado.vet_datos(uuid),mimo_v12_privado.vet_operar(text,jsonb),mimo_v12_privado.vet_proteger_publicacion() from public,anon,authenticated;
revoke all on function public.mimo_vet_v1(text,jsonb) from public,anon;
grant execute on function mimo_v12_privado.vet_operar(text,jsonb),public.mimo_vet_v1(text,jsonb) to authenticated;
-- Conserva la API institucional y excluye el circuito veterinario de las operaciones antiguas.
CREATE OR REPLACE FUNCTION mimo_v12_privado.operar(accion text, datos jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
 u uuid := auth.uid();
 correo_actual text;
 admin boolean;
 perfil uuid;
 v_correo text;
 token text;
 inv mimo_v12_privado.invitaciones%rowtype;
 prop mimo_v12_privado.propuestas%rowtype;
 salida jsonb;
begin
 select lower(a.email) into correo_actual from auth.users a
 where a.id=u and a.email_confirmed_at is not null and a.deleted_at is null and a.is_anonymous is not true;
 if u is null or correo_actual is null then raise exception 'Necesitás una cuenta con correo confirmado.'; end if;
 select exists(select 1 from public.permisos p where p.usuario_id=u and p.rol in ('administrador','superadministrador')) into admin;
 if accion in ('crear','listar_admin','revocar','quitar','revisar','crear_ficha') and not admin then raise exception 'Acceso administrativo requerido.'; end if;
 if accion='crear_ficha' then
   insert into public.perfiles_especiales(tipo,nombre,pais,provincia,ciudad,organizacion)
   values(datos->>'tipo',trim(datos->>'nombre'),upper(trim(datos->>'pais')),trim(datos->>'provincia'),trim(datos->>'ciudad'),case when datos->>'tipo'='rescatista' then datos->>'organizacion' else '' end)
   returning id into perfil;
   insert into public.perfiles_especiales_privados(id,contacto,notas) values(perfil,'','');
   return jsonb_build_object('perfil_id',perfil);
 elsif accion='crear' then
   perfil := (datos->>'perfil_id')::uuid; v_correo := lower(trim(datos->>'correo')); token := datos->>'token';
   if v_correo is null or char_length(v_correo)>254 or v_correo !~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+ or token is null or token !~ '^[0-9a-f]{64} then raise exception 'Correo o invitación inválidos.'; end if;
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found then raise exception 'Ficha inexistente o archivada.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Usá el alta veterinaria'; end if;
   update mimo_v12_privado.invitaciones i set revocado_en=now() where i.perfil_id=perfil and i.correo=v_correo and i.usado_en is null and i.revocado_en is null;
   insert into mimo_v12_privado.invitaciones(perfil_id,correo,huella,creado_por) values(perfil,v_correo,sha256(convert_to(token,'UTF8')),u) returning * into inv;
   return jsonb_build_object('id',inv.id,'vence_en',inv.vence_en);
 elsif accion='aceptar' then
   token := datos->>'token';
   if token is null or token !~ '^[0-9a-f]{64} then raise exception 'Invitación inválida.'; end if;
   -- Bloqueo en el mismo orden que crear: primero ficha, luego invitación.
   select i.perfil_id into perfil from mimo_v12_privado.invitaciones i where i.huella=sha256(convert_to(token,'UTF8')) and i.finalidad='responsable';
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found then raise exception 'Invitación inválida, vencida o revocada.'; end if;
   update mimo_v12_privado.invitaciones i set usado_en=now(),usado_por=u
    where i.huella=sha256(convert_to(token,'UTF8')) and i.finalidad='responsable' and i.correo=correo_actual and i.usado_en is null and i.revocado_en is null and i.vence_en>now() returning * into inv;
   if not found then raise exception 'Invitación inválida, vencida, usada, revocada o destinada a otro correo.'; end if;
   insert into mimo_v12_privado.responsables(perfil_id,usuario_id) values(inv.perfil_id,u) on conflict do nothing;
   return jsonb_build_object('perfil_id',inv.perfil_id);
 elsif accion='mis_perfiles' then
   select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'nombre',p.nombre,'tipo',p.tipo,'estado',p.estado,'zona',p.zona,'especies',p.especies,'descripcion',p.descripcion) order by p.nombre),'[]'::jsonb) into salida
   from public.perfiles_especiales p join mimo_v12_privado.responsables r on r.perfil_id=p.id where r.usuario_id=u and p.estado<>'Archivado';
   return salida;
 elsif accion='proponer' then
   perfil := (datos->>'perfil_id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found or not exists(select 1 from mimo_v12_privado.responsables r where r.perfil_id=perfil and r.usuario_id=u) then raise exception 'No administrás esta ficha.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Editá la ficha desde el alta veterinaria'; end if;
   insert into mimo_v12_privado.propuestas(perfil_id,autor_id,zona,especies,descripcion) values(perfil,u,coalesce(datos->>'zona',''),coalesce(datos->>'especies',''),coalesce(datos->>'descripcion',''));
   return jsonb_build_object('ok',true);
 elsif accion='listar_admin' then
   return jsonb_build_object(
    'fichas',(select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'nombre',p.nombre,'tipo',p.tipo,'estado',p.estado) order by p.nombre),'[]'::jsonb) from public.perfiles_especiales p),
    'invitaciones',(select coalesce(jsonb_agg(jsonb_build_object('id',i.id,'perfil_id',i.perfil_id,'nombre',p.nombre,'correo',i.correo,'vence_en',i.vence_en,'estado',case when i.usado_en is not null then 'Usada' when i.revocado_en is not null then 'Revocada' when i.vence_en<=now() then 'Vencida' else 'Pendiente' end) order by i.creado_en desc),'[]'::jsonb) from mimo_v12_privado.invitaciones i join public.perfiles_especiales p on p.id=i.perfil_id where i.finalidad='responsable'),
    'responsables',(select coalesce(jsonb_agg(jsonb_build_object('perfil_id',r.perfil_id,'usuario_id',r.usuario_id,'nombre',p.nombre,'correo',a.email)),'[]'::jsonb) from mimo_v12_privado.responsables r join public.perfiles_especiales p on p.id=r.perfil_id join auth.users a on a.id=r.usuario_id),
    'propuestas',(select coalesce(jsonb_agg(jsonb_build_object('id',s.id,'nombre',p.nombre,'zona',s.zona,'especies',s.especies,'descripcion',s.descripcion,'estado',s.estado) order by s.creado_en desc),'[]'::jsonb) from mimo_v12_privado.propuestas s join public.perfiles_especiales p on p.id=s.perfil_id where s.estado='Pendiente'));
 elsif accion='revocar' then
   update mimo_v12_privado.invitaciones set revocado_en=now() where id=(datos->>'id')::uuid and finalidad='responsable' and usado_en is null and revocado_en is null;
   if not found then raise exception 'La invitación ya no está pendiente.'; end if;
 elsif accion='quitar' then
   perfil := (datos->>'perfil_id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil for update;
   delete from mimo_v12_privado.responsables r where r.perfil_id=perfil and r.usuario_id=(datos->>'usuario_id')::uuid;
   update mimo_v12_privado.invitaciones i set revocado_en=now() where i.perfil_id=perfil and i.usado_en is null and i.revocado_en is null and i.correo=(select lower(a.email) from auth.users a where a.id=(datos->>'usuario_id')::uuid);
   update mimo_v12_privado.propuestas s set estado='Rechazada',revisado_en=now() where s.perfil_id=perfil and s.autor_id=(datos->>'usuario_id')::uuid and s.estado='Pendiente';
 elsif accion='revisar' then
   select s.perfil_id into perfil from mimo_v12_privado.propuestas s where s.id=(datos->>'id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil for update;
   select * into prop from mimo_v12_privado.propuestas s where s.id=(datos->>'id')::uuid and s.estado='Pendiente' for update;
   if not found then raise exception 'Propuesta ya revisada o inexistente.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Revisá la ficha desde el alta veterinaria'; end if;
   if datos->>'decision'='Aprobada' then
     update public.perfiles_especiales p set zona=prop.zona,especies=prop.especies,descripcion=prop.descripcion,actualizado_en=now() where p.id=prop.perfil_id and p.estado<>'Archivado';
     if not found then raise exception 'La ficha está archivada.'; end if;
   elsif datos->>'decision' is distinct from 'Rechazada' then raise exception 'Decisión inválida.'; end if;
   update mimo_v12_privado.propuestas set estado=datos->>'decision',revisado_en=now() where id=prop.id;
 else raise exception 'Operación inválida.';
 end if;
 return jsonb_build_object('ok',true);
end; $function$;
commit;
) then raise exception 'Completá la estética y su establecimiento si solicitás publicarla'; end if;
  end if;
  if coalesce(clin->>'lat','')<>'' or coalesce(clin->>'lng','')<>'' then
   if coalesce(clin->>'lat','') !~ '^-?[0-9]+(\.[0-9]+)?$' or coalesce(clin->>'lng','') !~ '^-?[0-9]+(\.[0-9]+)?$' then raise exception 'Coordenadas inválidas'; end if;
   if abs((clin->>'lat')::numeric)>90 or abs((clin->>'lng')::numeric)>180 then raise exception 'Coordenadas inválidas'; end if;
  end if;
  insert into mimo_v12_privado.vet_personal(perfil_id,datos) values(p,personal) on conflict on constraint vet_personal_pkey do update set datos=excluded.datos;
  update mimo_v12_privado.vet_alta a set profesional=prof,solicita=pp,estado=case when enviar then 'pendiente' else 'borrador' end,verificado_en=null,actualizado_en=now() where a.perfil_id=p;
  -- Solo la ficha gestionada por este flujo pasa a revisión. No borra reservas ni datos históricos.
  update public.perfiles_especiales f set estado='Borrador',autorizado=false,actualizado_en=now() where f.id=p;
  insert into mimo_v12_privado.vet_clinicas(perfil_id,datos,activa,solicita,estado) values(p,clin,tc,pc,case when enviar and pc then 'pendiente' else 'borrador' end) on conflict on constraint vet_clinicas_perfil_id_key do update set datos=excluded.datos,activa=excluded.activa,solicita=excluded.solicita,estado=excluded.estado returning id into cid;
  insert into mimo_v12_privado.vet_esteticas(clinica_id,datos,activa,solicita,estado) values(cid,est,te,pe,case when enviar and pe then 'pendiente' else 'borrador' end) on conflict on constraint vet_esteticas_clinica_id_key do update set datos=excluded.datos,activa=excluded.activa,solicita=excluded.solicita,estado=excluded.estado;
  return mimo_v12_privado.vet_datos(p)||jsonb_build_object('correo',correo);
 elsif accion='revisar' then
  destino:=datos->>'entidad';decision:=datos->>'decision';nota:=btrim(coalesce(datos->>'nota',''));
  if destino not in ('profesional','clinica','estetica') or decision not in ('aprobado','rechazado','suspendido') or char_length(nota) not between 1 and 1200 then raise exception 'Decisión inválida o sin motivo'; end if;
  if v.titular is null or not exists(select 1 from mimo_v12_privado.responsables r where r.perfil_id=p and r.usuario_id=v.titular) or v.titular=u then raise exception 'No se puede revisar esta ficha'; end if;
  if destino='profesional' then
   if decision='aprobado' and (v.estado<>'pendiente' or coalesce((datos->>'matricula_comprobada')::boolean,false) is not true) then raise exception 'Requiere matrícula comprobada y ficha pendiente'; end if;
   prof:=v.profesional;
   update mimo_v12_privado.vet_alta a set estado=decision,verificado_en=case when decision='aprobado' then now() else null end,actualizado_en=now() where a.perfil_id=p;
   if decision='aprobado' then
    update public.perfiles_especiales f set nombre=prof->>'nombre',pais=prof->>'pais',provincia=prof->>'provincia',ciudad=prof->>'localidad',zona=coalesce(prof->>'cobertura',''),especies=prof->>'especies',matricula=prof->>'matricula',autoridad=(prof->>'jurisdiccion')||' · '||(prof->>'entidad'),especialidad=coalesce(prof->>'especialidades',''),descripcion=coalesce(prof->>'descripcion',''),estado=case when v.solicita then 'Publicado local' else 'Borrador' end,autorizado=v.solicita,actualizado_en=now() where f.id=p;
   else update public.perfiles_especiales f set estado='Borrador',autorizado=false,actualizado_en=now() where f.id=p; end if;
  elsif destino='clinica' then
   update mimo_v12_privado.vet_clinicas c set estado=decision where c.perfil_id=p and (decision<>'aprobado' or (c.estado='pendiente' and c.activa and c.solicita and mimo_v12_privado.vet_aprobado(p)));
   if not found then raise exception 'Clínica no pendiente o profesional no aprobado'; end if;
  else
   update mimo_v12_privado.vet_esteticas e set estado=decision from mimo_v12_privado.vet_clinicas c where c.perfil_id=p and e.clinica_id=c.id and (decision<>'aprobado' or (e.estado='pendiente' and e.activa and e.solicita and c.activa and mimo_v12_privado.vet_aprobado(p)));
   if not found then raise exception 'Estética no pendiente o profesional no aprobado'; end if;
  end if;
  insert into mimo_v12_privado.vet_auditoria(perfil_id,actor,accion,nota) values(p,u,destino||':'||decision,nota);
  return jsonb_build_object('ok',true);
 end if;
 raise exception 'Operación inválida';
end $$;
-- Evita publicación por el editor institucional anterior mientras no exista aprobación.
create or replace function mimo_v12_privado.vet_proteger_publicacion()
returns trigger language plpgsql security definer set search_path='' as $$
begin
 if new.estado='Publicado local' and exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=new.id) and not exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=new.id and a.solicita and mimo_v12_privado.vet_aprobado(new.id) and new.tipo='veterinario' and new.autorizado and a.profesional->>'matricula'=new.matricula and a.profesional->>'nombre'=new.nombre and ((a.profesional->>'jurisdiccion')||' · '||(a.profesional->>'entidad'))=new.autoridad and a.profesional->>'pais'=new.pais and a.profesional->>'provincia'=new.provincia and a.profesional->>'localidad'=new.ciudad and a.profesional->>'especies'=new.especies and coalesce(a.profesional->>'cobertura','')=new.zona and coalesce(a.profesional->>'especialidades','')=new.especialidad and coalesce(a.profesional->>'descripcion','')=new.descripcion) then raise exception 'La ficha veterinaria requiere revisión y consentimiento'; end if;
 return new;
end $$;
create trigger vet_proteger_publicacion before update on public.perfiles_especiales for each row execute function mimo_v12_privado.vet_proteger_publicacion();
-- Si se retira un responsable, retirar la ficha del directorio sin borrar sus datos.
create or replace function mimo_v12_privado.vet_retira_responsable()
returns trigger language plpgsql security definer set search_path='' as $
begin
 if exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=old.perfil_id and a.titular=old.usuario_id) then
  update mimo_v12_privado.vet_alta a set estado='suspendido',verificado_en=null,actualizado_en=now() where a.perfil_id=old.perfil_id;
  update public.perfiles_especiales f set estado='Borrador',autorizado=false where f.id=old.perfil_id and f.estado<>'Archivado';
  insert into mimo_v12_privado.vet_auditoria(perfil_id,actor,accion) select old.perfil_id,coalesce(auth.uid(),old.usuario_id),'retirar_responsable';
 end if;
 return old;
end $;
create trigger vet_retira_responsable after delete on mimo_v12_privado.responsables for each row execute function mimo_v12_privado.vet_retira_responsable();
revoke all on function mimo_v12_privado.vet_retira_responsable() from public,anon,authenticated;
create or replace function public.mimo_vet_v1(accion text,datos jsonb default '{}'::jsonb)
returns jsonb language sql set search_path='' as $$ select mimo_v12_privado.vet_operar(accion,datos) $$;
revoke all on function mimo_v12_privado.vet_confirmado(),mimo_v12_privado.vet_admin(),mimo_v12_privado.vet_titular(uuid),mimo_v12_privado.vet_aprobado(uuid),mimo_v12_privado.vet_campos(jsonb,text[]),mimo_v12_privado.vet_completo(jsonb,text[]),mimo_v12_privado.vet_datos(uuid),mimo_v12_privado.vet_operar(text,jsonb),mimo_v12_privado.vet_proteger_publicacion() from public,anon,authenticated;
revoke all on function public.mimo_vet_v1(text,jsonb) from public,anon;
grant execute on function mimo_v12_privado.vet_operar(text,jsonb),public.mimo_vet_v1(text,jsonb) to authenticated;
-- Conserva la API institucional y excluye el circuito veterinario de las operaciones antiguas.
CREATE OR REPLACE FUNCTION mimo_v12_privado.operar(accion text, datos jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
 u uuid := auth.uid();
 correo_actual text;
 admin boolean;
 perfil uuid;
 v_correo text;
 token text;
 inv mimo_v12_privado.invitaciones%rowtype;
 prop mimo_v12_privado.propuestas%rowtype;
 salida jsonb;
begin
 select lower(a.email) into correo_actual from auth.users a
 where a.id=u and a.email_confirmed_at is not null and a.deleted_at is null and a.is_anonymous is not true;
 if u is null or correo_actual is null then raise exception 'Necesitás una cuenta con correo confirmado.'; end if;
 select exists(select 1 from public.permisos p where p.usuario_id=u and p.rol in ('administrador','superadministrador')) into admin;
 if accion in ('crear','listar_admin','revocar','quitar','revisar','crear_ficha') and not admin then raise exception 'Acceso administrativo requerido.'; end if;
 if accion='crear_ficha' then
   insert into public.perfiles_especiales(tipo,nombre,pais,provincia,ciudad,organizacion)
   values(datos->>'tipo',trim(datos->>'nombre'),upper(trim(datos->>'pais')),trim(datos->>'provincia'),trim(datos->>'ciudad'),case when datos->>'tipo'='rescatista' then datos->>'organizacion' else '' end)
   returning id into perfil;
   insert into public.perfiles_especiales_privados(id,contacto,notas) values(perfil,'','');
   return jsonb_build_object('perfil_id',perfil);
 elsif accion='crear' then
   perfil := (datos->>'perfil_id')::uuid; v_correo := lower(trim(datos->>'correo')); token := datos->>'token';
   if v_correo is null or char_length(v_correo)>254 or v_correo !~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+ or token is null or token !~ '^[0-9a-f]{64} then raise exception 'Correo o invitación inválidos.'; end if;
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found then raise exception 'Ficha inexistente o archivada.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Usá el alta veterinaria'; end if;
   update mimo_v12_privado.invitaciones i set revocado_en=now() where i.perfil_id=perfil and i.correo=v_correo and i.usado_en is null and i.revocado_en is null;
   insert into mimo_v12_privado.invitaciones(perfil_id,correo,huella,creado_por) values(perfil,v_correo,sha256(convert_to(token,'UTF8')),u) returning * into inv;
   return jsonb_build_object('id',inv.id,'vence_en',inv.vence_en);
 elsif accion='aceptar' then
   token := datos->>'token';
   if token is null or token !~ '^[0-9a-f]{64} then raise exception 'Invitación inválida.'; end if;
   -- Bloqueo en el mismo orden que crear: primero ficha, luego invitación.
   select i.perfil_id into perfil from mimo_v12_privado.invitaciones i where i.huella=sha256(convert_to(token,'UTF8')) and i.finalidad='responsable';
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found then raise exception 'Invitación inválida, vencida o revocada.'; end if;
   update mimo_v12_privado.invitaciones i set usado_en=now(),usado_por=u
    where i.huella=sha256(convert_to(token,'UTF8')) and i.finalidad='responsable' and i.correo=correo_actual and i.usado_en is null and i.revocado_en is null and i.vence_en>now() returning * into inv;
   if not found then raise exception 'Invitación inválida, vencida, usada, revocada o destinada a otro correo.'; end if;
   insert into mimo_v12_privado.responsables(perfil_id,usuario_id) values(inv.perfil_id,u) on conflict do nothing;
   return jsonb_build_object('perfil_id',inv.perfil_id);
 elsif accion='mis_perfiles' then
   select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'nombre',p.nombre,'tipo',p.tipo,'estado',p.estado,'zona',p.zona,'especies',p.especies,'descripcion',p.descripcion) order by p.nombre),'[]'::jsonb) into salida
   from public.perfiles_especiales p join mimo_v12_privado.responsables r on r.perfil_id=p.id where r.usuario_id=u and p.estado<>'Archivado';
   return salida;
 elsif accion='proponer' then
   perfil := (datos->>'perfil_id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found or not exists(select 1 from mimo_v12_privado.responsables r where r.perfil_id=perfil and r.usuario_id=u) then raise exception 'No administrás esta ficha.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Editá la ficha desde el alta veterinaria'; end if;
   insert into mimo_v12_privado.propuestas(perfil_id,autor_id,zona,especies,descripcion) values(perfil,u,coalesce(datos->>'zona',''),coalesce(datos->>'especies',''),coalesce(datos->>'descripcion',''));
   return jsonb_build_object('ok',true);
 elsif accion='listar_admin' then
   return jsonb_build_object(
    'fichas',(select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'nombre',p.nombre,'tipo',p.tipo,'estado',p.estado) order by p.nombre),'[]'::jsonb) from public.perfiles_especiales p),
    'invitaciones',(select coalesce(jsonb_agg(jsonb_build_object('id',i.id,'perfil_id',i.perfil_id,'nombre',p.nombre,'correo',i.correo,'vence_en',i.vence_en,'estado',case when i.usado_en is not null then 'Usada' when i.revocado_en is not null then 'Revocada' when i.vence_en<=now() then 'Vencida' else 'Pendiente' end) order by i.creado_en desc),'[]'::jsonb) from mimo_v12_privado.invitaciones i join public.perfiles_especiales p on p.id=i.perfil_id where i.finalidad='responsable'),
    'responsables',(select coalesce(jsonb_agg(jsonb_build_object('perfil_id',r.perfil_id,'usuario_id',r.usuario_id,'nombre',p.nombre,'correo',a.email)),'[]'::jsonb) from mimo_v12_privado.responsables r join public.perfiles_especiales p on p.id=r.perfil_id join auth.users a on a.id=r.usuario_id),
    'propuestas',(select coalesce(jsonb_agg(jsonb_build_object('id',s.id,'nombre',p.nombre,'zona',s.zona,'especies',s.especies,'descripcion',s.descripcion,'estado',s.estado) order by s.creado_en desc),'[]'::jsonb) from mimo_v12_privado.propuestas s join public.perfiles_especiales p on p.id=s.perfil_id where s.estado='Pendiente'));
 elsif accion='revocar' then
   update mimo_v12_privado.invitaciones set revocado_en=now() where id=(datos->>'id')::uuid and finalidad='responsable' and usado_en is null and revocado_en is null;
   if not found then raise exception 'La invitación ya no está pendiente.'; end if;
 elsif accion='quitar' then
   perfil := (datos->>'perfil_id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil for update;
   delete from mimo_v12_privado.responsables r where r.perfil_id=perfil and r.usuario_id=(datos->>'usuario_id')::uuid;
   update mimo_v12_privado.invitaciones i set revocado_en=now() where i.perfil_id=perfil and i.usado_en is null and i.revocado_en is null and i.correo=(select lower(a.email) from auth.users a where a.id=(datos->>'usuario_id')::uuid);
   update mimo_v12_privado.propuestas s set estado='Rechazada',revisado_en=now() where s.perfil_id=perfil and s.autor_id=(datos->>'usuario_id')::uuid and s.estado='Pendiente';
 elsif accion='revisar' then
   select s.perfil_id into perfil from mimo_v12_privado.propuestas s where s.id=(datos->>'id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil for update;
   select * into prop from mimo_v12_privado.propuestas s where s.id=(datos->>'id')::uuid and s.estado='Pendiente' for update;
   if not found then raise exception 'Propuesta ya revisada o inexistente.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Revisá la ficha desde el alta veterinaria'; end if;
   if datos->>'decision'='Aprobada' then
     update public.perfiles_especiales p set zona=prop.zona,especies=prop.especies,descripcion=prop.descripcion,actualizado_en=now() where p.id=prop.perfil_id and p.estado<>'Archivado';
     if not found then raise exception 'La ficha está archivada.'; end if;
   elsif datos->>'decision' is distinct from 'Rechazada' then raise exception 'Decisión inválida.'; end if;
   update mimo_v12_privado.propuestas set estado=datos->>'decision',revisado_en=now() where id=prop.id;
 else raise exception 'Operación inválida.';
 end if;
 return jsonb_build_object('ok',true);
end; $function$;
commit;
 or prof->>'pais' !~ '^[A-Z]{2} or char_length(prof->>'nombre')>100 or char_length(prof->>'matricula')>80 or char_length((prof->>'jurisdiccion')||' · '||(prof->>'entidad'))>180 or char_length(prof->>'provincia')>100 or char_length(prof->>'localidad')>100 or char_length(coalesce(prof->>'cobertura',''))>300 or char_length(prof->>'especies')>300 or char_length(coalesce(prof->>'especialidades',''))>300 then raise exception 'Revisá la extensión de los campos profesionales'; end if;
   if pc and not mimo_v12_privado.vet_completo(clin,array['nombre','direccion','pais','provincia','localidad','servicios']) then raise exception 'Completá la clínica si solicitás publicarla'; end if;
   if pe and (not mimo_v12_privado.vet_completo(est,array['servicios','especies','tamanos','modalidad']) or not mimo_v12_privado.vet_completo(clin,array['nombre','direccion','pais','provincia','localidad'])) then raise exception 'Completá la estética y su establecimiento si solicitás publicarla'; end if;
  end if;
  if coalesce(clin->>'lat','')<>'' or coalesce(clin->>'lng','')<>'' then
   if coalesce(clin->>'lat','') !~ '^-?[0-9]+(\.[0-9]+)?$' or coalesce(clin->>'lng','') !~ '^-?[0-9]+(\.[0-9]+)?$' then raise exception 'Coordenadas inválidas'; end if;
   if abs((clin->>'lat')::numeric)>90 or abs((clin->>'lng')::numeric)>180 then raise exception 'Coordenadas inválidas'; end if;
  end if;
  insert into mimo_v12_privado.vet_personal(perfil_id,datos) values(p,personal) on conflict on constraint vet_personal_pkey do update set datos=excluded.datos;
  update mimo_v12_privado.vet_alta a set profesional=prof,solicita=pp,estado=case when enviar then 'pendiente' else 'borrador' end,verificado_en=null,actualizado_en=now() where a.perfil_id=p;
  -- Solo la ficha gestionada por este flujo pasa a revisión. No borra reservas ni datos históricos.
  update public.perfiles_especiales f set estado='Borrador',autorizado=false,actualizado_en=now() where f.id=p;
  insert into mimo_v12_privado.vet_clinicas(perfil_id,datos,activa,solicita,estado) values(p,clin,tc,pc,case when enviar and pc then 'pendiente' else 'borrador' end) on conflict on constraint vet_clinicas_perfil_id_key do update set datos=excluded.datos,activa=excluded.activa,solicita=excluded.solicita,estado=excluded.estado returning id into cid;
  insert into mimo_v12_privado.vet_esteticas(clinica_id,datos,activa,solicita,estado) values(cid,est,te,pe,case when enviar and pe then 'pendiente' else 'borrador' end) on conflict on constraint vet_esteticas_clinica_id_key do update set datos=excluded.datos,activa=excluded.activa,solicita=excluded.solicita,estado=excluded.estado;
  return mimo_v12_privado.vet_datos(p)||jsonb_build_object('correo',correo);
 elsif accion='revisar' then
  destino:=datos->>'entidad';decision:=datos->>'decision';nota:=btrim(coalesce(datos->>'nota',''));
  if destino not in ('profesional','clinica','estetica') or decision not in ('aprobado','rechazado','suspendido') or char_length(nota) not between 1 and 1200 then raise exception 'Decisión inválida o sin motivo'; end if;
  if v.titular is null or not exists(select 1 from mimo_v12_privado.responsables r where r.perfil_id=p and r.usuario_id=v.titular) or v.titular=u then raise exception 'No se puede revisar esta ficha'; end if;
  if destino='profesional' then
   if decision='aprobado' and (v.estado<>'pendiente' or coalesce((datos->>'matricula_comprobada')::boolean,false) is not true) then raise exception 'Requiere matrícula comprobada y ficha pendiente'; end if;
   prof:=v.profesional;
   update mimo_v12_privado.vet_alta a set estado=decision,verificado_en=case when decision='aprobado' then now() else null end,actualizado_en=now() where a.perfil_id=p;
   if decision='aprobado' then
    update public.perfiles_especiales f set nombre=prof->>'nombre',pais=prof->>'pais',provincia=prof->>'provincia',ciudad=prof->>'localidad',zona=coalesce(prof->>'cobertura',''),especies=prof->>'especies',matricula=prof->>'matricula',autoridad=(prof->>'jurisdiccion')||' · '||(prof->>'entidad'),especialidad=coalesce(prof->>'especialidades',''),descripcion=coalesce(prof->>'descripcion',''),estado=case when v.solicita then 'Publicado local' else 'Borrador' end,autorizado=v.solicita,actualizado_en=now() where f.id=p;
   else update public.perfiles_especiales f set estado='Borrador',autorizado=false,actualizado_en=now() where f.id=p; end if;
  elsif destino='clinica' then
   update mimo_v12_privado.vet_clinicas c set estado=decision where c.perfil_id=p and (decision<>'aprobado' or (c.estado='pendiente' and c.activa and c.solicita and mimo_v12_privado.vet_aprobado(p)));
   if not found then raise exception 'Clínica no pendiente o profesional no aprobado'; end if;
  else
   update mimo_v12_privado.vet_esteticas e set estado=decision from mimo_v12_privado.vet_clinicas c where c.perfil_id=p and e.clinica_id=c.id and (decision<>'aprobado' or (e.estado='pendiente' and e.activa and e.solicita and c.activa and mimo_v12_privado.vet_aprobado(p)));
   if not found then raise exception 'Estética no pendiente o profesional no aprobado'; end if;
  end if;
  insert into mimo_v12_privado.vet_auditoria(perfil_id,actor,accion,nota) values(p,u,destino||':'||decision,nota);
  return jsonb_build_object('ok',true);
 end if;
 raise exception 'Operación inválida';
end $$;
-- Evita publicación por el editor institucional anterior mientras no exista aprobación.
create or replace function mimo_v12_privado.vet_proteger_publicacion()
returns trigger language plpgsql security definer set search_path='' as $$
begin
 if new.estado='Publicado local' and exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=new.id) and not exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=new.id and a.solicita and mimo_v12_privado.vet_aprobado(new.id) and new.tipo='veterinario' and new.autorizado and a.profesional->>'matricula'=new.matricula and a.profesional->>'nombre'=new.nombre and ((a.profesional->>'jurisdiccion')||' · '||(a.profesional->>'entidad'))=new.autoridad and a.profesional->>'pais'=new.pais and a.profesional->>'provincia'=new.provincia and a.profesional->>'localidad'=new.ciudad and a.profesional->>'especies'=new.especies and coalesce(a.profesional->>'cobertura','')=new.zona and coalesce(a.profesional->>'especialidades','')=new.especialidad and coalesce(a.profesional->>'descripcion','')=new.descripcion) then raise exception 'La ficha veterinaria requiere revisión y consentimiento'; end if;
 return new;
end $$;
create trigger vet_proteger_publicacion before update on public.perfiles_especiales for each row execute function mimo_v12_privado.vet_proteger_publicacion();
-- Si se retira un responsable, retirar la ficha del directorio sin borrar sus datos.
create or replace function mimo_v12_privado.vet_retira_responsable()
returns trigger language plpgsql security definer set search_path='' as $
begin
 if exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=old.perfil_id and a.titular=old.usuario_id) then
  update mimo_v12_privado.vet_alta a set estado='suspendido',verificado_en=null,actualizado_en=now() where a.perfil_id=old.perfil_id;
  update public.perfiles_especiales f set estado='Borrador',autorizado=false where f.id=old.perfil_id and f.estado<>'Archivado';
  insert into mimo_v12_privado.vet_auditoria(perfil_id,actor,accion) select old.perfil_id,coalesce(auth.uid(),old.usuario_id),'retirar_responsable';
 end if;
 return old;
end $;
create trigger vet_retira_responsable after delete on mimo_v12_privado.responsables for each row execute function mimo_v12_privado.vet_retira_responsable();
revoke all on function mimo_v12_privado.vet_retira_responsable() from public,anon,authenticated;
create or replace function public.mimo_vet_v1(accion text,datos jsonb default '{}'::jsonb)
returns jsonb language sql set search_path='' as $$ select mimo_v12_privado.vet_operar(accion,datos) $$;
revoke all on function mimo_v12_privado.vet_confirmado(),mimo_v12_privado.vet_admin(),mimo_v12_privado.vet_titular(uuid),mimo_v12_privado.vet_aprobado(uuid),mimo_v12_privado.vet_campos(jsonb,text[]),mimo_v12_privado.vet_completo(jsonb,text[]),mimo_v12_privado.vet_datos(uuid),mimo_v12_privado.vet_operar(text,jsonb),mimo_v12_privado.vet_proteger_publicacion() from public,anon,authenticated;
revoke all on function public.mimo_vet_v1(text,jsonb) from public,anon;
grant execute on function mimo_v12_privado.vet_operar(text,jsonb),public.mimo_vet_v1(text,jsonb) to authenticated;
-- Conserva la API institucional y excluye el circuito veterinario de las operaciones antiguas.
CREATE OR REPLACE FUNCTION mimo_v12_privado.operar(accion text, datos jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
 u uuid := auth.uid();
 correo_actual text;
 admin boolean;
 perfil uuid;
 v_correo text;
 token text;
 inv mimo_v12_privado.invitaciones%rowtype;
 prop mimo_v12_privado.propuestas%rowtype;
 salida jsonb;
begin
 select lower(a.email) into correo_actual from auth.users a
 where a.id=u and a.email_confirmed_at is not null and a.deleted_at is null and a.is_anonymous is not true;
 if u is null or correo_actual is null then raise exception 'Necesitás una cuenta con correo confirmado.'; end if;
 select exists(select 1 from public.permisos p where p.usuario_id=u and p.rol in ('administrador','superadministrador')) into admin;
 if accion in ('crear','listar_admin','revocar','quitar','revisar','crear_ficha') and not admin then raise exception 'Acceso administrativo requerido.'; end if;
 if accion='crear_ficha' then
   insert into public.perfiles_especiales(tipo,nombre,pais,provincia,ciudad,organizacion)
   values(datos->>'tipo',trim(datos->>'nombre'),upper(trim(datos->>'pais')),trim(datos->>'provincia'),trim(datos->>'ciudad'),case when datos->>'tipo'='rescatista' then datos->>'organizacion' else '' end)
   returning id into perfil;
   insert into public.perfiles_especiales_privados(id,contacto,notas) values(perfil,'','');
   return jsonb_build_object('perfil_id',perfil);
 elsif accion='crear' then
   perfil := (datos->>'perfil_id')::uuid; v_correo := lower(trim(datos->>'correo')); token := datos->>'token';
   if v_correo is null or char_length(v_correo)>254 or v_correo !~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+ or token is null or token !~ '^[0-9a-f]{64} then raise exception 'Correo o invitación inválidos.'; end if;
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found then raise exception 'Ficha inexistente o archivada.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Usá el alta veterinaria'; end if;
   update mimo_v12_privado.invitaciones i set revocado_en=now() where i.perfil_id=perfil and i.correo=v_correo and i.usado_en is null and i.revocado_en is null;
   insert into mimo_v12_privado.invitaciones(perfil_id,correo,huella,creado_por) values(perfil,v_correo,sha256(convert_to(token,'UTF8')),u) returning * into inv;
   return jsonb_build_object('id',inv.id,'vence_en',inv.vence_en);
 elsif accion='aceptar' then
   token := datos->>'token';
   if token is null or token !~ '^[0-9a-f]{64} then raise exception 'Invitación inválida.'; end if;
   -- Bloqueo en el mismo orden que crear: primero ficha, luego invitación.
   select i.perfil_id into perfil from mimo_v12_privado.invitaciones i where i.huella=sha256(convert_to(token,'UTF8')) and i.finalidad='responsable';
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found then raise exception 'Invitación inválida, vencida o revocada.'; end if;
   update mimo_v12_privado.invitaciones i set usado_en=now(),usado_por=u
    where i.huella=sha256(convert_to(token,'UTF8')) and i.finalidad='responsable' and i.correo=correo_actual and i.usado_en is null and i.revocado_en is null and i.vence_en>now() returning * into inv;
   if not found then raise exception 'Invitación inválida, vencida, usada, revocada o destinada a otro correo.'; end if;
   insert into mimo_v12_privado.responsables(perfil_id,usuario_id) values(inv.perfil_id,u) on conflict do nothing;
   return jsonb_build_object('perfil_id',inv.perfil_id);
 elsif accion='mis_perfiles' then
   select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'nombre',p.nombre,'tipo',p.tipo,'estado',p.estado,'zona',p.zona,'especies',p.especies,'descripcion',p.descripcion) order by p.nombre),'[]'::jsonb) into salida
   from public.perfiles_especiales p join mimo_v12_privado.responsables r on r.perfil_id=p.id where r.usuario_id=u and p.estado<>'Archivado';
   return salida;
 elsif accion='proponer' then
   perfil := (datos->>'perfil_id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found or not exists(select 1 from mimo_v12_privado.responsables r where r.perfil_id=perfil and r.usuario_id=u) then raise exception 'No administrás esta ficha.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Editá la ficha desde el alta veterinaria'; end if;
   insert into mimo_v12_privado.propuestas(perfil_id,autor_id,zona,especies,descripcion) values(perfil,u,coalesce(datos->>'zona',''),coalesce(datos->>'especies',''),coalesce(datos->>'descripcion',''));
   return jsonb_build_object('ok',true);
 elsif accion='listar_admin' then
   return jsonb_build_object(
    'fichas',(select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'nombre',p.nombre,'tipo',p.tipo,'estado',p.estado) order by p.nombre),'[]'::jsonb) from public.perfiles_especiales p),
    'invitaciones',(select coalesce(jsonb_agg(jsonb_build_object('id',i.id,'perfil_id',i.perfil_id,'nombre',p.nombre,'correo',i.correo,'vence_en',i.vence_en,'estado',case when i.usado_en is not null then 'Usada' when i.revocado_en is not null then 'Revocada' when i.vence_en<=now() then 'Vencida' else 'Pendiente' end) order by i.creado_en desc),'[]'::jsonb) from mimo_v12_privado.invitaciones i join public.perfiles_especiales p on p.id=i.perfil_id where i.finalidad='responsable'),
    'responsables',(select coalesce(jsonb_agg(jsonb_build_object('perfil_id',r.perfil_id,'usuario_id',r.usuario_id,'nombre',p.nombre,'correo',a.email)),'[]'::jsonb) from mimo_v12_privado.responsables r join public.perfiles_especiales p on p.id=r.perfil_id join auth.users a on a.id=r.usuario_id),
    'propuestas',(select coalesce(jsonb_agg(jsonb_build_object('id',s.id,'nombre',p.nombre,'zona',s.zona,'especies',s.especies,'descripcion',s.descripcion,'estado',s.estado) order by s.creado_en desc),'[]'::jsonb) from mimo_v12_privado.propuestas s join public.perfiles_especiales p on p.id=s.perfil_id where s.estado='Pendiente'));
 elsif accion='revocar' then
   update mimo_v12_privado.invitaciones set revocado_en=now() where id=(datos->>'id')::uuid and finalidad='responsable' and usado_en is null and revocado_en is null;
   if not found then raise exception 'La invitación ya no está pendiente.'; end if;
 elsif accion='quitar' then
   perfil := (datos->>'perfil_id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil for update;
   delete from mimo_v12_privado.responsables r where r.perfil_id=perfil and r.usuario_id=(datos->>'usuario_id')::uuid;
   update mimo_v12_privado.invitaciones i set revocado_en=now() where i.perfil_id=perfil and i.usado_en is null and i.revocado_en is null and i.correo=(select lower(a.email) from auth.users a where a.id=(datos->>'usuario_id')::uuid);
   update mimo_v12_privado.propuestas s set estado='Rechazada',revisado_en=now() where s.perfil_id=perfil and s.autor_id=(datos->>'usuario_id')::uuid and s.estado='Pendiente';
 elsif accion='revisar' then
   select s.perfil_id into perfil from mimo_v12_privado.propuestas s where s.id=(datos->>'id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil for update;
   select * into prop from mimo_v12_privado.propuestas s where s.id=(datos->>'id')::uuid and s.estado='Pendiente' for update;
   if not found then raise exception 'Propuesta ya revisada o inexistente.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Revisá la ficha desde el alta veterinaria'; end if;
   if datos->>'decision'='Aprobada' then
     update public.perfiles_especiales p set zona=prop.zona,especies=prop.especies,descripcion=prop.descripcion,actualizado_en=now() where p.id=prop.perfil_id and p.estado<>'Archivado';
     if not found then raise exception 'La ficha está archivada.'; end if;
   elsif datos->>'decision' is distinct from 'Rechazada' then raise exception 'Decisión inválida.'; end if;
   update mimo_v12_privado.propuestas set estado=datos->>'decision',revisado_en=now() where id=prop.id;
 else raise exception 'Operación inválida.';
 end if;
 return jsonb_build_object('ok',true);
end; $function$;
commit;
 or char_length(prof->>'nombre')>100 or char_length(prof->>'matricula')>80 or char_length((prof->>'jurisdiccion')||' · '||(prof->>'entidad'))>180 or char_length(prof->>'provincia')>100 or char_length(prof->>'localidad')>100 or char_length(coalesce(prof->>'cobertura',''))>300 or char_length(prof->>'especies')>300 or char_length(coalesce(prof->>'especialidades',''))>300 then raise exception 'Revisá la extensión de los campos profesionales'; end if;
   if pc and not mimo_v12_privado.vet_completo(clin,array['nombre','direccion','pais','provincia','localidad','servicios']) then raise exception 'Completá la clínica si solicitás publicarla'; end if;
   if pe and (not mimo_v12_privado.vet_completo(est,array['servicios','especies','tamanos','modalidad']) or not mimo_v12_privado.vet_completo(clin,array['nombre','direccion','pais','provincia','localidad'])) then raise exception 'Completá la estética y su establecimiento si solicitás publicarla'; end if;
  end if;
  if coalesce(clin->>'lat','')<>'' or coalesce(clin->>'lng','')<>'' then
   if coalesce(clin->>'lat','') !~ '^-?[0-9]+(\.[0-9]+)?$' or coalesce(clin->>'lng','') !~ '^-?[0-9]+(\.[0-9]+)?$' then raise exception 'Coordenadas inválidas'; end if;
   if abs((clin->>'lat')::numeric)>90 or abs((clin->>'lng')::numeric)>180 then raise exception 'Coordenadas inválidas'; end if;
  end if;
  insert into mimo_v12_privado.vet_personal(perfil_id,datos) values(p,personal) on conflict on constraint vet_personal_pkey do update set datos=excluded.datos;
  update mimo_v12_privado.vet_alta a set profesional=prof,solicita=pp,estado=case when enviar then 'pendiente' else 'borrador' end,verificado_en=null,actualizado_en=now() where a.perfil_id=p;
  -- Solo la ficha gestionada por este flujo pasa a revisión. No borra reservas ni datos históricos.
  update public.perfiles_especiales f set estado='Borrador',autorizado=false,actualizado_en=now() where f.id=p;
  insert into mimo_v12_privado.vet_clinicas(perfil_id,datos,activa,solicita,estado) values(p,clin,tc,pc,case when enviar and pc then 'pendiente' else 'borrador' end) on conflict on constraint vet_clinicas_perfil_id_key do update set datos=excluded.datos,activa=excluded.activa,solicita=excluded.solicita,estado=excluded.estado returning id into cid;
  insert into mimo_v12_privado.vet_esteticas(clinica_id,datos,activa,solicita,estado) values(cid,est,te,pe,case when enviar and pe then 'pendiente' else 'borrador' end) on conflict on constraint vet_esteticas_clinica_id_key do update set datos=excluded.datos,activa=excluded.activa,solicita=excluded.solicita,estado=excluded.estado;
  return mimo_v12_privado.vet_datos(p)||jsonb_build_object('correo',correo);
 elsif accion='revisar' then
  destino:=datos->>'entidad';decision:=datos->>'decision';nota:=btrim(coalesce(datos->>'nota',''));
  if destino not in ('profesional','clinica','estetica') or decision not in ('aprobado','rechazado','suspendido') or char_length(nota) not between 1 and 1200 then raise exception 'Decisión inválida o sin motivo'; end if;
  if v.titular is null or not exists(select 1 from mimo_v12_privado.responsables r where r.perfil_id=p and r.usuario_id=v.titular) or v.titular=u then raise exception 'No se puede revisar esta ficha'; end if;
  if destino='profesional' then
   if decision='aprobado' and (v.estado<>'pendiente' or coalesce((datos->>'matricula_comprobada')::boolean,false) is not true) then raise exception 'Requiere matrícula comprobada y ficha pendiente'; end if;
   prof:=v.profesional;
   update mimo_v12_privado.vet_alta a set estado=decision,verificado_en=case when decision='aprobado' then now() else null end,actualizado_en=now() where a.perfil_id=p;
   if decision='aprobado' then
    update public.perfiles_especiales f set nombre=prof->>'nombre',pais=prof->>'pais',provincia=prof->>'provincia',ciudad=prof->>'localidad',zona=coalesce(prof->>'cobertura',''),especies=prof->>'especies',matricula=prof->>'matricula',autoridad=(prof->>'jurisdiccion')||' · '||(prof->>'entidad'),especialidad=coalesce(prof->>'especialidades',''),descripcion=coalesce(prof->>'descripcion',''),estado=case when v.solicita then 'Publicado local' else 'Borrador' end,autorizado=v.solicita,actualizado_en=now() where f.id=p;
   else update public.perfiles_especiales f set estado='Borrador',autorizado=false,actualizado_en=now() where f.id=p; end if;
  elsif destino='clinica' then
   update mimo_v12_privado.vet_clinicas c set estado=decision where c.perfil_id=p and (decision<>'aprobado' or (c.estado='pendiente' and c.activa and c.solicita and mimo_v12_privado.vet_aprobado(p)));
   if not found then raise exception 'Clínica no pendiente o profesional no aprobado'; end if;
  else
   update mimo_v12_privado.vet_esteticas e set estado=decision from mimo_v12_privado.vet_clinicas c where c.perfil_id=p and e.clinica_id=c.id and (decision<>'aprobado' or (e.estado='pendiente' and e.activa and e.solicita and c.activa and mimo_v12_privado.vet_aprobado(p)));
   if not found then raise exception 'Estética no pendiente o profesional no aprobado'; end if;
  end if;
  insert into mimo_v12_privado.vet_auditoria(perfil_id,actor,accion,nota) values(p,u,destino||':'||decision,nota);
  return jsonb_build_object('ok',true);
 end if;
 raise exception 'Operación inválida';
end $$;
-- Evita publicación por el editor institucional anterior mientras no exista aprobación.
create or replace function mimo_v12_privado.vet_proteger_publicacion()
returns trigger language plpgsql security definer set search_path='' as $$
begin
 if new.estado='Publicado local' and exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=new.id) and not exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=new.id and a.solicita and mimo_v12_privado.vet_aprobado(new.id) and new.tipo='veterinario' and new.autorizado and a.profesional->>'matricula'=new.matricula and a.profesional->>'nombre'=new.nombre and ((a.profesional->>'jurisdiccion')||' · '||(a.profesional->>'entidad'))=new.autoridad and a.profesional->>'pais'=new.pais and a.profesional->>'provincia'=new.provincia and a.profesional->>'localidad'=new.ciudad and a.profesional->>'especies'=new.especies and coalesce(a.profesional->>'cobertura','')=new.zona and coalesce(a.profesional->>'especialidades','')=new.especialidad and coalesce(a.profesional->>'descripcion','')=new.descripcion) then raise exception 'La ficha veterinaria requiere revisión y consentimiento'; end if;
 return new;
end $$;
create trigger vet_proteger_publicacion before update on public.perfiles_especiales for each row execute function mimo_v12_privado.vet_proteger_publicacion();
-- Si se retira un responsable, retirar la ficha del directorio sin borrar sus datos.
create or replace function mimo_v12_privado.vet_retira_responsable()
returns trigger language plpgsql security definer set search_path='' as $
begin
 if exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=old.perfil_id and a.titular=old.usuario_id) then
  update mimo_v12_privado.vet_alta a set estado='suspendido',verificado_en=null,actualizado_en=now() where a.perfil_id=old.perfil_id;
  update public.perfiles_especiales f set estado='Borrador',autorizado=false where f.id=old.perfil_id and f.estado<>'Archivado';
  insert into mimo_v12_privado.vet_auditoria(perfil_id,actor,accion) select old.perfil_id,coalesce(auth.uid(),old.usuario_id),'retirar_responsable';
 end if;
 return old;
end $;
create trigger vet_retira_responsable after delete on mimo_v12_privado.responsables for each row execute function mimo_v12_privado.vet_retira_responsable();
revoke all on function mimo_v12_privado.vet_retira_responsable() from public,anon,authenticated;
create or replace function public.mimo_vet_v1(accion text,datos jsonb default '{}'::jsonb)
returns jsonb language sql set search_path='' as $$ select mimo_v12_privado.vet_operar(accion,datos) $$;
revoke all on function mimo_v12_privado.vet_confirmado(),mimo_v12_privado.vet_admin(),mimo_v12_privado.vet_titular(uuid),mimo_v12_privado.vet_aprobado(uuid),mimo_v12_privado.vet_campos(jsonb,text[]),mimo_v12_privado.vet_completo(jsonb,text[]),mimo_v12_privado.vet_datos(uuid),mimo_v12_privado.vet_operar(text,jsonb),mimo_v12_privado.vet_proteger_publicacion() from public,anon,authenticated;
revoke all on function public.mimo_vet_v1(text,jsonb) from public,anon;
grant execute on function mimo_v12_privado.vet_operar(text,jsonb),public.mimo_vet_v1(text,jsonb) to authenticated;
-- Conserva la API institucional y excluye el circuito veterinario de las operaciones antiguas.
CREATE OR REPLACE FUNCTION mimo_v12_privado.operar(accion text, datos jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
 u uuid := auth.uid();
 correo_actual text;
 admin boolean;
 perfil uuid;
 v_correo text;
 token text;
 inv mimo_v12_privado.invitaciones%rowtype;
 prop mimo_v12_privado.propuestas%rowtype;
 salida jsonb;
begin
 select lower(a.email) into correo_actual from auth.users a
 where a.id=u and a.email_confirmed_at is not null and a.deleted_at is null and a.is_anonymous is not true;
 if u is null or correo_actual is null then raise exception 'Necesitás una cuenta con correo confirmado.'; end if;
 select exists(select 1 from public.permisos p where p.usuario_id=u and p.rol in ('administrador','superadministrador')) into admin;
 if accion in ('crear','listar_admin','revocar','quitar','revisar','crear_ficha') and not admin then raise exception 'Acceso administrativo requerido.'; end if;
 if accion='crear_ficha' then
   insert into public.perfiles_especiales(tipo,nombre,pais,provincia,ciudad,organizacion)
   values(datos->>'tipo',trim(datos->>'nombre'),upper(trim(datos->>'pais')),trim(datos->>'provincia'),trim(datos->>'ciudad'),case when datos->>'tipo'='rescatista' then datos->>'organizacion' else '' end)
   returning id into perfil;
   insert into public.perfiles_especiales_privados(id,contacto,notas) values(perfil,'','');
   return jsonb_build_object('perfil_id',perfil);
 elsif accion='crear' then
   perfil := (datos->>'perfil_id')::uuid; v_correo := lower(trim(datos->>'correo')); token := datos->>'token';
   if v_correo is null or char_length(v_correo)>254 or v_correo !~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+ or token is null or token !~ '^[0-9a-f]{64} then raise exception 'Correo o invitación inválidos.'; end if;
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found then raise exception 'Ficha inexistente o archivada.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Usá el alta veterinaria'; end if;
   update mimo_v12_privado.invitaciones i set revocado_en=now() where i.perfil_id=perfil and i.correo=v_correo and i.usado_en is null and i.revocado_en is null;
   insert into mimo_v12_privado.invitaciones(perfil_id,correo,huella,creado_por) values(perfil,v_correo,sha256(convert_to(token,'UTF8')),u) returning * into inv;
   return jsonb_build_object('id',inv.id,'vence_en',inv.vence_en);
 elsif accion='aceptar' then
   token := datos->>'token';
   if token is null or token !~ '^[0-9a-f]{64} then raise exception 'Invitación inválida.'; end if;
   -- Bloqueo en el mismo orden que crear: primero ficha, luego invitación.
   select i.perfil_id into perfil from mimo_v12_privado.invitaciones i where i.huella=sha256(convert_to(token,'UTF8')) and i.finalidad='responsable';
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found then raise exception 'Invitación inválida, vencida o revocada.'; end if;
   update mimo_v12_privado.invitaciones i set usado_en=now(),usado_por=u
    where i.huella=sha256(convert_to(token,'UTF8')) and i.finalidad='responsable' and i.correo=correo_actual and i.usado_en is null and i.revocado_en is null and i.vence_en>now() returning * into inv;
   if not found then raise exception 'Invitación inválida, vencida, usada, revocada o destinada a otro correo.'; end if;
   insert into mimo_v12_privado.responsables(perfil_id,usuario_id) values(inv.perfil_id,u) on conflict do nothing;
   return jsonb_build_object('perfil_id',inv.perfil_id);
 elsif accion='mis_perfiles' then
   select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'nombre',p.nombre,'tipo',p.tipo,'estado',p.estado,'zona',p.zona,'especies',p.especies,'descripcion',p.descripcion) order by p.nombre),'[]'::jsonb) into salida
   from public.perfiles_especiales p join mimo_v12_privado.responsables r on r.perfil_id=p.id where r.usuario_id=u and p.estado<>'Archivado';
   return salida;
 elsif accion='proponer' then
   perfil := (datos->>'perfil_id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found or not exists(select 1 from mimo_v12_privado.responsables r where r.perfil_id=perfil and r.usuario_id=u) then raise exception 'No administrás esta ficha.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Editá la ficha desde el alta veterinaria'; end if;
   insert into mimo_v12_privado.propuestas(perfil_id,autor_id,zona,especies,descripcion) values(perfil,u,coalesce(datos->>'zona',''),coalesce(datos->>'especies',''),coalesce(datos->>'descripcion',''));
   return jsonb_build_object('ok',true);
 elsif accion='listar_admin' then
   return jsonb_build_object(
    'fichas',(select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'nombre',p.nombre,'tipo',p.tipo,'estado',p.estado) order by p.nombre),'[]'::jsonb) from public.perfiles_especiales p),
    'invitaciones',(select coalesce(jsonb_agg(jsonb_build_object('id',i.id,'perfil_id',i.perfil_id,'nombre',p.nombre,'correo',i.correo,'vence_en',i.vence_en,'estado',case when i.usado_en is not null then 'Usada' when i.revocado_en is not null then 'Revocada' when i.vence_en<=now() then 'Vencida' else 'Pendiente' end) order by i.creado_en desc),'[]'::jsonb) from mimo_v12_privado.invitaciones i join public.perfiles_especiales p on p.id=i.perfil_id where i.finalidad='responsable'),
    'responsables',(select coalesce(jsonb_agg(jsonb_build_object('perfil_id',r.perfil_id,'usuario_id',r.usuario_id,'nombre',p.nombre,'correo',a.email)),'[]'::jsonb) from mimo_v12_privado.responsables r join public.perfiles_especiales p on p.id=r.perfil_id join auth.users a on a.id=r.usuario_id),
    'propuestas',(select coalesce(jsonb_agg(jsonb_build_object('id',s.id,'nombre',p.nombre,'zona',s.zona,'especies',s.especies,'descripcion',s.descripcion,'estado',s.estado) order by s.creado_en desc),'[]'::jsonb) from mimo_v12_privado.propuestas s join public.perfiles_especiales p on p.id=s.perfil_id where s.estado='Pendiente'));
 elsif accion='revocar' then
   update mimo_v12_privado.invitaciones set revocado_en=now() where id=(datos->>'id')::uuid and finalidad='responsable' and usado_en is null and revocado_en is null;
   if not found then raise exception 'La invitación ya no está pendiente.'; end if;
 elsif accion='quitar' then
   perfil := (datos->>'perfil_id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil for update;
   delete from mimo_v12_privado.responsables r where r.perfil_id=perfil and r.usuario_id=(datos->>'usuario_id')::uuid;
   update mimo_v12_privado.invitaciones i set revocado_en=now() where i.perfil_id=perfil and i.usado_en is null and i.revocado_en is null and i.correo=(select lower(a.email) from auth.users a where a.id=(datos->>'usuario_id')::uuid);
   update mimo_v12_privado.propuestas s set estado='Rechazada',revisado_en=now() where s.perfil_id=perfil and s.autor_id=(datos->>'usuario_id')::uuid and s.estado='Pendiente';
 elsif accion='revisar' then
   select s.perfil_id into perfil from mimo_v12_privado.propuestas s where s.id=(datos->>'id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil for update;
   select * into prop from mimo_v12_privado.propuestas s where s.id=(datos->>'id')::uuid and s.estado='Pendiente' for update;
   if not found then raise exception 'Propuesta ya revisada o inexistente.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Revisá la ficha desde el alta veterinaria'; end if;
   if datos->>'decision'='Aprobada' then
     update public.perfiles_especiales p set zona=prop.zona,especies=prop.especies,descripcion=prop.descripcion,actualizado_en=now() where p.id=prop.perfil_id and p.estado<>'Archivado';
     if not found then raise exception 'La ficha está archivada.'; end if;
   elsif datos->>'decision' is distinct from 'Rechazada' then raise exception 'Decisión inválida.'; end if;
   update mimo_v12_privado.propuestas set estado=datos->>'decision',revisado_en=now() where id=prop.id;
 else raise exception 'Operación inválida.';
 end if;
 return jsonb_build_object('ok',true);
end; $function$;
commit;
) then raise exception 'Completá la clínica si solicitás publicarla'; end if;
   if pe and (not mimo_v12_privado.vet_completo(est,array['servicios','especies','tamanos','modalidad']) or not mimo_v12_privado.vet_completo(clin,array['nombre','direccion','pais','provincia','localidad'])) then raise exception 'Completá la estética y su establecimiento si solicitás publicarla'; end if;
  end if;
  if coalesce(clin->>'lat','')<>'' or coalesce(clin->>'lng','')<>'' then
   if coalesce(clin->>'lat','') !~ '^-?[0-9]+(\.[0-9]+)?$' or coalesce(clin->>'lng','') !~ '^-?[0-9]+(\.[0-9]+)?$' then raise exception 'Coordenadas inválidas'; end if;
   if abs((clin->>'lat')::numeric)>90 or abs((clin->>'lng')::numeric)>180 then raise exception 'Coordenadas inválidas'; end if;
  end if;
  insert into mimo_v12_privado.vet_personal(perfil_id,datos) values(p,personal) on conflict on constraint vet_personal_pkey do update set datos=excluded.datos;
  update mimo_v12_privado.vet_alta a set profesional=prof,solicita=pp,estado=case when enviar then 'pendiente' else 'borrador' end,verificado_en=null,actualizado_en=now() where a.perfil_id=p;
  -- Solo la ficha gestionada por este flujo pasa a revisión. No borra reservas ni datos históricos.
  update public.perfiles_especiales f set estado='Borrador',autorizado=false,actualizado_en=now() where f.id=p;
  insert into mimo_v12_privado.vet_clinicas(perfil_id,datos,activa,solicita,estado) values(p,clin,tc,pc,case when enviar and pc then 'pendiente' else 'borrador' end) on conflict on constraint vet_clinicas_perfil_id_key do update set datos=excluded.datos,activa=excluded.activa,solicita=excluded.solicita,estado=excluded.estado returning id into cid;
  insert into mimo_v12_privado.vet_esteticas(clinica_id,datos,activa,solicita,estado) values(cid,est,te,pe,case when enviar and pe then 'pendiente' else 'borrador' end) on conflict on constraint vet_esteticas_clinica_id_key do update set datos=excluded.datos,activa=excluded.activa,solicita=excluded.solicita,estado=excluded.estado;
  return mimo_v12_privado.vet_datos(p)||jsonb_build_object('correo',correo);
 elsif accion='revisar' then
  destino:=datos->>'entidad';decision:=datos->>'decision';nota:=btrim(coalesce(datos->>'nota',''));
  if destino not in ('profesional','clinica','estetica') or decision not in ('aprobado','rechazado','suspendido') or char_length(nota) not between 1 and 1200 then raise exception 'Decisión inválida o sin motivo'; end if;
  if v.titular is null or not exists(select 1 from mimo_v12_privado.responsables r where r.perfil_id=p and r.usuario_id=v.titular) or v.titular=u then raise exception 'No se puede revisar esta ficha'; end if;
  if destino='profesional' then
   if decision='aprobado' and (v.estado<>'pendiente' or coalesce((datos->>'matricula_comprobada')::boolean,false) is not true) then raise exception 'Requiere matrícula comprobada y ficha pendiente'; end if;
   prof:=v.profesional;
   update mimo_v12_privado.vet_alta a set estado=decision,verificado_en=case when decision='aprobado' then now() else null end,actualizado_en=now() where a.perfil_id=p;
   if decision='aprobado' then
    update public.perfiles_especiales f set nombre=prof->>'nombre',pais=prof->>'pais',provincia=prof->>'provincia',ciudad=prof->>'localidad',zona=coalesce(prof->>'cobertura',''),especies=prof->>'especies',matricula=prof->>'matricula',autoridad=(prof->>'jurisdiccion')||' · '||(prof->>'entidad'),especialidad=coalesce(prof->>'especialidades',''),descripcion=coalesce(prof->>'descripcion',''),estado=case when v.solicita then 'Publicado local' else 'Borrador' end,autorizado=v.solicita,actualizado_en=now() where f.id=p;
   else update public.perfiles_especiales f set estado='Borrador',autorizado=false,actualizado_en=now() where f.id=p; end if;
  elsif destino='clinica' then
   update mimo_v12_privado.vet_clinicas c set estado=decision where c.perfil_id=p and (decision<>'aprobado' or (c.estado='pendiente' and c.activa and c.solicita and mimo_v12_privado.vet_aprobado(p)));
   if not found then raise exception 'Clínica no pendiente o profesional no aprobado'; end if;
  else
   update mimo_v12_privado.vet_esteticas e set estado=decision from mimo_v12_privado.vet_clinicas c where c.perfil_id=p and e.clinica_id=c.id and (decision<>'aprobado' or (e.estado='pendiente' and e.activa and e.solicita and c.activa and mimo_v12_privado.vet_aprobado(p)));
   if not found then raise exception 'Estética no pendiente o profesional no aprobado'; end if;
  end if;
  insert into mimo_v12_privado.vet_auditoria(perfil_id,actor,accion,nota) values(p,u,destino||':'||decision,nota);
  return jsonb_build_object('ok',true);
 end if;
 raise exception 'Operación inválida';
end $$;
-- Evita publicación por el editor institucional anterior mientras no exista aprobación.
create or replace function mimo_v12_privado.vet_proteger_publicacion()
returns trigger language plpgsql security definer set search_path='' as $$
begin
 if new.estado='Publicado local' and exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=new.id) and not exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=new.id and a.solicita and mimo_v12_privado.vet_aprobado(new.id) and new.tipo='veterinario' and new.autorizado and a.profesional->>'matricula'=new.matricula and a.profesional->>'nombre'=new.nombre and ((a.profesional->>'jurisdiccion')||' · '||(a.profesional->>'entidad'))=new.autoridad and a.profesional->>'pais'=new.pais and a.profesional->>'provincia'=new.provincia and a.profesional->>'localidad'=new.ciudad and a.profesional->>'especies'=new.especies and coalesce(a.profesional->>'cobertura','')=new.zona and coalesce(a.profesional->>'especialidades','')=new.especialidad and coalesce(a.profesional->>'descripcion','')=new.descripcion) then raise exception 'La ficha veterinaria requiere revisión y consentimiento'; end if;
 return new;
end $$;
create trigger vet_proteger_publicacion before update on public.perfiles_especiales for each row execute function mimo_v12_privado.vet_proteger_publicacion();
-- Si se retira un responsable, retirar la ficha del directorio sin borrar sus datos.
create or replace function mimo_v12_privado.vet_retira_responsable()
returns trigger language plpgsql security definer set search_path='' as $
begin
 if exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=old.perfil_id and a.titular=old.usuario_id) then
  update mimo_v12_privado.vet_alta a set estado='suspendido',verificado_en=null,actualizado_en=now() where a.perfil_id=old.perfil_id;
  update public.perfiles_especiales f set estado='Borrador',autorizado=false where f.id=old.perfil_id and f.estado<>'Archivado';
  insert into mimo_v12_privado.vet_auditoria(perfil_id,actor,accion) select old.perfil_id,coalesce(auth.uid(),old.usuario_id),'retirar_responsable';
 end if;
 return old;
end $;
create trigger vet_retira_responsable after delete on mimo_v12_privado.responsables for each row execute function mimo_v12_privado.vet_retira_responsable();
revoke all on function mimo_v12_privado.vet_retira_responsable() from public,anon,authenticated;
create or replace function public.mimo_vet_v1(accion text,datos jsonb default '{}'::jsonb)
returns jsonb language sql set search_path='' as $$ select mimo_v12_privado.vet_operar(accion,datos) $$;
revoke all on function mimo_v12_privado.vet_confirmado(),mimo_v12_privado.vet_admin(),mimo_v12_privado.vet_titular(uuid),mimo_v12_privado.vet_aprobado(uuid),mimo_v12_privado.vet_campos(jsonb,text[]),mimo_v12_privado.vet_completo(jsonb,text[]),mimo_v12_privado.vet_datos(uuid),mimo_v12_privado.vet_operar(text,jsonb),mimo_v12_privado.vet_proteger_publicacion() from public,anon,authenticated;
revoke all on function public.mimo_vet_v1(text,jsonb) from public,anon;
grant execute on function mimo_v12_privado.vet_operar(text,jsonb),public.mimo_vet_v1(text,jsonb) to authenticated;
-- Conserva la API institucional y excluye el circuito veterinario de las operaciones antiguas.
CREATE OR REPLACE FUNCTION mimo_v12_privado.operar(accion text, datos jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
 u uuid := auth.uid();
 correo_actual text;
 admin boolean;
 perfil uuid;
 v_correo text;
 token text;
 inv mimo_v12_privado.invitaciones%rowtype;
 prop mimo_v12_privado.propuestas%rowtype;
 salida jsonb;
begin
 select lower(a.email) into correo_actual from auth.users a
 where a.id=u and a.email_confirmed_at is not null and a.deleted_at is null and a.is_anonymous is not true;
 if u is null or correo_actual is null then raise exception 'Necesitás una cuenta con correo confirmado.'; end if;
 select exists(select 1 from public.permisos p where p.usuario_id=u and p.rol in ('administrador','superadministrador')) into admin;
 if accion in ('crear','listar_admin','revocar','quitar','revisar','crear_ficha') and not admin then raise exception 'Acceso administrativo requerido.'; end if;
 if accion='crear_ficha' then
   insert into public.perfiles_especiales(tipo,nombre,pais,provincia,ciudad,organizacion)
   values(datos->>'tipo',trim(datos->>'nombre'),upper(trim(datos->>'pais')),trim(datos->>'provincia'),trim(datos->>'ciudad'),case when datos->>'tipo'='rescatista' then datos->>'organizacion' else '' end)
   returning id into perfil;
   insert into public.perfiles_especiales_privados(id,contacto,notas) values(perfil,'','');
   return jsonb_build_object('perfil_id',perfil);
 elsif accion='crear' then
   perfil := (datos->>'perfil_id')::uuid; v_correo := lower(trim(datos->>'correo')); token := datos->>'token';
   if v_correo is null or char_length(v_correo)>254 or v_correo !~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+ or token is null or token !~ '^[0-9a-f]{64} then raise exception 'Correo o invitación inválidos.'; end if;
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found then raise exception 'Ficha inexistente o archivada.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Usá el alta veterinaria'; end if;
   update mimo_v12_privado.invitaciones i set revocado_en=now() where i.perfil_id=perfil and i.correo=v_correo and i.usado_en is null and i.revocado_en is null;
   insert into mimo_v12_privado.invitaciones(perfil_id,correo,huella,creado_por) values(perfil,v_correo,sha256(convert_to(token,'UTF8')),u) returning * into inv;
   return jsonb_build_object('id',inv.id,'vence_en',inv.vence_en);
 elsif accion='aceptar' then
   token := datos->>'token';
   if token is null or token !~ '^[0-9a-f]{64} then raise exception 'Invitación inválida.'; end if;
   -- Bloqueo en el mismo orden que crear: primero ficha, luego invitación.
   select i.perfil_id into perfil from mimo_v12_privado.invitaciones i where i.huella=sha256(convert_to(token,'UTF8')) and i.finalidad='responsable';
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found then raise exception 'Invitación inválida, vencida o revocada.'; end if;
   update mimo_v12_privado.invitaciones i set usado_en=now(),usado_por=u
    where i.huella=sha256(convert_to(token,'UTF8')) and i.finalidad='responsable' and i.correo=correo_actual and i.usado_en is null and i.revocado_en is null and i.vence_en>now() returning * into inv;
   if not found then raise exception 'Invitación inválida, vencida, usada, revocada o destinada a otro correo.'; end if;
   insert into mimo_v12_privado.responsables(perfil_id,usuario_id) values(inv.perfil_id,u) on conflict do nothing;
   return jsonb_build_object('perfil_id',inv.perfil_id);
 elsif accion='mis_perfiles' then
   select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'nombre',p.nombre,'tipo',p.tipo,'estado',p.estado,'zona',p.zona,'especies',p.especies,'descripcion',p.descripcion) order by p.nombre),'[]'::jsonb) into salida
   from public.perfiles_especiales p join mimo_v12_privado.responsables r on r.perfil_id=p.id where r.usuario_id=u and p.estado<>'Archivado';
   return salida;
 elsif accion='proponer' then
   perfil := (datos->>'perfil_id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found or not exists(select 1 from mimo_v12_privado.responsables r where r.perfil_id=perfil and r.usuario_id=u) then raise exception 'No administrás esta ficha.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Editá la ficha desde el alta veterinaria'; end if;
   insert into mimo_v12_privado.propuestas(perfil_id,autor_id,zona,especies,descripcion) values(perfil,u,coalesce(datos->>'zona',''),coalesce(datos->>'especies',''),coalesce(datos->>'descripcion',''));
   return jsonb_build_object('ok',true);
 elsif accion='listar_admin' then
   return jsonb_build_object(
    'fichas',(select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'nombre',p.nombre,'tipo',p.tipo,'estado',p.estado) order by p.nombre),'[]'::jsonb) from public.perfiles_especiales p),
    'invitaciones',(select coalesce(jsonb_agg(jsonb_build_object('id',i.id,'perfil_id',i.perfil_id,'nombre',p.nombre,'correo',i.correo,'vence_en',i.vence_en,'estado',case when i.usado_en is not null then 'Usada' when i.revocado_en is not null then 'Revocada' when i.vence_en<=now() then 'Vencida' else 'Pendiente' end) order by i.creado_en desc),'[]'::jsonb) from mimo_v12_privado.invitaciones i join public.perfiles_especiales p on p.id=i.perfil_id where i.finalidad='responsable'),
    'responsables',(select coalesce(jsonb_agg(jsonb_build_object('perfil_id',r.perfil_id,'usuario_id',r.usuario_id,'nombre',p.nombre,'correo',a.email)),'[]'::jsonb) from mimo_v12_privado.responsables r join public.perfiles_especiales p on p.id=r.perfil_id join auth.users a on a.id=r.usuario_id),
    'propuestas',(select coalesce(jsonb_agg(jsonb_build_object('id',s.id,'nombre',p.nombre,'zona',s.zona,'especies',s.especies,'descripcion',s.descripcion,'estado',s.estado) order by s.creado_en desc),'[]'::jsonb) from mimo_v12_privado.propuestas s join public.perfiles_especiales p on p.id=s.perfil_id where s.estado='Pendiente'));
 elsif accion='revocar' then
   update mimo_v12_privado.invitaciones set revocado_en=now() where id=(datos->>'id')::uuid and finalidad='responsable' and usado_en is null and revocado_en is null;
   if not found then raise exception 'La invitación ya no está pendiente.'; end if;
 elsif accion='quitar' then
   perfil := (datos->>'perfil_id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil for update;
   delete from mimo_v12_privado.responsables r where r.perfil_id=perfil and r.usuario_id=(datos->>'usuario_id')::uuid;
   update mimo_v12_privado.invitaciones i set revocado_en=now() where i.perfil_id=perfil and i.usado_en is null and i.revocado_en is null and i.correo=(select lower(a.email) from auth.users a where a.id=(datos->>'usuario_id')::uuid);
   update mimo_v12_privado.propuestas s set estado='Rechazada',revisado_en=now() where s.perfil_id=perfil and s.autor_id=(datos->>'usuario_id')::uuid and s.estado='Pendiente';
 elsif accion='revisar' then
   select s.perfil_id into perfil from mimo_v12_privado.propuestas s where s.id=(datos->>'id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil for update;
   select * into prop from mimo_v12_privado.propuestas s where s.id=(datos->>'id')::uuid and s.estado='Pendiente' for update;
   if not found then raise exception 'Propuesta ya revisada o inexistente.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Revisá la ficha desde el alta veterinaria'; end if;
   if datos->>'decision'='Aprobada' then
     update public.perfiles_especiales p set zona=prop.zona,especies=prop.especies,descripcion=prop.descripcion,actualizado_en=now() where p.id=prop.perfil_id and p.estado<>'Archivado';
     if not found then raise exception 'La ficha está archivada.'; end if;
   elsif datos->>'decision' is distinct from 'Rechazada' then raise exception 'Decisión inválida.'; end if;
   update mimo_v12_privado.propuestas set estado=datos->>'decision',revisado_en=now() where id=prop.id;
 else raise exception 'Operación inválida.';
 end if;
 return jsonb_build_object('ok',true);
end; $function$;
commit;
 or prof->>'pais' !~ '^[A-Z]{2} or char_length(prof->>'nombre')>100 or char_length(prof->>'matricula')>80 or char_length((prof->>'jurisdiccion')||' · '||(prof->>'entidad'))>180 or char_length(prof->>'provincia')>100 or char_length(prof->>'localidad')>100 or char_length(coalesce(prof->>'cobertura',''))>300 or char_length(prof->>'especies')>300 or char_length(coalesce(prof->>'especialidades',''))>300 then raise exception 'Revisá la extensión de los campos profesionales'; end if;
   if pc and not mimo_v12_privado.vet_completo(clin,array['nombre','direccion','pais','provincia','localidad','servicios']) then raise exception 'Completá la clínica si solicitás publicarla'; end if;
   if pe and (not mimo_v12_privado.vet_completo(est,array['servicios','especies','tamanos','modalidad']) or not mimo_v12_privado.vet_completo(clin,array['nombre','direccion','pais','provincia','localidad'])) then raise exception 'Completá la estética y su establecimiento si solicitás publicarla'; end if;
  end if;
  if coalesce(clin->>'lat','')<>'' or coalesce(clin->>'lng','')<>'' then
   if coalesce(clin->>'lat','') !~ '^-?[0-9]+(\.[0-9]+)?$' or coalesce(clin->>'lng','') !~ '^-?[0-9]+(\.[0-9]+)?$' then raise exception 'Coordenadas inválidas'; end if;
   if abs((clin->>'lat')::numeric)>90 or abs((clin->>'lng')::numeric)>180 then raise exception 'Coordenadas inválidas'; end if;
  end if;
  insert into mimo_v12_privado.vet_personal(perfil_id,datos) values(p,personal) on conflict on constraint vet_personal_pkey do update set datos=excluded.datos;
  update mimo_v12_privado.vet_alta a set profesional=prof,solicita=pp,estado=case when enviar then 'pendiente' else 'borrador' end,verificado_en=null,actualizado_en=now() where a.perfil_id=p;
  -- Solo la ficha gestionada por este flujo pasa a revisión. No borra reservas ni datos históricos.
  update public.perfiles_especiales f set estado='Borrador',autorizado=false,actualizado_en=now() where f.id=p;
  insert into mimo_v12_privado.vet_clinicas(perfil_id,datos,activa,solicita,estado) values(p,clin,tc,pc,case when enviar and pc then 'pendiente' else 'borrador' end) on conflict on constraint vet_clinicas_perfil_id_key do update set datos=excluded.datos,activa=excluded.activa,solicita=excluded.solicita,estado=excluded.estado returning id into cid;
  insert into mimo_v12_privado.vet_esteticas(clinica_id,datos,activa,solicita,estado) values(cid,est,te,pe,case when enviar and pe then 'pendiente' else 'borrador' end) on conflict on constraint vet_esteticas_clinica_id_key do update set datos=excluded.datos,activa=excluded.activa,solicita=excluded.solicita,estado=excluded.estado;
  return mimo_v12_privado.vet_datos(p)||jsonb_build_object('correo',correo);
 elsif accion='revisar' then
  destino:=datos->>'entidad';decision:=datos->>'decision';nota:=btrim(coalesce(datos->>'nota',''));
  if destino not in ('profesional','clinica','estetica') or decision not in ('aprobado','rechazado','suspendido') or char_length(nota) not between 1 and 1200 then raise exception 'Decisión inválida o sin motivo'; end if;
  if v.titular is null or not exists(select 1 from mimo_v12_privado.responsables r where r.perfil_id=p and r.usuario_id=v.titular) or v.titular=u then raise exception 'No se puede revisar esta ficha'; end if;
  if destino='profesional' then
   if decision='aprobado' and (v.estado<>'pendiente' or coalesce((datos->>'matricula_comprobada')::boolean,false) is not true) then raise exception 'Requiere matrícula comprobada y ficha pendiente'; end if;
   prof:=v.profesional;
   update mimo_v12_privado.vet_alta a set estado=decision,verificado_en=case when decision='aprobado' then now() else null end,actualizado_en=now() where a.perfil_id=p;
   if decision='aprobado' then
    update public.perfiles_especiales f set nombre=prof->>'nombre',pais=prof->>'pais',provincia=prof->>'provincia',ciudad=prof->>'localidad',zona=coalesce(prof->>'cobertura',''),especies=prof->>'especies',matricula=prof->>'matricula',autoridad=(prof->>'jurisdiccion')||' · '||(prof->>'entidad'),especialidad=coalesce(prof->>'especialidades',''),descripcion=coalesce(prof->>'descripcion',''),estado=case when v.solicita then 'Publicado local' else 'Borrador' end,autorizado=v.solicita,actualizado_en=now() where f.id=p;
   else update public.perfiles_especiales f set estado='Borrador',autorizado=false,actualizado_en=now() where f.id=p; end if;
  elsif destino='clinica' then
   update mimo_v12_privado.vet_clinicas c set estado=decision where c.perfil_id=p and (decision<>'aprobado' or (c.estado='pendiente' and c.activa and c.solicita and mimo_v12_privado.vet_aprobado(p)));
   if not found then raise exception 'Clínica no pendiente o profesional no aprobado'; end if;
  else
   update mimo_v12_privado.vet_esteticas e set estado=decision from mimo_v12_privado.vet_clinicas c where c.perfil_id=p and e.clinica_id=c.id and (decision<>'aprobado' or (e.estado='pendiente' and e.activa and e.solicita and c.activa and mimo_v12_privado.vet_aprobado(p)));
   if not found then raise exception 'Estética no pendiente o profesional no aprobado'; end if;
  end if;
  insert into mimo_v12_privado.vet_auditoria(perfil_id,actor,accion,nota) values(p,u,destino||':'||decision,nota);
  return jsonb_build_object('ok',true);
 end if;
 raise exception 'Operación inválida';
end $$;
-- Evita publicación por el editor institucional anterior mientras no exista aprobación.
create or replace function mimo_v12_privado.vet_proteger_publicacion()
returns trigger language plpgsql security definer set search_path='' as $$
begin
 if new.estado='Publicado local' and exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=new.id) and not exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=new.id and a.solicita and mimo_v12_privado.vet_aprobado(new.id) and new.tipo='veterinario' and new.autorizado and a.profesional->>'matricula'=new.matricula and a.profesional->>'nombre'=new.nombre and ((a.profesional->>'jurisdiccion')||' · '||(a.profesional->>'entidad'))=new.autoridad and a.profesional->>'pais'=new.pais and a.profesional->>'provincia'=new.provincia and a.profesional->>'localidad'=new.ciudad and a.profesional->>'especies'=new.especies and coalesce(a.profesional->>'cobertura','')=new.zona and coalesce(a.profesional->>'especialidades','')=new.especialidad and coalesce(a.profesional->>'descripcion','')=new.descripcion) then raise exception 'La ficha veterinaria requiere revisión y consentimiento'; end if;
 return new;
end $$;
create trigger vet_proteger_publicacion before update on public.perfiles_especiales for each row execute function mimo_v12_privado.vet_proteger_publicacion();
-- Si se retira un responsable, retirar la ficha del directorio sin borrar sus datos.
create or replace function mimo_v12_privado.vet_retira_responsable()
returns trigger language plpgsql security definer set search_path='' as $
begin
 if exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=old.perfil_id and a.titular=old.usuario_id) then
  update mimo_v12_privado.vet_alta a set estado='suspendido',verificado_en=null,actualizado_en=now() where a.perfil_id=old.perfil_id;
  update public.perfiles_especiales f set estado='Borrador',autorizado=false where f.id=old.perfil_id and f.estado<>'Archivado';
  insert into mimo_v12_privado.vet_auditoria(perfil_id,actor,accion) select old.perfil_id,coalesce(auth.uid(),old.usuario_id),'retirar_responsable';
 end if;
 return old;
end $;
create trigger vet_retira_responsable after delete on mimo_v12_privado.responsables for each row execute function mimo_v12_privado.vet_retira_responsable();
revoke all on function mimo_v12_privado.vet_retira_responsable() from public,anon,authenticated;
create or replace function public.mimo_vet_v1(accion text,datos jsonb default '{}'::jsonb)
returns jsonb language sql set search_path='' as $$ select mimo_v12_privado.vet_operar(accion,datos) $$;
revoke all on function mimo_v12_privado.vet_confirmado(),mimo_v12_privado.vet_admin(),mimo_v12_privado.vet_titular(uuid),mimo_v12_privado.vet_aprobado(uuid),mimo_v12_privado.vet_campos(jsonb,text[]),mimo_v12_privado.vet_completo(jsonb,text[]),mimo_v12_privado.vet_datos(uuid),mimo_v12_privado.vet_operar(text,jsonb),mimo_v12_privado.vet_proteger_publicacion() from public,anon,authenticated;
revoke all on function public.mimo_vet_v1(text,jsonb) from public,anon;
grant execute on function mimo_v12_privado.vet_operar(text,jsonb),public.mimo_vet_v1(text,jsonb) to authenticated;
-- Conserva la API institucional y excluye el circuito veterinario de las operaciones antiguas.
CREATE OR REPLACE FUNCTION mimo_v12_privado.operar(accion text, datos jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
 u uuid := auth.uid();
 correo_actual text;
 admin boolean;
 perfil uuid;
 v_correo text;
 token text;
 inv mimo_v12_privado.invitaciones%rowtype;
 prop mimo_v12_privado.propuestas%rowtype;
 salida jsonb;
begin
 select lower(a.email) into correo_actual from auth.users a
 where a.id=u and a.email_confirmed_at is not null and a.deleted_at is null and a.is_anonymous is not true;
 if u is null or correo_actual is null then raise exception 'Necesitás una cuenta con correo confirmado.'; end if;
 select exists(select 1 from public.permisos p where p.usuario_id=u and p.rol in ('administrador','superadministrador')) into admin;
 if accion in ('crear','listar_admin','revocar','quitar','revisar','crear_ficha') and not admin then raise exception 'Acceso administrativo requerido.'; end if;
 if accion='crear_ficha' then
   insert into public.perfiles_especiales(tipo,nombre,pais,provincia,ciudad,organizacion)
   values(datos->>'tipo',trim(datos->>'nombre'),upper(trim(datos->>'pais')),trim(datos->>'provincia'),trim(datos->>'ciudad'),case when datos->>'tipo'='rescatista' then datos->>'organizacion' else '' end)
   returning id into perfil;
   insert into public.perfiles_especiales_privados(id,contacto,notas) values(perfil,'','');
   return jsonb_build_object('perfil_id',perfil);
 elsif accion='crear' then
   perfil := (datos->>'perfil_id')::uuid; v_correo := lower(trim(datos->>'correo')); token := datos->>'token';
   if v_correo is null or char_length(v_correo)>254 or v_correo !~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+ or token is null or token !~ '^[0-9a-f]{64} then raise exception 'Correo o invitación inválidos.'; end if;
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found then raise exception 'Ficha inexistente o archivada.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Usá el alta veterinaria'; end if;
   update mimo_v12_privado.invitaciones i set revocado_en=now() where i.perfil_id=perfil and i.correo=v_correo and i.usado_en is null and i.revocado_en is null;
   insert into mimo_v12_privado.invitaciones(perfil_id,correo,huella,creado_por) values(perfil,v_correo,sha256(convert_to(token,'UTF8')),u) returning * into inv;
   return jsonb_build_object('id',inv.id,'vence_en',inv.vence_en);
 elsif accion='aceptar' then
   token := datos->>'token';
   if token is null or token !~ '^[0-9a-f]{64} then raise exception 'Invitación inválida.'; end if;
   -- Bloqueo en el mismo orden que crear: primero ficha, luego invitación.
   select i.perfil_id into perfil from mimo_v12_privado.invitaciones i where i.huella=sha256(convert_to(token,'UTF8')) and i.finalidad='responsable';
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found then raise exception 'Invitación inválida, vencida o revocada.'; end if;
   update mimo_v12_privado.invitaciones i set usado_en=now(),usado_por=u
    where i.huella=sha256(convert_to(token,'UTF8')) and i.finalidad='responsable' and i.correo=correo_actual and i.usado_en is null and i.revocado_en is null and i.vence_en>now() returning * into inv;
   if not found then raise exception 'Invitación inválida, vencida, usada, revocada o destinada a otro correo.'; end if;
   insert into mimo_v12_privado.responsables(perfil_id,usuario_id) values(inv.perfil_id,u) on conflict do nothing;
   return jsonb_build_object('perfil_id',inv.perfil_id);
 elsif accion='mis_perfiles' then
   select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'nombre',p.nombre,'tipo',p.tipo,'estado',p.estado,'zona',p.zona,'especies',p.especies,'descripcion',p.descripcion) order by p.nombre),'[]'::jsonb) into salida
   from public.perfiles_especiales p join mimo_v12_privado.responsables r on r.perfil_id=p.id where r.usuario_id=u and p.estado<>'Archivado';
   return salida;
 elsif accion='proponer' then
   perfil := (datos->>'perfil_id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found or not exists(select 1 from mimo_v12_privado.responsables r where r.perfil_id=perfil and r.usuario_id=u) then raise exception 'No administrás esta ficha.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Editá la ficha desde el alta veterinaria'; end if;
   insert into mimo_v12_privado.propuestas(perfil_id,autor_id,zona,especies,descripcion) values(perfil,u,coalesce(datos->>'zona',''),coalesce(datos->>'especies',''),coalesce(datos->>'descripcion',''));
   return jsonb_build_object('ok',true);
 elsif accion='listar_admin' then
   return jsonb_build_object(
    'fichas',(select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'nombre',p.nombre,'tipo',p.tipo,'estado',p.estado) order by p.nombre),'[]'::jsonb) from public.perfiles_especiales p),
    'invitaciones',(select coalesce(jsonb_agg(jsonb_build_object('id',i.id,'perfil_id',i.perfil_id,'nombre',p.nombre,'correo',i.correo,'vence_en',i.vence_en,'estado',case when i.usado_en is not null then 'Usada' when i.revocado_en is not null then 'Revocada' when i.vence_en<=now() then 'Vencida' else 'Pendiente' end) order by i.creado_en desc),'[]'::jsonb) from mimo_v12_privado.invitaciones i join public.perfiles_especiales p on p.id=i.perfil_id where i.finalidad='responsable'),
    'responsables',(select coalesce(jsonb_agg(jsonb_build_object('perfil_id',r.perfil_id,'usuario_id',r.usuario_id,'nombre',p.nombre,'correo',a.email)),'[]'::jsonb) from mimo_v12_privado.responsables r join public.perfiles_especiales p on p.id=r.perfil_id join auth.users a on a.id=r.usuario_id),
    'propuestas',(select coalesce(jsonb_agg(jsonb_build_object('id',s.id,'nombre',p.nombre,'zona',s.zona,'especies',s.especies,'descripcion',s.descripcion,'estado',s.estado) order by s.creado_en desc),'[]'::jsonb) from mimo_v12_privado.propuestas s join public.perfiles_especiales p on p.id=s.perfil_id where s.estado='Pendiente'));
 elsif accion='revocar' then
   update mimo_v12_privado.invitaciones set revocado_en=now() where id=(datos->>'id')::uuid and finalidad='responsable' and usado_en is null and revocado_en is null;
   if not found then raise exception 'La invitación ya no está pendiente.'; end if;
 elsif accion='quitar' then
   perfil := (datos->>'perfil_id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil for update;
   delete from mimo_v12_privado.responsables r where r.perfil_id=perfil and r.usuario_id=(datos->>'usuario_id')::uuid;
   update mimo_v12_privado.invitaciones i set revocado_en=now() where i.perfil_id=perfil and i.usado_en is null and i.revocado_en is null and i.correo=(select lower(a.email) from auth.users a where a.id=(datos->>'usuario_id')::uuid);
   update mimo_v12_privado.propuestas s set estado='Rechazada',revisado_en=now() where s.perfil_id=perfil and s.autor_id=(datos->>'usuario_id')::uuid and s.estado='Pendiente';
 elsif accion='revisar' then
   select s.perfil_id into perfil from mimo_v12_privado.propuestas s where s.id=(datos->>'id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil for update;
   select * into prop from mimo_v12_privado.propuestas s where s.id=(datos->>'id')::uuid and s.estado='Pendiente' for update;
   if not found then raise exception 'Propuesta ya revisada o inexistente.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Revisá la ficha desde el alta veterinaria'; end if;
   if datos->>'decision'='Aprobada' then
     update public.perfiles_especiales p set zona=prop.zona,especies=prop.especies,descripcion=prop.descripcion,actualizado_en=now() where p.id=prop.perfil_id and p.estado<>'Archivado';
     if not found then raise exception 'La ficha está archivada.'; end if;
   elsif datos->>'decision' is distinct from 'Rechazada' then raise exception 'Decisión inválida.'; end if;
   update mimo_v12_privado.propuestas set estado=datos->>'decision',revisado_en=now() where id=prop.id;
 else raise exception 'Operación inválida.';
 end if;
 return jsonb_build_object('ok',true);
end; $function$;
commit;
 or char_length(prof->>'nombre')>100 or char_length(prof->>'matricula')>80 or char_length((prof->>'jurisdiccion')||' · '||(prof->>'entidad'))>180 or char_length(prof->>'provincia')>100 or char_length(prof->>'localidad')>100 or char_length(coalesce(prof->>'cobertura',''))>300 or char_length(prof->>'especies')>300 or char_length(coalesce(prof->>'especialidades',''))>300 then raise exception 'Revisá la extensión de los campos profesionales'; end if;
   if pc and not mimo_v12_privado.vet_completo(clin,array['nombre','direccion','pais','provincia','localidad','servicios']) then raise exception 'Completá la clínica si solicitás publicarla'; end if;
   if pe and (not mimo_v12_privado.vet_completo(est,array['servicios','especies','tamanos','modalidad']) or not mimo_v12_privado.vet_completo(clin,array['nombre','direccion','pais','provincia','localidad'])) then raise exception 'Completá la estética y su establecimiento si solicitás publicarla'; end if;
  end if;
  if coalesce(clin->>'lat','')<>'' or coalesce(clin->>'lng','')<>'' then
   if coalesce(clin->>'lat','') !~ '^-?[0-9]+(\.[0-9]+)?$' or coalesce(clin->>'lng','') !~ '^-?[0-9]+(\.[0-9]+)?$' then raise exception 'Coordenadas inválidas'; end if;
   if abs((clin->>'lat')::numeric)>90 or abs((clin->>'lng')::numeric)>180 then raise exception 'Coordenadas inválidas'; end if;
  end if;
  insert into mimo_v12_privado.vet_personal(perfil_id,datos) values(p,personal) on conflict on constraint vet_personal_pkey do update set datos=excluded.datos;
  update mimo_v12_privado.vet_alta a set profesional=prof,solicita=pp,estado=case when enviar then 'pendiente' else 'borrador' end,verificado_en=null,actualizado_en=now() where a.perfil_id=p;
  -- Solo la ficha gestionada por este flujo pasa a revisión. No borra reservas ni datos históricos.
  update public.perfiles_especiales f set estado='Borrador',autorizado=false,actualizado_en=now() where f.id=p;
  insert into mimo_v12_privado.vet_clinicas(perfil_id,datos,activa,solicita,estado) values(p,clin,tc,pc,case when enviar and pc then 'pendiente' else 'borrador' end) on conflict on constraint vet_clinicas_perfil_id_key do update set datos=excluded.datos,activa=excluded.activa,solicita=excluded.solicita,estado=excluded.estado returning id into cid;
  insert into mimo_v12_privado.vet_esteticas(clinica_id,datos,activa,solicita,estado) values(cid,est,te,pe,case when enviar and pe then 'pendiente' else 'borrador' end) on conflict on constraint vet_esteticas_clinica_id_key do update set datos=excluded.datos,activa=excluded.activa,solicita=excluded.solicita,estado=excluded.estado;
  return mimo_v12_privado.vet_datos(p)||jsonb_build_object('correo',correo);
 elsif accion='revisar' then
  destino:=datos->>'entidad';decision:=datos->>'decision';nota:=btrim(coalesce(datos->>'nota',''));
  if destino not in ('profesional','clinica','estetica') or decision not in ('aprobado','rechazado','suspendido') or char_length(nota) not between 1 and 1200 then raise exception 'Decisión inválida o sin motivo'; end if;
  if v.titular is null or not exists(select 1 from mimo_v12_privado.responsables r where r.perfil_id=p and r.usuario_id=v.titular) or v.titular=u then raise exception 'No se puede revisar esta ficha'; end if;
  if destino='profesional' then
   if decision='aprobado' and (v.estado<>'pendiente' or coalesce((datos->>'matricula_comprobada')::boolean,false) is not true) then raise exception 'Requiere matrícula comprobada y ficha pendiente'; end if;
   prof:=v.profesional;
   update mimo_v12_privado.vet_alta a set estado=decision,verificado_en=case when decision='aprobado' then now() else null end,actualizado_en=now() where a.perfil_id=p;
   if decision='aprobado' then
    update public.perfiles_especiales f set nombre=prof->>'nombre',pais=prof->>'pais',provincia=prof->>'provincia',ciudad=prof->>'localidad',zona=coalesce(prof->>'cobertura',''),especies=prof->>'especies',matricula=prof->>'matricula',autoridad=(prof->>'jurisdiccion')||' · '||(prof->>'entidad'),especialidad=coalesce(prof->>'especialidades',''),descripcion=coalesce(prof->>'descripcion',''),estado=case when v.solicita then 'Publicado local' else 'Borrador' end,autorizado=v.solicita,actualizado_en=now() where f.id=p;
   else update public.perfiles_especiales f set estado='Borrador',autorizado=false,actualizado_en=now() where f.id=p; end if;
  elsif destino='clinica' then
   update mimo_v12_privado.vet_clinicas c set estado=decision where c.perfil_id=p and (decision<>'aprobado' or (c.estado='pendiente' and c.activa and c.solicita and mimo_v12_privado.vet_aprobado(p)));
   if not found then raise exception 'Clínica no pendiente o profesional no aprobado'; end if;
  else
   update mimo_v12_privado.vet_esteticas e set estado=decision from mimo_v12_privado.vet_clinicas c where c.perfil_id=p and e.clinica_id=c.id and (decision<>'aprobado' or (e.estado='pendiente' and e.activa and e.solicita and c.activa and mimo_v12_privado.vet_aprobado(p)));
   if not found then raise exception 'Estética no pendiente o profesional no aprobado'; end if;
  end if;
  insert into mimo_v12_privado.vet_auditoria(perfil_id,actor,accion,nota) values(p,u,destino||':'||decision,nota);
  return jsonb_build_object('ok',true);
 end if;
 raise exception 'Operación inválida';
end $$;
-- Evita publicación por el editor institucional anterior mientras no exista aprobación.
create or replace function mimo_v12_privado.vet_proteger_publicacion()
returns trigger language plpgsql security definer set search_path='' as $$
begin
 if new.estado='Publicado local' and exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=new.id) and not exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=new.id and a.solicita and mimo_v12_privado.vet_aprobado(new.id) and new.tipo='veterinario' and new.autorizado and a.profesional->>'matricula'=new.matricula and a.profesional->>'nombre'=new.nombre and ((a.profesional->>'jurisdiccion')||' · '||(a.profesional->>'entidad'))=new.autoridad and a.profesional->>'pais'=new.pais and a.profesional->>'provincia'=new.provincia and a.profesional->>'localidad'=new.ciudad and a.profesional->>'especies'=new.especies and coalesce(a.profesional->>'cobertura','')=new.zona and coalesce(a.profesional->>'especialidades','')=new.especialidad and coalesce(a.profesional->>'descripcion','')=new.descripcion) then raise exception 'La ficha veterinaria requiere revisión y consentimiento'; end if;
 return new;
end $$;
create trigger vet_proteger_publicacion before update on public.perfiles_especiales for each row execute function mimo_v12_privado.vet_proteger_publicacion();
-- Si se retira un responsable, retirar la ficha del directorio sin borrar sus datos.
create or replace function mimo_v12_privado.vet_retira_responsable()
returns trigger language plpgsql security definer set search_path='' as $
begin
 if exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=old.perfil_id and a.titular=old.usuario_id) then
  update mimo_v12_privado.vet_alta a set estado='suspendido',verificado_en=null,actualizado_en=now() where a.perfil_id=old.perfil_id;
  update public.perfiles_especiales f set estado='Borrador',autorizado=false where f.id=old.perfil_id and f.estado<>'Archivado';
  insert into mimo_v12_privado.vet_auditoria(perfil_id,actor,accion) select old.perfil_id,coalesce(auth.uid(),old.usuario_id),'retirar_responsable';
 end if;
 return old;
end $;
create trigger vet_retira_responsable after delete on mimo_v12_privado.responsables for each row execute function mimo_v12_privado.vet_retira_responsable();
revoke all on function mimo_v12_privado.vet_retira_responsable() from public,anon,authenticated;
create or replace function public.mimo_vet_v1(accion text,datos jsonb default '{}'::jsonb)
returns jsonb language sql set search_path='' as $$ select mimo_v12_privado.vet_operar(accion,datos) $$;
revoke all on function mimo_v12_privado.vet_confirmado(),mimo_v12_privado.vet_admin(),mimo_v12_privado.vet_titular(uuid),mimo_v12_privado.vet_aprobado(uuid),mimo_v12_privado.vet_campos(jsonb,text[]),mimo_v12_privado.vet_completo(jsonb,text[]),mimo_v12_privado.vet_datos(uuid),mimo_v12_privado.vet_operar(text,jsonb),mimo_v12_privado.vet_proteger_publicacion() from public,anon,authenticated;
revoke all on function public.mimo_vet_v1(text,jsonb) from public,anon;
grant execute on function mimo_v12_privado.vet_operar(text,jsonb),public.mimo_vet_v1(text,jsonb) to authenticated;
-- Conserva la API institucional y excluye el circuito veterinario de las operaciones antiguas.
CREATE OR REPLACE FUNCTION mimo_v12_privado.operar(accion text, datos jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
 u uuid := auth.uid();
 correo_actual text;
 admin boolean;
 perfil uuid;
 v_correo text;
 token text;
 inv mimo_v12_privado.invitaciones%rowtype;
 prop mimo_v12_privado.propuestas%rowtype;
 salida jsonb;
begin
 select lower(a.email) into correo_actual from auth.users a
 where a.id=u and a.email_confirmed_at is not null and a.deleted_at is null and a.is_anonymous is not true;
 if u is null or correo_actual is null then raise exception 'Necesitás una cuenta con correo confirmado.'; end if;
 select exists(select 1 from public.permisos p where p.usuario_id=u and p.rol in ('administrador','superadministrador')) into admin;
 if accion in ('crear','listar_admin','revocar','quitar','revisar','crear_ficha') and not admin then raise exception 'Acceso administrativo requerido.'; end if;
 if accion='crear_ficha' then
   insert into public.perfiles_especiales(tipo,nombre,pais,provincia,ciudad,organizacion)
   values(datos->>'tipo',trim(datos->>'nombre'),upper(trim(datos->>'pais')),trim(datos->>'provincia'),trim(datos->>'ciudad'),case when datos->>'tipo'='rescatista' then datos->>'organizacion' else '' end)
   returning id into perfil;
   insert into public.perfiles_especiales_privados(id,contacto,notas) values(perfil,'','');
   return jsonb_build_object('perfil_id',perfil);
 elsif accion='crear' then
   perfil := (datos->>'perfil_id')::uuid; v_correo := lower(trim(datos->>'correo')); token := datos->>'token';
   if v_correo is null or char_length(v_correo)>254 or v_correo !~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+ or token is null or token !~ '^[0-9a-f]{64} then raise exception 'Correo o invitación inválidos.'; end if;
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found then raise exception 'Ficha inexistente o archivada.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Usá el alta veterinaria'; end if;
   update mimo_v12_privado.invitaciones i set revocado_en=now() where i.perfil_id=perfil and i.correo=v_correo and i.usado_en is null and i.revocado_en is null;
   insert into mimo_v12_privado.invitaciones(perfil_id,correo,huella,creado_por) values(perfil,v_correo,sha256(convert_to(token,'UTF8')),u) returning * into inv;
   return jsonb_build_object('id',inv.id,'vence_en',inv.vence_en);
 elsif accion='aceptar' then
   token := datos->>'token';
   if token is null or token !~ '^[0-9a-f]{64} then raise exception 'Invitación inválida.'; end if;
   -- Bloqueo en el mismo orden que crear: primero ficha, luego invitación.
   select i.perfil_id into perfil from mimo_v12_privado.invitaciones i where i.huella=sha256(convert_to(token,'UTF8')) and i.finalidad='responsable';
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found then raise exception 'Invitación inválida, vencida o revocada.'; end if;
   update mimo_v12_privado.invitaciones i set usado_en=now(),usado_por=u
    where i.huella=sha256(convert_to(token,'UTF8')) and i.finalidad='responsable' and i.correo=correo_actual and i.usado_en is null and i.revocado_en is null and i.vence_en>now() returning * into inv;
   if not found then raise exception 'Invitación inválida, vencida, usada, revocada o destinada a otro correo.'; end if;
   insert into mimo_v12_privado.responsables(perfil_id,usuario_id) values(inv.perfil_id,u) on conflict do nothing;
   return jsonb_build_object('perfil_id',inv.perfil_id);
 elsif accion='mis_perfiles' then
   select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'nombre',p.nombre,'tipo',p.tipo,'estado',p.estado,'zona',p.zona,'especies',p.especies,'descripcion',p.descripcion) order by p.nombre),'[]'::jsonb) into salida
   from public.perfiles_especiales p join mimo_v12_privado.responsables r on r.perfil_id=p.id where r.usuario_id=u and p.estado<>'Archivado';
   return salida;
 elsif accion='proponer' then
   perfil := (datos->>'perfil_id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found or not exists(select 1 from mimo_v12_privado.responsables r where r.perfil_id=perfil and r.usuario_id=u) then raise exception 'No administrás esta ficha.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Editá la ficha desde el alta veterinaria'; end if;
   insert into mimo_v12_privado.propuestas(perfil_id,autor_id,zona,especies,descripcion) values(perfil,u,coalesce(datos->>'zona',''),coalesce(datos->>'especies',''),coalesce(datos->>'descripcion',''));
   return jsonb_build_object('ok',true);
 elsif accion='listar_admin' then
   return jsonb_build_object(
    'fichas',(select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'nombre',p.nombre,'tipo',p.tipo,'estado',p.estado) order by p.nombre),'[]'::jsonb) from public.perfiles_especiales p),
    'invitaciones',(select coalesce(jsonb_agg(jsonb_build_object('id',i.id,'perfil_id',i.perfil_id,'nombre',p.nombre,'correo',i.correo,'vence_en',i.vence_en,'estado',case when i.usado_en is not null then 'Usada' when i.revocado_en is not null then 'Revocada' when i.vence_en<=now() then 'Vencida' else 'Pendiente' end) order by i.creado_en desc),'[]'::jsonb) from mimo_v12_privado.invitaciones i join public.perfiles_especiales p on p.id=i.perfil_id where i.finalidad='responsable'),
    'responsables',(select coalesce(jsonb_agg(jsonb_build_object('perfil_id',r.perfil_id,'usuario_id',r.usuario_id,'nombre',p.nombre,'correo',a.email)),'[]'::jsonb) from mimo_v12_privado.responsables r join public.perfiles_especiales p on p.id=r.perfil_id join auth.users a on a.id=r.usuario_id),
    'propuestas',(select coalesce(jsonb_agg(jsonb_build_object('id',s.id,'nombre',p.nombre,'zona',s.zona,'especies',s.especies,'descripcion',s.descripcion,'estado',s.estado) order by s.creado_en desc),'[]'::jsonb) from mimo_v12_privado.propuestas s join public.perfiles_especiales p on p.id=s.perfil_id where s.estado='Pendiente'));
 elsif accion='revocar' then
   update mimo_v12_privado.invitaciones set revocado_en=now() where id=(datos->>'id')::uuid and finalidad='responsable' and usado_en is null and revocado_en is null;
   if not found then raise exception 'La invitación ya no está pendiente.'; end if;
 elsif accion='quitar' then
   perfil := (datos->>'perfil_id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil for update;
   delete from mimo_v12_privado.responsables r where r.perfil_id=perfil and r.usuario_id=(datos->>'usuario_id')::uuid;
   update mimo_v12_privado.invitaciones i set revocado_en=now() where i.perfil_id=perfil and i.usado_en is null and i.revocado_en is null and i.correo=(select lower(a.email) from auth.users a where a.id=(datos->>'usuario_id')::uuid);
   update mimo_v12_privado.propuestas s set estado='Rechazada',revisado_en=now() where s.perfil_id=perfil and s.autor_id=(datos->>'usuario_id')::uuid and s.estado='Pendiente';
 elsif accion='revisar' then
   select s.perfil_id into perfil from mimo_v12_privado.propuestas s where s.id=(datos->>'id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil for update;
   select * into prop from mimo_v12_privado.propuestas s where s.id=(datos->>'id')::uuid and s.estado='Pendiente' for update;
   if not found then raise exception 'Propuesta ya revisada o inexistente.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Revisá la ficha desde el alta veterinaria'; end if;
   if datos->>'decision'='Aprobada' then
     update public.perfiles_especiales p set zona=prop.zona,especies=prop.especies,descripcion=prop.descripcion,actualizado_en=now() where p.id=prop.perfil_id and p.estado<>'Archivado';
     if not found then raise exception 'La ficha está archivada.'; end if;
   elsif datos->>'decision' is distinct from 'Rechazada' then raise exception 'Decisión inválida.'; end if;
   update mimo_v12_privado.propuestas set estado=datos->>'decision',revisado_en=now() where id=prop.id;
 else raise exception 'Operación inválida.';
 end if;
 return jsonb_build_object('ok',true);
end; $function$;
commit;
) then raise exception 'Completá la estética y su establecimiento si solicitás publicarla'; end if;
  end if;
  if coalesce(clin->>'lat','')<>'' or coalesce(clin->>'lng','')<>'' then
   if coalesce(clin->>'lat','') !~ '^-?[0-9]+(\.[0-9]+)?$' or coalesce(clin->>'lng','') !~ '^-?[0-9]+(\.[0-9]+)?$' then raise exception 'Coordenadas inválidas'; end if;
   if abs((clin->>'lat')::numeric)>90 or abs((clin->>'lng')::numeric)>180 then raise exception 'Coordenadas inválidas'; end if;
  end if;
  insert into mimo_v12_privado.vet_personal(perfil_id,datos) values(p,personal) on conflict on constraint vet_personal_pkey do update set datos=excluded.datos;
  update mimo_v12_privado.vet_alta a set profesional=prof,solicita=pp,estado=case when enviar then 'pendiente' else 'borrador' end,verificado_en=null,actualizado_en=now() where a.perfil_id=p;
  -- Solo la ficha gestionada por este flujo pasa a revisión. No borra reservas ni datos históricos.
  update public.perfiles_especiales f set estado='Borrador',autorizado=false,actualizado_en=now() where f.id=p;
  insert into mimo_v12_privado.vet_clinicas(perfil_id,datos,activa,solicita,estado) values(p,clin,tc,pc,case when enviar and pc then 'pendiente' else 'borrador' end) on conflict on constraint vet_clinicas_perfil_id_key do update set datos=excluded.datos,activa=excluded.activa,solicita=excluded.solicita,estado=excluded.estado returning id into cid;
  insert into mimo_v12_privado.vet_esteticas(clinica_id,datos,activa,solicita,estado) values(cid,est,te,pe,case when enviar and pe then 'pendiente' else 'borrador' end) on conflict on constraint vet_esteticas_clinica_id_key do update set datos=excluded.datos,activa=excluded.activa,solicita=excluded.solicita,estado=excluded.estado;
  return mimo_v12_privado.vet_datos(p)||jsonb_build_object('correo',correo);
 elsif accion='revisar' then
  destino:=datos->>'entidad';decision:=datos->>'decision';nota:=btrim(coalesce(datos->>'nota',''));
  if destino is null or decision is null or destino not in ('profesional','clinica','estetica') or decision not in ('aprobado','rechazado','suspendido') or char_length(nota) not between 1 and 1200 then raise exception 'Decisión inválida o sin motivo'; end if;
  if v.titular is null or not exists(select 1 from mimo_v12_privado.responsables r where r.perfil_id=p and r.usuario_id=v.titular) or v.titular=u then raise exception 'No se puede revisar esta ficha'; end if;
  if destino='profesional' then
   if decision='aprobado' and (v.estado<>'pendiente' or coalesce((datos->>'matricula_comprobada')::boolean,false) is not true) then raise exception 'Requiere matrícula comprobada y ficha pendiente'; end if;
   prof:=v.profesional;
   update mimo_v12_privado.vet_alta a set estado=decision,verificado_en=case when decision='aprobado' then now() else null end,actualizado_en=now() where a.perfil_id=p;
   if decision='aprobado' then
    update public.perfiles_especiales f set nombre=prof->>'nombre',pais=prof->>'pais',provincia=prof->>'provincia',ciudad=prof->>'localidad',zona=coalesce(prof->>'cobertura',''),especies=prof->>'especies',matricula=prof->>'matricula',autoridad=(prof->>'jurisdiccion')||' · '||(prof->>'entidad'),especialidad=coalesce(prof->>'especialidades',''),descripcion=coalesce(prof->>'descripcion',''),estado=case when v.solicita then 'Publicado local' else 'Borrador' end,autorizado=v.solicita,actualizado_en=now() where f.id=p;
   else update public.perfiles_especiales f set estado='Borrador',autorizado=false,actualizado_en=now() where f.id=p; end if;
  elsif destino='clinica' then
   update mimo_v12_privado.vet_clinicas c set estado=decision where c.perfil_id=p and (decision<>'aprobado' or (c.estado='pendiente' and c.activa and c.solicita and mimo_v12_privado.vet_aprobado(p)));
   if not found then raise exception 'Clínica no pendiente o profesional no aprobado'; end if;
  else
   update mimo_v12_privado.vet_esteticas e set estado=decision from mimo_v12_privado.vet_clinicas c where c.perfil_id=p and e.clinica_id=c.id and (decision<>'aprobado' or (e.estado='pendiente' and e.activa and e.solicita and c.activa and mimo_v12_privado.vet_aprobado(p)));
   if not found then raise exception 'Estética no pendiente o profesional no aprobado'; end if;
  end if;
  insert into mimo_v12_privado.vet_auditoria(perfil_id,actor,accion,nota) values(p,u,destino||':'||decision,nota);
  return jsonb_build_object('ok',true);
 end if;
 raise exception 'Operación inválida';
end $$;
-- Evita publicación por el editor institucional anterior mientras no exista aprobación.
create or replace function mimo_v12_privado.vet_proteger_publicacion()
returns trigger language plpgsql security definer set search_path='' as $$
begin
 if new.estado='Publicado local' and exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=new.id) and not exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=new.id and a.solicita and mimo_v12_privado.vet_aprobado(new.id) and new.tipo='veterinario' and new.autorizado and a.profesional->>'matricula'=new.matricula and a.profesional->>'nombre'=new.nombre and ((a.profesional->>'jurisdiccion')||' · '||(a.profesional->>'entidad'))=new.autoridad and a.profesional->>'pais'=new.pais and a.profesional->>'provincia'=new.provincia and a.profesional->>'localidad'=new.ciudad and a.profesional->>'especies'=new.especies and coalesce(a.profesional->>'cobertura','')=new.zona and coalesce(a.profesional->>'especialidades','')=new.especialidad and coalesce(a.profesional->>'descripcion','')=new.descripcion) then raise exception 'La ficha veterinaria requiere revisión y consentimiento'; end if;
 return new;
end $$;
create trigger vet_proteger_publicacion before update on public.perfiles_especiales for each row execute function mimo_v12_privado.vet_proteger_publicacion();
-- Si se retira un responsable, retirar la ficha del directorio sin borrar sus datos.
create or replace function mimo_v12_privado.vet_retira_responsable()
returns trigger language plpgsql security definer set search_path='' as $
begin
 if exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=old.perfil_id and a.titular=old.usuario_id) then
  update mimo_v12_privado.vet_alta a set estado='suspendido',verificado_en=null,actualizado_en=now() where a.perfil_id=old.perfil_id;
  update public.perfiles_especiales f set estado='Borrador',autorizado=false where f.id=old.perfil_id and f.estado<>'Archivado';
  insert into mimo_v12_privado.vet_auditoria(perfil_id,actor,accion) select old.perfil_id,coalesce(auth.uid(),old.usuario_id),'retirar_responsable';
 end if;
 return old;
end $;
create trigger vet_retira_responsable after delete on mimo_v12_privado.responsables for each row execute function mimo_v12_privado.vet_retira_responsable();
revoke all on function mimo_v12_privado.vet_retira_responsable() from public,anon,authenticated;
create or replace function public.mimo_vet_v1(accion text,datos jsonb default '{}'::jsonb)
returns jsonb language sql set search_path='' as $$ select mimo_v12_privado.vet_operar(accion,datos) $$;
revoke all on function mimo_v12_privado.vet_confirmado(),mimo_v12_privado.vet_admin(),mimo_v12_privado.vet_titular(uuid),mimo_v12_privado.vet_aprobado(uuid),mimo_v12_privado.vet_campos(jsonb,text[]),mimo_v12_privado.vet_completo(jsonb,text[]),mimo_v12_privado.vet_datos(uuid),mimo_v12_privado.vet_operar(text,jsonb),mimo_v12_privado.vet_proteger_publicacion() from public,anon,authenticated;
revoke all on function public.mimo_vet_v1(text,jsonb) from public,anon;
grant execute on function mimo_v12_privado.vet_operar(text,jsonb),public.mimo_vet_v1(text,jsonb) to authenticated;
-- Conserva la API institucional y excluye el circuito veterinario de las operaciones antiguas.
CREATE OR REPLACE FUNCTION mimo_v12_privado.operar(accion text, datos jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
 u uuid := auth.uid();
 correo_actual text;
 admin boolean;
 perfil uuid;
 v_correo text;
 token text;
 inv mimo_v12_privado.invitaciones%rowtype;
 prop mimo_v12_privado.propuestas%rowtype;
 salida jsonb;
begin
 select lower(a.email) into correo_actual from auth.users a
 where a.id=u and a.email_confirmed_at is not null and a.deleted_at is null and a.is_anonymous is not true;
 if u is null or correo_actual is null then raise exception 'Necesitás una cuenta con correo confirmado.'; end if;
 select exists(select 1 from public.permisos p where p.usuario_id=u and p.rol in ('administrador','superadministrador')) into admin;
 if accion in ('crear','listar_admin','revocar','quitar','revisar','crear_ficha') and not admin then raise exception 'Acceso administrativo requerido.'; end if;
 if accion='crear_ficha' then
   insert into public.perfiles_especiales(tipo,nombre,pais,provincia,ciudad,organizacion)
   values(datos->>'tipo',trim(datos->>'nombre'),upper(trim(datos->>'pais')),trim(datos->>'provincia'),trim(datos->>'ciudad'),case when datos->>'tipo'='rescatista' then datos->>'organizacion' else '' end)
   returning id into perfil;
   insert into public.perfiles_especiales_privados(id,contacto,notas) values(perfil,'','');
   return jsonb_build_object('perfil_id',perfil);
 elsif accion='crear' then
   perfil := (datos->>'perfil_id')::uuid; v_correo := lower(trim(datos->>'correo')); token := datos->>'token';
   if v_correo is null or char_length(v_correo)>254 or v_correo !~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+ or token is null or token !~ '^[0-9a-f]{64} then raise exception 'Correo o invitación inválidos.'; end if;
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found then raise exception 'Ficha inexistente o archivada.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Usá el alta veterinaria'; end if;
   update mimo_v12_privado.invitaciones i set revocado_en=now() where i.perfil_id=perfil and i.correo=v_correo and i.usado_en is null and i.revocado_en is null;
   insert into mimo_v12_privado.invitaciones(perfil_id,correo,huella,creado_por) values(perfil,v_correo,sha256(convert_to(token,'UTF8')),u) returning * into inv;
   return jsonb_build_object('id',inv.id,'vence_en',inv.vence_en);
 elsif accion='aceptar' then
   token := datos->>'token';
   if token is null or token !~ '^[0-9a-f]{64} then raise exception 'Invitación inválida.'; end if;
   -- Bloqueo en el mismo orden que crear: primero ficha, luego invitación.
   select i.perfil_id into perfil from mimo_v12_privado.invitaciones i where i.huella=sha256(convert_to(token,'UTF8')) and i.finalidad='responsable';
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found then raise exception 'Invitación inválida, vencida o revocada.'; end if;
   update mimo_v12_privado.invitaciones i set usado_en=now(),usado_por=u
    where i.huella=sha256(convert_to(token,'UTF8')) and i.finalidad='responsable' and i.correo=correo_actual and i.usado_en is null and i.revocado_en is null and i.vence_en>now() returning * into inv;
   if not found then raise exception 'Invitación inválida, vencida, usada, revocada o destinada a otro correo.'; end if;
   insert into mimo_v12_privado.responsables(perfil_id,usuario_id) values(inv.perfil_id,u) on conflict do nothing;
   return jsonb_build_object('perfil_id',inv.perfil_id);
 elsif accion='mis_perfiles' then
   select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'nombre',p.nombre,'tipo',p.tipo,'estado',p.estado,'zona',p.zona,'especies',p.especies,'descripcion',p.descripcion) order by p.nombre),'[]'::jsonb) into salida
   from public.perfiles_especiales p join mimo_v12_privado.responsables r on r.perfil_id=p.id where r.usuario_id=u and p.estado<>'Archivado';
   return salida;
 elsif accion='proponer' then
   perfil := (datos->>'perfil_id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found or not exists(select 1 from mimo_v12_privado.responsables r where r.perfil_id=perfil and r.usuario_id=u) then raise exception 'No administrás esta ficha.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Editá la ficha desde el alta veterinaria'; end if;
   insert into mimo_v12_privado.propuestas(perfil_id,autor_id,zona,especies,descripcion) values(perfil,u,coalesce(datos->>'zona',''),coalesce(datos->>'especies',''),coalesce(datos->>'descripcion',''));
   return jsonb_build_object('ok',true);
 elsif accion='listar_admin' then
   return jsonb_build_object(
    'fichas',(select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'nombre',p.nombre,'tipo',p.tipo,'estado',p.estado) order by p.nombre),'[]'::jsonb) from public.perfiles_especiales p),
    'invitaciones',(select coalesce(jsonb_agg(jsonb_build_object('id',i.id,'perfil_id',i.perfil_id,'nombre',p.nombre,'correo',i.correo,'vence_en',i.vence_en,'estado',case when i.usado_en is not null then 'Usada' when i.revocado_en is not null then 'Revocada' when i.vence_en<=now() then 'Vencida' else 'Pendiente' end) order by i.creado_en desc),'[]'::jsonb) from mimo_v12_privado.invitaciones i join public.perfiles_especiales p on p.id=i.perfil_id where i.finalidad='responsable'),
    'responsables',(select coalesce(jsonb_agg(jsonb_build_object('perfil_id',r.perfil_id,'usuario_id',r.usuario_id,'nombre',p.nombre,'correo',a.email)),'[]'::jsonb) from mimo_v12_privado.responsables r join public.perfiles_especiales p on p.id=r.perfil_id join auth.users a on a.id=r.usuario_id),
    'propuestas',(select coalesce(jsonb_agg(jsonb_build_object('id',s.id,'nombre',p.nombre,'zona',s.zona,'especies',s.especies,'descripcion',s.descripcion,'estado',s.estado) order by s.creado_en desc),'[]'::jsonb) from mimo_v12_privado.propuestas s join public.perfiles_especiales p on p.id=s.perfil_id where s.estado='Pendiente'));
 elsif accion='revocar' then
   update mimo_v12_privado.invitaciones set revocado_en=now() where id=(datos->>'id')::uuid and finalidad='responsable' and usado_en is null and revocado_en is null;
   if not found then raise exception 'La invitación ya no está pendiente.'; end if;
 elsif accion='quitar' then
   perfil := (datos->>'perfil_id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil for update;
   delete from mimo_v12_privado.responsables r where r.perfil_id=perfil and r.usuario_id=(datos->>'usuario_id')::uuid;
   update mimo_v12_privado.invitaciones i set revocado_en=now() where i.perfil_id=perfil and i.usado_en is null and i.revocado_en is null and i.correo=(select lower(a.email) from auth.users a where a.id=(datos->>'usuario_id')::uuid);
   update mimo_v12_privado.propuestas s set estado='Rechazada',revisado_en=now() where s.perfil_id=perfil and s.autor_id=(datos->>'usuario_id')::uuid and s.estado='Pendiente';
 elsif accion='revisar' then
   select s.perfil_id into perfil from mimo_v12_privado.propuestas s where s.id=(datos->>'id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil for update;
   select * into prop from mimo_v12_privado.propuestas s where s.id=(datos->>'id')::uuid and s.estado='Pendiente' for update;
   if not found then raise exception 'Propuesta ya revisada o inexistente.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Revisá la ficha desde el alta veterinaria'; end if;
   if datos->>'decision'='Aprobada' then
     update public.perfiles_especiales p set zona=prop.zona,especies=prop.especies,descripcion=prop.descripcion,actualizado_en=now() where p.id=prop.perfil_id and p.estado<>'Archivado';
     if not found then raise exception 'La ficha está archivada.'; end if;
   elsif datos->>'decision' is distinct from 'Rechazada' then raise exception 'Decisión inválida.'; end if;
   update mimo_v12_privado.propuestas set estado=datos->>'decision',revisado_en=now() where id=prop.id;
 else raise exception 'Operación inválida.';
 end if;
 return jsonb_build_object('ok',true);
end; $function$;
commit;
 or char_length(prof->>'nombre')>100 or char_length(prof->>'matricula')>80 or char_length((prof->>'jurisdiccion')||' · '||(prof->>'entidad'))>180 or char_length(prof->>'provincia')>100 or char_length(prof->>'localidad')>100 or char_length(coalesce(prof->>'cobertura',''))>300 or char_length(prof->>'especies')>300 or char_length(coalesce(prof->>'especialidades',''))>300 then raise exception 'Revisá la extensión de los campos profesionales'; end if;
   if pc and not mimo_v12_privado.vet_completo(clin,array['nombre','direccion','pais','provincia','localidad','servicios']) then raise exception 'Completá la clínica si solicitás publicarla'; end if;
   if pe and (not mimo_v12_privado.vet_completo(est,array['servicios','especies','tamanos','modalidad']) or not mimo_v12_privado.vet_completo(clin,array['nombre','direccion','pais','provincia','localidad'])) then raise exception 'Completá la estética y su establecimiento si solicitás publicarla'; end if;
  end if;
  if coalesce(clin->>'lat','')<>'' or coalesce(clin->>'lng','')<>'' then
   if coalesce(clin->>'lat','') !~ '^-?[0-9]+(\.[0-9]+)?$' or coalesce(clin->>'lng','') !~ '^-?[0-9]+(\.[0-9]+)?$' then raise exception 'Coordenadas inválidas'; end if;
   if abs((clin->>'lat')::numeric)>90 or abs((clin->>'lng')::numeric)>180 then raise exception 'Coordenadas inválidas'; end if;
  end if;
  insert into mimo_v12_privado.vet_personal(perfil_id,datos) values(p,personal) on conflict on constraint vet_personal_pkey do update set datos=excluded.datos;
  update mimo_v12_privado.vet_alta a set profesional=prof,solicita=pp,estado=case when enviar then 'pendiente' else 'borrador' end,verificado_en=null,actualizado_en=now() where a.perfil_id=p;
  -- Solo la ficha gestionada por este flujo pasa a revisión. No borra reservas ni datos históricos.
  update public.perfiles_especiales f set estado='Borrador',autorizado=false,actualizado_en=now() where f.id=p;
  insert into mimo_v12_privado.vet_clinicas(perfil_id,datos,activa,solicita,estado) values(p,clin,tc,pc,case when enviar and pc then 'pendiente' else 'borrador' end) on conflict on constraint vet_clinicas_perfil_id_key do update set datos=excluded.datos,activa=excluded.activa,solicita=excluded.solicita,estado=excluded.estado returning id into cid;
  insert into mimo_v12_privado.vet_esteticas(clinica_id,datos,activa,solicita,estado) values(cid,est,te,pe,case when enviar and pe then 'pendiente' else 'borrador' end) on conflict on constraint vet_esteticas_clinica_id_key do update set datos=excluded.datos,activa=excluded.activa,solicita=excluded.solicita,estado=excluded.estado;
  return mimo_v12_privado.vet_datos(p)||jsonb_build_object('correo',correo);
 elsif accion='revisar' then
  destino:=datos->>'entidad';decision:=datos->>'decision';nota:=btrim(coalesce(datos->>'nota',''));
  if destino not in ('profesional','clinica','estetica') or decision not in ('aprobado','rechazado','suspendido') or char_length(nota) not between 1 and 1200 then raise exception 'Decisión inválida o sin motivo'; end if;
  if v.titular is null or not exists(select 1 from mimo_v12_privado.responsables r where r.perfil_id=p and r.usuario_id=v.titular) or v.titular=u then raise exception 'No se puede revisar esta ficha'; end if;
  if destino='profesional' then
   if decision='aprobado' and (v.estado<>'pendiente' or coalesce((datos->>'matricula_comprobada')::boolean,false) is not true) then raise exception 'Requiere matrícula comprobada y ficha pendiente'; end if;
   prof:=v.profesional;
   update mimo_v12_privado.vet_alta a set estado=decision,verificado_en=case when decision='aprobado' then now() else null end,actualizado_en=now() where a.perfil_id=p;
   if decision='aprobado' then
    update public.perfiles_especiales f set nombre=prof->>'nombre',pais=prof->>'pais',provincia=prof->>'provincia',ciudad=prof->>'localidad',zona=coalesce(prof->>'cobertura',''),especies=prof->>'especies',matricula=prof->>'matricula',autoridad=(prof->>'jurisdiccion')||' · '||(prof->>'entidad'),especialidad=coalesce(prof->>'especialidades',''),descripcion=coalesce(prof->>'descripcion',''),estado=case when v.solicita then 'Publicado local' else 'Borrador' end,autorizado=v.solicita,actualizado_en=now() where f.id=p;
   else update public.perfiles_especiales f set estado='Borrador',autorizado=false,actualizado_en=now() where f.id=p; end if;
  elsif destino='clinica' then
   update mimo_v12_privado.vet_clinicas c set estado=decision where c.perfil_id=p and (decision<>'aprobado' or (c.estado='pendiente' and c.activa and c.solicita and mimo_v12_privado.vet_aprobado(p)));
   if not found then raise exception 'Clínica no pendiente o profesional no aprobado'; end if;
  else
   update mimo_v12_privado.vet_esteticas e set estado=decision from mimo_v12_privado.vet_clinicas c where c.perfil_id=p and e.clinica_id=c.id and (decision<>'aprobado' or (e.estado='pendiente' and e.activa and e.solicita and c.activa and mimo_v12_privado.vet_aprobado(p)));
   if not found then raise exception 'Estética no pendiente o profesional no aprobado'; end if;
  end if;
  insert into mimo_v12_privado.vet_auditoria(perfil_id,actor,accion,nota) values(p,u,destino||':'||decision,nota);
  return jsonb_build_object('ok',true);
 end if;
 raise exception 'Operación inválida';
end $$;
-- Evita publicación por el editor institucional anterior mientras no exista aprobación.
create or replace function mimo_v12_privado.vet_proteger_publicacion()
returns trigger language plpgsql security definer set search_path='' as $$
begin
 if new.estado='Publicado local' and exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=new.id) and not exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=new.id and a.solicita and mimo_v12_privado.vet_aprobado(new.id) and new.tipo='veterinario' and new.autorizado and a.profesional->>'matricula'=new.matricula and a.profesional->>'nombre'=new.nombre and ((a.profesional->>'jurisdiccion')||' · '||(a.profesional->>'entidad'))=new.autoridad and a.profesional->>'pais'=new.pais and a.profesional->>'provincia'=new.provincia and a.profesional->>'localidad'=new.ciudad and a.profesional->>'especies'=new.especies and coalesce(a.profesional->>'cobertura','')=new.zona and coalesce(a.profesional->>'especialidades','')=new.especialidad and coalesce(a.profesional->>'descripcion','')=new.descripcion) then raise exception 'La ficha veterinaria requiere revisión y consentimiento'; end if;
 return new;
end $$;
create trigger vet_proteger_publicacion before update on public.perfiles_especiales for each row execute function mimo_v12_privado.vet_proteger_publicacion();
-- Si se retira un responsable, retirar la ficha del directorio sin borrar sus datos.
create or replace function mimo_v12_privado.vet_retira_responsable()
returns trigger language plpgsql security definer set search_path='' as $
begin
 if exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=old.perfil_id and a.titular=old.usuario_id) then
  update mimo_v12_privado.vet_alta a set estado='suspendido',verificado_en=null,actualizado_en=now() where a.perfil_id=old.perfil_id;
  update public.perfiles_especiales f set estado='Borrador',autorizado=false where f.id=old.perfil_id and f.estado<>'Archivado';
  insert into mimo_v12_privado.vet_auditoria(perfil_id,actor,accion) select old.perfil_id,coalesce(auth.uid(),old.usuario_id),'retirar_responsable';
 end if;
 return old;
end $;
create trigger vet_retira_responsable after delete on mimo_v12_privado.responsables for each row execute function mimo_v12_privado.vet_retira_responsable();
revoke all on function mimo_v12_privado.vet_retira_responsable() from public,anon,authenticated;
create or replace function public.mimo_vet_v1(accion text,datos jsonb default '{}'::jsonb)
returns jsonb language sql set search_path='' as $$ select mimo_v12_privado.vet_operar(accion,datos) $$;
revoke all on function mimo_v12_privado.vet_confirmado(),mimo_v12_privado.vet_admin(),mimo_v12_privado.vet_titular(uuid),mimo_v12_privado.vet_aprobado(uuid),mimo_v12_privado.vet_campos(jsonb,text[]),mimo_v12_privado.vet_completo(jsonb,text[]),mimo_v12_privado.vet_datos(uuid),mimo_v12_privado.vet_operar(text,jsonb),mimo_v12_privado.vet_proteger_publicacion() from public,anon,authenticated;
revoke all on function public.mimo_vet_v1(text,jsonb) from public,anon;
grant execute on function mimo_v12_privado.vet_operar(text,jsonb),public.mimo_vet_v1(text,jsonb) to authenticated;
-- Conserva la API institucional y excluye el circuito veterinario de las operaciones antiguas.
CREATE OR REPLACE FUNCTION mimo_v12_privado.operar(accion text, datos jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
 u uuid := auth.uid();
 correo_actual text;
 admin boolean;
 perfil uuid;
 v_correo text;
 token text;
 inv mimo_v12_privado.invitaciones%rowtype;
 prop mimo_v12_privado.propuestas%rowtype;
 salida jsonb;
begin
 select lower(a.email) into correo_actual from auth.users a
 where a.id=u and a.email_confirmed_at is not null and a.deleted_at is null and a.is_anonymous is not true;
 if u is null or correo_actual is null then raise exception 'Necesitás una cuenta con correo confirmado.'; end if;
 select exists(select 1 from public.permisos p where p.usuario_id=u and p.rol in ('administrador','superadministrador')) into admin;
 if accion in ('crear','listar_admin','revocar','quitar','revisar','crear_ficha') and not admin then raise exception 'Acceso administrativo requerido.'; end if;
 if accion='crear_ficha' then
   insert into public.perfiles_especiales(tipo,nombre,pais,provincia,ciudad,organizacion)
   values(datos->>'tipo',trim(datos->>'nombre'),upper(trim(datos->>'pais')),trim(datos->>'provincia'),trim(datos->>'ciudad'),case when datos->>'tipo'='rescatista' then datos->>'organizacion' else '' end)
   returning id into perfil;
   insert into public.perfiles_especiales_privados(id,contacto,notas) values(perfil,'','');
   return jsonb_build_object('perfil_id',perfil);
 elsif accion='crear' then
   perfil := (datos->>'perfil_id')::uuid; v_correo := lower(trim(datos->>'correo')); token := datos->>'token';
   if v_correo is null or char_length(v_correo)>254 or v_correo !~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+ or token is null or token !~ '^[0-9a-f]{64} then raise exception 'Correo o invitación inválidos.'; end if;
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found then raise exception 'Ficha inexistente o archivada.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Usá el alta veterinaria'; end if;
   update mimo_v12_privado.invitaciones i set revocado_en=now() where i.perfil_id=perfil and i.correo=v_correo and i.usado_en is null and i.revocado_en is null;
   insert into mimo_v12_privado.invitaciones(perfil_id,correo,huella,creado_por) values(perfil,v_correo,sha256(convert_to(token,'UTF8')),u) returning * into inv;
   return jsonb_build_object('id',inv.id,'vence_en',inv.vence_en);
 elsif accion='aceptar' then
   token := datos->>'token';
   if token is null or token !~ '^[0-9a-f]{64} then raise exception 'Invitación inválida.'; end if;
   -- Bloqueo en el mismo orden que crear: primero ficha, luego invitación.
   select i.perfil_id into perfil from mimo_v12_privado.invitaciones i where i.huella=sha256(convert_to(token,'UTF8')) and i.finalidad='responsable';
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found then raise exception 'Invitación inválida, vencida o revocada.'; end if;
   update mimo_v12_privado.invitaciones i set usado_en=now(),usado_por=u
    where i.huella=sha256(convert_to(token,'UTF8')) and i.finalidad='responsable' and i.correo=correo_actual and i.usado_en is null and i.revocado_en is null and i.vence_en>now() returning * into inv;
   if not found then raise exception 'Invitación inválida, vencida, usada, revocada o destinada a otro correo.'; end if;
   insert into mimo_v12_privado.responsables(perfil_id,usuario_id) values(inv.perfil_id,u) on conflict do nothing;
   return jsonb_build_object('perfil_id',inv.perfil_id);
 elsif accion='mis_perfiles' then
   select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'nombre',p.nombre,'tipo',p.tipo,'estado',p.estado,'zona',p.zona,'especies',p.especies,'descripcion',p.descripcion) order by p.nombre),'[]'::jsonb) into salida
   from public.perfiles_especiales p join mimo_v12_privado.responsables r on r.perfil_id=p.id where r.usuario_id=u and p.estado<>'Archivado';
   return salida;
 elsif accion='proponer' then
   perfil := (datos->>'perfil_id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found or not exists(select 1 from mimo_v12_privado.responsables r where r.perfil_id=perfil and r.usuario_id=u) then raise exception 'No administrás esta ficha.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Editá la ficha desde el alta veterinaria'; end if;
   insert into mimo_v12_privado.propuestas(perfil_id,autor_id,zona,especies,descripcion) values(perfil,u,coalesce(datos->>'zona',''),coalesce(datos->>'especies',''),coalesce(datos->>'descripcion',''));
   return jsonb_build_object('ok',true);
 elsif accion='listar_admin' then
   return jsonb_build_object(
    'fichas',(select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'nombre',p.nombre,'tipo',p.tipo,'estado',p.estado) order by p.nombre),'[]'::jsonb) from public.perfiles_especiales p),
    'invitaciones',(select coalesce(jsonb_agg(jsonb_build_object('id',i.id,'perfil_id',i.perfil_id,'nombre',p.nombre,'correo',i.correo,'vence_en',i.vence_en,'estado',case when i.usado_en is not null then 'Usada' when i.revocado_en is not null then 'Revocada' when i.vence_en<=now() then 'Vencida' else 'Pendiente' end) order by i.creado_en desc),'[]'::jsonb) from mimo_v12_privado.invitaciones i join public.perfiles_especiales p on p.id=i.perfil_id where i.finalidad='responsable'),
    'responsables',(select coalesce(jsonb_agg(jsonb_build_object('perfil_id',r.perfil_id,'usuario_id',r.usuario_id,'nombre',p.nombre,'correo',a.email)),'[]'::jsonb) from mimo_v12_privado.responsables r join public.perfiles_especiales p on p.id=r.perfil_id join auth.users a on a.id=r.usuario_id),
    'propuestas',(select coalesce(jsonb_agg(jsonb_build_object('id',s.id,'nombre',p.nombre,'zona',s.zona,'especies',s.especies,'descripcion',s.descripcion,'estado',s.estado) order by s.creado_en desc),'[]'::jsonb) from mimo_v12_privado.propuestas s join public.perfiles_especiales p on p.id=s.perfil_id where s.estado='Pendiente'));
 elsif accion='revocar' then
   update mimo_v12_privado.invitaciones set revocado_en=now() where id=(datos->>'id')::uuid and finalidad='responsable' and usado_en is null and revocado_en is null;
   if not found then raise exception 'La invitación ya no está pendiente.'; end if;
 elsif accion='quitar' then
   perfil := (datos->>'perfil_id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil for update;
   delete from mimo_v12_privado.responsables r where r.perfil_id=perfil and r.usuario_id=(datos->>'usuario_id')::uuid;
   update mimo_v12_privado.invitaciones i set revocado_en=now() where i.perfil_id=perfil and i.usado_en is null and i.revocado_en is null and i.correo=(select lower(a.email) from auth.users a where a.id=(datos->>'usuario_id')::uuid);
   update mimo_v12_privado.propuestas s set estado='Rechazada',revisado_en=now() where s.perfil_id=perfil and s.autor_id=(datos->>'usuario_id')::uuid and s.estado='Pendiente';
 elsif accion='revisar' then
   select s.perfil_id into perfil from mimo_v12_privado.propuestas s where s.id=(datos->>'id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil for update;
   select * into prop from mimo_v12_privado.propuestas s where s.id=(datos->>'id')::uuid and s.estado='Pendiente' for update;
   if not found then raise exception 'Propuesta ya revisada o inexistente.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Revisá la ficha desde el alta veterinaria'; end if;
   if datos->>'decision'='Aprobada' then
     update public.perfiles_especiales p set zona=prop.zona,especies=prop.especies,descripcion=prop.descripcion,actualizado_en=now() where p.id=prop.perfil_id and p.estado<>'Archivado';
     if not found then raise exception 'La ficha está archivada.'; end if;
   elsif datos->>'decision' is distinct from 'Rechazada' then raise exception 'Decisión inválida.'; end if;
   update mimo_v12_privado.propuestas set estado=datos->>'decision',revisado_en=now() where id=prop.id;
 else raise exception 'Operación inválida.';
 end if;
 return jsonb_build_object('ok',true);
end; $function$;
commit;
) then raise exception 'Completá la clínica si solicitás publicarla'; end if;
   if pe and (not mimo_v12_privado.vet_completo(est,array['servicios','especies','tamanos','modalidad']) or not mimo_v12_privado.vet_completo(clin,array['nombre','direccion','pais','provincia','localidad'])) then raise exception 'Completá la estética y su establecimiento si solicitás publicarla'; end if;
  end if;
  if coalesce(clin->>'lat','')<>'' or coalesce(clin->>'lng','')<>'' then
   if coalesce(clin->>'lat','') !~ '^-?[0-9]+(\.[0-9]+)?$' or coalesce(clin->>'lng','') !~ '^-?[0-9]+(\.[0-9]+)?$' then raise exception 'Coordenadas inválidas'; end if;
   if abs((clin->>'lat')::numeric)>90 or abs((clin->>'lng')::numeric)>180 then raise exception 'Coordenadas inválidas'; end if;
  end if;
  insert into mimo_v12_privado.vet_personal(perfil_id,datos) values(p,personal) on conflict on constraint vet_personal_pkey do update set datos=excluded.datos;
  update mimo_v12_privado.vet_alta a set profesional=prof,solicita=pp,estado=case when enviar then 'pendiente' else 'borrador' end,verificado_en=null,actualizado_en=now() where a.perfil_id=p;
  -- Solo la ficha gestionada por este flujo pasa a revisión. No borra reservas ni datos históricos.
  update public.perfiles_especiales f set estado='Borrador',autorizado=false,actualizado_en=now() where f.id=p;
  insert into mimo_v12_privado.vet_clinicas(perfil_id,datos,activa,solicita,estado) values(p,clin,tc,pc,case when enviar and pc then 'pendiente' else 'borrador' end) on conflict on constraint vet_clinicas_perfil_id_key do update set datos=excluded.datos,activa=excluded.activa,solicita=excluded.solicita,estado=excluded.estado returning id into cid;
  insert into mimo_v12_privado.vet_esteticas(clinica_id,datos,activa,solicita,estado) values(cid,est,te,pe,case when enviar and pe then 'pendiente' else 'borrador' end) on conflict on constraint vet_esteticas_clinica_id_key do update set datos=excluded.datos,activa=excluded.activa,solicita=excluded.solicita,estado=excluded.estado;
  return mimo_v12_privado.vet_datos(p)||jsonb_build_object('correo',correo);
 elsif accion='revisar' then
  destino:=datos->>'entidad';decision:=datos->>'decision';nota:=btrim(coalesce(datos->>'nota',''));
  if destino not in ('profesional','clinica','estetica') or decision not in ('aprobado','rechazado','suspendido') or char_length(nota) not between 1 and 1200 then raise exception 'Decisión inválida o sin motivo'; end if;
  if v.titular is null or not exists(select 1 from mimo_v12_privado.responsables r where r.perfil_id=p and r.usuario_id=v.titular) or v.titular=u then raise exception 'No se puede revisar esta ficha'; end if;
  if destino='profesional' then
   if decision='aprobado' and (v.estado<>'pendiente' or coalesce((datos->>'matricula_comprobada')::boolean,false) is not true) then raise exception 'Requiere matrícula comprobada y ficha pendiente'; end if;
   prof:=v.profesional;
   update mimo_v12_privado.vet_alta a set estado=decision,verificado_en=case when decision='aprobado' then now() else null end,actualizado_en=now() where a.perfil_id=p;
   if decision='aprobado' then
    update public.perfiles_especiales f set nombre=prof->>'nombre',pais=prof->>'pais',provincia=prof->>'provincia',ciudad=prof->>'localidad',zona=coalesce(prof->>'cobertura',''),especies=prof->>'especies',matricula=prof->>'matricula',autoridad=(prof->>'jurisdiccion')||' · '||(prof->>'entidad'),especialidad=coalesce(prof->>'especialidades',''),descripcion=coalesce(prof->>'descripcion',''),estado=case when v.solicita then 'Publicado local' else 'Borrador' end,autorizado=v.solicita,actualizado_en=now() where f.id=p;
   else update public.perfiles_especiales f set estado='Borrador',autorizado=false,actualizado_en=now() where f.id=p; end if;
  elsif destino='clinica' then
   update mimo_v12_privado.vet_clinicas c set estado=decision where c.perfil_id=p and (decision<>'aprobado' or (c.estado='pendiente' and c.activa and c.solicita and mimo_v12_privado.vet_aprobado(p)));
   if not found then raise exception 'Clínica no pendiente o profesional no aprobado'; end if;
  else
   update mimo_v12_privado.vet_esteticas e set estado=decision from mimo_v12_privado.vet_clinicas c where c.perfil_id=p and e.clinica_id=c.id and (decision<>'aprobado' or (e.estado='pendiente' and e.activa and e.solicita and c.activa and mimo_v12_privado.vet_aprobado(p)));
   if not found then raise exception 'Estética no pendiente o profesional no aprobado'; end if;
  end if;
  insert into mimo_v12_privado.vet_auditoria(perfil_id,actor,accion,nota) values(p,u,destino||':'||decision,nota);
  return jsonb_build_object('ok',true);
 end if;
 raise exception 'Operación inválida';
end $$;
-- Evita publicación por el editor institucional anterior mientras no exista aprobación.
create or replace function mimo_v12_privado.vet_proteger_publicacion()
returns trigger language plpgsql security definer set search_path='' as $$
begin
 if new.estado='Publicado local' and exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=new.id) and not exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=new.id and a.solicita and mimo_v12_privado.vet_aprobado(new.id) and new.tipo='veterinario' and new.autorizado and a.profesional->>'matricula'=new.matricula and a.profesional->>'nombre'=new.nombre and ((a.profesional->>'jurisdiccion')||' · '||(a.profesional->>'entidad'))=new.autoridad and a.profesional->>'pais'=new.pais and a.profesional->>'provincia'=new.provincia and a.profesional->>'localidad'=new.ciudad and a.profesional->>'especies'=new.especies and coalesce(a.profesional->>'cobertura','')=new.zona and coalesce(a.profesional->>'especialidades','')=new.especialidad and coalesce(a.profesional->>'descripcion','')=new.descripcion) then raise exception 'La ficha veterinaria requiere revisión y consentimiento'; end if;
 return new;
end $$;
create trigger vet_proteger_publicacion before update on public.perfiles_especiales for each row execute function mimo_v12_privado.vet_proteger_publicacion();
-- Si se retira un responsable, retirar la ficha del directorio sin borrar sus datos.
create or replace function mimo_v12_privado.vet_retira_responsable()
returns trigger language plpgsql security definer set search_path='' as $
begin
 if exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=old.perfil_id and a.titular=old.usuario_id) then
  update mimo_v12_privado.vet_alta a set estado='suspendido',verificado_en=null,actualizado_en=now() where a.perfil_id=old.perfil_id;
  update public.perfiles_especiales f set estado='Borrador',autorizado=false where f.id=old.perfil_id and f.estado<>'Archivado';
  insert into mimo_v12_privado.vet_auditoria(perfil_id,actor,accion) select old.perfil_id,coalesce(auth.uid(),old.usuario_id),'retirar_responsable';
 end if;
 return old;
end $;
create trigger vet_retira_responsable after delete on mimo_v12_privado.responsables for each row execute function mimo_v12_privado.vet_retira_responsable();
revoke all on function mimo_v12_privado.vet_retira_responsable() from public,anon,authenticated;
create or replace function public.mimo_vet_v1(accion text,datos jsonb default '{}'::jsonb)
returns jsonb language sql set search_path='' as $$ select mimo_v12_privado.vet_operar(accion,datos) $$;
revoke all on function mimo_v12_privado.vet_confirmado(),mimo_v12_privado.vet_admin(),mimo_v12_privado.vet_titular(uuid),mimo_v12_privado.vet_aprobado(uuid),mimo_v12_privado.vet_campos(jsonb,text[]),mimo_v12_privado.vet_completo(jsonb,text[]),mimo_v12_privado.vet_datos(uuid),mimo_v12_privado.vet_operar(text,jsonb),mimo_v12_privado.vet_proteger_publicacion() from public,anon,authenticated;
revoke all on function public.mimo_vet_v1(text,jsonb) from public,anon;
grant execute on function mimo_v12_privado.vet_operar(text,jsonb),public.mimo_vet_v1(text,jsonb) to authenticated;
-- Conserva la API institucional y excluye el circuito veterinario de las operaciones antiguas.
CREATE OR REPLACE FUNCTION mimo_v12_privado.operar(accion text, datos jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
 u uuid := auth.uid();
 correo_actual text;
 admin boolean;
 perfil uuid;
 v_correo text;
 token text;
 inv mimo_v12_privado.invitaciones%rowtype;
 prop mimo_v12_privado.propuestas%rowtype;
 salida jsonb;
begin
 select lower(a.email) into correo_actual from auth.users a
 where a.id=u and a.email_confirmed_at is not null and a.deleted_at is null and a.is_anonymous is not true;
 if u is null or correo_actual is null then raise exception 'Necesitás una cuenta con correo confirmado.'; end if;
 select exists(select 1 from public.permisos p where p.usuario_id=u and p.rol in ('administrador','superadministrador')) into admin;
 if accion in ('crear','listar_admin','revocar','quitar','revisar','crear_ficha') and not admin then raise exception 'Acceso administrativo requerido.'; end if;
 if accion='crear_ficha' then
   insert into public.perfiles_especiales(tipo,nombre,pais,provincia,ciudad,organizacion)
   values(datos->>'tipo',trim(datos->>'nombre'),upper(trim(datos->>'pais')),trim(datos->>'provincia'),trim(datos->>'ciudad'),case when datos->>'tipo'='rescatista' then datos->>'organizacion' else '' end)
   returning id into perfil;
   insert into public.perfiles_especiales_privados(id,contacto,notas) values(perfil,'','');
   return jsonb_build_object('perfil_id',perfil);
 elsif accion='crear' then
   perfil := (datos->>'perfil_id')::uuid; v_correo := lower(trim(datos->>'correo')); token := datos->>'token';
   if v_correo is null or char_length(v_correo)>254 or v_correo !~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+ or token is null or token !~ '^[0-9a-f]{64} then raise exception 'Correo o invitación inválidos.'; end if;
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found then raise exception 'Ficha inexistente o archivada.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Usá el alta veterinaria'; end if;
   update mimo_v12_privado.invitaciones i set revocado_en=now() where i.perfil_id=perfil and i.correo=v_correo and i.usado_en is null and i.revocado_en is null;
   insert into mimo_v12_privado.invitaciones(perfil_id,correo,huella,creado_por) values(perfil,v_correo,sha256(convert_to(token,'UTF8')),u) returning * into inv;
   return jsonb_build_object('id',inv.id,'vence_en',inv.vence_en);
 elsif accion='aceptar' then
   token := datos->>'token';
   if token is null or token !~ '^[0-9a-f]{64} then raise exception 'Invitación inválida.'; end if;
   -- Bloqueo en el mismo orden que crear: primero ficha, luego invitación.
   select i.perfil_id into perfil from mimo_v12_privado.invitaciones i where i.huella=sha256(convert_to(token,'UTF8')) and i.finalidad='responsable';
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found then raise exception 'Invitación inválida, vencida o revocada.'; end if;
   update mimo_v12_privado.invitaciones i set usado_en=now(),usado_por=u
    where i.huella=sha256(convert_to(token,'UTF8')) and i.finalidad='responsable' and i.correo=correo_actual and i.usado_en is null and i.revocado_en is null and i.vence_en>now() returning * into inv;
   if not found then raise exception 'Invitación inválida, vencida, usada, revocada o destinada a otro correo.'; end if;
   insert into mimo_v12_privado.responsables(perfil_id,usuario_id) values(inv.perfil_id,u) on conflict do nothing;
   return jsonb_build_object('perfil_id',inv.perfil_id);
 elsif accion='mis_perfiles' then
   select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'nombre',p.nombre,'tipo',p.tipo,'estado',p.estado,'zona',p.zona,'especies',p.especies,'descripcion',p.descripcion) order by p.nombre),'[]'::jsonb) into salida
   from public.perfiles_especiales p join mimo_v12_privado.responsables r on r.perfil_id=p.id where r.usuario_id=u and p.estado<>'Archivado';
   return salida;
 elsif accion='proponer' then
   perfil := (datos->>'perfil_id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found or not exists(select 1 from mimo_v12_privado.responsables r where r.perfil_id=perfil and r.usuario_id=u) then raise exception 'No administrás esta ficha.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Editá la ficha desde el alta veterinaria'; end if;
   insert into mimo_v12_privado.propuestas(perfil_id,autor_id,zona,especies,descripcion) values(perfil,u,coalesce(datos->>'zona',''),coalesce(datos->>'especies',''),coalesce(datos->>'descripcion',''));
   return jsonb_build_object('ok',true);
 elsif accion='listar_admin' then
   return jsonb_build_object(
    'fichas',(select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'nombre',p.nombre,'tipo',p.tipo,'estado',p.estado) order by p.nombre),'[]'::jsonb) from public.perfiles_especiales p),
    'invitaciones',(select coalesce(jsonb_agg(jsonb_build_object('id',i.id,'perfil_id',i.perfil_id,'nombre',p.nombre,'correo',i.correo,'vence_en',i.vence_en,'estado',case when i.usado_en is not null then 'Usada' when i.revocado_en is not null then 'Revocada' when i.vence_en<=now() then 'Vencida' else 'Pendiente' end) order by i.creado_en desc),'[]'::jsonb) from mimo_v12_privado.invitaciones i join public.perfiles_especiales p on p.id=i.perfil_id where i.finalidad='responsable'),
    'responsables',(select coalesce(jsonb_agg(jsonb_build_object('perfil_id',r.perfil_id,'usuario_id',r.usuario_id,'nombre',p.nombre,'correo',a.email)),'[]'::jsonb) from mimo_v12_privado.responsables r join public.perfiles_especiales p on p.id=r.perfil_id join auth.users a on a.id=r.usuario_id),
    'propuestas',(select coalesce(jsonb_agg(jsonb_build_object('id',s.id,'nombre',p.nombre,'zona',s.zona,'especies',s.especies,'descripcion',s.descripcion,'estado',s.estado) order by s.creado_en desc),'[]'::jsonb) from mimo_v12_privado.propuestas s join public.perfiles_especiales p on p.id=s.perfil_id where s.estado='Pendiente'));
 elsif accion='revocar' then
   update mimo_v12_privado.invitaciones set revocado_en=now() where id=(datos->>'id')::uuid and finalidad='responsable' and usado_en is null and revocado_en is null;
   if not found then raise exception 'La invitación ya no está pendiente.'; end if;
 elsif accion='quitar' then
   perfil := (datos->>'perfil_id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil for update;
   delete from mimo_v12_privado.responsables r where r.perfil_id=perfil and r.usuario_id=(datos->>'usuario_id')::uuid;
   update mimo_v12_privado.invitaciones i set revocado_en=now() where i.perfil_id=perfil and i.usado_en is null and i.revocado_en is null and i.correo=(select lower(a.email) from auth.users a where a.id=(datos->>'usuario_id')::uuid);
   update mimo_v12_privado.propuestas s set estado='Rechazada',revisado_en=now() where s.perfil_id=perfil and s.autor_id=(datos->>'usuario_id')::uuid and s.estado='Pendiente';
 elsif accion='revisar' then
   select s.perfil_id into perfil from mimo_v12_privado.propuestas s where s.id=(datos->>'id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil for update;
   select * into prop from mimo_v12_privado.propuestas s where s.id=(datos->>'id')::uuid and s.estado='Pendiente' for update;
   if not found then raise exception 'Propuesta ya revisada o inexistente.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Revisá la ficha desde el alta veterinaria'; end if;
   if datos->>'decision'='Aprobada' then
     update public.perfiles_especiales p set zona=prop.zona,especies=prop.especies,descripcion=prop.descripcion,actualizado_en=now() where p.id=prop.perfil_id and p.estado<>'Archivado';
     if not found then raise exception 'La ficha está archivada.'; end if;
   elsif datos->>'decision' is distinct from 'Rechazada' then raise exception 'Decisión inválida.'; end if;
   update mimo_v12_privado.propuestas set estado=datos->>'decision',revisado_en=now() where id=prop.id;
 else raise exception 'Operación inválida.';
 end if;
 return jsonb_build_object('ok',true);
end; $function$;
commit;
 or prof->>'pais' !~ '^[A-Z]{2} or char_length(prof->>'nombre')>100 or char_length(prof->>'matricula')>80 or char_length((prof->>'jurisdiccion')||' · '||(prof->>'entidad'))>180 or char_length(prof->>'provincia')>100 or char_length(prof->>'localidad')>100 or char_length(coalesce(prof->>'cobertura',''))>300 or char_length(prof->>'especies')>300 or char_length(coalesce(prof->>'especialidades',''))>300 then raise exception 'Revisá la extensión de los campos profesionales'; end if;
   if pc and not mimo_v12_privado.vet_completo(clin,array['nombre','direccion','pais','provincia','localidad','servicios']) then raise exception 'Completá la clínica si solicitás publicarla'; end if;
   if pe and (not mimo_v12_privado.vet_completo(est,array['servicios','especies','tamanos','modalidad']) or not mimo_v12_privado.vet_completo(clin,array['nombre','direccion','pais','provincia','localidad'])) then raise exception 'Completá la estética y su establecimiento si solicitás publicarla'; end if;
  end if;
  if coalesce(clin->>'lat','')<>'' or coalesce(clin->>'lng','')<>'' then
   if coalesce(clin->>'lat','') !~ '^-?[0-9]+(\.[0-9]+)?$' or coalesce(clin->>'lng','') !~ '^-?[0-9]+(\.[0-9]+)?$' then raise exception 'Coordenadas inválidas'; end if;
   if abs((clin->>'lat')::numeric)>90 or abs((clin->>'lng')::numeric)>180 then raise exception 'Coordenadas inválidas'; end if;
  end if;
  insert into mimo_v12_privado.vet_personal(perfil_id,datos) values(p,personal) on conflict on constraint vet_personal_pkey do update set datos=excluded.datos;
  update mimo_v12_privado.vet_alta a set profesional=prof,solicita=pp,estado=case when enviar then 'pendiente' else 'borrador' end,verificado_en=null,actualizado_en=now() where a.perfil_id=p;
  -- Solo la ficha gestionada por este flujo pasa a revisión. No borra reservas ni datos históricos.
  update public.perfiles_especiales f set estado='Borrador',autorizado=false,actualizado_en=now() where f.id=p;
  insert into mimo_v12_privado.vet_clinicas(perfil_id,datos,activa,solicita,estado) values(p,clin,tc,pc,case when enviar and pc then 'pendiente' else 'borrador' end) on conflict on constraint vet_clinicas_perfil_id_key do update set datos=excluded.datos,activa=excluded.activa,solicita=excluded.solicita,estado=excluded.estado returning id into cid;
  insert into mimo_v12_privado.vet_esteticas(clinica_id,datos,activa,solicita,estado) values(cid,est,te,pe,case when enviar and pe then 'pendiente' else 'borrador' end) on conflict on constraint vet_esteticas_clinica_id_key do update set datos=excluded.datos,activa=excluded.activa,solicita=excluded.solicita,estado=excluded.estado;
  return mimo_v12_privado.vet_datos(p)||jsonb_build_object('correo',correo);
 elsif accion='revisar' then
  destino:=datos->>'entidad';decision:=datos->>'decision';nota:=btrim(coalesce(datos->>'nota',''));
  if destino not in ('profesional','clinica','estetica') or decision not in ('aprobado','rechazado','suspendido') or char_length(nota) not between 1 and 1200 then raise exception 'Decisión inválida o sin motivo'; end if;
  if v.titular is null or not exists(select 1 from mimo_v12_privado.responsables r where r.perfil_id=p and r.usuario_id=v.titular) or v.titular=u then raise exception 'No se puede revisar esta ficha'; end if;
  if destino='profesional' then
   if decision='aprobado' and (v.estado<>'pendiente' or coalesce((datos->>'matricula_comprobada')::boolean,false) is not true) then raise exception 'Requiere matrícula comprobada y ficha pendiente'; end if;
   prof:=v.profesional;
   update mimo_v12_privado.vet_alta a set estado=decision,verificado_en=case when decision='aprobado' then now() else null end,actualizado_en=now() where a.perfil_id=p;
   if decision='aprobado' then
    update public.perfiles_especiales f set nombre=prof->>'nombre',pais=prof->>'pais',provincia=prof->>'provincia',ciudad=prof->>'localidad',zona=coalesce(prof->>'cobertura',''),especies=prof->>'especies',matricula=prof->>'matricula',autoridad=(prof->>'jurisdiccion')||' · '||(prof->>'entidad'),especialidad=coalesce(prof->>'especialidades',''),descripcion=coalesce(prof->>'descripcion',''),estado=case when v.solicita then 'Publicado local' else 'Borrador' end,autorizado=v.solicita,actualizado_en=now() where f.id=p;
   else update public.perfiles_especiales f set estado='Borrador',autorizado=false,actualizado_en=now() where f.id=p; end if;
  elsif destino='clinica' then
   update mimo_v12_privado.vet_clinicas c set estado=decision where c.perfil_id=p and (decision<>'aprobado' or (c.estado='pendiente' and c.activa and c.solicita and mimo_v12_privado.vet_aprobado(p)));
   if not found then raise exception 'Clínica no pendiente o profesional no aprobado'; end if;
  else
   update mimo_v12_privado.vet_esteticas e set estado=decision from mimo_v12_privado.vet_clinicas c where c.perfil_id=p and e.clinica_id=c.id and (decision<>'aprobado' or (e.estado='pendiente' and e.activa and e.solicita and c.activa and mimo_v12_privado.vet_aprobado(p)));
   if not found then raise exception 'Estética no pendiente o profesional no aprobado'; end if;
  end if;
  insert into mimo_v12_privado.vet_auditoria(perfil_id,actor,accion,nota) values(p,u,destino||':'||decision,nota);
  return jsonb_build_object('ok',true);
 end if;
 raise exception 'Operación inválida';
end $$;
-- Evita publicación por el editor institucional anterior mientras no exista aprobación.
create or replace function mimo_v12_privado.vet_proteger_publicacion()
returns trigger language plpgsql security definer set search_path='' as $$
begin
 if new.estado='Publicado local' and exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=new.id) and not exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=new.id and a.solicita and mimo_v12_privado.vet_aprobado(new.id) and new.tipo='veterinario' and new.autorizado and a.profesional->>'matricula'=new.matricula and a.profesional->>'nombre'=new.nombre and ((a.profesional->>'jurisdiccion')||' · '||(a.profesional->>'entidad'))=new.autoridad and a.profesional->>'pais'=new.pais and a.profesional->>'provincia'=new.provincia and a.profesional->>'localidad'=new.ciudad and a.profesional->>'especies'=new.especies and coalesce(a.profesional->>'cobertura','')=new.zona and coalesce(a.profesional->>'especialidades','')=new.especialidad and coalesce(a.profesional->>'descripcion','')=new.descripcion) then raise exception 'La ficha veterinaria requiere revisión y consentimiento'; end if;
 return new;
end $$;
create trigger vet_proteger_publicacion before update on public.perfiles_especiales for each row execute function mimo_v12_privado.vet_proteger_publicacion();
-- Si se retira un responsable, retirar la ficha del directorio sin borrar sus datos.
create or replace function mimo_v12_privado.vet_retira_responsable()
returns trigger language plpgsql security definer set search_path='' as $
begin
 if exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=old.perfil_id and a.titular=old.usuario_id) then
  update mimo_v12_privado.vet_alta a set estado='suspendido',verificado_en=null,actualizado_en=now() where a.perfil_id=old.perfil_id;
  update public.perfiles_especiales f set estado='Borrador',autorizado=false where f.id=old.perfil_id and f.estado<>'Archivado';
  insert into mimo_v12_privado.vet_auditoria(perfil_id,actor,accion) select old.perfil_id,coalesce(auth.uid(),old.usuario_id),'retirar_responsable';
 end if;
 return old;
end $;
create trigger vet_retira_responsable after delete on mimo_v12_privado.responsables for each row execute function mimo_v12_privado.vet_retira_responsable();
revoke all on function mimo_v12_privado.vet_retira_responsable() from public,anon,authenticated;
create or replace function public.mimo_vet_v1(accion text,datos jsonb default '{}'::jsonb)
returns jsonb language sql set search_path='' as $$ select mimo_v12_privado.vet_operar(accion,datos) $$;
revoke all on function mimo_v12_privado.vet_confirmado(),mimo_v12_privado.vet_admin(),mimo_v12_privado.vet_titular(uuid),mimo_v12_privado.vet_aprobado(uuid),mimo_v12_privado.vet_campos(jsonb,text[]),mimo_v12_privado.vet_completo(jsonb,text[]),mimo_v12_privado.vet_datos(uuid),mimo_v12_privado.vet_operar(text,jsonb),mimo_v12_privado.vet_proteger_publicacion() from public,anon,authenticated;
revoke all on function public.mimo_vet_v1(text,jsonb) from public,anon;
grant execute on function mimo_v12_privado.vet_operar(text,jsonb),public.mimo_vet_v1(text,jsonb) to authenticated;
-- Conserva la API institucional y excluye el circuito veterinario de las operaciones antiguas.
CREATE OR REPLACE FUNCTION mimo_v12_privado.operar(accion text, datos jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
 u uuid := auth.uid();
 correo_actual text;
 admin boolean;
 perfil uuid;
 v_correo text;
 token text;
 inv mimo_v12_privado.invitaciones%rowtype;
 prop mimo_v12_privado.propuestas%rowtype;
 salida jsonb;
begin
 select lower(a.email) into correo_actual from auth.users a
 where a.id=u and a.email_confirmed_at is not null and a.deleted_at is null and a.is_anonymous is not true;
 if u is null or correo_actual is null then raise exception 'Necesitás una cuenta con correo confirmado.'; end if;
 select exists(select 1 from public.permisos p where p.usuario_id=u and p.rol in ('administrador','superadministrador')) into admin;
 if accion in ('crear','listar_admin','revocar','quitar','revisar','crear_ficha') and not admin then raise exception 'Acceso administrativo requerido.'; end if;
 if accion='crear_ficha' then
   insert into public.perfiles_especiales(tipo,nombre,pais,provincia,ciudad,organizacion)
   values(datos->>'tipo',trim(datos->>'nombre'),upper(trim(datos->>'pais')),trim(datos->>'provincia'),trim(datos->>'ciudad'),case when datos->>'tipo'='rescatista' then datos->>'organizacion' else '' end)
   returning id into perfil;
   insert into public.perfiles_especiales_privados(id,contacto,notas) values(perfil,'','');
   return jsonb_build_object('perfil_id',perfil);
 elsif accion='crear' then
   perfil := (datos->>'perfil_id')::uuid; v_correo := lower(trim(datos->>'correo')); token := datos->>'token';
   if v_correo is null or char_length(v_correo)>254 or v_correo !~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+ or token is null or token !~ '^[0-9a-f]{64} then raise exception 'Correo o invitación inválidos.'; end if;
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found then raise exception 'Ficha inexistente o archivada.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Usá el alta veterinaria'; end if;
   update mimo_v12_privado.invitaciones i set revocado_en=now() where i.perfil_id=perfil and i.correo=v_correo and i.usado_en is null and i.revocado_en is null;
   insert into mimo_v12_privado.invitaciones(perfil_id,correo,huella,creado_por) values(perfil,v_correo,sha256(convert_to(token,'UTF8')),u) returning * into inv;
   return jsonb_build_object('id',inv.id,'vence_en',inv.vence_en);
 elsif accion='aceptar' then
   token := datos->>'token';
   if token is null or token !~ '^[0-9a-f]{64} then raise exception 'Invitación inválida.'; end if;
   -- Bloqueo en el mismo orden que crear: primero ficha, luego invitación.
   select i.perfil_id into perfil from mimo_v12_privado.invitaciones i where i.huella=sha256(convert_to(token,'UTF8')) and i.finalidad='responsable';
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found then raise exception 'Invitación inválida, vencida o revocada.'; end if;
   update mimo_v12_privado.invitaciones i set usado_en=now(),usado_por=u
    where i.huella=sha256(convert_to(token,'UTF8')) and i.finalidad='responsable' and i.correo=correo_actual and i.usado_en is null and i.revocado_en is null and i.vence_en>now() returning * into inv;
   if not found then raise exception 'Invitación inválida, vencida, usada, revocada o destinada a otro correo.'; end if;
   insert into mimo_v12_privado.responsables(perfil_id,usuario_id) values(inv.perfil_id,u) on conflict do nothing;
   return jsonb_build_object('perfil_id',inv.perfil_id);
 elsif accion='mis_perfiles' then
   select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'nombre',p.nombre,'tipo',p.tipo,'estado',p.estado,'zona',p.zona,'especies',p.especies,'descripcion',p.descripcion) order by p.nombre),'[]'::jsonb) into salida
   from public.perfiles_especiales p join mimo_v12_privado.responsables r on r.perfil_id=p.id where r.usuario_id=u and p.estado<>'Archivado';
   return salida;
 elsif accion='proponer' then
   perfil := (datos->>'perfil_id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found or not exists(select 1 from mimo_v12_privado.responsables r where r.perfil_id=perfil and r.usuario_id=u) then raise exception 'No administrás esta ficha.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Editá la ficha desde el alta veterinaria'; end if;
   insert into mimo_v12_privado.propuestas(perfil_id,autor_id,zona,especies,descripcion) values(perfil,u,coalesce(datos->>'zona',''),coalesce(datos->>'especies',''),coalesce(datos->>'descripcion',''));
   return jsonb_build_object('ok',true);
 elsif accion='listar_admin' then
   return jsonb_build_object(
    'fichas',(select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'nombre',p.nombre,'tipo',p.tipo,'estado',p.estado) order by p.nombre),'[]'::jsonb) from public.perfiles_especiales p),
    'invitaciones',(select coalesce(jsonb_agg(jsonb_build_object('id',i.id,'perfil_id',i.perfil_id,'nombre',p.nombre,'correo',i.correo,'vence_en',i.vence_en,'estado',case when i.usado_en is not null then 'Usada' when i.revocado_en is not null then 'Revocada' when i.vence_en<=now() then 'Vencida' else 'Pendiente' end) order by i.creado_en desc),'[]'::jsonb) from mimo_v12_privado.invitaciones i join public.perfiles_especiales p on p.id=i.perfil_id where i.finalidad='responsable'),
    'responsables',(select coalesce(jsonb_agg(jsonb_build_object('perfil_id',r.perfil_id,'usuario_id',r.usuario_id,'nombre',p.nombre,'correo',a.email)),'[]'::jsonb) from mimo_v12_privado.responsables r join public.perfiles_especiales p on p.id=r.perfil_id join auth.users a on a.id=r.usuario_id),
    'propuestas',(select coalesce(jsonb_agg(jsonb_build_object('id',s.id,'nombre',p.nombre,'zona',s.zona,'especies',s.especies,'descripcion',s.descripcion,'estado',s.estado) order by s.creado_en desc),'[]'::jsonb) from mimo_v12_privado.propuestas s join public.perfiles_especiales p on p.id=s.perfil_id where s.estado='Pendiente'));
 elsif accion='revocar' then
   update mimo_v12_privado.invitaciones set revocado_en=now() where id=(datos->>'id')::uuid and finalidad='responsable' and usado_en is null and revocado_en is null;
   if not found then raise exception 'La invitación ya no está pendiente.'; end if;
 elsif accion='quitar' then
   perfil := (datos->>'perfil_id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil for update;
   delete from mimo_v12_privado.responsables r where r.perfil_id=perfil and r.usuario_id=(datos->>'usuario_id')::uuid;
   update mimo_v12_privado.invitaciones i set revocado_en=now() where i.perfil_id=perfil and i.usado_en is null and i.revocado_en is null and i.correo=(select lower(a.email) from auth.users a where a.id=(datos->>'usuario_id')::uuid);
   update mimo_v12_privado.propuestas s set estado='Rechazada',revisado_en=now() where s.perfil_id=perfil and s.autor_id=(datos->>'usuario_id')::uuid and s.estado='Pendiente';
 elsif accion='revisar' then
   select s.perfil_id into perfil from mimo_v12_privado.propuestas s where s.id=(datos->>'id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil for update;
   select * into prop from mimo_v12_privado.propuestas s where s.id=(datos->>'id')::uuid and s.estado='Pendiente' for update;
   if not found then raise exception 'Propuesta ya revisada o inexistente.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Revisá la ficha desde el alta veterinaria'; end if;
   if datos->>'decision'='Aprobada' then
     update public.perfiles_especiales p set zona=prop.zona,especies=prop.especies,descripcion=prop.descripcion,actualizado_en=now() where p.id=prop.perfil_id and p.estado<>'Archivado';
     if not found then raise exception 'La ficha está archivada.'; end if;
   elsif datos->>'decision' is distinct from 'Rechazada' then raise exception 'Decisión inválida.'; end if;
   update mimo_v12_privado.propuestas set estado=datos->>'decision',revisado_en=now() where id=prop.id;
 else raise exception 'Operación inválida.';
 end if;
 return jsonb_build_object('ok',true);
end; $function$;
commit;
 or char_length(prof->>'nombre')>100 or char_length(prof->>'matricula')>80 or char_length((prof->>'jurisdiccion')||' · '||(prof->>'entidad'))>180 or char_length(prof->>'provincia')>100 or char_length(prof->>'localidad')>100 or char_length(coalesce(prof->>'cobertura',''))>300 or char_length(prof->>'especies')>300 or char_length(coalesce(prof->>'especialidades',''))>300 then raise exception 'Revisá la extensión de los campos profesionales'; end if;
   if pc and not mimo_v12_privado.vet_completo(clin,array['nombre','direccion','pais','provincia','localidad','servicios']) then raise exception 'Completá la clínica si solicitás publicarla'; end if;
   if pe and (not mimo_v12_privado.vet_completo(est,array['servicios','especies','tamanos','modalidad']) or not mimo_v12_privado.vet_completo(clin,array['nombre','direccion','pais','provincia','localidad'])) then raise exception 'Completá la estética y su establecimiento si solicitás publicarla'; end if;
  end if;
  if coalesce(clin->>'lat','')<>'' or coalesce(clin->>'lng','')<>'' then
   if coalesce(clin->>'lat','') !~ '^-?[0-9]+(\.[0-9]+)?$' or coalesce(clin->>'lng','') !~ '^-?[0-9]+(\.[0-9]+)?$' then raise exception 'Coordenadas inválidas'; end if;
   if abs((clin->>'lat')::numeric)>90 or abs((clin->>'lng')::numeric)>180 then raise exception 'Coordenadas inválidas'; end if;
  end if;
  insert into mimo_v12_privado.vet_personal(perfil_id,datos) values(p,personal) on conflict on constraint vet_personal_pkey do update set datos=excluded.datos;
  update mimo_v12_privado.vet_alta a set profesional=prof,solicita=pp,estado=case when enviar then 'pendiente' else 'borrador' end,verificado_en=null,actualizado_en=now() where a.perfil_id=p;
  -- Solo la ficha gestionada por este flujo pasa a revisión. No borra reservas ni datos históricos.
  update public.perfiles_especiales f set estado='Borrador',autorizado=false,actualizado_en=now() where f.id=p;
  insert into mimo_v12_privado.vet_clinicas(perfil_id,datos,activa,solicita,estado) values(p,clin,tc,pc,case when enviar and pc then 'pendiente' else 'borrador' end) on conflict on constraint vet_clinicas_perfil_id_key do update set datos=excluded.datos,activa=excluded.activa,solicita=excluded.solicita,estado=excluded.estado returning id into cid;
  insert into mimo_v12_privado.vet_esteticas(clinica_id,datos,activa,solicita,estado) values(cid,est,te,pe,case when enviar and pe then 'pendiente' else 'borrador' end) on conflict on constraint vet_esteticas_clinica_id_key do update set datos=excluded.datos,activa=excluded.activa,solicita=excluded.solicita,estado=excluded.estado;
  return mimo_v12_privado.vet_datos(p)||jsonb_build_object('correo',correo);
 elsif accion='revisar' then
  destino:=datos->>'entidad';decision:=datos->>'decision';nota:=btrim(coalesce(datos->>'nota',''));
  if destino not in ('profesional','clinica','estetica') or decision not in ('aprobado','rechazado','suspendido') or char_length(nota) not between 1 and 1200 then raise exception 'Decisión inválida o sin motivo'; end if;
  if v.titular is null or not exists(select 1 from mimo_v12_privado.responsables r where r.perfil_id=p and r.usuario_id=v.titular) or v.titular=u then raise exception 'No se puede revisar esta ficha'; end if;
  if destino='profesional' then
   if decision='aprobado' and (v.estado<>'pendiente' or coalesce((datos->>'matricula_comprobada')::boolean,false) is not true) then raise exception 'Requiere matrícula comprobada y ficha pendiente'; end if;
   prof:=v.profesional;
   update mimo_v12_privado.vet_alta a set estado=decision,verificado_en=case when decision='aprobado' then now() else null end,actualizado_en=now() where a.perfil_id=p;
   if decision='aprobado' then
    update public.perfiles_especiales f set nombre=prof->>'nombre',pais=prof->>'pais',provincia=prof->>'provincia',ciudad=prof->>'localidad',zona=coalesce(prof->>'cobertura',''),especies=prof->>'especies',matricula=prof->>'matricula',autoridad=(prof->>'jurisdiccion')||' · '||(prof->>'entidad'),especialidad=coalesce(prof->>'especialidades',''),descripcion=coalesce(prof->>'descripcion',''),estado=case when v.solicita then 'Publicado local' else 'Borrador' end,autorizado=v.solicita,actualizado_en=now() where f.id=p;
   else update public.perfiles_especiales f set estado='Borrador',autorizado=false,actualizado_en=now() where f.id=p; end if;
  elsif destino='clinica' then
   update mimo_v12_privado.vet_clinicas c set estado=decision where c.perfil_id=p and (decision<>'aprobado' or (c.estado='pendiente' and c.activa and c.solicita and mimo_v12_privado.vet_aprobado(p)));
   if not found then raise exception 'Clínica no pendiente o profesional no aprobado'; end if;
  else
   update mimo_v12_privado.vet_esteticas e set estado=decision from mimo_v12_privado.vet_clinicas c where c.perfil_id=p and e.clinica_id=c.id and (decision<>'aprobado' or (e.estado='pendiente' and e.activa and e.solicita and c.activa and mimo_v12_privado.vet_aprobado(p)));
   if not found then raise exception 'Estética no pendiente o profesional no aprobado'; end if;
  end if;
  insert into mimo_v12_privado.vet_auditoria(perfil_id,actor,accion,nota) values(p,u,destino||':'||decision,nota);
  return jsonb_build_object('ok',true);
 end if;
 raise exception 'Operación inválida';
end $$;
-- Evita publicación por el editor institucional anterior mientras no exista aprobación.
create or replace function mimo_v12_privado.vet_proteger_publicacion()
returns trigger language plpgsql security definer set search_path='' as $$
begin
 if new.estado='Publicado local' and exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=new.id) and not exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=new.id and a.solicita and mimo_v12_privado.vet_aprobado(new.id) and new.tipo='veterinario' and new.autorizado and a.profesional->>'matricula'=new.matricula and a.profesional->>'nombre'=new.nombre and ((a.profesional->>'jurisdiccion')||' · '||(a.profesional->>'entidad'))=new.autoridad and a.profesional->>'pais'=new.pais and a.profesional->>'provincia'=new.provincia and a.profesional->>'localidad'=new.ciudad and a.profesional->>'especies'=new.especies and coalesce(a.profesional->>'cobertura','')=new.zona and coalesce(a.profesional->>'especialidades','')=new.especialidad and coalesce(a.profesional->>'descripcion','')=new.descripcion) then raise exception 'La ficha veterinaria requiere revisión y consentimiento'; end if;
 return new;
end $$;
create trigger vet_proteger_publicacion before update on public.perfiles_especiales for each row execute function mimo_v12_privado.vet_proteger_publicacion();
-- Si se retira un responsable, retirar la ficha del directorio sin borrar sus datos.
create or replace function mimo_v12_privado.vet_retira_responsable()
returns trigger language plpgsql security definer set search_path='' as $
begin
 if exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=old.perfil_id and a.titular=old.usuario_id) then
  update mimo_v12_privado.vet_alta a set estado='suspendido',verificado_en=null,actualizado_en=now() where a.perfil_id=old.perfil_id;
  update public.perfiles_especiales f set estado='Borrador',autorizado=false where f.id=old.perfil_id and f.estado<>'Archivado';
  insert into mimo_v12_privado.vet_auditoria(perfil_id,actor,accion) select old.perfil_id,coalesce(auth.uid(),old.usuario_id),'retirar_responsable';
 end if;
 return old;
end $;
create trigger vet_retira_responsable after delete on mimo_v12_privado.responsables for each row execute function mimo_v12_privado.vet_retira_responsable();
revoke all on function mimo_v12_privado.vet_retira_responsable() from public,anon,authenticated;
create or replace function public.mimo_vet_v1(accion text,datos jsonb default '{}'::jsonb)
returns jsonb language sql set search_path='' as $$ select mimo_v12_privado.vet_operar(accion,datos) $$;
revoke all on function mimo_v12_privado.vet_confirmado(),mimo_v12_privado.vet_admin(),mimo_v12_privado.vet_titular(uuid),mimo_v12_privado.vet_aprobado(uuid),mimo_v12_privado.vet_campos(jsonb,text[]),mimo_v12_privado.vet_completo(jsonb,text[]),mimo_v12_privado.vet_datos(uuid),mimo_v12_privado.vet_operar(text,jsonb),mimo_v12_privado.vet_proteger_publicacion() from public,anon,authenticated;
revoke all on function public.mimo_vet_v1(text,jsonb) from public,anon;
grant execute on function mimo_v12_privado.vet_operar(text,jsonb),public.mimo_vet_v1(text,jsonb) to authenticated;
-- Conserva la API institucional y excluye el circuito veterinario de las operaciones antiguas.
CREATE OR REPLACE FUNCTION mimo_v12_privado.operar(accion text, datos jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
 u uuid := auth.uid();
 correo_actual text;
 admin boolean;
 perfil uuid;
 v_correo text;
 token text;
 inv mimo_v12_privado.invitaciones%rowtype;
 prop mimo_v12_privado.propuestas%rowtype;
 salida jsonb;
begin
 select lower(a.email) into correo_actual from auth.users a
 where a.id=u and a.email_confirmed_at is not null and a.deleted_at is null and a.is_anonymous is not true;
 if u is null or correo_actual is null then raise exception 'Necesitás una cuenta con correo confirmado.'; end if;
 select exists(select 1 from public.permisos p where p.usuario_id=u and p.rol in ('administrador','superadministrador')) into admin;
 if accion in ('crear','listar_admin','revocar','quitar','revisar','crear_ficha') and not admin then raise exception 'Acceso administrativo requerido.'; end if;
 if accion='crear_ficha' then
   insert into public.perfiles_especiales(tipo,nombre,pais,provincia,ciudad,organizacion)
   values(datos->>'tipo',trim(datos->>'nombre'),upper(trim(datos->>'pais')),trim(datos->>'provincia'),trim(datos->>'ciudad'),case when datos->>'tipo'='rescatista' then datos->>'organizacion' else '' end)
   returning id into perfil;
   insert into public.perfiles_especiales_privados(id,contacto,notas) values(perfil,'','');
   return jsonb_build_object('perfil_id',perfil);
 elsif accion='crear' then
   perfil := (datos->>'perfil_id')::uuid; v_correo := lower(trim(datos->>'correo')); token := datos->>'token';
   if v_correo is null or char_length(v_correo)>254 or v_correo !~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+ or token is null or token !~ '^[0-9a-f]{64} then raise exception 'Correo o invitación inválidos.'; end if;
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found then raise exception 'Ficha inexistente o archivada.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Usá el alta veterinaria'; end if;
   update mimo_v12_privado.invitaciones i set revocado_en=now() where i.perfil_id=perfil and i.correo=v_correo and i.usado_en is null and i.revocado_en is null;
   insert into mimo_v12_privado.invitaciones(perfil_id,correo,huella,creado_por) values(perfil,v_correo,sha256(convert_to(token,'UTF8')),u) returning * into inv;
   return jsonb_build_object('id',inv.id,'vence_en',inv.vence_en);
 elsif accion='aceptar' then
   token := datos->>'token';
   if token is null or token !~ '^[0-9a-f]{64} then raise exception 'Invitación inválida.'; end if;
   -- Bloqueo en el mismo orden que crear: primero ficha, luego invitación.
   select i.perfil_id into perfil from mimo_v12_privado.invitaciones i where i.huella=sha256(convert_to(token,'UTF8')) and i.finalidad='responsable';
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found then raise exception 'Invitación inválida, vencida o revocada.'; end if;
   update mimo_v12_privado.invitaciones i set usado_en=now(),usado_por=u
    where i.huella=sha256(convert_to(token,'UTF8')) and i.finalidad='responsable' and i.correo=correo_actual and i.usado_en is null and i.revocado_en is null and i.vence_en>now() returning * into inv;
   if not found then raise exception 'Invitación inválida, vencida, usada, revocada o destinada a otro correo.'; end if;
   insert into mimo_v12_privado.responsables(perfil_id,usuario_id) values(inv.perfil_id,u) on conflict do nothing;
   return jsonb_build_object('perfil_id',inv.perfil_id);
 elsif accion='mis_perfiles' then
   select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'nombre',p.nombre,'tipo',p.tipo,'estado',p.estado,'zona',p.zona,'especies',p.especies,'descripcion',p.descripcion) order by p.nombre),'[]'::jsonb) into salida
   from public.perfiles_especiales p join mimo_v12_privado.responsables r on r.perfil_id=p.id where r.usuario_id=u and p.estado<>'Archivado';
   return salida;
 elsif accion='proponer' then
   perfil := (datos->>'perfil_id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found or not exists(select 1 from mimo_v12_privado.responsables r where r.perfil_id=perfil and r.usuario_id=u) then raise exception 'No administrás esta ficha.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Editá la ficha desde el alta veterinaria'; end if;
   insert into mimo_v12_privado.propuestas(perfil_id,autor_id,zona,especies,descripcion) values(perfil,u,coalesce(datos->>'zona',''),coalesce(datos->>'especies',''),coalesce(datos->>'descripcion',''));
   return jsonb_build_object('ok',true);
 elsif accion='listar_admin' then
   return jsonb_build_object(
    'fichas',(select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'nombre',p.nombre,'tipo',p.tipo,'estado',p.estado) order by p.nombre),'[]'::jsonb) from public.perfiles_especiales p),
    'invitaciones',(select coalesce(jsonb_agg(jsonb_build_object('id',i.id,'perfil_id',i.perfil_id,'nombre',p.nombre,'correo',i.correo,'vence_en',i.vence_en,'estado',case when i.usado_en is not null then 'Usada' when i.revocado_en is not null then 'Revocada' when i.vence_en<=now() then 'Vencida' else 'Pendiente' end) order by i.creado_en desc),'[]'::jsonb) from mimo_v12_privado.invitaciones i join public.perfiles_especiales p on p.id=i.perfil_id where i.finalidad='responsable'),
    'responsables',(select coalesce(jsonb_agg(jsonb_build_object('perfil_id',r.perfil_id,'usuario_id',r.usuario_id,'nombre',p.nombre,'correo',a.email)),'[]'::jsonb) from mimo_v12_privado.responsables r join public.perfiles_especiales p on p.id=r.perfil_id join auth.users a on a.id=r.usuario_id),
    'propuestas',(select coalesce(jsonb_agg(jsonb_build_object('id',s.id,'nombre',p.nombre,'zona',s.zona,'especies',s.especies,'descripcion',s.descripcion,'estado',s.estado) order by s.creado_en desc),'[]'::jsonb) from mimo_v12_privado.propuestas s join public.perfiles_especiales p on p.id=s.perfil_id where s.estado='Pendiente'));
 elsif accion='revocar' then
   update mimo_v12_privado.invitaciones set revocado_en=now() where id=(datos->>'id')::uuid and finalidad='responsable' and usado_en is null and revocado_en is null;
   if not found then raise exception 'La invitación ya no está pendiente.'; end if;
 elsif accion='quitar' then
   perfil := (datos->>'perfil_id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil for update;
   delete from mimo_v12_privado.responsables r where r.perfil_id=perfil and r.usuario_id=(datos->>'usuario_id')::uuid;
   update mimo_v12_privado.invitaciones i set revocado_en=now() where i.perfil_id=perfil and i.usado_en is null and i.revocado_en is null and i.correo=(select lower(a.email) from auth.users a where a.id=(datos->>'usuario_id')::uuid);
   update mimo_v12_privado.propuestas s set estado='Rechazada',revisado_en=now() where s.perfil_id=perfil and s.autor_id=(datos->>'usuario_id')::uuid and s.estado='Pendiente';
 elsif accion='revisar' then
   select s.perfil_id into perfil from mimo_v12_privado.propuestas s where s.id=(datos->>'id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil for update;
   select * into prop from mimo_v12_privado.propuestas s where s.id=(datos->>'id')::uuid and s.estado='Pendiente' for update;
   if not found then raise exception 'Propuesta ya revisada o inexistente.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Revisá la ficha desde el alta veterinaria'; end if;
   if datos->>'decision'='Aprobada' then
     update public.perfiles_especiales p set zona=prop.zona,especies=prop.especies,descripcion=prop.descripcion,actualizado_en=now() where p.id=prop.perfil_id and p.estado<>'Archivado';
     if not found then raise exception 'La ficha está archivada.'; end if;
   elsif datos->>'decision' is distinct from 'Rechazada' then raise exception 'Decisión inválida.'; end if;
   update mimo_v12_privado.propuestas set estado=datos->>'decision',revisado_en=now() where id=prop.id;
 else raise exception 'Operación inválida.';
 end if;
 return jsonb_build_object('ok',true);
end; $function$;
commit;
) then raise exception 'Completá la estética y su establecimiento si solicitás publicarla'; end if;
  end if;
  if coalesce(clin->>'lat','')<>'' or coalesce(clin->>'lng','')<>'' then
   if coalesce(clin->>'lat','') !~ '^-?[0-9]+(\.[0-9]+)?$' or coalesce(clin->>'lng','') !~ '^-?[0-9]+(\.[0-9]+)?$' then raise exception 'Coordenadas inválidas'; end if;
   if abs((clin->>'lat')::numeric)>90 or abs((clin->>'lng')::numeric)>180 then raise exception 'Coordenadas inválidas'; end if;
  end if;
  insert into mimo_v12_privado.vet_personal(perfil_id,datos) values(p,personal) on conflict on constraint vet_personal_pkey do update set datos=excluded.datos;
  update mimo_v12_privado.vet_alta a set profesional=prof,solicita=pp,estado=case when enviar then 'pendiente' else 'borrador' end,verificado_en=null,actualizado_en=now() where a.perfil_id=p;
  -- Solo la ficha gestionada por este flujo pasa a revisión. No borra reservas ni datos históricos.
  update public.perfiles_especiales f set estado='Borrador',autorizado=false,actualizado_en=now() where f.id=p;
  insert into mimo_v12_privado.vet_clinicas(perfil_id,datos,activa,solicita,estado) values(p,clin,tc,pc,case when enviar and pc then 'pendiente' else 'borrador' end) on conflict on constraint vet_clinicas_perfil_id_key do update set datos=excluded.datos,activa=excluded.activa,solicita=excluded.solicita,estado=excluded.estado returning id into cid;
  insert into mimo_v12_privado.vet_esteticas(clinica_id,datos,activa,solicita,estado) values(cid,est,te,pe,case when enviar and pe then 'pendiente' else 'borrador' end) on conflict on constraint vet_esteticas_clinica_id_key do update set datos=excluded.datos,activa=excluded.activa,solicita=excluded.solicita,estado=excluded.estado;
  return mimo_v12_privado.vet_datos(p)||jsonb_build_object('correo',correo);
 elsif accion='revisar' then
  destino:=datos->>'entidad';decision:=datos->>'decision';nota:=btrim(coalesce(datos->>'nota',''));
  if destino not in ('profesional','clinica','estetica') or decision not in ('aprobado','rechazado','suspendido') or char_length(nota) not between 1 and 1200 then raise exception 'Decisión inválida o sin motivo'; end if;
  if v.titular is null or not exists(select 1 from mimo_v12_privado.responsables r where r.perfil_id=p and r.usuario_id=v.titular) or v.titular=u then raise exception 'No se puede revisar esta ficha'; end if;
  if destino='profesional' then
   if decision='aprobado' and (v.estado<>'pendiente' or coalesce((datos->>'matricula_comprobada')::boolean,false) is not true) then raise exception 'Requiere matrícula comprobada y ficha pendiente'; end if;
   prof:=v.profesional;
   update mimo_v12_privado.vet_alta a set estado=decision,verificado_en=case when decision='aprobado' then now() else null end,actualizado_en=now() where a.perfil_id=p;
   if decision='aprobado' then
    update public.perfiles_especiales f set nombre=prof->>'nombre',pais=prof->>'pais',provincia=prof->>'provincia',ciudad=prof->>'localidad',zona=coalesce(prof->>'cobertura',''),especies=prof->>'especies',matricula=prof->>'matricula',autoridad=(prof->>'jurisdiccion')||' · '||(prof->>'entidad'),especialidad=coalesce(prof->>'especialidades',''),descripcion=coalesce(prof->>'descripcion',''),estado=case when v.solicita then 'Publicado local' else 'Borrador' end,autorizado=v.solicita,actualizado_en=now() where f.id=p;
   else update public.perfiles_especiales f set estado='Borrador',autorizado=false,actualizado_en=now() where f.id=p; end if;
  elsif destino='clinica' then
   update mimo_v12_privado.vet_clinicas c set estado=decision where c.perfil_id=p and (decision<>'aprobado' or (c.estado='pendiente' and c.activa and c.solicita and mimo_v12_privado.vet_aprobado(p)));
   if not found then raise exception 'Clínica no pendiente o profesional no aprobado'; end if;
  else
   update mimo_v12_privado.vet_esteticas e set estado=decision from mimo_v12_privado.vet_clinicas c where c.perfil_id=p and e.clinica_id=c.id and (decision<>'aprobado' or (e.estado='pendiente' and e.activa and e.solicita and c.activa and mimo_v12_privado.vet_aprobado(p)));
   if not found then raise exception 'Estética no pendiente o profesional no aprobado'; end if;
  end if;
  insert into mimo_v12_privado.vet_auditoria(perfil_id,actor,accion,nota) values(p,u,destino||':'||decision,nota);
  return jsonb_build_object('ok',true);
 end if;
 raise exception 'Operación inválida';
end $$;
-- Evita publicación por el editor institucional anterior mientras no exista aprobación.
create or replace function mimo_v12_privado.vet_proteger_publicacion()
returns trigger language plpgsql security definer set search_path='' as $$
begin
 if new.estado='Publicado local' and exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=new.id) and not exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=new.id and a.solicita and mimo_v12_privado.vet_aprobado(new.id) and new.tipo='veterinario' and new.autorizado and a.profesional->>'matricula'=new.matricula and a.profesional->>'nombre'=new.nombre and ((a.profesional->>'jurisdiccion')||' · '||(a.profesional->>'entidad'))=new.autoridad and a.profesional->>'pais'=new.pais and a.profesional->>'provincia'=new.provincia and a.profesional->>'localidad'=new.ciudad and a.profesional->>'especies'=new.especies and coalesce(a.profesional->>'cobertura','')=new.zona and coalesce(a.profesional->>'especialidades','')=new.especialidad and coalesce(a.profesional->>'descripcion','')=new.descripcion) then raise exception 'La ficha veterinaria requiere revisión y consentimiento'; end if;
 return new;
end $$;
create trigger vet_proteger_publicacion before update on public.perfiles_especiales for each row execute function mimo_v12_privado.vet_proteger_publicacion();
-- Si se retira un responsable, retirar la ficha del directorio sin borrar sus datos.
create or replace function mimo_v12_privado.vet_retira_responsable()
returns trigger language plpgsql security definer set search_path='' as $
begin
 if exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=old.perfil_id and a.titular=old.usuario_id) then
  update mimo_v12_privado.vet_alta a set estado='suspendido',verificado_en=null,actualizado_en=now() where a.perfil_id=old.perfil_id;
  update public.perfiles_especiales f set estado='Borrador',autorizado=false where f.id=old.perfil_id and f.estado<>'Archivado';
  insert into mimo_v12_privado.vet_auditoria(perfil_id,actor,accion) select old.perfil_id,coalesce(auth.uid(),old.usuario_id),'retirar_responsable';
 end if;
 return old;
end $;
create trigger vet_retira_responsable after delete on mimo_v12_privado.responsables for each row execute function mimo_v12_privado.vet_retira_responsable();
revoke all on function mimo_v12_privado.vet_retira_responsable() from public,anon,authenticated;
create or replace function public.mimo_vet_v1(accion text,datos jsonb default '{}'::jsonb)
returns jsonb language sql set search_path='' as $$ select mimo_v12_privado.vet_operar(accion,datos) $$;
revoke all on function mimo_v12_privado.vet_confirmado(),mimo_v12_privado.vet_admin(),mimo_v12_privado.vet_titular(uuid),mimo_v12_privado.vet_aprobado(uuid),mimo_v12_privado.vet_campos(jsonb,text[]),mimo_v12_privado.vet_completo(jsonb,text[]),mimo_v12_privado.vet_datos(uuid),mimo_v12_privado.vet_operar(text,jsonb),mimo_v12_privado.vet_proteger_publicacion() from public,anon,authenticated;
revoke all on function public.mimo_vet_v1(text,jsonb) from public,anon;
grant execute on function mimo_v12_privado.vet_operar(text,jsonb),public.mimo_vet_v1(text,jsonb) to authenticated;
-- Conserva la API institucional y excluye el circuito veterinario de las operaciones antiguas.
CREATE OR REPLACE FUNCTION mimo_v12_privado.operar(accion text, datos jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
 u uuid := auth.uid();
 correo_actual text;
 admin boolean;
 perfil uuid;
 v_correo text;
 token text;
 inv mimo_v12_privado.invitaciones%rowtype;
 prop mimo_v12_privado.propuestas%rowtype;
 salida jsonb;
begin
 select lower(a.email) into correo_actual from auth.users a
 where a.id=u and a.email_confirmed_at is not null and a.deleted_at is null and a.is_anonymous is not true;
 if u is null or correo_actual is null then raise exception 'Necesitás una cuenta con correo confirmado.'; end if;
 select exists(select 1 from public.permisos p where p.usuario_id=u and p.rol in ('administrador','superadministrador')) into admin;
 if accion in ('crear','listar_admin','revocar','quitar','revisar','crear_ficha') and not admin then raise exception 'Acceso administrativo requerido.'; end if;
 if accion='crear_ficha' then
   insert into public.perfiles_especiales(tipo,nombre,pais,provincia,ciudad,organizacion)
   values(datos->>'tipo',trim(datos->>'nombre'),upper(trim(datos->>'pais')),trim(datos->>'provincia'),trim(datos->>'ciudad'),case when datos->>'tipo'='rescatista' then datos->>'organizacion' else '' end)
   returning id into perfil;
   insert into public.perfiles_especiales_privados(id,contacto,notas) values(perfil,'','');
   return jsonb_build_object('perfil_id',perfil);
 elsif accion='crear' then
   perfil := (datos->>'perfil_id')::uuid; v_correo := lower(trim(datos->>'correo')); token := datos->>'token';
   if v_correo is null or char_length(v_correo)>254 or v_correo !~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+ or token is null or token !~ '^[0-9a-f]{64} then raise exception 'Correo o invitación inválidos.'; end if;
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found then raise exception 'Ficha inexistente o archivada.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Usá el alta veterinaria'; end if;
   update mimo_v12_privado.invitaciones i set revocado_en=now() where i.perfil_id=perfil and i.correo=v_correo and i.usado_en is null and i.revocado_en is null;
   insert into mimo_v12_privado.invitaciones(perfil_id,correo,huella,creado_por) values(perfil,v_correo,sha256(convert_to(token,'UTF8')),u) returning * into inv;
   return jsonb_build_object('id',inv.id,'vence_en',inv.vence_en);
 elsif accion='aceptar' then
   token := datos->>'token';
   if token is null or token !~ '^[0-9a-f]{64} then raise exception 'Invitación inválida.'; end if;
   -- Bloqueo en el mismo orden que crear: primero ficha, luego invitación.
   select i.perfil_id into perfil from mimo_v12_privado.invitaciones i where i.huella=sha256(convert_to(token,'UTF8')) and i.finalidad='responsable';
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found then raise exception 'Invitación inválida, vencida o revocada.'; end if;
   update mimo_v12_privado.invitaciones i set usado_en=now(),usado_por=u
    where i.huella=sha256(convert_to(token,'UTF8')) and i.finalidad='responsable' and i.correo=correo_actual and i.usado_en is null and i.revocado_en is null and i.vence_en>now() returning * into inv;
   if not found then raise exception 'Invitación inválida, vencida, usada, revocada o destinada a otro correo.'; end if;
   insert into mimo_v12_privado.responsables(perfil_id,usuario_id) values(inv.perfil_id,u) on conflict do nothing;
   return jsonb_build_object('perfil_id',inv.perfil_id);
 elsif accion='mis_perfiles' then
   select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'nombre',p.nombre,'tipo',p.tipo,'estado',p.estado,'zona',p.zona,'especies',p.especies,'descripcion',p.descripcion) order by p.nombre),'[]'::jsonb) into salida
   from public.perfiles_especiales p join mimo_v12_privado.responsables r on r.perfil_id=p.id where r.usuario_id=u and p.estado<>'Archivado';
   return salida;
 elsif accion='proponer' then
   perfil := (datos->>'perfil_id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found or not exists(select 1 from mimo_v12_privado.responsables r where r.perfil_id=perfil and r.usuario_id=u) then raise exception 'No administrás esta ficha.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Editá la ficha desde el alta veterinaria'; end if;
   insert into mimo_v12_privado.propuestas(perfil_id,autor_id,zona,especies,descripcion) values(perfil,u,coalesce(datos->>'zona',''),coalesce(datos->>'especies',''),coalesce(datos->>'descripcion',''));
   return jsonb_build_object('ok',true);
 elsif accion='listar_admin' then
   return jsonb_build_object(
    'fichas',(select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'nombre',p.nombre,'tipo',p.tipo,'estado',p.estado) order by p.nombre),'[]'::jsonb) from public.perfiles_especiales p),
    'invitaciones',(select coalesce(jsonb_agg(jsonb_build_object('id',i.id,'perfil_id',i.perfil_id,'nombre',p.nombre,'correo',i.correo,'vence_en',i.vence_en,'estado',case when i.usado_en is not null then 'Usada' when i.revocado_en is not null then 'Revocada' when i.vence_en<=now() then 'Vencida' else 'Pendiente' end) order by i.creado_en desc),'[]'::jsonb) from mimo_v12_privado.invitaciones i join public.perfiles_especiales p on p.id=i.perfil_id where i.finalidad='responsable'),
    'responsables',(select coalesce(jsonb_agg(jsonb_build_object('perfil_id',r.perfil_id,'usuario_id',r.usuario_id,'nombre',p.nombre,'correo',a.email)),'[]'::jsonb) from mimo_v12_privado.responsables r join public.perfiles_especiales p on p.id=r.perfil_id join auth.users a on a.id=r.usuario_id),
    'propuestas',(select coalesce(jsonb_agg(jsonb_build_object('id',s.id,'nombre',p.nombre,'zona',s.zona,'especies',s.especies,'descripcion',s.descripcion,'estado',s.estado) order by s.creado_en desc),'[]'::jsonb) from mimo_v12_privado.propuestas s join public.perfiles_especiales p on p.id=s.perfil_id where s.estado='Pendiente'));
 elsif accion='revocar' then
   update mimo_v12_privado.invitaciones set revocado_en=now() where id=(datos->>'id')::uuid and finalidad='responsable' and usado_en is null and revocado_en is null;
   if not found then raise exception 'La invitación ya no está pendiente.'; end if;
 elsif accion='quitar' then
   perfil := (datos->>'perfil_id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil for update;
   delete from mimo_v12_privado.responsables r where r.perfil_id=perfil and r.usuario_id=(datos->>'usuario_id')::uuid;
   update mimo_v12_privado.invitaciones i set revocado_en=now() where i.perfil_id=perfil and i.usado_en is null and i.revocado_en is null and i.correo=(select lower(a.email) from auth.users a where a.id=(datos->>'usuario_id')::uuid);
   update mimo_v12_privado.propuestas s set estado='Rechazada',revisado_en=now() where s.perfil_id=perfil and s.autor_id=(datos->>'usuario_id')::uuid and s.estado='Pendiente';
 elsif accion='revisar' then
   select s.perfil_id into perfil from mimo_v12_privado.propuestas s where s.id=(datos->>'id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil for update;
   select * into prop from mimo_v12_privado.propuestas s where s.id=(datos->>'id')::uuid and s.estado='Pendiente' for update;
   if not found then raise exception 'Propuesta ya revisada o inexistente.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Revisá la ficha desde el alta veterinaria'; end if;
   if datos->>'decision'='Aprobada' then
     update public.perfiles_especiales p set zona=prop.zona,especies=prop.especies,descripcion=prop.descripcion,actualizado_en=now() where p.id=prop.perfil_id and p.estado<>'Archivado';
     if not found then raise exception 'La ficha está archivada.'; end if;
   elsif datos->>'decision' is distinct from 'Rechazada' then raise exception 'Decisión inválida.'; end if;
   update mimo_v12_privado.propuestas set estado=datos->>'decision',revisado_en=now() where id=prop.id;
 else raise exception 'Operación inválida.';
 end if;
 return jsonb_build_object('ok',true);
end; $function$;
commit;
 or prof->>'pais' !~ '^[A-Z]{2} or char_length(prof->>'nombre')>100 or char_length(prof->>'matricula')>80 or char_length((prof->>'jurisdiccion')||' · '||(prof->>'entidad'))>180 or char_length(prof->>'provincia')>100 or char_length(prof->>'localidad')>100 or char_length(coalesce(prof->>'cobertura',''))>300 or char_length(prof->>'especies')>300 or char_length(coalesce(prof->>'especialidades',''))>300 then raise exception 'Revisá la extensión de los campos profesionales'; end if;
   if pc and not mimo_v12_privado.vet_completo(clin,array['nombre','direccion','pais','provincia','localidad','servicios']) then raise exception 'Completá la clínica si solicitás publicarla'; end if;
   if pe and (not mimo_v12_privado.vet_completo(est,array['servicios','especies','tamanos','modalidad']) or not mimo_v12_privado.vet_completo(clin,array['nombre','direccion','pais','provincia','localidad'])) then raise exception 'Completá la estética y su establecimiento si solicitás publicarla'; end if;
  end if;
  if coalesce(clin->>'lat','')<>'' or coalesce(clin->>'lng','')<>'' then
   if coalesce(clin->>'lat','') !~ '^-?[0-9]+(\.[0-9]+)?$' or coalesce(clin->>'lng','') !~ '^-?[0-9]+(\.[0-9]+)?$' then raise exception 'Coordenadas inválidas'; end if;
   if abs((clin->>'lat')::numeric)>90 or abs((clin->>'lng')::numeric)>180 then raise exception 'Coordenadas inválidas'; end if;
  end if;
  insert into mimo_v12_privado.vet_personal(perfil_id,datos) values(p,personal) on conflict on constraint vet_personal_pkey do update set datos=excluded.datos;
  update mimo_v12_privado.vet_alta a set profesional=prof,solicita=pp,estado=case when enviar then 'pendiente' else 'borrador' end,verificado_en=null,actualizado_en=now() where a.perfil_id=p;
  -- Solo la ficha gestionada por este flujo pasa a revisión. No borra reservas ni datos históricos.
  update public.perfiles_especiales f set estado='Borrador',autorizado=false,actualizado_en=now() where f.id=p;
  insert into mimo_v12_privado.vet_clinicas(perfil_id,datos,activa,solicita,estado) values(p,clin,tc,pc,case when enviar and pc then 'pendiente' else 'borrador' end) on conflict on constraint vet_clinicas_perfil_id_key do update set datos=excluded.datos,activa=excluded.activa,solicita=excluded.solicita,estado=excluded.estado returning id into cid;
  insert into mimo_v12_privado.vet_esteticas(clinica_id,datos,activa,solicita,estado) values(cid,est,te,pe,case when enviar and pe then 'pendiente' else 'borrador' end) on conflict on constraint vet_esteticas_clinica_id_key do update set datos=excluded.datos,activa=excluded.activa,solicita=excluded.solicita,estado=excluded.estado;
  return mimo_v12_privado.vet_datos(p)||jsonb_build_object('correo',correo);
 elsif accion='revisar' then
  destino:=datos->>'entidad';decision:=datos->>'decision';nota:=btrim(coalesce(datos->>'nota',''));
  if destino not in ('profesional','clinica','estetica') or decision not in ('aprobado','rechazado','suspendido') or char_length(nota) not between 1 and 1200 then raise exception 'Decisión inválida o sin motivo'; end if;
  if v.titular is null or not exists(select 1 from mimo_v12_privado.responsables r where r.perfil_id=p and r.usuario_id=v.titular) or v.titular=u then raise exception 'No se puede revisar esta ficha'; end if;
  if destino='profesional' then
   if decision='aprobado' and (v.estado<>'pendiente' or coalesce((datos->>'matricula_comprobada')::boolean,false) is not true) then raise exception 'Requiere matrícula comprobada y ficha pendiente'; end if;
   prof:=v.profesional;
   update mimo_v12_privado.vet_alta a set estado=decision,verificado_en=case when decision='aprobado' then now() else null end,actualizado_en=now() where a.perfil_id=p;
   if decision='aprobado' then
    update public.perfiles_especiales f set nombre=prof->>'nombre',pais=prof->>'pais',provincia=prof->>'provincia',ciudad=prof->>'localidad',zona=coalesce(prof->>'cobertura',''),especies=prof->>'especies',matricula=prof->>'matricula',autoridad=(prof->>'jurisdiccion')||' · '||(prof->>'entidad'),especialidad=coalesce(prof->>'especialidades',''),descripcion=coalesce(prof->>'descripcion',''),estado=case when v.solicita then 'Publicado local' else 'Borrador' end,autorizado=v.solicita,actualizado_en=now() where f.id=p;
   else update public.perfiles_especiales f set estado='Borrador',autorizado=false,actualizado_en=now() where f.id=p; end if;
  elsif destino='clinica' then
   update mimo_v12_privado.vet_clinicas c set estado=decision where c.perfil_id=p and (decision<>'aprobado' or (c.estado='pendiente' and c.activa and c.solicita and mimo_v12_privado.vet_aprobado(p)));
   if not found then raise exception 'Clínica no pendiente o profesional no aprobado'; end if;
  else
   update mimo_v12_privado.vet_esteticas e set estado=decision from mimo_v12_privado.vet_clinicas c where c.perfil_id=p and e.clinica_id=c.id and (decision<>'aprobado' or (e.estado='pendiente' and e.activa and e.solicita and c.activa and mimo_v12_privado.vet_aprobado(p)));
   if not found then raise exception 'Estética no pendiente o profesional no aprobado'; end if;
  end if;
  insert into mimo_v12_privado.vet_auditoria(perfil_id,actor,accion,nota) values(p,u,destino||':'||decision,nota);
  return jsonb_build_object('ok',true);
 end if;
 raise exception 'Operación inválida';
end $$;
-- Evita publicación por el editor institucional anterior mientras no exista aprobación.
create or replace function mimo_v12_privado.vet_proteger_publicacion()
returns trigger language plpgsql security definer set search_path='' as $$
begin
 if new.estado='Publicado local' and exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=new.id) and not exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=new.id and a.solicita and mimo_v12_privado.vet_aprobado(new.id) and new.tipo='veterinario' and new.autorizado and a.profesional->>'matricula'=new.matricula and a.profesional->>'nombre'=new.nombre and ((a.profesional->>'jurisdiccion')||' · '||(a.profesional->>'entidad'))=new.autoridad and a.profesional->>'pais'=new.pais and a.profesional->>'provincia'=new.provincia and a.profesional->>'localidad'=new.ciudad and a.profesional->>'especies'=new.especies and coalesce(a.profesional->>'cobertura','')=new.zona and coalesce(a.profesional->>'especialidades','')=new.especialidad and coalesce(a.profesional->>'descripcion','')=new.descripcion) then raise exception 'La ficha veterinaria requiere revisión y consentimiento'; end if;
 return new;
end $$;
create trigger vet_proteger_publicacion before update on public.perfiles_especiales for each row execute function mimo_v12_privado.vet_proteger_publicacion();
-- Si se retira un responsable, retirar la ficha del directorio sin borrar sus datos.
create or replace function mimo_v12_privado.vet_retira_responsable()
returns trigger language plpgsql security definer set search_path='' as $
begin
 if exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=old.perfil_id and a.titular=old.usuario_id) then
  update mimo_v12_privado.vet_alta a set estado='suspendido',verificado_en=null,actualizado_en=now() where a.perfil_id=old.perfil_id;
  update public.perfiles_especiales f set estado='Borrador',autorizado=false where f.id=old.perfil_id and f.estado<>'Archivado';
  insert into mimo_v12_privado.vet_auditoria(perfil_id,actor,accion) select old.perfil_id,coalesce(auth.uid(),old.usuario_id),'retirar_responsable';
 end if;
 return old;
end $;
create trigger vet_retira_responsable after delete on mimo_v12_privado.responsables for each row execute function mimo_v12_privado.vet_retira_responsable();
revoke all on function mimo_v12_privado.vet_retira_responsable() from public,anon,authenticated;
create or replace function public.mimo_vet_v1(accion text,datos jsonb default '{}'::jsonb)
returns jsonb language sql set search_path='' as $$ select mimo_v12_privado.vet_operar(accion,datos) $$;
revoke all on function mimo_v12_privado.vet_confirmado(),mimo_v12_privado.vet_admin(),mimo_v12_privado.vet_titular(uuid),mimo_v12_privado.vet_aprobado(uuid),mimo_v12_privado.vet_campos(jsonb,text[]),mimo_v12_privado.vet_completo(jsonb,text[]),mimo_v12_privado.vet_datos(uuid),mimo_v12_privado.vet_operar(text,jsonb),mimo_v12_privado.vet_proteger_publicacion() from public,anon,authenticated;
revoke all on function public.mimo_vet_v1(text,jsonb) from public,anon;
grant execute on function mimo_v12_privado.vet_operar(text,jsonb),public.mimo_vet_v1(text,jsonb) to authenticated;
-- Conserva la API institucional y excluye el circuito veterinario de las operaciones antiguas.
CREATE OR REPLACE FUNCTION mimo_v12_privado.operar(accion text, datos jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
 u uuid := auth.uid();
 correo_actual text;
 admin boolean;
 perfil uuid;
 v_correo text;
 token text;
 inv mimo_v12_privado.invitaciones%rowtype;
 prop mimo_v12_privado.propuestas%rowtype;
 salida jsonb;
begin
 select lower(a.email) into correo_actual from auth.users a
 where a.id=u and a.email_confirmed_at is not null and a.deleted_at is null and a.is_anonymous is not true;
 if u is null or correo_actual is null then raise exception 'Necesitás una cuenta con correo confirmado.'; end if;
 select exists(select 1 from public.permisos p where p.usuario_id=u and p.rol in ('administrador','superadministrador')) into admin;
 if accion in ('crear','listar_admin','revocar','quitar','revisar','crear_ficha') and not admin then raise exception 'Acceso administrativo requerido.'; end if;
 if accion='crear_ficha' then
   insert into public.perfiles_especiales(tipo,nombre,pais,provincia,ciudad,organizacion)
   values(datos->>'tipo',trim(datos->>'nombre'),upper(trim(datos->>'pais')),trim(datos->>'provincia'),trim(datos->>'ciudad'),case when datos->>'tipo'='rescatista' then datos->>'organizacion' else '' end)
   returning id into perfil;
   insert into public.perfiles_especiales_privados(id,contacto,notas) values(perfil,'','');
   return jsonb_build_object('perfil_id',perfil);
 elsif accion='crear' then
   perfil := (datos->>'perfil_id')::uuid; v_correo := lower(trim(datos->>'correo')); token := datos->>'token';
   if v_correo is null or char_length(v_correo)>254 or v_correo !~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+ or token is null or token !~ '^[0-9a-f]{64} then raise exception 'Correo o invitación inválidos.'; end if;
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found then raise exception 'Ficha inexistente o archivada.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Usá el alta veterinaria'; end if;
   update mimo_v12_privado.invitaciones i set revocado_en=now() where i.perfil_id=perfil and i.correo=v_correo and i.usado_en is null and i.revocado_en is null;
   insert into mimo_v12_privado.invitaciones(perfil_id,correo,huella,creado_por) values(perfil,v_correo,sha256(convert_to(token,'UTF8')),u) returning * into inv;
   return jsonb_build_object('id',inv.id,'vence_en',inv.vence_en);
 elsif accion='aceptar' then
   token := datos->>'token';
   if token is null or token !~ '^[0-9a-f]{64} then raise exception 'Invitación inválida.'; end if;
   -- Bloqueo en el mismo orden que crear: primero ficha, luego invitación.
   select i.perfil_id into perfil from mimo_v12_privado.invitaciones i where i.huella=sha256(convert_to(token,'UTF8')) and i.finalidad='responsable';
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found then raise exception 'Invitación inválida, vencida o revocada.'; end if;
   update mimo_v12_privado.invitaciones i set usado_en=now(),usado_por=u
    where i.huella=sha256(convert_to(token,'UTF8')) and i.finalidad='responsable' and i.correo=correo_actual and i.usado_en is null and i.revocado_en is null and i.vence_en>now() returning * into inv;
   if not found then raise exception 'Invitación inválida, vencida, usada, revocada o destinada a otro correo.'; end if;
   insert into mimo_v12_privado.responsables(perfil_id,usuario_id) values(inv.perfil_id,u) on conflict do nothing;
   return jsonb_build_object('perfil_id',inv.perfil_id);
 elsif accion='mis_perfiles' then
   select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'nombre',p.nombre,'tipo',p.tipo,'estado',p.estado,'zona',p.zona,'especies',p.especies,'descripcion',p.descripcion) order by p.nombre),'[]'::jsonb) into salida
   from public.perfiles_especiales p join mimo_v12_privado.responsables r on r.perfil_id=p.id where r.usuario_id=u and p.estado<>'Archivado';
   return salida;
 elsif accion='proponer' then
   perfil := (datos->>'perfil_id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found or not exists(select 1 from mimo_v12_privado.responsables r where r.perfil_id=perfil and r.usuario_id=u) then raise exception 'No administrás esta ficha.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Editá la ficha desde el alta veterinaria'; end if;
   insert into mimo_v12_privado.propuestas(perfil_id,autor_id,zona,especies,descripcion) values(perfil,u,coalesce(datos->>'zona',''),coalesce(datos->>'especies',''),coalesce(datos->>'descripcion',''));
   return jsonb_build_object('ok',true);
 elsif accion='listar_admin' then
   return jsonb_build_object(
    'fichas',(select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'nombre',p.nombre,'tipo',p.tipo,'estado',p.estado) order by p.nombre),'[]'::jsonb) from public.perfiles_especiales p),
    'invitaciones',(select coalesce(jsonb_agg(jsonb_build_object('id',i.id,'perfil_id',i.perfil_id,'nombre',p.nombre,'correo',i.correo,'vence_en',i.vence_en,'estado',case when i.usado_en is not null then 'Usada' when i.revocado_en is not null then 'Revocada' when i.vence_en<=now() then 'Vencida' else 'Pendiente' end) order by i.creado_en desc),'[]'::jsonb) from mimo_v12_privado.invitaciones i join public.perfiles_especiales p on p.id=i.perfil_id where i.finalidad='responsable'),
    'responsables',(select coalesce(jsonb_agg(jsonb_build_object('perfil_id',r.perfil_id,'usuario_id',r.usuario_id,'nombre',p.nombre,'correo',a.email)),'[]'::jsonb) from mimo_v12_privado.responsables r join public.perfiles_especiales p on p.id=r.perfil_id join auth.users a on a.id=r.usuario_id),
    'propuestas',(select coalesce(jsonb_agg(jsonb_build_object('id',s.id,'nombre',p.nombre,'zona',s.zona,'especies',s.especies,'descripcion',s.descripcion,'estado',s.estado) order by s.creado_en desc),'[]'::jsonb) from mimo_v12_privado.propuestas s join public.perfiles_especiales p on p.id=s.perfil_id where s.estado='Pendiente'));
 elsif accion='revocar' then
   update mimo_v12_privado.invitaciones set revocado_en=now() where id=(datos->>'id')::uuid and finalidad='responsable' and usado_en is null and revocado_en is null;
   if not found then raise exception 'La invitación ya no está pendiente.'; end if;
 elsif accion='quitar' then
   perfil := (datos->>'perfil_id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil for update;
   delete from mimo_v12_privado.responsables r where r.perfil_id=perfil and r.usuario_id=(datos->>'usuario_id')::uuid;
   update mimo_v12_privado.invitaciones i set revocado_en=now() where i.perfil_id=perfil and i.usado_en is null and i.revocado_en is null and i.correo=(select lower(a.email) from auth.users a where a.id=(datos->>'usuario_id')::uuid);
   update mimo_v12_privado.propuestas s set estado='Rechazada',revisado_en=now() where s.perfil_id=perfil and s.autor_id=(datos->>'usuario_id')::uuid and s.estado='Pendiente';
 elsif accion='revisar' then
   select s.perfil_id into perfil from mimo_v12_privado.propuestas s where s.id=(datos->>'id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil for update;
   select * into prop from mimo_v12_privado.propuestas s where s.id=(datos->>'id')::uuid and s.estado='Pendiente' for update;
   if not found then raise exception 'Propuesta ya revisada o inexistente.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Revisá la ficha desde el alta veterinaria'; end if;
   if datos->>'decision'='Aprobada' then
     update public.perfiles_especiales p set zona=prop.zona,especies=prop.especies,descripcion=prop.descripcion,actualizado_en=now() where p.id=prop.perfil_id and p.estado<>'Archivado';
     if not found then raise exception 'La ficha está archivada.'; end if;
   elsif datos->>'decision' is distinct from 'Rechazada' then raise exception 'Decisión inválida.'; end if;
   update mimo_v12_privado.propuestas set estado=datos->>'decision',revisado_en=now() where id=prop.id;
 else raise exception 'Operación inválida.';
 end if;
 return jsonb_build_object('ok',true);
end; $function$;
commit;
 or char_length(prof->>'nombre')>100 or char_length(prof->>'matricula')>80 or char_length((prof->>'jurisdiccion')||' · '||(prof->>'entidad'))>180 or char_length(prof->>'provincia')>100 or char_length(prof->>'localidad')>100 or char_length(coalesce(prof->>'cobertura',''))>300 or char_length(prof->>'especies')>300 or char_length(coalesce(prof->>'especialidades',''))>300 then raise exception 'Revisá la extensión de los campos profesionales'; end if;
   if pc and not mimo_v12_privado.vet_completo(clin,array['nombre','direccion','pais','provincia','localidad','servicios']) then raise exception 'Completá la clínica si solicitás publicarla'; end if;
   if pe and (not mimo_v12_privado.vet_completo(est,array['servicios','especies','tamanos','modalidad']) or not mimo_v12_privado.vet_completo(clin,array['nombre','direccion','pais','provincia','localidad'])) then raise exception 'Completá la estética y su establecimiento si solicitás publicarla'; end if;
  end if;
  if coalesce(clin->>'lat','')<>'' or coalesce(clin->>'lng','')<>'' then
   if coalesce(clin->>'lat','') !~ '^-?[0-9]+(\.[0-9]+)?$' or coalesce(clin->>'lng','') !~ '^-?[0-9]+(\.[0-9]+)?$' then raise exception 'Coordenadas inválidas'; end if;
   if abs((clin->>'lat')::numeric)>90 or abs((clin->>'lng')::numeric)>180 then raise exception 'Coordenadas inválidas'; end if;
  end if;
  insert into mimo_v12_privado.vet_personal(perfil_id,datos) values(p,personal) on conflict on constraint vet_personal_pkey do update set datos=excluded.datos;
  update mimo_v12_privado.vet_alta a set profesional=prof,solicita=pp,estado=case when enviar then 'pendiente' else 'borrador' end,verificado_en=null,actualizado_en=now() where a.perfil_id=p;
  -- Solo la ficha gestionada por este flujo pasa a revisión. No borra reservas ni datos históricos.
  update public.perfiles_especiales f set estado='Borrador',autorizado=false,actualizado_en=now() where f.id=p;
  insert into mimo_v12_privado.vet_clinicas(perfil_id,datos,activa,solicita,estado) values(p,clin,tc,pc,case when enviar and pc then 'pendiente' else 'borrador' end) on conflict on constraint vet_clinicas_perfil_id_key do update set datos=excluded.datos,activa=excluded.activa,solicita=excluded.solicita,estado=excluded.estado returning id into cid;
  insert into mimo_v12_privado.vet_esteticas(clinica_id,datos,activa,solicita,estado) values(cid,est,te,pe,case when enviar and pe then 'pendiente' else 'borrador' end) on conflict on constraint vet_esteticas_clinica_id_key do update set datos=excluded.datos,activa=excluded.activa,solicita=excluded.solicita,estado=excluded.estado;
  return mimo_v12_privado.vet_datos(p)||jsonb_build_object('correo',correo);
 elsif accion='revisar' then
  destino:=datos->>'entidad';decision:=datos->>'decision';nota:=btrim(coalesce(datos->>'nota',''));
  if destino not in ('profesional','clinica','estetica') or decision not in ('aprobado','rechazado','suspendido') or char_length(nota) not between 1 and 1200 then raise exception 'Decisión inválida o sin motivo'; end if;
  if v.titular is null or not exists(select 1 from mimo_v12_privado.responsables r where r.perfil_id=p and r.usuario_id=v.titular) or v.titular=u then raise exception 'No se puede revisar esta ficha'; end if;
  if destino='profesional' then
   if decision='aprobado' and (v.estado<>'pendiente' or coalesce((datos->>'matricula_comprobada')::boolean,false) is not true) then raise exception 'Requiere matrícula comprobada y ficha pendiente'; end if;
   prof:=v.profesional;
   update mimo_v12_privado.vet_alta a set estado=decision,verificado_en=case when decision='aprobado' then now() else null end,actualizado_en=now() where a.perfil_id=p;
   if decision='aprobado' then
    update public.perfiles_especiales f set nombre=prof->>'nombre',pais=prof->>'pais',provincia=prof->>'provincia',ciudad=prof->>'localidad',zona=coalesce(prof->>'cobertura',''),especies=prof->>'especies',matricula=prof->>'matricula',autoridad=(prof->>'jurisdiccion')||' · '||(prof->>'entidad'),especialidad=coalesce(prof->>'especialidades',''),descripcion=coalesce(prof->>'descripcion',''),estado=case when v.solicita then 'Publicado local' else 'Borrador' end,autorizado=v.solicita,actualizado_en=now() where f.id=p;
   else update public.perfiles_especiales f set estado='Borrador',autorizado=false,actualizado_en=now() where f.id=p; end if;
  elsif destino='clinica' then
   update mimo_v12_privado.vet_clinicas c set estado=decision where c.perfil_id=p and (decision<>'aprobado' or (c.estado='pendiente' and c.activa and c.solicita and mimo_v12_privado.vet_aprobado(p)));
   if not found then raise exception 'Clínica no pendiente o profesional no aprobado'; end if;
  else
   update mimo_v12_privado.vet_esteticas e set estado=decision from mimo_v12_privado.vet_clinicas c where c.perfil_id=p and e.clinica_id=c.id and (decision<>'aprobado' or (e.estado='pendiente' and e.activa and e.solicita and c.activa and mimo_v12_privado.vet_aprobado(p)));
   if not found then raise exception 'Estética no pendiente o profesional no aprobado'; end if;
  end if;
  insert into mimo_v12_privado.vet_auditoria(perfil_id,actor,accion,nota) values(p,u,destino||':'||decision,nota);
  return jsonb_build_object('ok',true);
 end if;
 raise exception 'Operación inválida';
end $$;
-- Evita publicación por el editor institucional anterior mientras no exista aprobación.
create or replace function mimo_v12_privado.vet_proteger_publicacion()
returns trigger language plpgsql security definer set search_path='' as $$
begin
 if new.estado='Publicado local' and exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=new.id) and not exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=new.id and a.solicita and mimo_v12_privado.vet_aprobado(new.id) and new.tipo='veterinario' and new.autorizado and a.profesional->>'matricula'=new.matricula and a.profesional->>'nombre'=new.nombre and ((a.profesional->>'jurisdiccion')||' · '||(a.profesional->>'entidad'))=new.autoridad and a.profesional->>'pais'=new.pais and a.profesional->>'provincia'=new.provincia and a.profesional->>'localidad'=new.ciudad and a.profesional->>'especies'=new.especies and coalesce(a.profesional->>'cobertura','')=new.zona and coalesce(a.profesional->>'especialidades','')=new.especialidad and coalesce(a.profesional->>'descripcion','')=new.descripcion) then raise exception 'La ficha veterinaria requiere revisión y consentimiento'; end if;
 return new;
end $$;
create trigger vet_proteger_publicacion before update on public.perfiles_especiales for each row execute function mimo_v12_privado.vet_proteger_publicacion();
-- Si se retira un responsable, retirar la ficha del directorio sin borrar sus datos.
create or replace function mimo_v12_privado.vet_retira_responsable()
returns trigger language plpgsql security definer set search_path='' as $
begin
 if exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=old.perfil_id and a.titular=old.usuario_id) then
  update mimo_v12_privado.vet_alta a set estado='suspendido',verificado_en=null,actualizado_en=now() where a.perfil_id=old.perfil_id;
  update public.perfiles_especiales f set estado='Borrador',autorizado=false where f.id=old.perfil_id and f.estado<>'Archivado';
  insert into mimo_v12_privado.vet_auditoria(perfil_id,actor,accion) select old.perfil_id,coalesce(auth.uid(),old.usuario_id),'retirar_responsable';
 end if;
 return old;
end $;
create trigger vet_retira_responsable after delete on mimo_v12_privado.responsables for each row execute function mimo_v12_privado.vet_retira_responsable();
revoke all on function mimo_v12_privado.vet_retira_responsable() from public,anon,authenticated;
create or replace function public.mimo_vet_v1(accion text,datos jsonb default '{}'::jsonb)
returns jsonb language sql set search_path='' as $$ select mimo_v12_privado.vet_operar(accion,datos) $$;
revoke all on function mimo_v12_privado.vet_confirmado(),mimo_v12_privado.vet_admin(),mimo_v12_privado.vet_titular(uuid),mimo_v12_privado.vet_aprobado(uuid),mimo_v12_privado.vet_campos(jsonb,text[]),mimo_v12_privado.vet_completo(jsonb,text[]),mimo_v12_privado.vet_datos(uuid),mimo_v12_privado.vet_operar(text,jsonb),mimo_v12_privado.vet_proteger_publicacion() from public,anon,authenticated;
revoke all on function public.mimo_vet_v1(text,jsonb) from public,anon;
grant execute on function mimo_v12_privado.vet_operar(text,jsonb),public.mimo_vet_v1(text,jsonb) to authenticated;
-- Conserva la API institucional y excluye el circuito veterinario de las operaciones antiguas.
CREATE OR REPLACE FUNCTION mimo_v12_privado.operar(accion text, datos jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
 u uuid := auth.uid();
 correo_actual text;
 admin boolean;
 perfil uuid;
 v_correo text;
 token text;
 inv mimo_v12_privado.invitaciones%rowtype;
 prop mimo_v12_privado.propuestas%rowtype;
 salida jsonb;
begin
 select lower(a.email) into correo_actual from auth.users a
 where a.id=u and a.email_confirmed_at is not null and a.deleted_at is null and a.is_anonymous is not true;
 if u is null or correo_actual is null then raise exception 'Necesitás una cuenta con correo confirmado.'; end if;
 select exists(select 1 from public.permisos p where p.usuario_id=u and p.rol in ('administrador','superadministrador')) into admin;
 if accion in ('crear','listar_admin','revocar','quitar','revisar','crear_ficha') and not admin then raise exception 'Acceso administrativo requerido.'; end if;
 if accion='crear_ficha' then
   insert into public.perfiles_especiales(tipo,nombre,pais,provincia,ciudad,organizacion)
   values(datos->>'tipo',trim(datos->>'nombre'),upper(trim(datos->>'pais')),trim(datos->>'provincia'),trim(datos->>'ciudad'),case when datos->>'tipo'='rescatista' then datos->>'organizacion' else '' end)
   returning id into perfil;
   insert into public.perfiles_especiales_privados(id,contacto,notas) values(perfil,'','');
   return jsonb_build_object('perfil_id',perfil);
 elsif accion='crear' then
   perfil := (datos->>'perfil_id')::uuid; v_correo := lower(trim(datos->>'correo')); token := datos->>'token';
   if v_correo is null or char_length(v_correo)>254 or v_correo !~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+ or token is null or token !~ '^[0-9a-f]{64} then raise exception 'Correo o invitación inválidos.'; end if;
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found then raise exception 'Ficha inexistente o archivada.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Usá el alta veterinaria'; end if;
   update mimo_v12_privado.invitaciones i set revocado_en=now() where i.perfil_id=perfil and i.correo=v_correo and i.usado_en is null and i.revocado_en is null;
   insert into mimo_v12_privado.invitaciones(perfil_id,correo,huella,creado_por) values(perfil,v_correo,sha256(convert_to(token,'UTF8')),u) returning * into inv;
   return jsonb_build_object('id',inv.id,'vence_en',inv.vence_en);
 elsif accion='aceptar' then
   token := datos->>'token';
   if token is null or token !~ '^[0-9a-f]{64} then raise exception 'Invitación inválida.'; end if;
   -- Bloqueo en el mismo orden que crear: primero ficha, luego invitación.
   select i.perfil_id into perfil from mimo_v12_privado.invitaciones i where i.huella=sha256(convert_to(token,'UTF8')) and i.finalidad='responsable';
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found then raise exception 'Invitación inválida, vencida o revocada.'; end if;
   update mimo_v12_privado.invitaciones i set usado_en=now(),usado_por=u
    where i.huella=sha256(convert_to(token,'UTF8')) and i.finalidad='responsable' and i.correo=correo_actual and i.usado_en is null and i.revocado_en is null and i.vence_en>now() returning * into inv;
   if not found then raise exception 'Invitación inválida, vencida, usada, revocada o destinada a otro correo.'; end if;
   insert into mimo_v12_privado.responsables(perfil_id,usuario_id) values(inv.perfil_id,u) on conflict do nothing;
   return jsonb_build_object('perfil_id',inv.perfil_id);
 elsif accion='mis_perfiles' then
   select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'nombre',p.nombre,'tipo',p.tipo,'estado',p.estado,'zona',p.zona,'especies',p.especies,'descripcion',p.descripcion) order by p.nombre),'[]'::jsonb) into salida
   from public.perfiles_especiales p join mimo_v12_privado.responsables r on r.perfil_id=p.id where r.usuario_id=u and p.estado<>'Archivado';
   return salida;
 elsif accion='proponer' then
   perfil := (datos->>'perfil_id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found or not exists(select 1 from mimo_v12_privado.responsables r where r.perfil_id=perfil and r.usuario_id=u) then raise exception 'No administrás esta ficha.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Editá la ficha desde el alta veterinaria'; end if;
   insert into mimo_v12_privado.propuestas(perfil_id,autor_id,zona,especies,descripcion) values(perfil,u,coalesce(datos->>'zona',''),coalesce(datos->>'especies',''),coalesce(datos->>'descripcion',''));
   return jsonb_build_object('ok',true);
 elsif accion='listar_admin' then
   return jsonb_build_object(
    'fichas',(select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'nombre',p.nombre,'tipo',p.tipo,'estado',p.estado) order by p.nombre),'[]'::jsonb) from public.perfiles_especiales p),
    'invitaciones',(select coalesce(jsonb_agg(jsonb_build_object('id',i.id,'perfil_id',i.perfil_id,'nombre',p.nombre,'correo',i.correo,'vence_en',i.vence_en,'estado',case when i.usado_en is not null then 'Usada' when i.revocado_en is not null then 'Revocada' when i.vence_en<=now() then 'Vencida' else 'Pendiente' end) order by i.creado_en desc),'[]'::jsonb) from mimo_v12_privado.invitaciones i join public.perfiles_especiales p on p.id=i.perfil_id where i.finalidad='responsable'),
    'responsables',(select coalesce(jsonb_agg(jsonb_build_object('perfil_id',r.perfil_id,'usuario_id',r.usuario_id,'nombre',p.nombre,'correo',a.email)),'[]'::jsonb) from mimo_v12_privado.responsables r join public.perfiles_especiales p on p.id=r.perfil_id join auth.users a on a.id=r.usuario_id),
    'propuestas',(select coalesce(jsonb_agg(jsonb_build_object('id',s.id,'nombre',p.nombre,'zona',s.zona,'especies',s.especies,'descripcion',s.descripcion,'estado',s.estado) order by s.creado_en desc),'[]'::jsonb) from mimo_v12_privado.propuestas s join public.perfiles_especiales p on p.id=s.perfil_id where s.estado='Pendiente'));
 elsif accion='revocar' then
   update mimo_v12_privado.invitaciones set revocado_en=now() where id=(datos->>'id')::uuid and finalidad='responsable' and usado_en is null and revocado_en is null;
   if not found then raise exception 'La invitación ya no está pendiente.'; end if;
 elsif accion='quitar' then
   perfil := (datos->>'perfil_id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil for update;
   delete from mimo_v12_privado.responsables r where r.perfil_id=perfil and r.usuario_id=(datos->>'usuario_id')::uuid;
   update mimo_v12_privado.invitaciones i set revocado_en=now() where i.perfil_id=perfil and i.usado_en is null and i.revocado_en is null and i.correo=(select lower(a.email) from auth.users a where a.id=(datos->>'usuario_id')::uuid);
   update mimo_v12_privado.propuestas s set estado='Rechazada',revisado_en=now() where s.perfil_id=perfil and s.autor_id=(datos->>'usuario_id')::uuid and s.estado='Pendiente';
 elsif accion='revisar' then
   select s.perfil_id into perfil from mimo_v12_privado.propuestas s where s.id=(datos->>'id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil for update;
   select * into prop from mimo_v12_privado.propuestas s where s.id=(datos->>'id')::uuid and s.estado='Pendiente' for update;
   if not found then raise exception 'Propuesta ya revisada o inexistente.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Revisá la ficha desde el alta veterinaria'; end if;
   if datos->>'decision'='Aprobada' then
     update public.perfiles_especiales p set zona=prop.zona,especies=prop.especies,descripcion=prop.descripcion,actualizado_en=now() where p.id=prop.perfil_id and p.estado<>'Archivado';
     if not found then raise exception 'La ficha está archivada.'; end if;
   elsif datos->>'decision' is distinct from 'Rechazada' then raise exception 'Decisión inválida.'; end if;
   update mimo_v12_privado.propuestas set estado=datos->>'decision',revisado_en=now() where id=prop.id;
 else raise exception 'Operación inválida.';
 end if;
 return jsonb_build_object('ok',true);
end; $function$;
commit;
) then raise exception 'Completá la clínica si solicitás publicarla'; end if;
   if pe and (not mimo_v12_privado.vet_completo(est,array['servicios','especies','tamanos','modalidad']) or not mimo_v12_privado.vet_completo(clin,array['nombre','direccion','pais','provincia','localidad'])) then raise exception 'Completá la estética y su establecimiento si solicitás publicarla'; end if;
  end if;
  if coalesce(clin->>'lat','')<>'' or coalesce(clin->>'lng','')<>'' then
   if coalesce(clin->>'lat','') !~ '^-?[0-9]+(\.[0-9]+)?$' or coalesce(clin->>'lng','') !~ '^-?[0-9]+(\.[0-9]+)?$' then raise exception 'Coordenadas inválidas'; end if;
   if abs((clin->>'lat')::numeric)>90 or abs((clin->>'lng')::numeric)>180 then raise exception 'Coordenadas inválidas'; end if;
  end if;
  insert into mimo_v12_privado.vet_personal(perfil_id,datos) values(p,personal) on conflict on constraint vet_personal_pkey do update set datos=excluded.datos;
  update mimo_v12_privado.vet_alta a set profesional=prof,solicita=pp,estado=case when enviar then 'pendiente' else 'borrador' end,verificado_en=null,actualizado_en=now() where a.perfil_id=p;
  -- Solo la ficha gestionada por este flujo pasa a revisión. No borra reservas ni datos históricos.
  update public.perfiles_especiales f set estado='Borrador',autorizado=false,actualizado_en=now() where f.id=p;
  insert into mimo_v12_privado.vet_clinicas(perfil_id,datos,activa,solicita,estado) values(p,clin,tc,pc,case when enviar and pc then 'pendiente' else 'borrador' end) on conflict on constraint vet_clinicas_perfil_id_key do update set datos=excluded.datos,activa=excluded.activa,solicita=excluded.solicita,estado=excluded.estado returning id into cid;
  insert into mimo_v12_privado.vet_esteticas(clinica_id,datos,activa,solicita,estado) values(cid,est,te,pe,case when enviar and pe then 'pendiente' else 'borrador' end) on conflict on constraint vet_esteticas_clinica_id_key do update set datos=excluded.datos,activa=excluded.activa,solicita=excluded.solicita,estado=excluded.estado;
  return mimo_v12_privado.vet_datos(p)||jsonb_build_object('correo',correo);
 elsif accion='revisar' then
  destino:=datos->>'entidad';decision:=datos->>'decision';nota:=btrim(coalesce(datos->>'nota',''));
  if destino not in ('profesional','clinica','estetica') or decision not in ('aprobado','rechazado','suspendido') or char_length(nota) not between 1 and 1200 then raise exception 'Decisión inválida o sin motivo'; end if;
  if v.titular is null or not exists(select 1 from mimo_v12_privado.responsables r where r.perfil_id=p and r.usuario_id=v.titular) or v.titular=u then raise exception 'No se puede revisar esta ficha'; end if;
  if destino='profesional' then
   if decision='aprobado' and (v.estado<>'pendiente' or coalesce((datos->>'matricula_comprobada')::boolean,false) is not true) then raise exception 'Requiere matrícula comprobada y ficha pendiente'; end if;
   prof:=v.profesional;
   update mimo_v12_privado.vet_alta a set estado=decision,verificado_en=case when decision='aprobado' then now() else null end,actualizado_en=now() where a.perfil_id=p;
   if decision='aprobado' then
    update public.perfiles_especiales f set nombre=prof->>'nombre',pais=prof->>'pais',provincia=prof->>'provincia',ciudad=prof->>'localidad',zona=coalesce(prof->>'cobertura',''),especies=prof->>'especies',matricula=prof->>'matricula',autoridad=(prof->>'jurisdiccion')||' · '||(prof->>'entidad'),especialidad=coalesce(prof->>'especialidades',''),descripcion=coalesce(prof->>'descripcion',''),estado=case when v.solicita then 'Publicado local' else 'Borrador' end,autorizado=v.solicita,actualizado_en=now() where f.id=p;
   else update public.perfiles_especiales f set estado='Borrador',autorizado=false,actualizado_en=now() where f.id=p; end if;
  elsif destino='clinica' then
   update mimo_v12_privado.vet_clinicas c set estado=decision where c.perfil_id=p and (decision<>'aprobado' or (c.estado='pendiente' and c.activa and c.solicita and mimo_v12_privado.vet_aprobado(p)));
   if not found then raise exception 'Clínica no pendiente o profesional no aprobado'; end if;
  else
   update mimo_v12_privado.vet_esteticas e set estado=decision from mimo_v12_privado.vet_clinicas c where c.perfil_id=p and e.clinica_id=c.id and (decision<>'aprobado' or (e.estado='pendiente' and e.activa and e.solicita and c.activa and mimo_v12_privado.vet_aprobado(p)));
   if not found then raise exception 'Estética no pendiente o profesional no aprobado'; end if;
  end if;
  insert into mimo_v12_privado.vet_auditoria(perfil_id,actor,accion,nota) values(p,u,destino||':'||decision,nota);
  return jsonb_build_object('ok',true);
 end if;
 raise exception 'Operación inválida';
end $$;
-- Evita publicación por el editor institucional anterior mientras no exista aprobación.
create or replace function mimo_v12_privado.vet_proteger_publicacion()
returns trigger language plpgsql security definer set search_path='' as $$
begin
 if new.estado='Publicado local' and exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=new.id) and not exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=new.id and a.solicita and mimo_v12_privado.vet_aprobado(new.id) and new.tipo='veterinario' and new.autorizado and a.profesional->>'matricula'=new.matricula and a.profesional->>'nombre'=new.nombre and ((a.profesional->>'jurisdiccion')||' · '||(a.profesional->>'entidad'))=new.autoridad and a.profesional->>'pais'=new.pais and a.profesional->>'provincia'=new.provincia and a.profesional->>'localidad'=new.ciudad and a.profesional->>'especies'=new.especies and coalesce(a.profesional->>'cobertura','')=new.zona and coalesce(a.profesional->>'especialidades','')=new.especialidad and coalesce(a.profesional->>'descripcion','')=new.descripcion) then raise exception 'La ficha veterinaria requiere revisión y consentimiento'; end if;
 return new;
end $$;
create trigger vet_proteger_publicacion before update on public.perfiles_especiales for each row execute function mimo_v12_privado.vet_proteger_publicacion();
-- Si se retira un responsable, retirar la ficha del directorio sin borrar sus datos.
create or replace function mimo_v12_privado.vet_retira_responsable()
returns trigger language plpgsql security definer set search_path='' as $
begin
 if exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=old.perfil_id and a.titular=old.usuario_id) then
  update mimo_v12_privado.vet_alta a set estado='suspendido',verificado_en=null,actualizado_en=now() where a.perfil_id=old.perfil_id;
  update public.perfiles_especiales f set estado='Borrador',autorizado=false where f.id=old.perfil_id and f.estado<>'Archivado';
  insert into mimo_v12_privado.vet_auditoria(perfil_id,actor,accion) select old.perfil_id,coalesce(auth.uid(),old.usuario_id),'retirar_responsable';
 end if;
 return old;
end $;
create trigger vet_retira_responsable after delete on mimo_v12_privado.responsables for each row execute function mimo_v12_privado.vet_retira_responsable();
revoke all on function mimo_v12_privado.vet_retira_responsable() from public,anon,authenticated;
create or replace function public.mimo_vet_v1(accion text,datos jsonb default '{}'::jsonb)
returns jsonb language sql set search_path='' as $$ select mimo_v12_privado.vet_operar(accion,datos) $$;
revoke all on function mimo_v12_privado.vet_confirmado(),mimo_v12_privado.vet_admin(),mimo_v12_privado.vet_titular(uuid),mimo_v12_privado.vet_aprobado(uuid),mimo_v12_privado.vet_campos(jsonb,text[]),mimo_v12_privado.vet_completo(jsonb,text[]),mimo_v12_privado.vet_datos(uuid),mimo_v12_privado.vet_operar(text,jsonb),mimo_v12_privado.vet_proteger_publicacion() from public,anon,authenticated;
revoke all on function public.mimo_vet_v1(text,jsonb) from public,anon;
grant execute on function mimo_v12_privado.vet_operar(text,jsonb),public.mimo_vet_v1(text,jsonb) to authenticated;
-- Conserva la API institucional y excluye el circuito veterinario de las operaciones antiguas.
CREATE OR REPLACE FUNCTION mimo_v12_privado.operar(accion text, datos jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
 u uuid := auth.uid();
 correo_actual text;
 admin boolean;
 perfil uuid;
 v_correo text;
 token text;
 inv mimo_v12_privado.invitaciones%rowtype;
 prop mimo_v12_privado.propuestas%rowtype;
 salida jsonb;
begin
 select lower(a.email) into correo_actual from auth.users a
 where a.id=u and a.email_confirmed_at is not null and a.deleted_at is null and a.is_anonymous is not true;
 if u is null or correo_actual is null then raise exception 'Necesitás una cuenta con correo confirmado.'; end if;
 select exists(select 1 from public.permisos p where p.usuario_id=u and p.rol in ('administrador','superadministrador')) into admin;
 if accion in ('crear','listar_admin','revocar','quitar','revisar','crear_ficha') and not admin then raise exception 'Acceso administrativo requerido.'; end if;
 if accion='crear_ficha' then
   insert into public.perfiles_especiales(tipo,nombre,pais,provincia,ciudad,organizacion)
   values(datos->>'tipo',trim(datos->>'nombre'),upper(trim(datos->>'pais')),trim(datos->>'provincia'),trim(datos->>'ciudad'),case when datos->>'tipo'='rescatista' then datos->>'organizacion' else '' end)
   returning id into perfil;
   insert into public.perfiles_especiales_privados(id,contacto,notas) values(perfil,'','');
   return jsonb_build_object('perfil_id',perfil);
 elsif accion='crear' then
   perfil := (datos->>'perfil_id')::uuid; v_correo := lower(trim(datos->>'correo')); token := datos->>'token';
   if v_correo is null or char_length(v_correo)>254 or v_correo !~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+ or token is null or token !~ '^[0-9a-f]{64} then raise exception 'Correo o invitación inválidos.'; end if;
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found then raise exception 'Ficha inexistente o archivada.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Usá el alta veterinaria'; end if;
   update mimo_v12_privado.invitaciones i set revocado_en=now() where i.perfil_id=perfil and i.correo=v_correo and i.usado_en is null and i.revocado_en is null;
   insert into mimo_v12_privado.invitaciones(perfil_id,correo,huella,creado_por) values(perfil,v_correo,sha256(convert_to(token,'UTF8')),u) returning * into inv;
   return jsonb_build_object('id',inv.id,'vence_en',inv.vence_en);
 elsif accion='aceptar' then
   token := datos->>'token';
   if token is null or token !~ '^[0-9a-f]{64} then raise exception 'Invitación inválida.'; end if;
   -- Bloqueo en el mismo orden que crear: primero ficha, luego invitación.
   select i.perfil_id into perfil from mimo_v12_privado.invitaciones i where i.huella=sha256(convert_to(token,'UTF8')) and i.finalidad='responsable';
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found then raise exception 'Invitación inválida, vencida o revocada.'; end if;
   update mimo_v12_privado.invitaciones i set usado_en=now(),usado_por=u
    where i.huella=sha256(convert_to(token,'UTF8')) and i.finalidad='responsable' and i.correo=correo_actual and i.usado_en is null and i.revocado_en is null and i.vence_en>now() returning * into inv;
   if not found then raise exception 'Invitación inválida, vencida, usada, revocada o destinada a otro correo.'; end if;
   insert into mimo_v12_privado.responsables(perfil_id,usuario_id) values(inv.perfil_id,u) on conflict do nothing;
   return jsonb_build_object('perfil_id',inv.perfil_id);
 elsif accion='mis_perfiles' then
   select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'nombre',p.nombre,'tipo',p.tipo,'estado',p.estado,'zona',p.zona,'especies',p.especies,'descripcion',p.descripcion) order by p.nombre),'[]'::jsonb) into salida
   from public.perfiles_especiales p join mimo_v12_privado.responsables r on r.perfil_id=p.id where r.usuario_id=u and p.estado<>'Archivado';
   return salida;
 elsif accion='proponer' then
   perfil := (datos->>'perfil_id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found or not exists(select 1 from mimo_v12_privado.responsables r where r.perfil_id=perfil and r.usuario_id=u) then raise exception 'No administrás esta ficha.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Editá la ficha desde el alta veterinaria'; end if;
   insert into mimo_v12_privado.propuestas(perfil_id,autor_id,zona,especies,descripcion) values(perfil,u,coalesce(datos->>'zona',''),coalesce(datos->>'especies',''),coalesce(datos->>'descripcion',''));
   return jsonb_build_object('ok',true);
 elsif accion='listar_admin' then
   return jsonb_build_object(
    'fichas',(select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'nombre',p.nombre,'tipo',p.tipo,'estado',p.estado) order by p.nombre),'[]'::jsonb) from public.perfiles_especiales p),
    'invitaciones',(select coalesce(jsonb_agg(jsonb_build_object('id',i.id,'perfil_id',i.perfil_id,'nombre',p.nombre,'correo',i.correo,'vence_en',i.vence_en,'estado',case when i.usado_en is not null then 'Usada' when i.revocado_en is not null then 'Revocada' when i.vence_en<=now() then 'Vencida' else 'Pendiente' end) order by i.creado_en desc),'[]'::jsonb) from mimo_v12_privado.invitaciones i join public.perfiles_especiales p on p.id=i.perfil_id where i.finalidad='responsable'),
    'responsables',(select coalesce(jsonb_agg(jsonb_build_object('perfil_id',r.perfil_id,'usuario_id',r.usuario_id,'nombre',p.nombre,'correo',a.email)),'[]'::jsonb) from mimo_v12_privado.responsables r join public.perfiles_especiales p on p.id=r.perfil_id join auth.users a on a.id=r.usuario_id),
    'propuestas',(select coalesce(jsonb_agg(jsonb_build_object('id',s.id,'nombre',p.nombre,'zona',s.zona,'especies',s.especies,'descripcion',s.descripcion,'estado',s.estado) order by s.creado_en desc),'[]'::jsonb) from mimo_v12_privado.propuestas s join public.perfiles_especiales p on p.id=s.perfil_id where s.estado='Pendiente'));
 elsif accion='revocar' then
   update mimo_v12_privado.invitaciones set revocado_en=now() where id=(datos->>'id')::uuid and finalidad='responsable' and usado_en is null and revocado_en is null;
   if not found then raise exception 'La invitación ya no está pendiente.'; end if;
 elsif accion='quitar' then
   perfil := (datos->>'perfil_id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil for update;
   delete from mimo_v12_privado.responsables r where r.perfil_id=perfil and r.usuario_id=(datos->>'usuario_id')::uuid;
   update mimo_v12_privado.invitaciones i set revocado_en=now() where i.perfil_id=perfil and i.usado_en is null and i.revocado_en is null and i.correo=(select lower(a.email) from auth.users a where a.id=(datos->>'usuario_id')::uuid);
   update mimo_v12_privado.propuestas s set estado='Rechazada',revisado_en=now() where s.perfil_id=perfil and s.autor_id=(datos->>'usuario_id')::uuid and s.estado='Pendiente';
 elsif accion='revisar' then
   select s.perfil_id into perfil from mimo_v12_privado.propuestas s where s.id=(datos->>'id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil for update;
   select * into prop from mimo_v12_privado.propuestas s where s.id=(datos->>'id')::uuid and s.estado='Pendiente' for update;
   if not found then raise exception 'Propuesta ya revisada o inexistente.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Revisá la ficha desde el alta veterinaria'; end if;
   if datos->>'decision'='Aprobada' then
     update public.perfiles_especiales p set zona=prop.zona,especies=prop.especies,descripcion=prop.descripcion,actualizado_en=now() where p.id=prop.perfil_id and p.estado<>'Archivado';
     if not found then raise exception 'La ficha está archivada.'; end if;
   elsif datos->>'decision' is distinct from 'Rechazada' then raise exception 'Decisión inválida.'; end if;
   update mimo_v12_privado.propuestas set estado=datos->>'decision',revisado_en=now() where id=prop.id;
 else raise exception 'Operación inválida.';
 end if;
 return jsonb_build_object('ok',true);
end; $function$;
commit;
 or prof->>'pais' !~ '^[A-Z]{2} or char_length(prof->>'nombre')>100 or char_length(prof->>'matricula')>80 or char_length((prof->>'jurisdiccion')||' · '||(prof->>'entidad'))>180 or char_length(prof->>'provincia')>100 or char_length(prof->>'localidad')>100 or char_length(coalesce(prof->>'cobertura',''))>300 or char_length(prof->>'especies')>300 or char_length(coalesce(prof->>'especialidades',''))>300 then raise exception 'Revisá la extensión de los campos profesionales'; end if;
   if pc and not mimo_v12_privado.vet_completo(clin,array['nombre','direccion','pais','provincia','localidad','servicios']) then raise exception 'Completá la clínica si solicitás publicarla'; end if;
   if pe and (not mimo_v12_privado.vet_completo(est,array['servicios','especies','tamanos','modalidad']) or not mimo_v12_privado.vet_completo(clin,array['nombre','direccion','pais','provincia','localidad'])) then raise exception 'Completá la estética y su establecimiento si solicitás publicarla'; end if;
  end if;
  if coalesce(clin->>'lat','')<>'' or coalesce(clin->>'lng','')<>'' then
   if coalesce(clin->>'lat','') !~ '^-?[0-9]+(\.[0-9]+)?$' or coalesce(clin->>'lng','') !~ '^-?[0-9]+(\.[0-9]+)?$' then raise exception 'Coordenadas inválidas'; end if;
   if abs((clin->>'lat')::numeric)>90 or abs((clin->>'lng')::numeric)>180 then raise exception 'Coordenadas inválidas'; end if;
  end if;
  insert into mimo_v12_privado.vet_personal(perfil_id,datos) values(p,personal) on conflict on constraint vet_personal_pkey do update set datos=excluded.datos;
  update mimo_v12_privado.vet_alta a set profesional=prof,solicita=pp,estado=case when enviar then 'pendiente' else 'borrador' end,verificado_en=null,actualizado_en=now() where a.perfil_id=p;
  -- Solo la ficha gestionada por este flujo pasa a revisión. No borra reservas ni datos históricos.
  update public.perfiles_especiales f set estado='Borrador',autorizado=false,actualizado_en=now() where f.id=p;
  insert into mimo_v12_privado.vet_clinicas(perfil_id,datos,activa,solicita,estado) values(p,clin,tc,pc,case when enviar and pc then 'pendiente' else 'borrador' end) on conflict on constraint vet_clinicas_perfil_id_key do update set datos=excluded.datos,activa=excluded.activa,solicita=excluded.solicita,estado=excluded.estado returning id into cid;
  insert into mimo_v12_privado.vet_esteticas(clinica_id,datos,activa,solicita,estado) values(cid,est,te,pe,case when enviar and pe then 'pendiente' else 'borrador' end) on conflict on constraint vet_esteticas_clinica_id_key do update set datos=excluded.datos,activa=excluded.activa,solicita=excluded.solicita,estado=excluded.estado;
  return mimo_v12_privado.vet_datos(p)||jsonb_build_object('correo',correo);
 elsif accion='revisar' then
  destino:=datos->>'entidad';decision:=datos->>'decision';nota:=btrim(coalesce(datos->>'nota',''));
  if destino not in ('profesional','clinica','estetica') or decision not in ('aprobado','rechazado','suspendido') or char_length(nota) not between 1 and 1200 then raise exception 'Decisión inválida o sin motivo'; end if;
  if v.titular is null or not exists(select 1 from mimo_v12_privado.responsables r where r.perfil_id=p and r.usuario_id=v.titular) or v.titular=u then raise exception 'No se puede revisar esta ficha'; end if;
  if destino='profesional' then
   if decision='aprobado' and (v.estado<>'pendiente' or coalesce((datos->>'matricula_comprobada')::boolean,false) is not true) then raise exception 'Requiere matrícula comprobada y ficha pendiente'; end if;
   prof:=v.profesional;
   update mimo_v12_privado.vet_alta a set estado=decision,verificado_en=case when decision='aprobado' then now() else null end,actualizado_en=now() where a.perfil_id=p;
   if decision='aprobado' then
    update public.perfiles_especiales f set nombre=prof->>'nombre',pais=prof->>'pais',provincia=prof->>'provincia',ciudad=prof->>'localidad',zona=coalesce(prof->>'cobertura',''),especies=prof->>'especies',matricula=prof->>'matricula',autoridad=(prof->>'jurisdiccion')||' · '||(prof->>'entidad'),especialidad=coalesce(prof->>'especialidades',''),descripcion=coalesce(prof->>'descripcion',''),estado=case when v.solicita then 'Publicado local' else 'Borrador' end,autorizado=v.solicita,actualizado_en=now() where f.id=p;
   else update public.perfiles_especiales f set estado='Borrador',autorizado=false,actualizado_en=now() where f.id=p; end if;
  elsif destino='clinica' then
   update mimo_v12_privado.vet_clinicas c set estado=decision where c.perfil_id=p and (decision<>'aprobado' or (c.estado='pendiente' and c.activa and c.solicita and mimo_v12_privado.vet_aprobado(p)));
   if not found then raise exception 'Clínica no pendiente o profesional no aprobado'; end if;
  else
   update mimo_v12_privado.vet_esteticas e set estado=decision from mimo_v12_privado.vet_clinicas c where c.perfil_id=p and e.clinica_id=c.id and (decision<>'aprobado' or (e.estado='pendiente' and e.activa and e.solicita and c.activa and mimo_v12_privado.vet_aprobado(p)));
   if not found then raise exception 'Estética no pendiente o profesional no aprobado'; end if;
  end if;
  insert into mimo_v12_privado.vet_auditoria(perfil_id,actor,accion,nota) values(p,u,destino||':'||decision,nota);
  return jsonb_build_object('ok',true);
 end if;
 raise exception 'Operación inválida';
end $$;
-- Evita publicación por el editor institucional anterior mientras no exista aprobación.
create or replace function mimo_v12_privado.vet_proteger_publicacion()
returns trigger language plpgsql security definer set search_path='' as $$
begin
 if new.estado='Publicado local' and exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=new.id) and not exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=new.id and a.solicita and mimo_v12_privado.vet_aprobado(new.id) and new.tipo='veterinario' and new.autorizado and a.profesional->>'matricula'=new.matricula and a.profesional->>'nombre'=new.nombre and ((a.profesional->>'jurisdiccion')||' · '||(a.profesional->>'entidad'))=new.autoridad and a.profesional->>'pais'=new.pais and a.profesional->>'provincia'=new.provincia and a.profesional->>'localidad'=new.ciudad and a.profesional->>'especies'=new.especies and coalesce(a.profesional->>'cobertura','')=new.zona and coalesce(a.profesional->>'especialidades','')=new.especialidad and coalesce(a.profesional->>'descripcion','')=new.descripcion) then raise exception 'La ficha veterinaria requiere revisión y consentimiento'; end if;
 return new;
end $$;
create trigger vet_proteger_publicacion before update on public.perfiles_especiales for each row execute function mimo_v12_privado.vet_proteger_publicacion();
-- Si se retira un responsable, retirar la ficha del directorio sin borrar sus datos.
create or replace function mimo_v12_privado.vet_retira_responsable()
returns trigger language plpgsql security definer set search_path='' as $
begin
 if exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=old.perfil_id and a.titular=old.usuario_id) then
  update mimo_v12_privado.vet_alta a set estado='suspendido',verificado_en=null,actualizado_en=now() where a.perfil_id=old.perfil_id;
  update public.perfiles_especiales f set estado='Borrador',autorizado=false where f.id=old.perfil_id and f.estado<>'Archivado';
  insert into mimo_v12_privado.vet_auditoria(perfil_id,actor,accion) select old.perfil_id,coalesce(auth.uid(),old.usuario_id),'retirar_responsable';
 end if;
 return old;
end $;
create trigger vet_retira_responsable after delete on mimo_v12_privado.responsables for each row execute function mimo_v12_privado.vet_retira_responsable();
revoke all on function mimo_v12_privado.vet_retira_responsable() from public,anon,authenticated;
create or replace function public.mimo_vet_v1(accion text,datos jsonb default '{}'::jsonb)
returns jsonb language sql set search_path='' as $$ select mimo_v12_privado.vet_operar(accion,datos) $$;
revoke all on function mimo_v12_privado.vet_confirmado(),mimo_v12_privado.vet_admin(),mimo_v12_privado.vet_titular(uuid),mimo_v12_privado.vet_aprobado(uuid),mimo_v12_privado.vet_campos(jsonb,text[]),mimo_v12_privado.vet_completo(jsonb,text[]),mimo_v12_privado.vet_datos(uuid),mimo_v12_privado.vet_operar(text,jsonb),mimo_v12_privado.vet_proteger_publicacion() from public,anon,authenticated;
revoke all on function public.mimo_vet_v1(text,jsonb) from public,anon;
grant execute on function mimo_v12_privado.vet_operar(text,jsonb),public.mimo_vet_v1(text,jsonb) to authenticated;
-- Conserva la API institucional y excluye el circuito veterinario de las operaciones antiguas.
CREATE OR REPLACE FUNCTION mimo_v12_privado.operar(accion text, datos jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
 u uuid := auth.uid();
 correo_actual text;
 admin boolean;
 perfil uuid;
 v_correo text;
 token text;
 inv mimo_v12_privado.invitaciones%rowtype;
 prop mimo_v12_privado.propuestas%rowtype;
 salida jsonb;
begin
 select lower(a.email) into correo_actual from auth.users a
 where a.id=u and a.email_confirmed_at is not null and a.deleted_at is null and a.is_anonymous is not true;
 if u is null or correo_actual is null then raise exception 'Necesitás una cuenta con correo confirmado.'; end if;
 select exists(select 1 from public.permisos p where p.usuario_id=u and p.rol in ('administrador','superadministrador')) into admin;
 if accion in ('crear','listar_admin','revocar','quitar','revisar','crear_ficha') and not admin then raise exception 'Acceso administrativo requerido.'; end if;
 if accion='crear_ficha' then
   insert into public.perfiles_especiales(tipo,nombre,pais,provincia,ciudad,organizacion)
   values(datos->>'tipo',trim(datos->>'nombre'),upper(trim(datos->>'pais')),trim(datos->>'provincia'),trim(datos->>'ciudad'),case when datos->>'tipo'='rescatista' then datos->>'organizacion' else '' end)
   returning id into perfil;
   insert into public.perfiles_especiales_privados(id,contacto,notas) values(perfil,'','');
   return jsonb_build_object('perfil_id',perfil);
 elsif accion='crear' then
   perfil := (datos->>'perfil_id')::uuid; v_correo := lower(trim(datos->>'correo')); token := datos->>'token';
   if v_correo is null or char_length(v_correo)>254 or v_correo !~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+ or token is null or token !~ '^[0-9a-f]{64} then raise exception 'Correo o invitación inválidos.'; end if;
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found then raise exception 'Ficha inexistente o archivada.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Usá el alta veterinaria'; end if;
   update mimo_v12_privado.invitaciones i set revocado_en=now() where i.perfil_id=perfil and i.correo=v_correo and i.usado_en is null and i.revocado_en is null;
   insert into mimo_v12_privado.invitaciones(perfil_id,correo,huella,creado_por) values(perfil,v_correo,sha256(convert_to(token,'UTF8')),u) returning * into inv;
   return jsonb_build_object('id',inv.id,'vence_en',inv.vence_en);
 elsif accion='aceptar' then
   token := datos->>'token';
   if token is null or token !~ '^[0-9a-f]{64} then raise exception 'Invitación inválida.'; end if;
   -- Bloqueo en el mismo orden que crear: primero ficha, luego invitación.
   select i.perfil_id into perfil from mimo_v12_privado.invitaciones i where i.huella=sha256(convert_to(token,'UTF8')) and i.finalidad='responsable';
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found then raise exception 'Invitación inválida, vencida o revocada.'; end if;
   update mimo_v12_privado.invitaciones i set usado_en=now(),usado_por=u
    where i.huella=sha256(convert_to(token,'UTF8')) and i.finalidad='responsable' and i.correo=correo_actual and i.usado_en is null and i.revocado_en is null and i.vence_en>now() returning * into inv;
   if not found then raise exception 'Invitación inválida, vencida, usada, revocada o destinada a otro correo.'; end if;
   insert into mimo_v12_privado.responsables(perfil_id,usuario_id) values(inv.perfil_id,u) on conflict do nothing;
   return jsonb_build_object('perfil_id',inv.perfil_id);
 elsif accion='mis_perfiles' then
   select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'nombre',p.nombre,'tipo',p.tipo,'estado',p.estado,'zona',p.zona,'especies',p.especies,'descripcion',p.descripcion) order by p.nombre),'[]'::jsonb) into salida
   from public.perfiles_especiales p join mimo_v12_privado.responsables r on r.perfil_id=p.id where r.usuario_id=u and p.estado<>'Archivado';
   return salida;
 elsif accion='proponer' then
   perfil := (datos->>'perfil_id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found or not exists(select 1 from mimo_v12_privado.responsables r where r.perfil_id=perfil and r.usuario_id=u) then raise exception 'No administrás esta ficha.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Editá la ficha desde el alta veterinaria'; end if;
   insert into mimo_v12_privado.propuestas(perfil_id,autor_id,zona,especies,descripcion) values(perfil,u,coalesce(datos->>'zona',''),coalesce(datos->>'especies',''),coalesce(datos->>'descripcion',''));
   return jsonb_build_object('ok',true);
 elsif accion='listar_admin' then
   return jsonb_build_object(
    'fichas',(select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'nombre',p.nombre,'tipo',p.tipo,'estado',p.estado) order by p.nombre),'[]'::jsonb) from public.perfiles_especiales p),
    'invitaciones',(select coalesce(jsonb_agg(jsonb_build_object('id',i.id,'perfil_id',i.perfil_id,'nombre',p.nombre,'correo',i.correo,'vence_en',i.vence_en,'estado',case when i.usado_en is not null then 'Usada' when i.revocado_en is not null then 'Revocada' when i.vence_en<=now() then 'Vencida' else 'Pendiente' end) order by i.creado_en desc),'[]'::jsonb) from mimo_v12_privado.invitaciones i join public.perfiles_especiales p on p.id=i.perfil_id where i.finalidad='responsable'),
    'responsables',(select coalesce(jsonb_agg(jsonb_build_object('perfil_id',r.perfil_id,'usuario_id',r.usuario_id,'nombre',p.nombre,'correo',a.email)),'[]'::jsonb) from mimo_v12_privado.responsables r join public.perfiles_especiales p on p.id=r.perfil_id join auth.users a on a.id=r.usuario_id),
    'propuestas',(select coalesce(jsonb_agg(jsonb_build_object('id',s.id,'nombre',p.nombre,'zona',s.zona,'especies',s.especies,'descripcion',s.descripcion,'estado',s.estado) order by s.creado_en desc),'[]'::jsonb) from mimo_v12_privado.propuestas s join public.perfiles_especiales p on p.id=s.perfil_id where s.estado='Pendiente'));
 elsif accion='revocar' then
   update mimo_v12_privado.invitaciones set revocado_en=now() where id=(datos->>'id')::uuid and finalidad='responsable' and usado_en is null and revocado_en is null;
   if not found then raise exception 'La invitación ya no está pendiente.'; end if;
 elsif accion='quitar' then
   perfil := (datos->>'perfil_id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil for update;
   delete from mimo_v12_privado.responsables r where r.perfil_id=perfil and r.usuario_id=(datos->>'usuario_id')::uuid;
   update mimo_v12_privado.invitaciones i set revocado_en=now() where i.perfil_id=perfil and i.usado_en is null and i.revocado_en is null and i.correo=(select lower(a.email) from auth.users a where a.id=(datos->>'usuario_id')::uuid);
   update mimo_v12_privado.propuestas s set estado='Rechazada',revisado_en=now() where s.perfil_id=perfil and s.autor_id=(datos->>'usuario_id')::uuid and s.estado='Pendiente';
 elsif accion='revisar' then
   select s.perfil_id into perfil from mimo_v12_privado.propuestas s where s.id=(datos->>'id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil for update;
   select * into prop from mimo_v12_privado.propuestas s where s.id=(datos->>'id')::uuid and s.estado='Pendiente' for update;
   if not found then raise exception 'Propuesta ya revisada o inexistente.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Revisá la ficha desde el alta veterinaria'; end if;
   if datos->>'decision'='Aprobada' then
     update public.perfiles_especiales p set zona=prop.zona,especies=prop.especies,descripcion=prop.descripcion,actualizado_en=now() where p.id=prop.perfil_id and p.estado<>'Archivado';
     if not found then raise exception 'La ficha está archivada.'; end if;
   elsif datos->>'decision' is distinct from 'Rechazada' then raise exception 'Decisión inválida.'; end if;
   update mimo_v12_privado.propuestas set estado=datos->>'decision',revisado_en=now() where id=prop.id;
 else raise exception 'Operación inválida.';
 end if;
 return jsonb_build_object('ok',true);
end; $function$;
commit;
 or char_length(prof->>'nombre')>100 or char_length(prof->>'matricula')>80 or char_length((prof->>'jurisdiccion')||' · '||(prof->>'entidad'))>180 or char_length(prof->>'provincia')>100 or char_length(prof->>'localidad')>100 or char_length(coalesce(prof->>'cobertura',''))>300 or char_length(prof->>'especies')>300 or char_length(coalesce(prof->>'especialidades',''))>300 then raise exception 'Revisá la extensión de los campos profesionales'; end if;
   if pc and not mimo_v12_privado.vet_completo(clin,array['nombre','direccion','pais','provincia','localidad','servicios']) then raise exception 'Completá la clínica si solicitás publicarla'; end if;
   if pe and (not mimo_v12_privado.vet_completo(est,array['servicios','especies','tamanos','modalidad']) or not mimo_v12_privado.vet_completo(clin,array['nombre','direccion','pais','provincia','localidad'])) then raise exception 'Completá la estética y su establecimiento si solicitás publicarla'; end if;
  end if;
  if coalesce(clin->>'lat','')<>'' or coalesce(clin->>'lng','')<>'' then
   if coalesce(clin->>'lat','') !~ '^-?[0-9]+(\.[0-9]+)?$' or coalesce(clin->>'lng','') !~ '^-?[0-9]+(\.[0-9]+)?$' then raise exception 'Coordenadas inválidas'; end if;
   if abs((clin->>'lat')::numeric)>90 or abs((clin->>'lng')::numeric)>180 then raise exception 'Coordenadas inválidas'; end if;
  end if;
  insert into mimo_v12_privado.vet_personal(perfil_id,datos) values(p,personal) on conflict on constraint vet_personal_pkey do update set datos=excluded.datos;
  update mimo_v12_privado.vet_alta a set profesional=prof,solicita=pp,estado=case when enviar then 'pendiente' else 'borrador' end,verificado_en=null,actualizado_en=now() where a.perfil_id=p;
  -- Solo la ficha gestionada por este flujo pasa a revisión. No borra reservas ni datos históricos.
  update public.perfiles_especiales f set estado='Borrador',autorizado=false,actualizado_en=now() where f.id=p;
  insert into mimo_v12_privado.vet_clinicas(perfil_id,datos,activa,solicita,estado) values(p,clin,tc,pc,case when enviar and pc then 'pendiente' else 'borrador' end) on conflict on constraint vet_clinicas_perfil_id_key do update set datos=excluded.datos,activa=excluded.activa,solicita=excluded.solicita,estado=excluded.estado returning id into cid;
  insert into mimo_v12_privado.vet_esteticas(clinica_id,datos,activa,solicita,estado) values(cid,est,te,pe,case when enviar and pe then 'pendiente' else 'borrador' end) on conflict on constraint vet_esteticas_clinica_id_key do update set datos=excluded.datos,activa=excluded.activa,solicita=excluded.solicita,estado=excluded.estado;
  return mimo_v12_privado.vet_datos(p)||jsonb_build_object('correo',correo);
 elsif accion='revisar' then
  destino:=datos->>'entidad';decision:=datos->>'decision';nota:=btrim(coalesce(datos->>'nota',''));
  if destino not in ('profesional','clinica','estetica') or decision not in ('aprobado','rechazado','suspendido') or char_length(nota) not between 1 and 1200 then raise exception 'Decisión inválida o sin motivo'; end if;
  if v.titular is null or not exists(select 1 from mimo_v12_privado.responsables r where r.perfil_id=p and r.usuario_id=v.titular) or v.titular=u then raise exception 'No se puede revisar esta ficha'; end if;
  if destino='profesional' then
   if decision='aprobado' and (v.estado<>'pendiente' or coalesce((datos->>'matricula_comprobada')::boolean,false) is not true) then raise exception 'Requiere matrícula comprobada y ficha pendiente'; end if;
   prof:=v.profesional;
   update mimo_v12_privado.vet_alta a set estado=decision,verificado_en=case when decision='aprobado' then now() else null end,actualizado_en=now() where a.perfil_id=p;
   if decision='aprobado' then
    update public.perfiles_especiales f set nombre=prof->>'nombre',pais=prof->>'pais',provincia=prof->>'provincia',ciudad=prof->>'localidad',zona=coalesce(prof->>'cobertura',''),especies=prof->>'especies',matricula=prof->>'matricula',autoridad=(prof->>'jurisdiccion')||' · '||(prof->>'entidad'),especialidad=coalesce(prof->>'especialidades',''),descripcion=coalesce(prof->>'descripcion',''),estado=case when v.solicita then 'Publicado local' else 'Borrador' end,autorizado=v.solicita,actualizado_en=now() where f.id=p;
   else update public.perfiles_especiales f set estado='Borrador',autorizado=false,actualizado_en=now() where f.id=p; end if;
  elsif destino='clinica' then
   update mimo_v12_privado.vet_clinicas c set estado=decision where c.perfil_id=p and (decision<>'aprobado' or (c.estado='pendiente' and c.activa and c.solicita and mimo_v12_privado.vet_aprobado(p)));
   if not found then raise exception 'Clínica no pendiente o profesional no aprobado'; end if;
  else
   update mimo_v12_privado.vet_esteticas e set estado=decision from mimo_v12_privado.vet_clinicas c where c.perfil_id=p and e.clinica_id=c.id and (decision<>'aprobado' or (e.estado='pendiente' and e.activa and e.solicita and c.activa and mimo_v12_privado.vet_aprobado(p)));
   if not found then raise exception 'Estética no pendiente o profesional no aprobado'; end if;
  end if;
  insert into mimo_v12_privado.vet_auditoria(perfil_id,actor,accion,nota) values(p,u,destino||':'||decision,nota);
  return jsonb_build_object('ok',true);
 end if;
 raise exception 'Operación inválida';
end $$;
-- Evita publicación por el editor institucional anterior mientras no exista aprobación.
create or replace function mimo_v12_privado.vet_proteger_publicacion()
returns trigger language plpgsql security definer set search_path='' as $$
begin
 if new.estado='Publicado local' and exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=new.id) and not exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=new.id and a.solicita and mimo_v12_privado.vet_aprobado(new.id) and new.tipo='veterinario' and new.autorizado and a.profesional->>'matricula'=new.matricula and a.profesional->>'nombre'=new.nombre and ((a.profesional->>'jurisdiccion')||' · '||(a.profesional->>'entidad'))=new.autoridad and a.profesional->>'pais'=new.pais and a.profesional->>'provincia'=new.provincia and a.profesional->>'localidad'=new.ciudad and a.profesional->>'especies'=new.especies and coalesce(a.profesional->>'cobertura','')=new.zona and coalesce(a.profesional->>'especialidades','')=new.especialidad and coalesce(a.profesional->>'descripcion','')=new.descripcion) then raise exception 'La ficha veterinaria requiere revisión y consentimiento'; end if;
 return new;
end $$;
create trigger vet_proteger_publicacion before update on public.perfiles_especiales for each row execute function mimo_v12_privado.vet_proteger_publicacion();
-- Si se retira un responsable, retirar la ficha del directorio sin borrar sus datos.
create or replace function mimo_v12_privado.vet_retira_responsable()
returns trigger language plpgsql security definer set search_path='' as $
begin
 if exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=old.perfil_id and a.titular=old.usuario_id) then
  update mimo_v12_privado.vet_alta a set estado='suspendido',verificado_en=null,actualizado_en=now() where a.perfil_id=old.perfil_id;
  update public.perfiles_especiales f set estado='Borrador',autorizado=false where f.id=old.perfil_id and f.estado<>'Archivado';
  insert into mimo_v12_privado.vet_auditoria(perfil_id,actor,accion) select old.perfil_id,coalesce(auth.uid(),old.usuario_id),'retirar_responsable';
 end if;
 return old;
end $;
create trigger vet_retira_responsable after delete on mimo_v12_privado.responsables for each row execute function mimo_v12_privado.vet_retira_responsable();
revoke all on function mimo_v12_privado.vet_retira_responsable() from public,anon,authenticated;
create or replace function public.mimo_vet_v1(accion text,datos jsonb default '{}'::jsonb)
returns jsonb language sql set search_path='' as $$ select mimo_v12_privado.vet_operar(accion,datos) $$;
revoke all on function mimo_v12_privado.vet_confirmado(),mimo_v12_privado.vet_admin(),mimo_v12_privado.vet_titular(uuid),mimo_v12_privado.vet_aprobado(uuid),mimo_v12_privado.vet_campos(jsonb,text[]),mimo_v12_privado.vet_completo(jsonb,text[]),mimo_v12_privado.vet_datos(uuid),mimo_v12_privado.vet_operar(text,jsonb),mimo_v12_privado.vet_proteger_publicacion() from public,anon,authenticated;
revoke all on function public.mimo_vet_v1(text,jsonb) from public,anon;
grant execute on function mimo_v12_privado.vet_operar(text,jsonb),public.mimo_vet_v1(text,jsonb) to authenticated;
-- Conserva la API institucional y excluye el circuito veterinario de las operaciones antiguas.
CREATE OR REPLACE FUNCTION mimo_v12_privado.operar(accion text, datos jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
 u uuid := auth.uid();
 correo_actual text;
 admin boolean;
 perfil uuid;
 v_correo text;
 token text;
 inv mimo_v12_privado.invitaciones%rowtype;
 prop mimo_v12_privado.propuestas%rowtype;
 salida jsonb;
begin
 select lower(a.email) into correo_actual from auth.users a
 where a.id=u and a.email_confirmed_at is not null and a.deleted_at is null and a.is_anonymous is not true;
 if u is null or correo_actual is null then raise exception 'Necesitás una cuenta con correo confirmado.'; end if;
 select exists(select 1 from public.permisos p where p.usuario_id=u and p.rol in ('administrador','superadministrador')) into admin;
 if accion in ('crear','listar_admin','revocar','quitar','revisar','crear_ficha') and not admin then raise exception 'Acceso administrativo requerido.'; end if;
 if accion='crear_ficha' then
   insert into public.perfiles_especiales(tipo,nombre,pais,provincia,ciudad,organizacion)
   values(datos->>'tipo',trim(datos->>'nombre'),upper(trim(datos->>'pais')),trim(datos->>'provincia'),trim(datos->>'ciudad'),case when datos->>'tipo'='rescatista' then datos->>'organizacion' else '' end)
   returning id into perfil;
   insert into public.perfiles_especiales_privados(id,contacto,notas) values(perfil,'','');
   return jsonb_build_object('perfil_id',perfil);
 elsif accion='crear' then
   perfil := (datos->>'perfil_id')::uuid; v_correo := lower(trim(datos->>'correo')); token := datos->>'token';
   if v_correo is null or char_length(v_correo)>254 or v_correo !~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+ or token is null or token !~ '^[0-9a-f]{64} then raise exception 'Correo o invitación inválidos.'; end if;
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found then raise exception 'Ficha inexistente o archivada.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Usá el alta veterinaria'; end if;
   update mimo_v12_privado.invitaciones i set revocado_en=now() where i.perfil_id=perfil and i.correo=v_correo and i.usado_en is null and i.revocado_en is null;
   insert into mimo_v12_privado.invitaciones(perfil_id,correo,huella,creado_por) values(perfil,v_correo,sha256(convert_to(token,'UTF8')),u) returning * into inv;
   return jsonb_build_object('id',inv.id,'vence_en',inv.vence_en);
 elsif accion='aceptar' then
   token := datos->>'token';
   if token is null or token !~ '^[0-9a-f]{64} then raise exception 'Invitación inválida.'; end if;
   -- Bloqueo en el mismo orden que crear: primero ficha, luego invitación.
   select i.perfil_id into perfil from mimo_v12_privado.invitaciones i where i.huella=sha256(convert_to(token,'UTF8')) and i.finalidad='responsable';
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found then raise exception 'Invitación inválida, vencida o revocada.'; end if;
   update mimo_v12_privado.invitaciones i set usado_en=now(),usado_por=u
    where i.huella=sha256(convert_to(token,'UTF8')) and i.finalidad='responsable' and i.correo=correo_actual and i.usado_en is null and i.revocado_en is null and i.vence_en>now() returning * into inv;
   if not found then raise exception 'Invitación inválida, vencida, usada, revocada o destinada a otro correo.'; end if;
   insert into mimo_v12_privado.responsables(perfil_id,usuario_id) values(inv.perfil_id,u) on conflict do nothing;
   return jsonb_build_object('perfil_id',inv.perfil_id);
 elsif accion='mis_perfiles' then
   select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'nombre',p.nombre,'tipo',p.tipo,'estado',p.estado,'zona',p.zona,'especies',p.especies,'descripcion',p.descripcion) order by p.nombre),'[]'::jsonb) into salida
   from public.perfiles_especiales p join mimo_v12_privado.responsables r on r.perfil_id=p.id where r.usuario_id=u and p.estado<>'Archivado';
   return salida;
 elsif accion='proponer' then
   perfil := (datos->>'perfil_id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found or not exists(select 1 from mimo_v12_privado.responsables r where r.perfil_id=perfil and r.usuario_id=u) then raise exception 'No administrás esta ficha.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Editá la ficha desde el alta veterinaria'; end if;
   insert into mimo_v12_privado.propuestas(perfil_id,autor_id,zona,especies,descripcion) values(perfil,u,coalesce(datos->>'zona',''),coalesce(datos->>'especies',''),coalesce(datos->>'descripcion',''));
   return jsonb_build_object('ok',true);
 elsif accion='listar_admin' then
   return jsonb_build_object(
    'fichas',(select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'nombre',p.nombre,'tipo',p.tipo,'estado',p.estado) order by p.nombre),'[]'::jsonb) from public.perfiles_especiales p),
    'invitaciones',(select coalesce(jsonb_agg(jsonb_build_object('id',i.id,'perfil_id',i.perfil_id,'nombre',p.nombre,'correo',i.correo,'vence_en',i.vence_en,'estado',case when i.usado_en is not null then 'Usada' when i.revocado_en is not null then 'Revocada' when i.vence_en<=now() then 'Vencida' else 'Pendiente' end) order by i.creado_en desc),'[]'::jsonb) from mimo_v12_privado.invitaciones i join public.perfiles_especiales p on p.id=i.perfil_id where i.finalidad='responsable'),
    'responsables',(select coalesce(jsonb_agg(jsonb_build_object('perfil_id',r.perfil_id,'usuario_id',r.usuario_id,'nombre',p.nombre,'correo',a.email)),'[]'::jsonb) from mimo_v12_privado.responsables r join public.perfiles_especiales p on p.id=r.perfil_id join auth.users a on a.id=r.usuario_id),
    'propuestas',(select coalesce(jsonb_agg(jsonb_build_object('id',s.id,'nombre',p.nombre,'zona',s.zona,'especies',s.especies,'descripcion',s.descripcion,'estado',s.estado) order by s.creado_en desc),'[]'::jsonb) from mimo_v12_privado.propuestas s join public.perfiles_especiales p on p.id=s.perfil_id where s.estado='Pendiente'));
 elsif accion='revocar' then
   update mimo_v12_privado.invitaciones set revocado_en=now() where id=(datos->>'id')::uuid and finalidad='responsable' and usado_en is null and revocado_en is null;
   if not found then raise exception 'La invitación ya no está pendiente.'; end if;
 elsif accion='quitar' then
   perfil := (datos->>'perfil_id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil for update;
   delete from mimo_v12_privado.responsables r where r.perfil_id=perfil and r.usuario_id=(datos->>'usuario_id')::uuid;
   update mimo_v12_privado.invitaciones i set revocado_en=now() where i.perfil_id=perfil and i.usado_en is null and i.revocado_en is null and i.correo=(select lower(a.email) from auth.users a where a.id=(datos->>'usuario_id')::uuid);
   update mimo_v12_privado.propuestas s set estado='Rechazada',revisado_en=now() where s.perfil_id=perfil and s.autor_id=(datos->>'usuario_id')::uuid and s.estado='Pendiente';
 elsif accion='revisar' then
   select s.perfil_id into perfil from mimo_v12_privado.propuestas s where s.id=(datos->>'id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil for update;
   select * into prop from mimo_v12_privado.propuestas s where s.id=(datos->>'id')::uuid and s.estado='Pendiente' for update;
   if not found then raise exception 'Propuesta ya revisada o inexistente.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Revisá la ficha desde el alta veterinaria'; end if;
   if datos->>'decision'='Aprobada' then
     update public.perfiles_especiales p set zona=prop.zona,especies=prop.especies,descripcion=prop.descripcion,actualizado_en=now() where p.id=prop.perfil_id and p.estado<>'Archivado';
     if not found then raise exception 'La ficha está archivada.'; end if;
   elsif datos->>'decision' is distinct from 'Rechazada' then raise exception 'Decisión inválida.'; end if;
   update mimo_v12_privado.propuestas set estado=datos->>'decision',revisado_en=now() where id=prop.id;
 else raise exception 'Operación inválida.';
 end if;
 return jsonb_build_object('ok',true);
end; $function$;
commit;
) then raise exception 'Completá la clínica si solicitás publicarla'; end if;
   if pe and (not mimo_v12_privado.vet_completo(est,array['servicios','especies','tamanos','modalidad']) or not mimo_v12_privado.vet_completo(clin,array['nombre','direccion','pais','provincia','localidad'])) then raise exception 'Completá la estética y su establecimiento si solicitás publicarla'; end if;
  end if;
  if coalesce(clin->>'lat','')<>'' or coalesce(clin->>'lng','')<>'' then
   if coalesce(clin->>'lat','') !~ '^-?[0-9]+(\.[0-9]+)?$' or coalesce(clin->>'lng','') !~ '^-?[0-9]+(\.[0-9]+)?$' then raise exception 'Coordenadas inválidas'; end if;
   if abs((clin->>'lat')::numeric)>90 or abs((clin->>'lng')::numeric)>180 then raise exception 'Coordenadas inválidas'; end if;
  end if;
  insert into mimo_v12_privado.vet_personal(perfil_id,datos) values(p,personal) on conflict on constraint vet_personal_pkey do update set datos=excluded.datos;
  update mimo_v12_privado.vet_alta a set profesional=prof,solicita=pp,estado=case when enviar then 'pendiente' else 'borrador' end,verificado_en=null,actualizado_en=now() where a.perfil_id=p;
  -- Solo la ficha gestionada por este flujo pasa a revisión. No borra reservas ni datos históricos.
  update public.perfiles_especiales f set estado='Borrador',autorizado=false,actualizado_en=now() where f.id=p;
  insert into mimo_v12_privado.vet_clinicas(perfil_id,datos,activa,solicita,estado) values(p,clin,tc,pc,case when enviar and pc then 'pendiente' else 'borrador' end) on conflict on constraint vet_clinicas_perfil_id_key do update set datos=excluded.datos,activa=excluded.activa,solicita=excluded.solicita,estado=excluded.estado returning id into cid;
  insert into mimo_v12_privado.vet_esteticas(clinica_id,datos,activa,solicita,estado) values(cid,est,te,pe,case when enviar and pe then 'pendiente' else 'borrador' end) on conflict on constraint vet_esteticas_clinica_id_key do update set datos=excluded.datos,activa=excluded.activa,solicita=excluded.solicita,estado=excluded.estado;
  return mimo_v12_privado.vet_datos(p)||jsonb_build_object('correo',correo);
 elsif accion='revisar' then
  destino:=datos->>'entidad';decision:=datos->>'decision';nota:=btrim(coalesce(datos->>'nota',''));
  if destino is null or decision is null or destino not in ('profesional','clinica','estetica') or decision not in ('aprobado','rechazado','suspendido') or char_length(nota) not between 1 and 1200 then raise exception 'Decisión inválida o sin motivo'; end if;
  if v.titular is null or not exists(select 1 from mimo_v12_privado.responsables r where r.perfil_id=p and r.usuario_id=v.titular) or v.titular=u then raise exception 'No se puede revisar esta ficha'; end if;
  if destino='profesional' then
   if decision='aprobado' and (v.estado<>'pendiente' or coalesce((datos->>'matricula_comprobada')::boolean,false) is not true) then raise exception 'Requiere matrícula comprobada y ficha pendiente'; end if;
   prof:=v.profesional;
   update mimo_v12_privado.vet_alta a set estado=decision,verificado_en=case when decision='aprobado' then now() else null end,actualizado_en=now() where a.perfil_id=p;
   if decision='aprobado' then
    update public.perfiles_especiales f set nombre=prof->>'nombre',pais=prof->>'pais',provincia=prof->>'provincia',ciudad=prof->>'localidad',zona=coalesce(prof->>'cobertura',''),especies=prof->>'especies',matricula=prof->>'matricula',autoridad=(prof->>'jurisdiccion')||' · '||(prof->>'entidad'),especialidad=coalesce(prof->>'especialidades',''),descripcion=coalesce(prof->>'descripcion',''),estado=case when v.solicita then 'Publicado local' else 'Borrador' end,autorizado=v.solicita,actualizado_en=now() where f.id=p;
   else update public.perfiles_especiales f set estado='Borrador',autorizado=false,actualizado_en=now() where f.id=p; end if;
  elsif destino='clinica' then
   update mimo_v12_privado.vet_clinicas c set estado=decision where c.perfil_id=p and (decision<>'aprobado' or (c.estado='pendiente' and c.activa and c.solicita and mimo_v12_privado.vet_aprobado(p)));
   if not found then raise exception 'Clínica no pendiente o profesional no aprobado'; end if;
  else
   update mimo_v12_privado.vet_esteticas e set estado=decision from mimo_v12_privado.vet_clinicas c where c.perfil_id=p and e.clinica_id=c.id and (decision<>'aprobado' or (e.estado='pendiente' and e.activa and e.solicita and c.activa and mimo_v12_privado.vet_aprobado(p)));
   if not found then raise exception 'Estética no pendiente o profesional no aprobado'; end if;
  end if;
  insert into mimo_v12_privado.vet_auditoria(perfil_id,actor,accion,nota) values(p,u,destino||':'||decision,nota);
  return jsonb_build_object('ok',true);
 end if;
 raise exception 'Operación inválida';
end $$;
-- Evita publicación por el editor institucional anterior mientras no exista aprobación.
create or replace function mimo_v12_privado.vet_proteger_publicacion()
returns trigger language plpgsql security definer set search_path='' as $$
begin
 if new.estado='Publicado local' and exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=new.id) and not exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=new.id and a.solicita and mimo_v12_privado.vet_aprobado(new.id) and new.tipo='veterinario' and new.autorizado and a.profesional->>'matricula'=new.matricula and a.profesional->>'nombre'=new.nombre and ((a.profesional->>'jurisdiccion')||' · '||(a.profesional->>'entidad'))=new.autoridad and a.profesional->>'pais'=new.pais and a.profesional->>'provincia'=new.provincia and a.profesional->>'localidad'=new.ciudad and a.profesional->>'especies'=new.especies and coalesce(a.profesional->>'cobertura','')=new.zona and coalesce(a.profesional->>'especialidades','')=new.especialidad and coalesce(a.profesional->>'descripcion','')=new.descripcion) then raise exception 'La ficha veterinaria requiere revisión y consentimiento'; end if;
 return new;
end $$;
create trigger vet_proteger_publicacion before update on public.perfiles_especiales for each row execute function mimo_v12_privado.vet_proteger_publicacion();
-- Si se retira un responsable, retirar la ficha del directorio sin borrar sus datos.
create or replace function mimo_v12_privado.vet_retira_responsable()
returns trigger language plpgsql security definer set search_path='' as $
begin
 if exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=old.perfil_id and a.titular=old.usuario_id) then
  update mimo_v12_privado.vet_alta a set estado='suspendido',verificado_en=null,actualizado_en=now() where a.perfil_id=old.perfil_id;
  update public.perfiles_especiales f set estado='Borrador',autorizado=false where f.id=old.perfil_id and f.estado<>'Archivado';
  insert into mimo_v12_privado.vet_auditoria(perfil_id,actor,accion) select old.perfil_id,coalesce(auth.uid(),old.usuario_id),'retirar_responsable';
 end if;
 return old;
end $;
create trigger vet_retira_responsable after delete on mimo_v12_privado.responsables for each row execute function mimo_v12_privado.vet_retira_responsable();
revoke all on function mimo_v12_privado.vet_retira_responsable() from public,anon,authenticated;
create or replace function public.mimo_vet_v1(accion text,datos jsonb default '{}'::jsonb)
returns jsonb language sql set search_path='' as $$ select mimo_v12_privado.vet_operar(accion,datos) $$;
revoke all on function mimo_v12_privado.vet_confirmado(),mimo_v12_privado.vet_admin(),mimo_v12_privado.vet_titular(uuid),mimo_v12_privado.vet_aprobado(uuid),mimo_v12_privado.vet_campos(jsonb,text[]),mimo_v12_privado.vet_completo(jsonb,text[]),mimo_v12_privado.vet_datos(uuid),mimo_v12_privado.vet_operar(text,jsonb),mimo_v12_privado.vet_proteger_publicacion() from public,anon,authenticated;
revoke all on function public.mimo_vet_v1(text,jsonb) from public,anon;
grant execute on function mimo_v12_privado.vet_operar(text,jsonb),public.mimo_vet_v1(text,jsonb) to authenticated;
-- Conserva la API institucional y excluye el circuito veterinario de las operaciones antiguas.
CREATE OR REPLACE FUNCTION mimo_v12_privado.operar(accion text, datos jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
 u uuid := auth.uid();
 correo_actual text;
 admin boolean;
 perfil uuid;
 v_correo text;
 token text;
 inv mimo_v12_privado.invitaciones%rowtype;
 prop mimo_v12_privado.propuestas%rowtype;
 salida jsonb;
begin
 select lower(a.email) into correo_actual from auth.users a
 where a.id=u and a.email_confirmed_at is not null and a.deleted_at is null and a.is_anonymous is not true;
 if u is null or correo_actual is null then raise exception 'Necesitás una cuenta con correo confirmado.'; end if;
 select exists(select 1 from public.permisos p where p.usuario_id=u and p.rol in ('administrador','superadministrador')) into admin;
 if accion in ('crear','listar_admin','revocar','quitar','revisar','crear_ficha') and not admin then raise exception 'Acceso administrativo requerido.'; end if;
 if accion='crear_ficha' then
   insert into public.perfiles_especiales(tipo,nombre,pais,provincia,ciudad,organizacion)
   values(datos->>'tipo',trim(datos->>'nombre'),upper(trim(datos->>'pais')),trim(datos->>'provincia'),trim(datos->>'ciudad'),case when datos->>'tipo'='rescatista' then datos->>'organizacion' else '' end)
   returning id into perfil;
   insert into public.perfiles_especiales_privados(id,contacto,notas) values(perfil,'','');
   return jsonb_build_object('perfil_id',perfil);
 elsif accion='crear' then
   perfil := (datos->>'perfil_id')::uuid; v_correo := lower(trim(datos->>'correo')); token := datos->>'token';
   if v_correo is null or char_length(v_correo)>254 or v_correo !~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+ or token is null or token !~ '^[0-9a-f]{64} then raise exception 'Correo o invitación inválidos.'; end if;
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found then raise exception 'Ficha inexistente o archivada.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Usá el alta veterinaria'; end if;
   update mimo_v12_privado.invitaciones i set revocado_en=now() where i.perfil_id=perfil and i.correo=v_correo and i.usado_en is null and i.revocado_en is null;
   insert into mimo_v12_privado.invitaciones(perfil_id,correo,huella,creado_por) values(perfil,v_correo,sha256(convert_to(token,'UTF8')),u) returning * into inv;
   return jsonb_build_object('id',inv.id,'vence_en',inv.vence_en);
 elsif accion='aceptar' then
   token := datos->>'token';
   if token is null or token !~ '^[0-9a-f]{64} then raise exception 'Invitación inválida.'; end if;
   -- Bloqueo en el mismo orden que crear: primero ficha, luego invitación.
   select i.perfil_id into perfil from mimo_v12_privado.invitaciones i where i.huella=sha256(convert_to(token,'UTF8')) and i.finalidad='responsable';
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found then raise exception 'Invitación inválida, vencida o revocada.'; end if;
   update mimo_v12_privado.invitaciones i set usado_en=now(),usado_por=u
    where i.huella=sha256(convert_to(token,'UTF8')) and i.finalidad='responsable' and i.correo=correo_actual and i.usado_en is null and i.revocado_en is null and i.vence_en>now() returning * into inv;
   if not found then raise exception 'Invitación inválida, vencida, usada, revocada o destinada a otro correo.'; end if;
   insert into mimo_v12_privado.responsables(perfil_id,usuario_id) values(inv.perfil_id,u) on conflict do nothing;
   return jsonb_build_object('perfil_id',inv.perfil_id);
 elsif accion='mis_perfiles' then
   select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'nombre',p.nombre,'tipo',p.tipo,'estado',p.estado,'zona',p.zona,'especies',p.especies,'descripcion',p.descripcion) order by p.nombre),'[]'::jsonb) into salida
   from public.perfiles_especiales p join mimo_v12_privado.responsables r on r.perfil_id=p.id where r.usuario_id=u and p.estado<>'Archivado';
   return salida;
 elsif accion='proponer' then
   perfil := (datos->>'perfil_id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found or not exists(select 1 from mimo_v12_privado.responsables r where r.perfil_id=perfil and r.usuario_id=u) then raise exception 'No administrás esta ficha.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Editá la ficha desde el alta veterinaria'; end if;
   insert into mimo_v12_privado.propuestas(perfil_id,autor_id,zona,especies,descripcion) values(perfil,u,coalesce(datos->>'zona',''),coalesce(datos->>'especies',''),coalesce(datos->>'descripcion',''));
   return jsonb_build_object('ok',true);
 elsif accion='listar_admin' then
   return jsonb_build_object(
    'fichas',(select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'nombre',p.nombre,'tipo',p.tipo,'estado',p.estado) order by p.nombre),'[]'::jsonb) from public.perfiles_especiales p),
    'invitaciones',(select coalesce(jsonb_agg(jsonb_build_object('id',i.id,'perfil_id',i.perfil_id,'nombre',p.nombre,'correo',i.correo,'vence_en',i.vence_en,'estado',case when i.usado_en is not null then 'Usada' when i.revocado_en is not null then 'Revocada' when i.vence_en<=now() then 'Vencida' else 'Pendiente' end) order by i.creado_en desc),'[]'::jsonb) from mimo_v12_privado.invitaciones i join public.perfiles_especiales p on p.id=i.perfil_id where i.finalidad='responsable'),
    'responsables',(select coalesce(jsonb_agg(jsonb_build_object('perfil_id',r.perfil_id,'usuario_id',r.usuario_id,'nombre',p.nombre,'correo',a.email)),'[]'::jsonb) from mimo_v12_privado.responsables r join public.perfiles_especiales p on p.id=r.perfil_id join auth.users a on a.id=r.usuario_id),
    'propuestas',(select coalesce(jsonb_agg(jsonb_build_object('id',s.id,'nombre',p.nombre,'zona',s.zona,'especies',s.especies,'descripcion',s.descripcion,'estado',s.estado) order by s.creado_en desc),'[]'::jsonb) from mimo_v12_privado.propuestas s join public.perfiles_especiales p on p.id=s.perfil_id where s.estado='Pendiente'));
 elsif accion='revocar' then
   update mimo_v12_privado.invitaciones set revocado_en=now() where id=(datos->>'id')::uuid and finalidad='responsable' and usado_en is null and revocado_en is null;
   if not found then raise exception 'La invitación ya no está pendiente.'; end if;
 elsif accion='quitar' then
   perfil := (datos->>'perfil_id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil for update;
   delete from mimo_v12_privado.responsables r where r.perfil_id=perfil and r.usuario_id=(datos->>'usuario_id')::uuid;
   update mimo_v12_privado.invitaciones i set revocado_en=now() where i.perfil_id=perfil and i.usado_en is null and i.revocado_en is null and i.correo=(select lower(a.email) from auth.users a where a.id=(datos->>'usuario_id')::uuid);
   update mimo_v12_privado.propuestas s set estado='Rechazada',revisado_en=now() where s.perfil_id=perfil and s.autor_id=(datos->>'usuario_id')::uuid and s.estado='Pendiente';
 elsif accion='revisar' then
   select s.perfil_id into perfil from mimo_v12_privado.propuestas s where s.id=(datos->>'id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil for update;
   select * into prop from mimo_v12_privado.propuestas s where s.id=(datos->>'id')::uuid and s.estado='Pendiente' for update;
   if not found then raise exception 'Propuesta ya revisada o inexistente.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Revisá la ficha desde el alta veterinaria'; end if;
   if datos->>'decision'='Aprobada' then
     update public.perfiles_especiales p set zona=prop.zona,especies=prop.especies,descripcion=prop.descripcion,actualizado_en=now() where p.id=prop.perfil_id and p.estado<>'Archivado';
     if not found then raise exception 'La ficha está archivada.'; end if;
   elsif datos->>'decision' is distinct from 'Rechazada' then raise exception 'Decisión inválida.'; end if;
   update mimo_v12_privado.propuestas set estado=datos->>'decision',revisado_en=now() where id=prop.id;
 else raise exception 'Operación inválida.';
 end if;
 return jsonb_build_object('ok',true);
end; $function$;
commit;
 or char_length(prof->>'nombre')>100 or char_length(prof->>'matricula')>80 or char_length((prof->>'jurisdiccion')||' · '||(prof->>'entidad'))>180 or char_length(prof->>'provincia')>100 or char_length(prof->>'localidad')>100 or char_length(coalesce(prof->>'cobertura',''))>300 or char_length(prof->>'especies')>300 or char_length(coalesce(prof->>'especialidades',''))>300 then raise exception 'Revisá la extensión de los campos profesionales'; end if;
   if pc and not mimo_v12_privado.vet_completo(clin,array['nombre','direccion','pais','provincia','localidad','servicios']) then raise exception 'Completá la clínica si solicitás publicarla'; end if;
   if pe and (not mimo_v12_privado.vet_completo(est,array['servicios','especies','tamanos','modalidad']) or not mimo_v12_privado.vet_completo(clin,array['nombre','direccion','pais','provincia','localidad'])) then raise exception 'Completá la estética y su establecimiento si solicitás publicarla'; end if;
  end if;
  if coalesce(clin->>'lat','')<>'' or coalesce(clin->>'lng','')<>'' then
   if coalesce(clin->>'lat','') !~ '^-?[0-9]+(\.[0-9]+)?$' or coalesce(clin->>'lng','') !~ '^-?[0-9]+(\.[0-9]+)?$' then raise exception 'Coordenadas inválidas'; end if;
   if abs((clin->>'lat')::numeric)>90 or abs((clin->>'lng')::numeric)>180 then raise exception 'Coordenadas inválidas'; end if;
  end if;
  insert into mimo_v12_privado.vet_personal(perfil_id,datos) values(p,personal) on conflict on constraint vet_personal_pkey do update set datos=excluded.datos;
  update mimo_v12_privado.vet_alta a set profesional=prof,solicita=pp,estado=case when enviar then 'pendiente' else 'borrador' end,verificado_en=null,actualizado_en=now() where a.perfil_id=p;
  -- Solo la ficha gestionada por este flujo pasa a revisión. No borra reservas ni datos históricos.
  update public.perfiles_especiales f set estado='Borrador',autorizado=false,actualizado_en=now() where f.id=p;
  insert into mimo_v12_privado.vet_clinicas(perfil_id,datos,activa,solicita,estado) values(p,clin,tc,pc,case when enviar and pc then 'pendiente' else 'borrador' end) on conflict on constraint vet_clinicas_perfil_id_key do update set datos=excluded.datos,activa=excluded.activa,solicita=excluded.solicita,estado=excluded.estado returning id into cid;
  insert into mimo_v12_privado.vet_esteticas(clinica_id,datos,activa,solicita,estado) values(cid,est,te,pe,case when enviar and pe then 'pendiente' else 'borrador' end) on conflict on constraint vet_esteticas_clinica_id_key do update set datos=excluded.datos,activa=excluded.activa,solicita=excluded.solicita,estado=excluded.estado;
  return mimo_v12_privado.vet_datos(p)||jsonb_build_object('correo',correo);
 elsif accion='revisar' then
  destino:=datos->>'entidad';decision:=datos->>'decision';nota:=btrim(coalesce(datos->>'nota',''));
  if destino not in ('profesional','clinica','estetica') or decision not in ('aprobado','rechazado','suspendido') or char_length(nota) not between 1 and 1200 then raise exception 'Decisión inválida o sin motivo'; end if;
  if v.titular is null or not exists(select 1 from mimo_v12_privado.responsables r where r.perfil_id=p and r.usuario_id=v.titular) or v.titular=u then raise exception 'No se puede revisar esta ficha'; end if;
  if destino='profesional' then
   if decision='aprobado' and (v.estado<>'pendiente' or coalesce((datos->>'matricula_comprobada')::boolean,false) is not true) then raise exception 'Requiere matrícula comprobada y ficha pendiente'; end if;
   prof:=v.profesional;
   update mimo_v12_privado.vet_alta a set estado=decision,verificado_en=case when decision='aprobado' then now() else null end,actualizado_en=now() where a.perfil_id=p;
   if decision='aprobado' then
    update public.perfiles_especiales f set nombre=prof->>'nombre',pais=prof->>'pais',provincia=prof->>'provincia',ciudad=prof->>'localidad',zona=coalesce(prof->>'cobertura',''),especies=prof->>'especies',matricula=prof->>'matricula',autoridad=(prof->>'jurisdiccion')||' · '||(prof->>'entidad'),especialidad=coalesce(prof->>'especialidades',''),descripcion=coalesce(prof->>'descripcion',''),estado=case when v.solicita then 'Publicado local' else 'Borrador' end,autorizado=v.solicita,actualizado_en=now() where f.id=p;
   else update public.perfiles_especiales f set estado='Borrador',autorizado=false,actualizado_en=now() where f.id=p; end if;
  elsif destino='clinica' then
   update mimo_v12_privado.vet_clinicas c set estado=decision where c.perfil_id=p and (decision<>'aprobado' or (c.estado='pendiente' and c.activa and c.solicita and mimo_v12_privado.vet_aprobado(p)));
   if not found then raise exception 'Clínica no pendiente o profesional no aprobado'; end if;
  else
   update mimo_v12_privado.vet_esteticas e set estado=decision from mimo_v12_privado.vet_clinicas c where c.perfil_id=p and e.clinica_id=c.id and (decision<>'aprobado' or (e.estado='pendiente' and e.activa and e.solicita and c.activa and mimo_v12_privado.vet_aprobado(p)));
   if not found then raise exception 'Estética no pendiente o profesional no aprobado'; end if;
  end if;
  insert into mimo_v12_privado.vet_auditoria(perfil_id,actor,accion,nota) values(p,u,destino||':'||decision,nota);
  return jsonb_build_object('ok',true);
 end if;
 raise exception 'Operación inválida';
end $$;
-- Evita publicación por el editor institucional anterior mientras no exista aprobación.
create or replace function mimo_v12_privado.vet_proteger_publicacion()
returns trigger language plpgsql security definer set search_path='' as $$
begin
 if new.estado='Publicado local' and exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=new.id) and not exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=new.id and a.solicita and mimo_v12_privado.vet_aprobado(new.id) and new.tipo='veterinario' and new.autorizado and a.profesional->>'matricula'=new.matricula and a.profesional->>'nombre'=new.nombre and ((a.profesional->>'jurisdiccion')||' · '||(a.profesional->>'entidad'))=new.autoridad and a.profesional->>'pais'=new.pais and a.profesional->>'provincia'=new.provincia and a.profesional->>'localidad'=new.ciudad and a.profesional->>'especies'=new.especies and coalesce(a.profesional->>'cobertura','')=new.zona and coalesce(a.profesional->>'especialidades','')=new.especialidad and coalesce(a.profesional->>'descripcion','')=new.descripcion) then raise exception 'La ficha veterinaria requiere revisión y consentimiento'; end if;
 return new;
end $$;
create trigger vet_proteger_publicacion before update on public.perfiles_especiales for each row execute function mimo_v12_privado.vet_proteger_publicacion();
-- Si se retira un responsable, retirar la ficha del directorio sin borrar sus datos.
create or replace function mimo_v12_privado.vet_retira_responsable()
returns trigger language plpgsql security definer set search_path='' as $
begin
 if exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=old.perfil_id and a.titular=old.usuario_id) then
  update mimo_v12_privado.vet_alta a set estado='suspendido',verificado_en=null,actualizado_en=now() where a.perfil_id=old.perfil_id;
  update public.perfiles_especiales f set estado='Borrador',autorizado=false where f.id=old.perfil_id and f.estado<>'Archivado';
  insert into mimo_v12_privado.vet_auditoria(perfil_id,actor,accion) select old.perfil_id,coalesce(auth.uid(),old.usuario_id),'retirar_responsable';
 end if;
 return old;
end $;
create trigger vet_retira_responsable after delete on mimo_v12_privado.responsables for each row execute function mimo_v12_privado.vet_retira_responsable();
revoke all on function mimo_v12_privado.vet_retira_responsable() from public,anon,authenticated;
create or replace function public.mimo_vet_v1(accion text,datos jsonb default '{}'::jsonb)
returns jsonb language sql set search_path='' as $$ select mimo_v12_privado.vet_operar(accion,datos) $$;
revoke all on function mimo_v12_privado.vet_confirmado(),mimo_v12_privado.vet_admin(),mimo_v12_privado.vet_titular(uuid),mimo_v12_privado.vet_aprobado(uuid),mimo_v12_privado.vet_campos(jsonb,text[]),mimo_v12_privado.vet_completo(jsonb,text[]),mimo_v12_privado.vet_datos(uuid),mimo_v12_privado.vet_operar(text,jsonb),mimo_v12_privado.vet_proteger_publicacion() from public,anon,authenticated;
revoke all on function public.mimo_vet_v1(text,jsonb) from public,anon;
grant execute on function mimo_v12_privado.vet_operar(text,jsonb),public.mimo_vet_v1(text,jsonb) to authenticated;
-- Conserva la API institucional y excluye el circuito veterinario de las operaciones antiguas.
CREATE OR REPLACE FUNCTION mimo_v12_privado.operar(accion text, datos jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
 u uuid := auth.uid();
 correo_actual text;
 admin boolean;
 perfil uuid;
 v_correo text;
 token text;
 inv mimo_v12_privado.invitaciones%rowtype;
 prop mimo_v12_privado.propuestas%rowtype;
 salida jsonb;
begin
 select lower(a.email) into correo_actual from auth.users a
 where a.id=u and a.email_confirmed_at is not null and a.deleted_at is null and a.is_anonymous is not true;
 if u is null or correo_actual is null then raise exception 'Necesitás una cuenta con correo confirmado.'; end if;
 select exists(select 1 from public.permisos p where p.usuario_id=u and p.rol in ('administrador','superadministrador')) into admin;
 if accion in ('crear','listar_admin','revocar','quitar','revisar','crear_ficha') and not admin then raise exception 'Acceso administrativo requerido.'; end if;
 if accion='crear_ficha' then
   insert into public.perfiles_especiales(tipo,nombre,pais,provincia,ciudad,organizacion)
   values(datos->>'tipo',trim(datos->>'nombre'),upper(trim(datos->>'pais')),trim(datos->>'provincia'),trim(datos->>'ciudad'),case when datos->>'tipo'='rescatista' then datos->>'organizacion' else '' end)
   returning id into perfil;
   insert into public.perfiles_especiales_privados(id,contacto,notas) values(perfil,'','');
   return jsonb_build_object('perfil_id',perfil);
 elsif accion='crear' then
   perfil := (datos->>'perfil_id')::uuid; v_correo := lower(trim(datos->>'correo')); token := datos->>'token';
   if v_correo is null or char_length(v_correo)>254 or v_correo !~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+ or token is null or token !~ '^[0-9a-f]{64} then raise exception 'Correo o invitación inválidos.'; end if;
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found then raise exception 'Ficha inexistente o archivada.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Usá el alta veterinaria'; end if;
   update mimo_v12_privado.invitaciones i set revocado_en=now() where i.perfil_id=perfil and i.correo=v_correo and i.usado_en is null and i.revocado_en is null;
   insert into mimo_v12_privado.invitaciones(perfil_id,correo,huella,creado_por) values(perfil,v_correo,sha256(convert_to(token,'UTF8')),u) returning * into inv;
   return jsonb_build_object('id',inv.id,'vence_en',inv.vence_en);
 elsif accion='aceptar' then
   token := datos->>'token';
   if token is null or token !~ '^[0-9a-f]{64} then raise exception 'Invitación inválida.'; end if;
   -- Bloqueo en el mismo orden que crear: primero ficha, luego invitación.
   select i.perfil_id into perfil from mimo_v12_privado.invitaciones i where i.huella=sha256(convert_to(token,'UTF8')) and i.finalidad='responsable';
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found then raise exception 'Invitación inválida, vencida o revocada.'; end if;
   update mimo_v12_privado.invitaciones i set usado_en=now(),usado_por=u
    where i.huella=sha256(convert_to(token,'UTF8')) and i.finalidad='responsable' and i.correo=correo_actual and i.usado_en is null and i.revocado_en is null and i.vence_en>now() returning * into inv;
   if not found then raise exception 'Invitación inválida, vencida, usada, revocada o destinada a otro correo.'; end if;
   insert into mimo_v12_privado.responsables(perfil_id,usuario_id) values(inv.perfil_id,u) on conflict do nothing;
   return jsonb_build_object('perfil_id',inv.perfil_id);
 elsif accion='mis_perfiles' then
   select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'nombre',p.nombre,'tipo',p.tipo,'estado',p.estado,'zona',p.zona,'especies',p.especies,'descripcion',p.descripcion) order by p.nombre),'[]'::jsonb) into salida
   from public.perfiles_especiales p join mimo_v12_privado.responsables r on r.perfil_id=p.id where r.usuario_id=u and p.estado<>'Archivado';
   return salida;
 elsif accion='proponer' then
   perfil := (datos->>'perfil_id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found or not exists(select 1 from mimo_v12_privado.responsables r where r.perfil_id=perfil and r.usuario_id=u) then raise exception 'No administrás esta ficha.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Editá la ficha desde el alta veterinaria'; end if;
   insert into mimo_v12_privado.propuestas(perfil_id,autor_id,zona,especies,descripcion) values(perfil,u,coalesce(datos->>'zona',''),coalesce(datos->>'especies',''),coalesce(datos->>'descripcion',''));
   return jsonb_build_object('ok',true);
 elsif accion='listar_admin' then
   return jsonb_build_object(
    'fichas',(select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'nombre',p.nombre,'tipo',p.tipo,'estado',p.estado) order by p.nombre),'[]'::jsonb) from public.perfiles_especiales p),
    'invitaciones',(select coalesce(jsonb_agg(jsonb_build_object('id',i.id,'perfil_id',i.perfil_id,'nombre',p.nombre,'correo',i.correo,'vence_en',i.vence_en,'estado',case when i.usado_en is not null then 'Usada' when i.revocado_en is not null then 'Revocada' when i.vence_en<=now() then 'Vencida' else 'Pendiente' end) order by i.creado_en desc),'[]'::jsonb) from mimo_v12_privado.invitaciones i join public.perfiles_especiales p on p.id=i.perfil_id where i.finalidad='responsable'),
    'responsables',(select coalesce(jsonb_agg(jsonb_build_object('perfil_id',r.perfil_id,'usuario_id',r.usuario_id,'nombre',p.nombre,'correo',a.email)),'[]'::jsonb) from mimo_v12_privado.responsables r join public.perfiles_especiales p on p.id=r.perfil_id join auth.users a on a.id=r.usuario_id),
    'propuestas',(select coalesce(jsonb_agg(jsonb_build_object('id',s.id,'nombre',p.nombre,'zona',s.zona,'especies',s.especies,'descripcion',s.descripcion,'estado',s.estado) order by s.creado_en desc),'[]'::jsonb) from mimo_v12_privado.propuestas s join public.perfiles_especiales p on p.id=s.perfil_id where s.estado='Pendiente'));
 elsif accion='revocar' then
   update mimo_v12_privado.invitaciones set revocado_en=now() where id=(datos->>'id')::uuid and finalidad='responsable' and usado_en is null and revocado_en is null;
   if not found then raise exception 'La invitación ya no está pendiente.'; end if;
 elsif accion='quitar' then
   perfil := (datos->>'perfil_id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil for update;
   delete from mimo_v12_privado.responsables r where r.perfil_id=perfil and r.usuario_id=(datos->>'usuario_id')::uuid;
   update mimo_v12_privado.invitaciones i set revocado_en=now() where i.perfil_id=perfil and i.usado_en is null and i.revocado_en is null and i.correo=(select lower(a.email) from auth.users a where a.id=(datos->>'usuario_id')::uuid);
   update mimo_v12_privado.propuestas s set estado='Rechazada',revisado_en=now() where s.perfil_id=perfil and s.autor_id=(datos->>'usuario_id')::uuid and s.estado='Pendiente';
 elsif accion='revisar' then
   select s.perfil_id into perfil from mimo_v12_privado.propuestas s where s.id=(datos->>'id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil for update;
   select * into prop from mimo_v12_privado.propuestas s where s.id=(datos->>'id')::uuid and s.estado='Pendiente' for update;
   if not found then raise exception 'Propuesta ya revisada o inexistente.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Revisá la ficha desde el alta veterinaria'; end if;
   if datos->>'decision'='Aprobada' then
     update public.perfiles_especiales p set zona=prop.zona,especies=prop.especies,descripcion=prop.descripcion,actualizado_en=now() where p.id=prop.perfil_id and p.estado<>'Archivado';
     if not found then raise exception 'La ficha está archivada.'; end if;
   elsif datos->>'decision' is distinct from 'Rechazada' then raise exception 'Decisión inválida.'; end if;
   update mimo_v12_privado.propuestas set estado=datos->>'decision',revisado_en=now() where id=prop.id;
 else raise exception 'Operación inválida.';
 end if;
 return jsonb_build_object('ok',true);
end; $function$;
commit;
) then raise exception 'Completá la clínica si solicitás publicarla'; end if;
   if pe and (not mimo_v12_privado.vet_completo(est,array['servicios','especies','tamanos','modalidad']) or not mimo_v12_privado.vet_completo(clin,array['nombre','direccion','pais','provincia','localidad'])) then raise exception 'Completá la estética y su establecimiento si solicitás publicarla'; end if;
  end if;
  if coalesce(clin->>'lat','')<>'' or coalesce(clin->>'lng','')<>'' then
   if coalesce(clin->>'lat','') !~ '^-?[0-9]+(\.[0-9]+)?$' or coalesce(clin->>'lng','') !~ '^-?[0-9]+(\.[0-9]+)?$' then raise exception 'Coordenadas inválidas'; end if;
   if abs((clin->>'lat')::numeric)>90 or abs((clin->>'lng')::numeric)>180 then raise exception 'Coordenadas inválidas'; end if;
  end if;
  insert into mimo_v12_privado.vet_personal(perfil_id,datos) values(p,personal) on conflict on constraint vet_personal_pkey do update set datos=excluded.datos;
  update mimo_v12_privado.vet_alta a set profesional=prof,solicita=pp,estado=case when enviar then 'pendiente' else 'borrador' end,verificado_en=null,actualizado_en=now() where a.perfil_id=p;
  -- Solo la ficha gestionada por este flujo pasa a revisión. No borra reservas ni datos históricos.
  update public.perfiles_especiales f set estado='Borrador',autorizado=false,actualizado_en=now() where f.id=p;
  insert into mimo_v12_privado.vet_clinicas(perfil_id,datos,activa,solicita,estado) values(p,clin,tc,pc,case when enviar and pc then 'pendiente' else 'borrador' end) on conflict on constraint vet_clinicas_perfil_id_key do update set datos=excluded.datos,activa=excluded.activa,solicita=excluded.solicita,estado=excluded.estado returning id into cid;
  insert into mimo_v12_privado.vet_esteticas(clinica_id,datos,activa,solicita,estado) values(cid,est,te,pe,case when enviar and pe then 'pendiente' else 'borrador' end) on conflict on constraint vet_esteticas_clinica_id_key do update set datos=excluded.datos,activa=excluded.activa,solicita=excluded.solicita,estado=excluded.estado;
  return mimo_v12_privado.vet_datos(p)||jsonb_build_object('correo',correo);
 elsif accion='revisar' then
  destino:=datos->>'entidad';decision:=datos->>'decision';nota:=btrim(coalesce(datos->>'nota',''));
  if destino not in ('profesional','clinica','estetica') or decision not in ('aprobado','rechazado','suspendido') or char_length(nota) not between 1 and 1200 then raise exception 'Decisión inválida o sin motivo'; end if;
  if v.titular is null or not exists(select 1 from mimo_v12_privado.responsables r where r.perfil_id=p and r.usuario_id=v.titular) or v.titular=u then raise exception 'No se puede revisar esta ficha'; end if;
  if destino='profesional' then
   if decision='aprobado' and (v.estado<>'pendiente' or coalesce((datos->>'matricula_comprobada')::boolean,false) is not true) then raise exception 'Requiere matrícula comprobada y ficha pendiente'; end if;
   prof:=v.profesional;
   update mimo_v12_privado.vet_alta a set estado=decision,verificado_en=case when decision='aprobado' then now() else null end,actualizado_en=now() where a.perfil_id=p;
   if decision='aprobado' then
    update public.perfiles_especiales f set nombre=prof->>'nombre',pais=prof->>'pais',provincia=prof->>'provincia',ciudad=prof->>'localidad',zona=coalesce(prof->>'cobertura',''),especies=prof->>'especies',matricula=prof->>'matricula',autoridad=(prof->>'jurisdiccion')||' · '||(prof->>'entidad'),especialidad=coalesce(prof->>'especialidades',''),descripcion=coalesce(prof->>'descripcion',''),estado=case when v.solicita then 'Publicado local' else 'Borrador' end,autorizado=v.solicita,actualizado_en=now() where f.id=p;
   else update public.perfiles_especiales f set estado='Borrador',autorizado=false,actualizado_en=now() where f.id=p; end if;
  elsif destino='clinica' then
   update mimo_v12_privado.vet_clinicas c set estado=decision where c.perfil_id=p and (decision<>'aprobado' or (c.estado='pendiente' and c.activa and c.solicita and mimo_v12_privado.vet_aprobado(p)));
   if not found then raise exception 'Clínica no pendiente o profesional no aprobado'; end if;
  else
   update mimo_v12_privado.vet_esteticas e set estado=decision from mimo_v12_privado.vet_clinicas c where c.perfil_id=p and e.clinica_id=c.id and (decision<>'aprobado' or (e.estado='pendiente' and e.activa and e.solicita and c.activa and mimo_v12_privado.vet_aprobado(p)));
   if not found then raise exception 'Estética no pendiente o profesional no aprobado'; end if;
  end if;
  insert into mimo_v12_privado.vet_auditoria(perfil_id,actor,accion,nota) values(p,u,destino||':'||decision,nota);
  return jsonb_build_object('ok',true);
 end if;
 raise exception 'Operación inválida';
end $$;
-- Evita publicación por el editor institucional anterior mientras no exista aprobación.
create or replace function mimo_v12_privado.vet_proteger_publicacion()
returns trigger language plpgsql security definer set search_path='' as $$
begin
 if new.estado='Publicado local' and exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=new.id) and not exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=new.id and a.solicita and mimo_v12_privado.vet_aprobado(new.id) and new.tipo='veterinario' and new.autorizado and a.profesional->>'matricula'=new.matricula and a.profesional->>'nombre'=new.nombre and ((a.profesional->>'jurisdiccion')||' · '||(a.profesional->>'entidad'))=new.autoridad and a.profesional->>'pais'=new.pais and a.profesional->>'provincia'=new.provincia and a.profesional->>'localidad'=new.ciudad and a.profesional->>'especies'=new.especies and coalesce(a.profesional->>'cobertura','')=new.zona and coalesce(a.profesional->>'especialidades','')=new.especialidad and coalesce(a.profesional->>'descripcion','')=new.descripcion) then raise exception 'La ficha veterinaria requiere revisión y consentimiento'; end if;
 return new;
end $$;
create trigger vet_proteger_publicacion before update on public.perfiles_especiales for each row execute function mimo_v12_privado.vet_proteger_publicacion();
-- Si se retira un responsable, retirar la ficha del directorio sin borrar sus datos.
create or replace function mimo_v12_privado.vet_retira_responsable()
returns trigger language plpgsql security definer set search_path='' as $
begin
 if exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=old.perfil_id and a.titular=old.usuario_id) then
  update mimo_v12_privado.vet_alta a set estado='suspendido',verificado_en=null,actualizado_en=now() where a.perfil_id=old.perfil_id;
  update public.perfiles_especiales f set estado='Borrador',autorizado=false where f.id=old.perfil_id and f.estado<>'Archivado';
  insert into mimo_v12_privado.vet_auditoria(perfil_id,actor,accion) select old.perfil_id,coalesce(auth.uid(),old.usuario_id),'retirar_responsable';
 end if;
 return old;
end $;
create trigger vet_retira_responsable after delete on mimo_v12_privado.responsables for each row execute function mimo_v12_privado.vet_retira_responsable();
revoke all on function mimo_v12_privado.vet_retira_responsable() from public,anon,authenticated;
create or replace function public.mimo_vet_v1(accion text,datos jsonb default '{}'::jsonb)
returns jsonb language sql set search_path='' as $$ select mimo_v12_privado.vet_operar(accion,datos) $$;
revoke all on function mimo_v12_privado.vet_confirmado(),mimo_v12_privado.vet_admin(),mimo_v12_privado.vet_titular(uuid),mimo_v12_privado.vet_aprobado(uuid),mimo_v12_privado.vet_campos(jsonb,text[]),mimo_v12_privado.vet_completo(jsonb,text[]),mimo_v12_privado.vet_datos(uuid),mimo_v12_privado.vet_operar(text,jsonb),mimo_v12_privado.vet_proteger_publicacion() from public,anon,authenticated;
revoke all on function public.mimo_vet_v1(text,jsonb) from public,anon;
grant execute on function mimo_v12_privado.vet_operar(text,jsonb),public.mimo_vet_v1(text,jsonb) to authenticated;
-- Conserva la API institucional y excluye el circuito veterinario de las operaciones antiguas.
CREATE OR REPLACE FUNCTION mimo_v12_privado.operar(accion text, datos jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
 u uuid := auth.uid();
 correo_actual text;
 admin boolean;
 perfil uuid;
 v_correo text;
 token text;
 inv mimo_v12_privado.invitaciones%rowtype;
 prop mimo_v12_privado.propuestas%rowtype;
 salida jsonb;
begin
 select lower(a.email) into correo_actual from auth.users a
 where a.id=u and a.email_confirmed_at is not null and a.deleted_at is null and a.is_anonymous is not true;
 if u is null or correo_actual is null then raise exception 'Necesitás una cuenta con correo confirmado.'; end if;
 select exists(select 1 from public.permisos p where p.usuario_id=u and p.rol in ('administrador','superadministrador')) into admin;
 if accion in ('crear','listar_admin','revocar','quitar','revisar','crear_ficha') and not admin then raise exception 'Acceso administrativo requerido.'; end if;
 if accion='crear_ficha' then
   insert into public.perfiles_especiales(tipo,nombre,pais,provincia,ciudad,organizacion)
   values(datos->>'tipo',trim(datos->>'nombre'),upper(trim(datos->>'pais')),trim(datos->>'provincia'),trim(datos->>'ciudad'),case when datos->>'tipo'='rescatista' then datos->>'organizacion' else '' end)
   returning id into perfil;
   insert into public.perfiles_especiales_privados(id,contacto,notas) values(perfil,'','');
   return jsonb_build_object('perfil_id',perfil);
 elsif accion='crear' then
   perfil := (datos->>'perfil_id')::uuid; v_correo := lower(trim(datos->>'correo')); token := datos->>'token';
   if v_correo is null or char_length(v_correo)>254 or v_correo !~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+ or token is null or token !~ '^[0-9a-f]{64} then raise exception 'Correo o invitación inválidos.'; end if;
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found then raise exception 'Ficha inexistente o archivada.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Usá el alta veterinaria'; end if;
   update mimo_v12_privado.invitaciones i set revocado_en=now() where i.perfil_id=perfil and i.correo=v_correo and i.usado_en is null and i.revocado_en is null;
   insert into mimo_v12_privado.invitaciones(perfil_id,correo,huella,creado_por) values(perfil,v_correo,sha256(convert_to(token,'UTF8')),u) returning * into inv;
   return jsonb_build_object('id',inv.id,'vence_en',inv.vence_en);
 elsif accion='aceptar' then
   token := datos->>'token';
   if token is null or token !~ '^[0-9a-f]{64} then raise exception 'Invitación inválida.'; end if;
   -- Bloqueo en el mismo orden que crear: primero ficha, luego invitación.
   select i.perfil_id into perfil from mimo_v12_privado.invitaciones i where i.huella=sha256(convert_to(token,'UTF8')) and i.finalidad='responsable';
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found then raise exception 'Invitación inválida, vencida o revocada.'; end if;
   update mimo_v12_privado.invitaciones i set usado_en=now(),usado_por=u
    where i.huella=sha256(convert_to(token,'UTF8')) and i.finalidad='responsable' and i.correo=correo_actual and i.usado_en is null and i.revocado_en is null and i.vence_en>now() returning * into inv;
   if not found then raise exception 'Invitación inválida, vencida, usada, revocada o destinada a otro correo.'; end if;
   insert into mimo_v12_privado.responsables(perfil_id,usuario_id) values(inv.perfil_id,u) on conflict do nothing;
   return jsonb_build_object('perfil_id',inv.perfil_id);
 elsif accion='mis_perfiles' then
   select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'nombre',p.nombre,'tipo',p.tipo,'estado',p.estado,'zona',p.zona,'especies',p.especies,'descripcion',p.descripcion) order by p.nombre),'[]'::jsonb) into salida
   from public.perfiles_especiales p join mimo_v12_privado.responsables r on r.perfil_id=p.id where r.usuario_id=u and p.estado<>'Archivado';
   return salida;
 elsif accion='proponer' then
   perfil := (datos->>'perfil_id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found or not exists(select 1 from mimo_v12_privado.responsables r where r.perfil_id=perfil and r.usuario_id=u) then raise exception 'No administrás esta ficha.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Editá la ficha desde el alta veterinaria'; end if;
   insert into mimo_v12_privado.propuestas(perfil_id,autor_id,zona,especies,descripcion) values(perfil,u,coalesce(datos->>'zona',''),coalesce(datos->>'especies',''),coalesce(datos->>'descripcion',''));
   return jsonb_build_object('ok',true);
 elsif accion='listar_admin' then
   return jsonb_build_object(
    'fichas',(select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'nombre',p.nombre,'tipo',p.tipo,'estado',p.estado) order by p.nombre),'[]'::jsonb) from public.perfiles_especiales p),
    'invitaciones',(select coalesce(jsonb_agg(jsonb_build_object('id',i.id,'perfil_id',i.perfil_id,'nombre',p.nombre,'correo',i.correo,'vence_en',i.vence_en,'estado',case when i.usado_en is not null then 'Usada' when i.revocado_en is not null then 'Revocada' when i.vence_en<=now() then 'Vencida' else 'Pendiente' end) order by i.creado_en desc),'[]'::jsonb) from mimo_v12_privado.invitaciones i join public.perfiles_especiales p on p.id=i.perfil_id where i.finalidad='responsable'),
    'responsables',(select coalesce(jsonb_agg(jsonb_build_object('perfil_id',r.perfil_id,'usuario_id',r.usuario_id,'nombre',p.nombre,'correo',a.email)),'[]'::jsonb) from mimo_v12_privado.responsables r join public.perfiles_especiales p on p.id=r.perfil_id join auth.users a on a.id=r.usuario_id),
    'propuestas',(select coalesce(jsonb_agg(jsonb_build_object('id',s.id,'nombre',p.nombre,'zona',s.zona,'especies',s.especies,'descripcion',s.descripcion,'estado',s.estado) order by s.creado_en desc),'[]'::jsonb) from mimo_v12_privado.propuestas s join public.perfiles_especiales p on p.id=s.perfil_id where s.estado='Pendiente'));
 elsif accion='revocar' then
   update mimo_v12_privado.invitaciones set revocado_en=now() where id=(datos->>'id')::uuid and finalidad='responsable' and usado_en is null and revocado_en is null;
   if not found then raise exception 'La invitación ya no está pendiente.'; end if;
 elsif accion='quitar' then
   perfil := (datos->>'perfil_id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil for update;
   delete from mimo_v12_privado.responsables r where r.perfil_id=perfil and r.usuario_id=(datos->>'usuario_id')::uuid;
   update mimo_v12_privado.invitaciones i set revocado_en=now() where i.perfil_id=perfil and i.usado_en is null and i.revocado_en is null and i.correo=(select lower(a.email) from auth.users a where a.id=(datos->>'usuario_id')::uuid);
   update mimo_v12_privado.propuestas s set estado='Rechazada',revisado_en=now() where s.perfil_id=perfil and s.autor_id=(datos->>'usuario_id')::uuid and s.estado='Pendiente';
 elsif accion='revisar' then
   select s.perfil_id into perfil from mimo_v12_privado.propuestas s where s.id=(datos->>'id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil for update;
   select * into prop from mimo_v12_privado.propuestas s where s.id=(datos->>'id')::uuid and s.estado='Pendiente' for update;
   if not found then raise exception 'Propuesta ya revisada o inexistente.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Revisá la ficha desde el alta veterinaria'; end if;
   if datos->>'decision'='Aprobada' then
     update public.perfiles_especiales p set zona=prop.zona,especies=prop.especies,descripcion=prop.descripcion,actualizado_en=now() where p.id=prop.perfil_id and p.estado<>'Archivado';
     if not found then raise exception 'La ficha está archivada.'; end if;
   elsif datos->>'decision' is distinct from 'Rechazada' then raise exception 'Decisión inválida.'; end if;
   update mimo_v12_privado.propuestas set estado=datos->>'decision',revisado_en=now() where id=prop.id;
 else raise exception 'Operación inválida.';
 end if;
 return jsonb_build_object('ok',true);
end; $function$;
commit;
 or prof->>'pais' !~ '^[A-Z]{2} or char_length(prof->>'nombre')>100 or char_length(prof->>'matricula')>80 or char_length((prof->>'jurisdiccion')||' · '||(prof->>'entidad'))>180 or char_length(prof->>'provincia')>100 or char_length(prof->>'localidad')>100 or char_length(coalesce(prof->>'cobertura',''))>300 or char_length(prof->>'especies')>300 or char_length(coalesce(prof->>'especialidades',''))>300 then raise exception 'Revisá la extensión de los campos profesionales'; end if;
   if pc and not mimo_v12_privado.vet_completo(clin,array['nombre','direccion','pais','provincia','localidad','servicios']) then raise exception 'Completá la clínica si solicitás publicarla'; end if;
   if pe and (not mimo_v12_privado.vet_completo(est,array['servicios','especies','tamanos','modalidad']) or not mimo_v12_privado.vet_completo(clin,array['nombre','direccion','pais','provincia','localidad'])) then raise exception 'Completá la estética y su establecimiento si solicitás publicarla'; end if;
  end if;
  if coalesce(clin->>'lat','')<>'' or coalesce(clin->>'lng','')<>'' then
   if coalesce(clin->>'lat','') !~ '^-?[0-9]+(\.[0-9]+)?$' or coalesce(clin->>'lng','') !~ '^-?[0-9]+(\.[0-9]+)?$' then raise exception 'Coordenadas inválidas'; end if;
   if abs((clin->>'lat')::numeric)>90 or abs((clin->>'lng')::numeric)>180 then raise exception 'Coordenadas inválidas'; end if;
  end if;
  insert into mimo_v12_privado.vet_personal(perfil_id,datos) values(p,personal) on conflict on constraint vet_personal_pkey do update set datos=excluded.datos;
  update mimo_v12_privado.vet_alta a set profesional=prof,solicita=pp,estado=case when enviar then 'pendiente' else 'borrador' end,verificado_en=null,actualizado_en=now() where a.perfil_id=p;
  -- Solo la ficha gestionada por este flujo pasa a revisión. No borra reservas ni datos históricos.
  update public.perfiles_especiales f set estado='Borrador',autorizado=false,actualizado_en=now() where f.id=p;
  insert into mimo_v12_privado.vet_clinicas(perfil_id,datos,activa,solicita,estado) values(p,clin,tc,pc,case when enviar and pc then 'pendiente' else 'borrador' end) on conflict on constraint vet_clinicas_perfil_id_key do update set datos=excluded.datos,activa=excluded.activa,solicita=excluded.solicita,estado=excluded.estado returning id into cid;
  insert into mimo_v12_privado.vet_esteticas(clinica_id,datos,activa,solicita,estado) values(cid,est,te,pe,case when enviar and pe then 'pendiente' else 'borrador' end) on conflict on constraint vet_esteticas_clinica_id_key do update set datos=excluded.datos,activa=excluded.activa,solicita=excluded.solicita,estado=excluded.estado;
  return mimo_v12_privado.vet_datos(p)||jsonb_build_object('correo',correo);
 elsif accion='revisar' then
  destino:=datos->>'entidad';decision:=datos->>'decision';nota:=btrim(coalesce(datos->>'nota',''));
  if destino not in ('profesional','clinica','estetica') or decision not in ('aprobado','rechazado','suspendido') or char_length(nota) not between 1 and 1200 then raise exception 'Decisión inválida o sin motivo'; end if;
  if v.titular is null or not exists(select 1 from mimo_v12_privado.responsables r where r.perfil_id=p and r.usuario_id=v.titular) or v.titular=u then raise exception 'No se puede revisar esta ficha'; end if;
  if destino='profesional' then
   if decision='aprobado' and (v.estado<>'pendiente' or coalesce((datos->>'matricula_comprobada')::boolean,false) is not true) then raise exception 'Requiere matrícula comprobada y ficha pendiente'; end if;
   prof:=v.profesional;
   update mimo_v12_privado.vet_alta a set estado=decision,verificado_en=case when decision='aprobado' then now() else null end,actualizado_en=now() where a.perfil_id=p;
   if decision='aprobado' then
    update public.perfiles_especiales f set nombre=prof->>'nombre',pais=prof->>'pais',provincia=prof->>'provincia',ciudad=prof->>'localidad',zona=coalesce(prof->>'cobertura',''),especies=prof->>'especies',matricula=prof->>'matricula',autoridad=(prof->>'jurisdiccion')||' · '||(prof->>'entidad'),especialidad=coalesce(prof->>'especialidades',''),descripcion=coalesce(prof->>'descripcion',''),estado=case when v.solicita then 'Publicado local' else 'Borrador' end,autorizado=v.solicita,actualizado_en=now() where f.id=p;
   else update public.perfiles_especiales f set estado='Borrador',autorizado=false,actualizado_en=now() where f.id=p; end if;
  elsif destino='clinica' then
   update mimo_v12_privado.vet_clinicas c set estado=decision where c.perfil_id=p and (decision<>'aprobado' or (c.estado='pendiente' and c.activa and c.solicita and mimo_v12_privado.vet_aprobado(p)));
   if not found then raise exception 'Clínica no pendiente o profesional no aprobado'; end if;
  else
   update mimo_v12_privado.vet_esteticas e set estado=decision from mimo_v12_privado.vet_clinicas c where c.perfil_id=p and e.clinica_id=c.id and (decision<>'aprobado' or (e.estado='pendiente' and e.activa and e.solicita and c.activa and mimo_v12_privado.vet_aprobado(p)));
   if not found then raise exception 'Estética no pendiente o profesional no aprobado'; end if;
  end if;
  insert into mimo_v12_privado.vet_auditoria(perfil_id,actor,accion,nota) values(p,u,destino||':'||decision,nota);
  return jsonb_build_object('ok',true);
 end if;
 raise exception 'Operación inválida';
end $$;
-- Evita publicación por el editor institucional anterior mientras no exista aprobación.
create or replace function mimo_v12_privado.vet_proteger_publicacion()
returns trigger language plpgsql security definer set search_path='' as $$
begin
 if new.estado='Publicado local' and exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=new.id) and not exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=new.id and a.solicita and mimo_v12_privado.vet_aprobado(new.id) and new.tipo='veterinario' and new.autorizado and a.profesional->>'matricula'=new.matricula and a.profesional->>'nombre'=new.nombre and ((a.profesional->>'jurisdiccion')||' · '||(a.profesional->>'entidad'))=new.autoridad and a.profesional->>'pais'=new.pais and a.profesional->>'provincia'=new.provincia and a.profesional->>'localidad'=new.ciudad and a.profesional->>'especies'=new.especies and coalesce(a.profesional->>'cobertura','')=new.zona and coalesce(a.profesional->>'especialidades','')=new.especialidad and coalesce(a.profesional->>'descripcion','')=new.descripcion) then raise exception 'La ficha veterinaria requiere revisión y consentimiento'; end if;
 return new;
end $$;
create trigger vet_proteger_publicacion before update on public.perfiles_especiales for each row execute function mimo_v12_privado.vet_proteger_publicacion();
-- Si se retira un responsable, retirar la ficha del directorio sin borrar sus datos.
create or replace function mimo_v12_privado.vet_retira_responsable()
returns trigger language plpgsql security definer set search_path='' as $
begin
 if exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=old.perfil_id and a.titular=old.usuario_id) then
  update mimo_v12_privado.vet_alta a set estado='suspendido',verificado_en=null,actualizado_en=now() where a.perfil_id=old.perfil_id;
  update public.perfiles_especiales f set estado='Borrador',autorizado=false where f.id=old.perfil_id and f.estado<>'Archivado';
  insert into mimo_v12_privado.vet_auditoria(perfil_id,actor,accion) select old.perfil_id,coalesce(auth.uid(),old.usuario_id),'retirar_responsable';
 end if;
 return old;
end $;
create trigger vet_retira_responsable after delete on mimo_v12_privado.responsables for each row execute function mimo_v12_privado.vet_retira_responsable();
revoke all on function mimo_v12_privado.vet_retira_responsable() from public,anon,authenticated;
create or replace function public.mimo_vet_v1(accion text,datos jsonb default '{}'::jsonb)
returns jsonb language sql set search_path='' as $$ select mimo_v12_privado.vet_operar(accion,datos) $$;
revoke all on function mimo_v12_privado.vet_confirmado(),mimo_v12_privado.vet_admin(),mimo_v12_privado.vet_titular(uuid),mimo_v12_privado.vet_aprobado(uuid),mimo_v12_privado.vet_campos(jsonb,text[]),mimo_v12_privado.vet_completo(jsonb,text[]),mimo_v12_privado.vet_datos(uuid),mimo_v12_privado.vet_operar(text,jsonb),mimo_v12_privado.vet_proteger_publicacion() from public,anon,authenticated;
revoke all on function public.mimo_vet_v1(text,jsonb) from public,anon;
grant execute on function mimo_v12_privado.vet_operar(text,jsonb),public.mimo_vet_v1(text,jsonb) to authenticated;
-- Conserva la API institucional y excluye el circuito veterinario de las operaciones antiguas.
CREATE OR REPLACE FUNCTION mimo_v12_privado.operar(accion text, datos jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
 u uuid := auth.uid();
 correo_actual text;
 admin boolean;
 perfil uuid;
 v_correo text;
 token text;
 inv mimo_v12_privado.invitaciones%rowtype;
 prop mimo_v12_privado.propuestas%rowtype;
 salida jsonb;
begin
 select lower(a.email) into correo_actual from auth.users a
 where a.id=u and a.email_confirmed_at is not null and a.deleted_at is null and a.is_anonymous is not true;
 if u is null or correo_actual is null then raise exception 'Necesitás una cuenta con correo confirmado.'; end if;
 select exists(select 1 from public.permisos p where p.usuario_id=u and p.rol in ('administrador','superadministrador')) into admin;
 if accion in ('crear','listar_admin','revocar','quitar','revisar','crear_ficha') and not admin then raise exception 'Acceso administrativo requerido.'; end if;
 if accion='crear_ficha' then
   insert into public.perfiles_especiales(tipo,nombre,pais,provincia,ciudad,organizacion)
   values(datos->>'tipo',trim(datos->>'nombre'),upper(trim(datos->>'pais')),trim(datos->>'provincia'),trim(datos->>'ciudad'),case when datos->>'tipo'='rescatista' then datos->>'organizacion' else '' end)
   returning id into perfil;
   insert into public.perfiles_especiales_privados(id,contacto,notas) values(perfil,'','');
   return jsonb_build_object('perfil_id',perfil);
 elsif accion='crear' then
   perfil := (datos->>'perfil_id')::uuid; v_correo := lower(trim(datos->>'correo')); token := datos->>'token';
   if v_correo is null or char_length(v_correo)>254 or v_correo !~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+ or token is null or token !~ '^[0-9a-f]{64} then raise exception 'Correo o invitación inválidos.'; end if;
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found then raise exception 'Ficha inexistente o archivada.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Usá el alta veterinaria'; end if;
   update mimo_v12_privado.invitaciones i set revocado_en=now() where i.perfil_id=perfil and i.correo=v_correo and i.usado_en is null and i.revocado_en is null;
   insert into mimo_v12_privado.invitaciones(perfil_id,correo,huella,creado_por) values(perfil,v_correo,sha256(convert_to(token,'UTF8')),u) returning * into inv;
   return jsonb_build_object('id',inv.id,'vence_en',inv.vence_en);
 elsif accion='aceptar' then
   token := datos->>'token';
   if token is null or token !~ '^[0-9a-f]{64} then raise exception 'Invitación inválida.'; end if;
   -- Bloqueo en el mismo orden que crear: primero ficha, luego invitación.
   select i.perfil_id into perfil from mimo_v12_privado.invitaciones i where i.huella=sha256(convert_to(token,'UTF8')) and i.finalidad='responsable';
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found then raise exception 'Invitación inválida, vencida o revocada.'; end if;
   update mimo_v12_privado.invitaciones i set usado_en=now(),usado_por=u
    where i.huella=sha256(convert_to(token,'UTF8')) and i.finalidad='responsable' and i.correo=correo_actual and i.usado_en is null and i.revocado_en is null and i.vence_en>now() returning * into inv;
   if not found then raise exception 'Invitación inválida, vencida, usada, revocada o destinada a otro correo.'; end if;
   insert into mimo_v12_privado.responsables(perfil_id,usuario_id) values(inv.perfil_id,u) on conflict do nothing;
   return jsonb_build_object('perfil_id',inv.perfil_id);
 elsif accion='mis_perfiles' then
   select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'nombre',p.nombre,'tipo',p.tipo,'estado',p.estado,'zona',p.zona,'especies',p.especies,'descripcion',p.descripcion) order by p.nombre),'[]'::jsonb) into salida
   from public.perfiles_especiales p join mimo_v12_privado.responsables r on r.perfil_id=p.id where r.usuario_id=u and p.estado<>'Archivado';
   return salida;
 elsif accion='proponer' then
   perfil := (datos->>'perfil_id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found or not exists(select 1 from mimo_v12_privado.responsables r where r.perfil_id=perfil and r.usuario_id=u) then raise exception 'No administrás esta ficha.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Editá la ficha desde el alta veterinaria'; end if;
   insert into mimo_v12_privado.propuestas(perfil_id,autor_id,zona,especies,descripcion) values(perfil,u,coalesce(datos->>'zona',''),coalesce(datos->>'especies',''),coalesce(datos->>'descripcion',''));
   return jsonb_build_object('ok',true);
 elsif accion='listar_admin' then
   return jsonb_build_object(
    'fichas',(select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'nombre',p.nombre,'tipo',p.tipo,'estado',p.estado) order by p.nombre),'[]'::jsonb) from public.perfiles_especiales p),
    'invitaciones',(select coalesce(jsonb_agg(jsonb_build_object('id',i.id,'perfil_id',i.perfil_id,'nombre',p.nombre,'correo',i.correo,'vence_en',i.vence_en,'estado',case when i.usado_en is not null then 'Usada' when i.revocado_en is not null then 'Revocada' when i.vence_en<=now() then 'Vencida' else 'Pendiente' end) order by i.creado_en desc),'[]'::jsonb) from mimo_v12_privado.invitaciones i join public.perfiles_especiales p on p.id=i.perfil_id where i.finalidad='responsable'),
    'responsables',(select coalesce(jsonb_agg(jsonb_build_object('perfil_id',r.perfil_id,'usuario_id',r.usuario_id,'nombre',p.nombre,'correo',a.email)),'[]'::jsonb) from mimo_v12_privado.responsables r join public.perfiles_especiales p on p.id=r.perfil_id join auth.users a on a.id=r.usuario_id),
    'propuestas',(select coalesce(jsonb_agg(jsonb_build_object('id',s.id,'nombre',p.nombre,'zona',s.zona,'especies',s.especies,'descripcion',s.descripcion,'estado',s.estado) order by s.creado_en desc),'[]'::jsonb) from mimo_v12_privado.propuestas s join public.perfiles_especiales p on p.id=s.perfil_id where s.estado='Pendiente'));
 elsif accion='revocar' then
   update mimo_v12_privado.invitaciones set revocado_en=now() where id=(datos->>'id')::uuid and finalidad='responsable' and usado_en is null and revocado_en is null;
   if not found then raise exception 'La invitación ya no está pendiente.'; end if;
 elsif accion='quitar' then
   perfil := (datos->>'perfil_id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil for update;
   delete from mimo_v12_privado.responsables r where r.perfil_id=perfil and r.usuario_id=(datos->>'usuario_id')::uuid;
   update mimo_v12_privado.invitaciones i set revocado_en=now() where i.perfil_id=perfil and i.usado_en is null and i.revocado_en is null and i.correo=(select lower(a.email) from auth.users a where a.id=(datos->>'usuario_id')::uuid);
   update mimo_v12_privado.propuestas s set estado='Rechazada',revisado_en=now() where s.perfil_id=perfil and s.autor_id=(datos->>'usuario_id')::uuid and s.estado='Pendiente';
 elsif accion='revisar' then
   select s.perfil_id into perfil from mimo_v12_privado.propuestas s where s.id=(datos->>'id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil for update;
   select * into prop from mimo_v12_privado.propuestas s where s.id=(datos->>'id')::uuid and s.estado='Pendiente' for update;
   if not found then raise exception 'Propuesta ya revisada o inexistente.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Revisá la ficha desde el alta veterinaria'; end if;
   if datos->>'decision'='Aprobada' then
     update public.perfiles_especiales p set zona=prop.zona,especies=prop.especies,descripcion=prop.descripcion,actualizado_en=now() where p.id=prop.perfil_id and p.estado<>'Archivado';
     if not found then raise exception 'La ficha está archivada.'; end if;
   elsif datos->>'decision' is distinct from 'Rechazada' then raise exception 'Decisión inválida.'; end if;
   update mimo_v12_privado.propuestas set estado=datos->>'decision',revisado_en=now() where id=prop.id;
 else raise exception 'Operación inválida.';
 end if;
 return jsonb_build_object('ok',true);
end; $function$;
commit;
 or char_length(prof->>'nombre')>100 or char_length(prof->>'matricula')>80 or char_length((prof->>'jurisdiccion')||' · '||(prof->>'entidad'))>180 or char_length(prof->>'provincia')>100 or char_length(prof->>'localidad')>100 or char_length(coalesce(prof->>'cobertura',''))>300 or char_length(prof->>'especies')>300 or char_length(coalesce(prof->>'especialidades',''))>300 then raise exception 'Revisá la extensión de los campos profesionales'; end if;
   if pc and not mimo_v12_privado.vet_completo(clin,array['nombre','direccion','pais','provincia','localidad','servicios']) then raise exception 'Completá la clínica si solicitás publicarla'; end if;
   if pe and (not mimo_v12_privado.vet_completo(est,array['servicios','especies','tamanos','modalidad']) or not mimo_v12_privado.vet_completo(clin,array['nombre','direccion','pais','provincia','localidad'])) then raise exception 'Completá la estética y su establecimiento si solicitás publicarla'; end if;
  end if;
  if coalesce(clin->>'lat','')<>'' or coalesce(clin->>'lng','')<>'' then
   if coalesce(clin->>'lat','') !~ '^-?[0-9]+(\.[0-9]+)?$' or coalesce(clin->>'lng','') !~ '^-?[0-9]+(\.[0-9]+)?$' then raise exception 'Coordenadas inválidas'; end if;
   if abs((clin->>'lat')::numeric)>90 or abs((clin->>'lng')::numeric)>180 then raise exception 'Coordenadas inválidas'; end if;
  end if;
  insert into mimo_v12_privado.vet_personal(perfil_id,datos) values(p,personal) on conflict on constraint vet_personal_pkey do update set datos=excluded.datos;
  update mimo_v12_privado.vet_alta a set profesional=prof,solicita=pp,estado=case when enviar then 'pendiente' else 'borrador' end,verificado_en=null,actualizado_en=now() where a.perfil_id=p;
  -- Solo la ficha gestionada por este flujo pasa a revisión. No borra reservas ni datos históricos.
  update public.perfiles_especiales f set estado='Borrador',autorizado=false,actualizado_en=now() where f.id=p;
  insert into mimo_v12_privado.vet_clinicas(perfil_id,datos,activa,solicita,estado) values(p,clin,tc,pc,case when enviar and pc then 'pendiente' else 'borrador' end) on conflict on constraint vet_clinicas_perfil_id_key do update set datos=excluded.datos,activa=excluded.activa,solicita=excluded.solicita,estado=excluded.estado returning id into cid;
  insert into mimo_v12_privado.vet_esteticas(clinica_id,datos,activa,solicita,estado) values(cid,est,te,pe,case when enviar and pe then 'pendiente' else 'borrador' end) on conflict on constraint vet_esteticas_clinica_id_key do update set datos=excluded.datos,activa=excluded.activa,solicita=excluded.solicita,estado=excluded.estado;
  return mimo_v12_privado.vet_datos(p)||jsonb_build_object('correo',correo);
 elsif accion='revisar' then
  destino:=datos->>'entidad';decision:=datos->>'decision';nota:=btrim(coalesce(datos->>'nota',''));
  if destino not in ('profesional','clinica','estetica') or decision not in ('aprobado','rechazado','suspendido') or char_length(nota) not between 1 and 1200 then raise exception 'Decisión inválida o sin motivo'; end if;
  if v.titular is null or not exists(select 1 from mimo_v12_privado.responsables r where r.perfil_id=p and r.usuario_id=v.titular) or v.titular=u then raise exception 'No se puede revisar esta ficha'; end if;
  if destino='profesional' then
   if decision='aprobado' and (v.estado<>'pendiente' or coalesce((datos->>'matricula_comprobada')::boolean,false) is not true) then raise exception 'Requiere matrícula comprobada y ficha pendiente'; end if;
   prof:=v.profesional;
   update mimo_v12_privado.vet_alta a set estado=decision,verificado_en=case when decision='aprobado' then now() else null end,actualizado_en=now() where a.perfil_id=p;
   if decision='aprobado' then
    update public.perfiles_especiales f set nombre=prof->>'nombre',pais=prof->>'pais',provincia=prof->>'provincia',ciudad=prof->>'localidad',zona=coalesce(prof->>'cobertura',''),especies=prof->>'especies',matricula=prof->>'matricula',autoridad=(prof->>'jurisdiccion')||' · '||(prof->>'entidad'),especialidad=coalesce(prof->>'especialidades',''),descripcion=coalesce(prof->>'descripcion',''),estado=case when v.solicita then 'Publicado local' else 'Borrador' end,autorizado=v.solicita,actualizado_en=now() where f.id=p;
   else update public.perfiles_especiales f set estado='Borrador',autorizado=false,actualizado_en=now() where f.id=p; end if;
  elsif destino='clinica' then
   update mimo_v12_privado.vet_clinicas c set estado=decision where c.perfil_id=p and (decision<>'aprobado' or (c.estado='pendiente' and c.activa and c.solicita and mimo_v12_privado.vet_aprobado(p)));
   if not found then raise exception 'Clínica no pendiente o profesional no aprobado'; end if;
  else
   update mimo_v12_privado.vet_esteticas e set estado=decision from mimo_v12_privado.vet_clinicas c where c.perfil_id=p and e.clinica_id=c.id and (decision<>'aprobado' or (e.estado='pendiente' and e.activa and e.solicita and c.activa and mimo_v12_privado.vet_aprobado(p)));
   if not found then raise exception 'Estética no pendiente o profesional no aprobado'; end if;
  end if;
  insert into mimo_v12_privado.vet_auditoria(perfil_id,actor,accion,nota) values(p,u,destino||':'||decision,nota);
  return jsonb_build_object('ok',true);
 end if;
 raise exception 'Operación inválida';
end $$;
-- Evita publicación por el editor institucional anterior mientras no exista aprobación.
create or replace function mimo_v12_privado.vet_proteger_publicacion()
returns trigger language plpgsql security definer set search_path='' as $$
begin
 if new.estado='Publicado local' and exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=new.id) and not exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=new.id and a.solicita and mimo_v12_privado.vet_aprobado(new.id) and new.tipo='veterinario' and new.autorizado and a.profesional->>'matricula'=new.matricula and a.profesional->>'nombre'=new.nombre and ((a.profesional->>'jurisdiccion')||' · '||(a.profesional->>'entidad'))=new.autoridad and a.profesional->>'pais'=new.pais and a.profesional->>'provincia'=new.provincia and a.profesional->>'localidad'=new.ciudad and a.profesional->>'especies'=new.especies and coalesce(a.profesional->>'cobertura','')=new.zona and coalesce(a.profesional->>'especialidades','')=new.especialidad and coalesce(a.profesional->>'descripcion','')=new.descripcion) then raise exception 'La ficha veterinaria requiere revisión y consentimiento'; end if;
 return new;
end $$;
create trigger vet_proteger_publicacion before update on public.perfiles_especiales for each row execute function mimo_v12_privado.vet_proteger_publicacion();
-- Si se retira un responsable, retirar la ficha del directorio sin borrar sus datos.
create or replace function mimo_v12_privado.vet_retira_responsable()
returns trigger language plpgsql security definer set search_path='' as $
begin
 if exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=old.perfil_id and a.titular=old.usuario_id) then
  update mimo_v12_privado.vet_alta a set estado='suspendido',verificado_en=null,actualizado_en=now() where a.perfil_id=old.perfil_id;
  update public.perfiles_especiales f set estado='Borrador',autorizado=false where f.id=old.perfil_id and f.estado<>'Archivado';
  insert into mimo_v12_privado.vet_auditoria(perfil_id,actor,accion) select old.perfil_id,coalesce(auth.uid(),old.usuario_id),'retirar_responsable';
 end if;
 return old;
end $;
create trigger vet_retira_responsable after delete on mimo_v12_privado.responsables for each row execute function mimo_v12_privado.vet_retira_responsable();
revoke all on function mimo_v12_privado.vet_retira_responsable() from public,anon,authenticated;
create or replace function public.mimo_vet_v1(accion text,datos jsonb default '{}'::jsonb)
returns jsonb language sql set search_path='' as $$ select mimo_v12_privado.vet_operar(accion,datos) $$;
revoke all on function mimo_v12_privado.vet_confirmado(),mimo_v12_privado.vet_admin(),mimo_v12_privado.vet_titular(uuid),mimo_v12_privado.vet_aprobado(uuid),mimo_v12_privado.vet_campos(jsonb,text[]),mimo_v12_privado.vet_completo(jsonb,text[]),mimo_v12_privado.vet_datos(uuid),mimo_v12_privado.vet_operar(text,jsonb),mimo_v12_privado.vet_proteger_publicacion() from public,anon,authenticated;
revoke all on function public.mimo_vet_v1(text,jsonb) from public,anon;
grant execute on function mimo_v12_privado.vet_operar(text,jsonb),public.mimo_vet_v1(text,jsonb) to authenticated;
-- Conserva la API institucional y excluye el circuito veterinario de las operaciones antiguas.
CREATE OR REPLACE FUNCTION mimo_v12_privado.operar(accion text, datos jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
 u uuid := auth.uid();
 correo_actual text;
 admin boolean;
 perfil uuid;
 v_correo text;
 token text;
 inv mimo_v12_privado.invitaciones%rowtype;
 prop mimo_v12_privado.propuestas%rowtype;
 salida jsonb;
begin
 select lower(a.email) into correo_actual from auth.users a
 where a.id=u and a.email_confirmed_at is not null and a.deleted_at is null and a.is_anonymous is not true;
 if u is null or correo_actual is null then raise exception 'Necesitás una cuenta con correo confirmado.'; end if;
 select exists(select 1 from public.permisos p where p.usuario_id=u and p.rol in ('administrador','superadministrador')) into admin;
 if accion in ('crear','listar_admin','revocar','quitar','revisar','crear_ficha') and not admin then raise exception 'Acceso administrativo requerido.'; end if;
 if accion='crear_ficha' then
   insert into public.perfiles_especiales(tipo,nombre,pais,provincia,ciudad,organizacion)
   values(datos->>'tipo',trim(datos->>'nombre'),upper(trim(datos->>'pais')),trim(datos->>'provincia'),trim(datos->>'ciudad'),case when datos->>'tipo'='rescatista' then datos->>'organizacion' else '' end)
   returning id into perfil;
   insert into public.perfiles_especiales_privados(id,contacto,notas) values(perfil,'','');
   return jsonb_build_object('perfil_id',perfil);
 elsif accion='crear' then
   perfil := (datos->>'perfil_id')::uuid; v_correo := lower(trim(datos->>'correo')); token := datos->>'token';
   if v_correo is null or char_length(v_correo)>254 or v_correo !~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+ or token is null or token !~ '^[0-9a-f]{64} then raise exception 'Correo o invitación inválidos.'; end if;
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found then raise exception 'Ficha inexistente o archivada.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Usá el alta veterinaria'; end if;
   update mimo_v12_privado.invitaciones i set revocado_en=now() where i.perfil_id=perfil and i.correo=v_correo and i.usado_en is null and i.revocado_en is null;
   insert into mimo_v12_privado.invitaciones(perfil_id,correo,huella,creado_por) values(perfil,v_correo,sha256(convert_to(token,'UTF8')),u) returning * into inv;
   return jsonb_build_object('id',inv.id,'vence_en',inv.vence_en);
 elsif accion='aceptar' then
   token := datos->>'token';
   if token is null or token !~ '^[0-9a-f]{64} then raise exception 'Invitación inválida.'; end if;
   -- Bloqueo en el mismo orden que crear: primero ficha, luego invitación.
   select i.perfil_id into perfil from mimo_v12_privado.invitaciones i where i.huella=sha256(convert_to(token,'UTF8')) and i.finalidad='responsable';
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found then raise exception 'Invitación inválida, vencida o revocada.'; end if;
   update mimo_v12_privado.invitaciones i set usado_en=now(),usado_por=u
    where i.huella=sha256(convert_to(token,'UTF8')) and i.finalidad='responsable' and i.correo=correo_actual and i.usado_en is null and i.revocado_en is null and i.vence_en>now() returning * into inv;
   if not found then raise exception 'Invitación inválida, vencida, usada, revocada o destinada a otro correo.'; end if;
   insert into mimo_v12_privado.responsables(perfil_id,usuario_id) values(inv.perfil_id,u) on conflict do nothing;
   return jsonb_build_object('perfil_id',inv.perfil_id);
 elsif accion='mis_perfiles' then
   select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'nombre',p.nombre,'tipo',p.tipo,'estado',p.estado,'zona',p.zona,'especies',p.especies,'descripcion',p.descripcion) order by p.nombre),'[]'::jsonb) into salida
   from public.perfiles_especiales p join mimo_v12_privado.responsables r on r.perfil_id=p.id where r.usuario_id=u and p.estado<>'Archivado';
   return salida;
 elsif accion='proponer' then
   perfil := (datos->>'perfil_id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found or not exists(select 1 from mimo_v12_privado.responsables r where r.perfil_id=perfil and r.usuario_id=u) then raise exception 'No administrás esta ficha.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Editá la ficha desde el alta veterinaria'; end if;
   insert into mimo_v12_privado.propuestas(perfil_id,autor_id,zona,especies,descripcion) values(perfil,u,coalesce(datos->>'zona',''),coalesce(datos->>'especies',''),coalesce(datos->>'descripcion',''));
   return jsonb_build_object('ok',true);
 elsif accion='listar_admin' then
   return jsonb_build_object(
    'fichas',(select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'nombre',p.nombre,'tipo',p.tipo,'estado',p.estado) order by p.nombre),'[]'::jsonb) from public.perfiles_especiales p),
    'invitaciones',(select coalesce(jsonb_agg(jsonb_build_object('id',i.id,'perfil_id',i.perfil_id,'nombre',p.nombre,'correo',i.correo,'vence_en',i.vence_en,'estado',case when i.usado_en is not null then 'Usada' when i.revocado_en is not null then 'Revocada' when i.vence_en<=now() then 'Vencida' else 'Pendiente' end) order by i.creado_en desc),'[]'::jsonb) from mimo_v12_privado.invitaciones i join public.perfiles_especiales p on p.id=i.perfil_id where i.finalidad='responsable'),
    'responsables',(select coalesce(jsonb_agg(jsonb_build_object('perfil_id',r.perfil_id,'usuario_id',r.usuario_id,'nombre',p.nombre,'correo',a.email)),'[]'::jsonb) from mimo_v12_privado.responsables r join public.perfiles_especiales p on p.id=r.perfil_id join auth.users a on a.id=r.usuario_id),
    'propuestas',(select coalesce(jsonb_agg(jsonb_build_object('id',s.id,'nombre',p.nombre,'zona',s.zona,'especies',s.especies,'descripcion',s.descripcion,'estado',s.estado) order by s.creado_en desc),'[]'::jsonb) from mimo_v12_privado.propuestas s join public.perfiles_especiales p on p.id=s.perfil_id where s.estado='Pendiente'));
 elsif accion='revocar' then
   update mimo_v12_privado.invitaciones set revocado_en=now() where id=(datos->>'id')::uuid and finalidad='responsable' and usado_en is null and revocado_en is null;
   if not found then raise exception 'La invitación ya no está pendiente.'; end if;
 elsif accion='quitar' then
   perfil := (datos->>'perfil_id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil for update;
   delete from mimo_v12_privado.responsables r where r.perfil_id=perfil and r.usuario_id=(datos->>'usuario_id')::uuid;
   update mimo_v12_privado.invitaciones i set revocado_en=now() where i.perfil_id=perfil and i.usado_en is null and i.revocado_en is null and i.correo=(select lower(a.email) from auth.users a where a.id=(datos->>'usuario_id')::uuid);
   update mimo_v12_privado.propuestas s set estado='Rechazada',revisado_en=now() where s.perfil_id=perfil and s.autor_id=(datos->>'usuario_id')::uuid and s.estado='Pendiente';
 elsif accion='revisar' then
   select s.perfil_id into perfil from mimo_v12_privado.propuestas s where s.id=(datos->>'id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil for update;
   select * into prop from mimo_v12_privado.propuestas s where s.id=(datos->>'id')::uuid and s.estado='Pendiente' for update;
   if not found then raise exception 'Propuesta ya revisada o inexistente.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Revisá la ficha desde el alta veterinaria'; end if;
   if datos->>'decision'='Aprobada' then
     update public.perfiles_especiales p set zona=prop.zona,especies=prop.especies,descripcion=prop.descripcion,actualizado_en=now() where p.id=prop.perfil_id and p.estado<>'Archivado';
     if not found then raise exception 'La ficha está archivada.'; end if;
   elsif datos->>'decision' is distinct from 'Rechazada' then raise exception 'Decisión inválida.'; end if;
   update mimo_v12_privado.propuestas set estado=datos->>'decision',revisado_en=now() where id=prop.id;
 else raise exception 'Operación inválida.';
 end if;
 return jsonb_build_object('ok',true);
end; $function$;
commit;
) then raise exception 'Completá la estética y su establecimiento si solicitás publicarla'; end if;
  end if;
  if coalesce(clin->>'lat','')<>'' or coalesce(clin->>'lng','')<>'' then
   if coalesce(clin->>'lat','') !~ '^-?[0-9]+(\.[0-9]+)?$' or coalesce(clin->>'lng','') !~ '^-?[0-9]+(\.[0-9]+)?$' then raise exception 'Coordenadas inválidas'; end if;
   if abs((clin->>'lat')::numeric)>90 or abs((clin->>'lng')::numeric)>180 then raise exception 'Coordenadas inválidas'; end if;
  end if;
  insert into mimo_v12_privado.vet_personal(perfil_id,datos) values(p,personal) on conflict on constraint vet_personal_pkey do update set datos=excluded.datos;
  update mimo_v12_privado.vet_alta a set profesional=prof,solicita=pp,estado=case when enviar then 'pendiente' else 'borrador' end,verificado_en=null,actualizado_en=now() where a.perfil_id=p;
  -- Solo la ficha gestionada por este flujo pasa a revisión. No borra reservas ni datos históricos.
  update public.perfiles_especiales f set estado='Borrador',autorizado=false,actualizado_en=now() where f.id=p;
  insert into mimo_v12_privado.vet_clinicas(perfil_id,datos,activa,solicita,estado) values(p,clin,tc,pc,case when enviar and pc then 'pendiente' else 'borrador' end) on conflict on constraint vet_clinicas_perfil_id_key do update set datos=excluded.datos,activa=excluded.activa,solicita=excluded.solicita,estado=excluded.estado returning id into cid;
  insert into mimo_v12_privado.vet_esteticas(clinica_id,datos,activa,solicita,estado) values(cid,est,te,pe,case when enviar and pe then 'pendiente' else 'borrador' end) on conflict on constraint vet_esteticas_clinica_id_key do update set datos=excluded.datos,activa=excluded.activa,solicita=excluded.solicita,estado=excluded.estado;
  return mimo_v12_privado.vet_datos(p)||jsonb_build_object('correo',correo);
 elsif accion='revisar' then
  destino:=datos->>'entidad';decision:=datos->>'decision';nota:=btrim(coalesce(datos->>'nota',''));
  if destino not in ('profesional','clinica','estetica') or decision not in ('aprobado','rechazado','suspendido') or char_length(nota) not between 1 and 1200 then raise exception 'Decisión inválida o sin motivo'; end if;
  if v.titular is null or not exists(select 1 from mimo_v12_privado.responsables r where r.perfil_id=p and r.usuario_id=v.titular) or v.titular=u then raise exception 'No se puede revisar esta ficha'; end if;
  if destino='profesional' then
   if decision='aprobado' and (v.estado<>'pendiente' or coalesce((datos->>'matricula_comprobada')::boolean,false) is not true) then raise exception 'Requiere matrícula comprobada y ficha pendiente'; end if;
   prof:=v.profesional;
   update mimo_v12_privado.vet_alta a set estado=decision,verificado_en=case when decision='aprobado' then now() else null end,actualizado_en=now() where a.perfil_id=p;
   if decision='aprobado' then
    update public.perfiles_especiales f set nombre=prof->>'nombre',pais=prof->>'pais',provincia=prof->>'provincia',ciudad=prof->>'localidad',zona=coalesce(prof->>'cobertura',''),especies=prof->>'especies',matricula=prof->>'matricula',autoridad=(prof->>'jurisdiccion')||' · '||(prof->>'entidad'),especialidad=coalesce(prof->>'especialidades',''),descripcion=coalesce(prof->>'descripcion',''),estado=case when v.solicita then 'Publicado local' else 'Borrador' end,autorizado=v.solicita,actualizado_en=now() where f.id=p;
   else update public.perfiles_especiales f set estado='Borrador',autorizado=false,actualizado_en=now() where f.id=p; end if;
  elsif destino='clinica' then
   update mimo_v12_privado.vet_clinicas c set estado=decision where c.perfil_id=p and (decision<>'aprobado' or (c.estado='pendiente' and c.activa and c.solicita and mimo_v12_privado.vet_aprobado(p)));
   if not found then raise exception 'Clínica no pendiente o profesional no aprobado'; end if;
  else
   update mimo_v12_privado.vet_esteticas e set estado=decision from mimo_v12_privado.vet_clinicas c where c.perfil_id=p and e.clinica_id=c.id and (decision<>'aprobado' or (e.estado='pendiente' and e.activa and e.solicita and c.activa and mimo_v12_privado.vet_aprobado(p)));
   if not found then raise exception 'Estética no pendiente o profesional no aprobado'; end if;
  end if;
  insert into mimo_v12_privado.vet_auditoria(perfil_id,actor,accion,nota) values(p,u,destino||':'||decision,nota);
  return jsonb_build_object('ok',true);
 end if;
 raise exception 'Operación inválida';
end $$;
-- Evita publicación por el editor institucional anterior mientras no exista aprobación.
create or replace function mimo_v12_privado.vet_proteger_publicacion()
returns trigger language plpgsql security definer set search_path='' as $$
begin
 if new.estado='Publicado local' and exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=new.id) and not exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=new.id and a.solicita and mimo_v12_privado.vet_aprobado(new.id) and new.tipo='veterinario' and new.autorizado and a.profesional->>'matricula'=new.matricula and a.profesional->>'nombre'=new.nombre and ((a.profesional->>'jurisdiccion')||' · '||(a.profesional->>'entidad'))=new.autoridad and a.profesional->>'pais'=new.pais and a.profesional->>'provincia'=new.provincia and a.profesional->>'localidad'=new.ciudad and a.profesional->>'especies'=new.especies and coalesce(a.profesional->>'cobertura','')=new.zona and coalesce(a.profesional->>'especialidades','')=new.especialidad and coalesce(a.profesional->>'descripcion','')=new.descripcion) then raise exception 'La ficha veterinaria requiere revisión y consentimiento'; end if;
 return new;
end $$;
create trigger vet_proteger_publicacion before update on public.perfiles_especiales for each row execute function mimo_v12_privado.vet_proteger_publicacion();
-- Si se retira un responsable, retirar la ficha del directorio sin borrar sus datos.
create or replace function mimo_v12_privado.vet_retira_responsable()
returns trigger language plpgsql security definer set search_path='' as $
begin
 if exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=old.perfil_id and a.titular=old.usuario_id) then
  update mimo_v12_privado.vet_alta a set estado='suspendido',verificado_en=null,actualizado_en=now() where a.perfil_id=old.perfil_id;
  update public.perfiles_especiales f set estado='Borrador',autorizado=false where f.id=old.perfil_id and f.estado<>'Archivado';
  insert into mimo_v12_privado.vet_auditoria(perfil_id,actor,accion) select old.perfil_id,coalesce(auth.uid(),old.usuario_id),'retirar_responsable';
 end if;
 return old;
end $;
create trigger vet_retira_responsable after delete on mimo_v12_privado.responsables for each row execute function mimo_v12_privado.vet_retira_responsable();
revoke all on function mimo_v12_privado.vet_retira_responsable() from public,anon,authenticated;
create or replace function public.mimo_vet_v1(accion text,datos jsonb default '{}'::jsonb)
returns jsonb language sql set search_path='' as $$ select mimo_v12_privado.vet_operar(accion,datos) $$;
revoke all on function mimo_v12_privado.vet_confirmado(),mimo_v12_privado.vet_admin(),mimo_v12_privado.vet_titular(uuid),mimo_v12_privado.vet_aprobado(uuid),mimo_v12_privado.vet_campos(jsonb,text[]),mimo_v12_privado.vet_completo(jsonb,text[]),mimo_v12_privado.vet_datos(uuid),mimo_v12_privado.vet_operar(text,jsonb),mimo_v12_privado.vet_proteger_publicacion() from public,anon,authenticated;
revoke all on function public.mimo_vet_v1(text,jsonb) from public,anon;
grant execute on function mimo_v12_privado.vet_operar(text,jsonb),public.mimo_vet_v1(text,jsonb) to authenticated;
-- Conserva la API institucional y excluye el circuito veterinario de las operaciones antiguas.
CREATE OR REPLACE FUNCTION mimo_v12_privado.operar(accion text, datos jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
 u uuid := auth.uid();
 correo_actual text;
 admin boolean;
 perfil uuid;
 v_correo text;
 token text;
 inv mimo_v12_privado.invitaciones%rowtype;
 prop mimo_v12_privado.propuestas%rowtype;
 salida jsonb;
begin
 select lower(a.email) into correo_actual from auth.users a
 where a.id=u and a.email_confirmed_at is not null and a.deleted_at is null and a.is_anonymous is not true;
 if u is null or correo_actual is null then raise exception 'Necesitás una cuenta con correo confirmado.'; end if;
 select exists(select 1 from public.permisos p where p.usuario_id=u and p.rol in ('administrador','superadministrador')) into admin;
 if accion in ('crear','listar_admin','revocar','quitar','revisar','crear_ficha') and not admin then raise exception 'Acceso administrativo requerido.'; end if;
 if accion='crear_ficha' then
   insert into public.perfiles_especiales(tipo,nombre,pais,provincia,ciudad,organizacion)
   values(datos->>'tipo',trim(datos->>'nombre'),upper(trim(datos->>'pais')),trim(datos->>'provincia'),trim(datos->>'ciudad'),case when datos->>'tipo'='rescatista' then datos->>'organizacion' else '' end)
   returning id into perfil;
   insert into public.perfiles_especiales_privados(id,contacto,notas) values(perfil,'','');
   return jsonb_build_object('perfil_id',perfil);
 elsif accion='crear' then
   perfil := (datos->>'perfil_id')::uuid; v_correo := lower(trim(datos->>'correo')); token := datos->>'token';
   if v_correo is null or char_length(v_correo)>254 or v_correo !~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+ or token is null or token !~ '^[0-9a-f]{64} then raise exception 'Correo o invitación inválidos.'; end if;
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found then raise exception 'Ficha inexistente o archivada.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Usá el alta veterinaria'; end if;
   update mimo_v12_privado.invitaciones i set revocado_en=now() where i.perfil_id=perfil and i.correo=v_correo and i.usado_en is null and i.revocado_en is null;
   insert into mimo_v12_privado.invitaciones(perfil_id,correo,huella,creado_por) values(perfil,v_correo,sha256(convert_to(token,'UTF8')),u) returning * into inv;
   return jsonb_build_object('id',inv.id,'vence_en',inv.vence_en);
 elsif accion='aceptar' then
   token := datos->>'token';
   if token is null or token !~ '^[0-9a-f]{64} then raise exception 'Invitación inválida.'; end if;
   -- Bloqueo en el mismo orden que crear: primero ficha, luego invitación.
   select i.perfil_id into perfil from mimo_v12_privado.invitaciones i where i.huella=sha256(convert_to(token,'UTF8')) and i.finalidad='responsable';
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found then raise exception 'Invitación inválida, vencida o revocada.'; end if;
   update mimo_v12_privado.invitaciones i set usado_en=now(),usado_por=u
    where i.huella=sha256(convert_to(token,'UTF8')) and i.finalidad='responsable' and i.correo=correo_actual and i.usado_en is null and i.revocado_en is null and i.vence_en>now() returning * into inv;
   if not found then raise exception 'Invitación inválida, vencida, usada, revocada o destinada a otro correo.'; end if;
   insert into mimo_v12_privado.responsables(perfil_id,usuario_id) values(inv.perfil_id,u) on conflict do nothing;
   return jsonb_build_object('perfil_id',inv.perfil_id);
 elsif accion='mis_perfiles' then
   select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'nombre',p.nombre,'tipo',p.tipo,'estado',p.estado,'zona',p.zona,'especies',p.especies,'descripcion',p.descripcion) order by p.nombre),'[]'::jsonb) into salida
   from public.perfiles_especiales p join mimo_v12_privado.responsables r on r.perfil_id=p.id where r.usuario_id=u and p.estado<>'Archivado';
   return salida;
 elsif accion='proponer' then
   perfil := (datos->>'perfil_id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found or not exists(select 1 from mimo_v12_privado.responsables r where r.perfil_id=perfil and r.usuario_id=u) then raise exception 'No administrás esta ficha.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Editá la ficha desde el alta veterinaria'; end if;
   insert into mimo_v12_privado.propuestas(perfil_id,autor_id,zona,especies,descripcion) values(perfil,u,coalesce(datos->>'zona',''),coalesce(datos->>'especies',''),coalesce(datos->>'descripcion',''));
   return jsonb_build_object('ok',true);
 elsif accion='listar_admin' then
   return jsonb_build_object(
    'fichas',(select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'nombre',p.nombre,'tipo',p.tipo,'estado',p.estado) order by p.nombre),'[]'::jsonb) from public.perfiles_especiales p),
    'invitaciones',(select coalesce(jsonb_agg(jsonb_build_object('id',i.id,'perfil_id',i.perfil_id,'nombre',p.nombre,'correo',i.correo,'vence_en',i.vence_en,'estado',case when i.usado_en is not null then 'Usada' when i.revocado_en is not null then 'Revocada' when i.vence_en<=now() then 'Vencida' else 'Pendiente' end) order by i.creado_en desc),'[]'::jsonb) from mimo_v12_privado.invitaciones i join public.perfiles_especiales p on p.id=i.perfil_id where i.finalidad='responsable'),
    'responsables',(select coalesce(jsonb_agg(jsonb_build_object('perfil_id',r.perfil_id,'usuario_id',r.usuario_id,'nombre',p.nombre,'correo',a.email)),'[]'::jsonb) from mimo_v12_privado.responsables r join public.perfiles_especiales p on p.id=r.perfil_id join auth.users a on a.id=r.usuario_id),
    'propuestas',(select coalesce(jsonb_agg(jsonb_build_object('id',s.id,'nombre',p.nombre,'zona',s.zona,'especies',s.especies,'descripcion',s.descripcion,'estado',s.estado) order by s.creado_en desc),'[]'::jsonb) from mimo_v12_privado.propuestas s join public.perfiles_especiales p on p.id=s.perfil_id where s.estado='Pendiente'));
 elsif accion='revocar' then
   update mimo_v12_privado.invitaciones set revocado_en=now() where id=(datos->>'id')::uuid and finalidad='responsable' and usado_en is null and revocado_en is null;
   if not found then raise exception 'La invitación ya no está pendiente.'; end if;
 elsif accion='quitar' then
   perfil := (datos->>'perfil_id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil for update;
   delete from mimo_v12_privado.responsables r where r.perfil_id=perfil and r.usuario_id=(datos->>'usuario_id')::uuid;
   update mimo_v12_privado.invitaciones i set revocado_en=now() where i.perfil_id=perfil and i.usado_en is null and i.revocado_en is null and i.correo=(select lower(a.email) from auth.users a where a.id=(datos->>'usuario_id')::uuid);
   update mimo_v12_privado.propuestas s set estado='Rechazada',revisado_en=now() where s.perfil_id=perfil and s.autor_id=(datos->>'usuario_id')::uuid and s.estado='Pendiente';
 elsif accion='revisar' then
   select s.perfil_id into perfil from mimo_v12_privado.propuestas s where s.id=(datos->>'id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil for update;
   select * into prop from mimo_v12_privado.propuestas s where s.id=(datos->>'id')::uuid and s.estado='Pendiente' for update;
   if not found then raise exception 'Propuesta ya revisada o inexistente.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Revisá la ficha desde el alta veterinaria'; end if;
   if datos->>'decision'='Aprobada' then
     update public.perfiles_especiales p set zona=prop.zona,especies=prop.especies,descripcion=prop.descripcion,actualizado_en=now() where p.id=prop.perfil_id and p.estado<>'Archivado';
     if not found then raise exception 'La ficha está archivada.'; end if;
   elsif datos->>'decision' is distinct from 'Rechazada' then raise exception 'Decisión inválida.'; end if;
   update mimo_v12_privado.propuestas set estado=datos->>'decision',revisado_en=now() where id=prop.id;
 else raise exception 'Operación inválida.';
 end if;
 return jsonb_build_object('ok',true);
end; $function$;
commit;
 or prof->>'pais' !~ '^[A-Z]{2} or char_length(prof->>'nombre')>100 or char_length(prof->>'matricula')>80 or char_length((prof->>'jurisdiccion')||' · '||(prof->>'entidad'))>180 or char_length(prof->>'provincia')>100 or char_length(prof->>'localidad')>100 or char_length(coalesce(prof->>'cobertura',''))>300 or char_length(prof->>'especies')>300 or char_length(coalesce(prof->>'especialidades',''))>300 then raise exception 'Revisá la extensión de los campos profesionales'; end if;
   if pc and not mimo_v12_privado.vet_completo(clin,array['nombre','direccion','pais','provincia','localidad','servicios']) then raise exception 'Completá la clínica si solicitás publicarla'; end if;
   if pe and (not mimo_v12_privado.vet_completo(est,array['servicios','especies','tamanos','modalidad']) or not mimo_v12_privado.vet_completo(clin,array['nombre','direccion','pais','provincia','localidad'])) then raise exception 'Completá la estética y su establecimiento si solicitás publicarla'; end if;
  end if;
  if coalesce(clin->>'lat','')<>'' or coalesce(clin->>'lng','')<>'' then
   if coalesce(clin->>'lat','') !~ '^-?[0-9]+(\.[0-9]+)?$' or coalesce(clin->>'lng','') !~ '^-?[0-9]+(\.[0-9]+)?$' then raise exception 'Coordenadas inválidas'; end if;
   if abs((clin->>'lat')::numeric)>90 or abs((clin->>'lng')::numeric)>180 then raise exception 'Coordenadas inválidas'; end if;
  end if;
  insert into mimo_v12_privado.vet_personal(perfil_id,datos) values(p,personal) on conflict on constraint vet_personal_pkey do update set datos=excluded.datos;
  update mimo_v12_privado.vet_alta a set profesional=prof,solicita=pp,estado=case when enviar then 'pendiente' else 'borrador' end,verificado_en=null,actualizado_en=now() where a.perfil_id=p;
  -- Solo la ficha gestionada por este flujo pasa a revisión. No borra reservas ni datos históricos.
  update public.perfiles_especiales f set estado='Borrador',autorizado=false,actualizado_en=now() where f.id=p;
  insert into mimo_v12_privado.vet_clinicas(perfil_id,datos,activa,solicita,estado) values(p,clin,tc,pc,case when enviar and pc then 'pendiente' else 'borrador' end) on conflict on constraint vet_clinicas_perfil_id_key do update set datos=excluded.datos,activa=excluded.activa,solicita=excluded.solicita,estado=excluded.estado returning id into cid;
  insert into mimo_v12_privado.vet_esteticas(clinica_id,datos,activa,solicita,estado) values(cid,est,te,pe,case when enviar and pe then 'pendiente' else 'borrador' end) on conflict on constraint vet_esteticas_clinica_id_key do update set datos=excluded.datos,activa=excluded.activa,solicita=excluded.solicita,estado=excluded.estado;
  return mimo_v12_privado.vet_datos(p)||jsonb_build_object('correo',correo);
 elsif accion='revisar' then
  destino:=datos->>'entidad';decision:=datos->>'decision';nota:=btrim(coalesce(datos->>'nota',''));
  if destino not in ('profesional','clinica','estetica') or decision not in ('aprobado','rechazado','suspendido') or char_length(nota) not between 1 and 1200 then raise exception 'Decisión inválida o sin motivo'; end if;
  if v.titular is null or not exists(select 1 from mimo_v12_privado.responsables r where r.perfil_id=p and r.usuario_id=v.titular) or v.titular=u then raise exception 'No se puede revisar esta ficha'; end if;
  if destino='profesional' then
   if decision='aprobado' and (v.estado<>'pendiente' or coalesce((datos->>'matricula_comprobada')::boolean,false) is not true) then raise exception 'Requiere matrícula comprobada y ficha pendiente'; end if;
   prof:=v.profesional;
   update mimo_v12_privado.vet_alta a set estado=decision,verificado_en=case when decision='aprobado' then now() else null end,actualizado_en=now() where a.perfil_id=p;
   if decision='aprobado' then
    update public.perfiles_especiales f set nombre=prof->>'nombre',pais=prof->>'pais',provincia=prof->>'provincia',ciudad=prof->>'localidad',zona=coalesce(prof->>'cobertura',''),especies=prof->>'especies',matricula=prof->>'matricula',autoridad=(prof->>'jurisdiccion')||' · '||(prof->>'entidad'),especialidad=coalesce(prof->>'especialidades',''),descripcion=coalesce(prof->>'descripcion',''),estado=case when v.solicita then 'Publicado local' else 'Borrador' end,autorizado=v.solicita,actualizado_en=now() where f.id=p;
   else update public.perfiles_especiales f set estado='Borrador',autorizado=false,actualizado_en=now() where f.id=p; end if;
  elsif destino='clinica' then
   update mimo_v12_privado.vet_clinicas c set estado=decision where c.perfil_id=p and (decision<>'aprobado' or (c.estado='pendiente' and c.activa and c.solicita and mimo_v12_privado.vet_aprobado(p)));
   if not found then raise exception 'Clínica no pendiente o profesional no aprobado'; end if;
  else
   update mimo_v12_privado.vet_esteticas e set estado=decision from mimo_v12_privado.vet_clinicas c where c.perfil_id=p and e.clinica_id=c.id and (decision<>'aprobado' or (e.estado='pendiente' and e.activa and e.solicita and c.activa and mimo_v12_privado.vet_aprobado(p)));
   if not found then raise exception 'Estética no pendiente o profesional no aprobado'; end if;
  end if;
  insert into mimo_v12_privado.vet_auditoria(perfil_id,actor,accion,nota) values(p,u,destino||':'||decision,nota);
  return jsonb_build_object('ok',true);
 end if;
 raise exception 'Operación inválida';
end $$;
-- Evita publicación por el editor institucional anterior mientras no exista aprobación.
create or replace function mimo_v12_privado.vet_proteger_publicacion()
returns trigger language plpgsql security definer set search_path='' as $$
begin
 if new.estado='Publicado local' and exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=new.id) and not exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=new.id and a.solicita and mimo_v12_privado.vet_aprobado(new.id) and new.tipo='veterinario' and new.autorizado and a.profesional->>'matricula'=new.matricula and a.profesional->>'nombre'=new.nombre and ((a.profesional->>'jurisdiccion')||' · '||(a.profesional->>'entidad'))=new.autoridad and a.profesional->>'pais'=new.pais and a.profesional->>'provincia'=new.provincia and a.profesional->>'localidad'=new.ciudad and a.profesional->>'especies'=new.especies and coalesce(a.profesional->>'cobertura','')=new.zona and coalesce(a.profesional->>'especialidades','')=new.especialidad and coalesce(a.profesional->>'descripcion','')=new.descripcion) then raise exception 'La ficha veterinaria requiere revisión y consentimiento'; end if;
 return new;
end $$;
create trigger vet_proteger_publicacion before update on public.perfiles_especiales for each row execute function mimo_v12_privado.vet_proteger_publicacion();
-- Si se retira un responsable, retirar la ficha del directorio sin borrar sus datos.
create or replace function mimo_v12_privado.vet_retira_responsable()
returns trigger language plpgsql security definer set search_path='' as $
begin
 if exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=old.perfil_id and a.titular=old.usuario_id) then
  update mimo_v12_privado.vet_alta a set estado='suspendido',verificado_en=null,actualizado_en=now() where a.perfil_id=old.perfil_id;
  update public.perfiles_especiales f set estado='Borrador',autorizado=false where f.id=old.perfil_id and f.estado<>'Archivado';
  insert into mimo_v12_privado.vet_auditoria(perfil_id,actor,accion) select old.perfil_id,coalesce(auth.uid(),old.usuario_id),'retirar_responsable';
 end if;
 return old;
end $;
create trigger vet_retira_responsable after delete on mimo_v12_privado.responsables for each row execute function mimo_v12_privado.vet_retira_responsable();
revoke all on function mimo_v12_privado.vet_retira_responsable() from public,anon,authenticated;
create or replace function public.mimo_vet_v1(accion text,datos jsonb default '{}'::jsonb)
returns jsonb language sql set search_path='' as $$ select mimo_v12_privado.vet_operar(accion,datos) $$;
revoke all on function mimo_v12_privado.vet_confirmado(),mimo_v12_privado.vet_admin(),mimo_v12_privado.vet_titular(uuid),mimo_v12_privado.vet_aprobado(uuid),mimo_v12_privado.vet_campos(jsonb,text[]),mimo_v12_privado.vet_completo(jsonb,text[]),mimo_v12_privado.vet_datos(uuid),mimo_v12_privado.vet_operar(text,jsonb),mimo_v12_privado.vet_proteger_publicacion() from public,anon,authenticated;
revoke all on function public.mimo_vet_v1(text,jsonb) from public,anon;
grant execute on function mimo_v12_privado.vet_operar(text,jsonb),public.mimo_vet_v1(text,jsonb) to authenticated;
-- Conserva la API institucional y excluye el circuito veterinario de las operaciones antiguas.
CREATE OR REPLACE FUNCTION mimo_v12_privado.operar(accion text, datos jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
 u uuid := auth.uid();
 correo_actual text;
 admin boolean;
 perfil uuid;
 v_correo text;
 token text;
 inv mimo_v12_privado.invitaciones%rowtype;
 prop mimo_v12_privado.propuestas%rowtype;
 salida jsonb;
begin
 select lower(a.email) into correo_actual from auth.users a
 where a.id=u and a.email_confirmed_at is not null and a.deleted_at is null and a.is_anonymous is not true;
 if u is null or correo_actual is null then raise exception 'Necesitás una cuenta con correo confirmado.'; end if;
 select exists(select 1 from public.permisos p where p.usuario_id=u and p.rol in ('administrador','superadministrador')) into admin;
 if accion in ('crear','listar_admin','revocar','quitar','revisar','crear_ficha') and not admin then raise exception 'Acceso administrativo requerido.'; end if;
 if accion='crear_ficha' then
   insert into public.perfiles_especiales(tipo,nombre,pais,provincia,ciudad,organizacion)
   values(datos->>'tipo',trim(datos->>'nombre'),upper(trim(datos->>'pais')),trim(datos->>'provincia'),trim(datos->>'ciudad'),case when datos->>'tipo'='rescatista' then datos->>'organizacion' else '' end)
   returning id into perfil;
   insert into public.perfiles_especiales_privados(id,contacto,notas) values(perfil,'','');
   return jsonb_build_object('perfil_id',perfil);
 elsif accion='crear' then
   perfil := (datos->>'perfil_id')::uuid; v_correo := lower(trim(datos->>'correo')); token := datos->>'token';
   if v_correo is null or char_length(v_correo)>254 or v_correo !~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+ or token is null or token !~ '^[0-9a-f]{64} then raise exception 'Correo o invitación inválidos.'; end if;
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found then raise exception 'Ficha inexistente o archivada.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Usá el alta veterinaria'; end if;
   update mimo_v12_privado.invitaciones i set revocado_en=now() where i.perfil_id=perfil and i.correo=v_correo and i.usado_en is null and i.revocado_en is null;
   insert into mimo_v12_privado.invitaciones(perfil_id,correo,huella,creado_por) values(perfil,v_correo,sha256(convert_to(token,'UTF8')),u) returning * into inv;
   return jsonb_build_object('id',inv.id,'vence_en',inv.vence_en);
 elsif accion='aceptar' then
   token := datos->>'token';
   if token is null or token !~ '^[0-9a-f]{64} then raise exception 'Invitación inválida.'; end if;
   -- Bloqueo en el mismo orden que crear: primero ficha, luego invitación.
   select i.perfil_id into perfil from mimo_v12_privado.invitaciones i where i.huella=sha256(convert_to(token,'UTF8')) and i.finalidad='responsable';
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found then raise exception 'Invitación inválida, vencida o revocada.'; end if;
   update mimo_v12_privado.invitaciones i set usado_en=now(),usado_por=u
    where i.huella=sha256(convert_to(token,'UTF8')) and i.finalidad='responsable' and i.correo=correo_actual and i.usado_en is null and i.revocado_en is null and i.vence_en>now() returning * into inv;
   if not found then raise exception 'Invitación inválida, vencida, usada, revocada o destinada a otro correo.'; end if;
   insert into mimo_v12_privado.responsables(perfil_id,usuario_id) values(inv.perfil_id,u) on conflict do nothing;
   return jsonb_build_object('perfil_id',inv.perfil_id);
 elsif accion='mis_perfiles' then
   select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'nombre',p.nombre,'tipo',p.tipo,'estado',p.estado,'zona',p.zona,'especies',p.especies,'descripcion',p.descripcion) order by p.nombre),'[]'::jsonb) into salida
   from public.perfiles_especiales p join mimo_v12_privado.responsables r on r.perfil_id=p.id where r.usuario_id=u and p.estado<>'Archivado';
   return salida;
 elsif accion='proponer' then
   perfil := (datos->>'perfil_id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found or not exists(select 1 from mimo_v12_privado.responsables r where r.perfil_id=perfil and r.usuario_id=u) then raise exception 'No administrás esta ficha.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Editá la ficha desde el alta veterinaria'; end if;
   insert into mimo_v12_privado.propuestas(perfil_id,autor_id,zona,especies,descripcion) values(perfil,u,coalesce(datos->>'zona',''),coalesce(datos->>'especies',''),coalesce(datos->>'descripcion',''));
   return jsonb_build_object('ok',true);
 elsif accion='listar_admin' then
   return jsonb_build_object(
    'fichas',(select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'nombre',p.nombre,'tipo',p.tipo,'estado',p.estado) order by p.nombre),'[]'::jsonb) from public.perfiles_especiales p),
    'invitaciones',(select coalesce(jsonb_agg(jsonb_build_object('id',i.id,'perfil_id',i.perfil_id,'nombre',p.nombre,'correo',i.correo,'vence_en',i.vence_en,'estado',case when i.usado_en is not null then 'Usada' when i.revocado_en is not null then 'Revocada' when i.vence_en<=now() then 'Vencida' else 'Pendiente' end) order by i.creado_en desc),'[]'::jsonb) from mimo_v12_privado.invitaciones i join public.perfiles_especiales p on p.id=i.perfil_id where i.finalidad='responsable'),
    'responsables',(select coalesce(jsonb_agg(jsonb_build_object('perfil_id',r.perfil_id,'usuario_id',r.usuario_id,'nombre',p.nombre,'correo',a.email)),'[]'::jsonb) from mimo_v12_privado.responsables r join public.perfiles_especiales p on p.id=r.perfil_id join auth.users a on a.id=r.usuario_id),
    'propuestas',(select coalesce(jsonb_agg(jsonb_build_object('id',s.id,'nombre',p.nombre,'zona',s.zona,'especies',s.especies,'descripcion',s.descripcion,'estado',s.estado) order by s.creado_en desc),'[]'::jsonb) from mimo_v12_privado.propuestas s join public.perfiles_especiales p on p.id=s.perfil_id where s.estado='Pendiente'));
 elsif accion='revocar' then
   update mimo_v12_privado.invitaciones set revocado_en=now() where id=(datos->>'id')::uuid and finalidad='responsable' and usado_en is null and revocado_en is null;
   if not found then raise exception 'La invitación ya no está pendiente.'; end if;
 elsif accion='quitar' then
   perfil := (datos->>'perfil_id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil for update;
   delete from mimo_v12_privado.responsables r where r.perfil_id=perfil and r.usuario_id=(datos->>'usuario_id')::uuid;
   update mimo_v12_privado.invitaciones i set revocado_en=now() where i.perfil_id=perfil and i.usado_en is null and i.revocado_en is null and i.correo=(select lower(a.email) from auth.users a where a.id=(datos->>'usuario_id')::uuid);
   update mimo_v12_privado.propuestas s set estado='Rechazada',revisado_en=now() where s.perfil_id=perfil and s.autor_id=(datos->>'usuario_id')::uuid and s.estado='Pendiente';
 elsif accion='revisar' then
   select s.perfil_id into perfil from mimo_v12_privado.propuestas s where s.id=(datos->>'id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil for update;
   select * into prop from mimo_v12_privado.propuestas s where s.id=(datos->>'id')::uuid and s.estado='Pendiente' for update;
   if not found then raise exception 'Propuesta ya revisada o inexistente.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Revisá la ficha desde el alta veterinaria'; end if;
   if datos->>'decision'='Aprobada' then
     update public.perfiles_especiales p set zona=prop.zona,especies=prop.especies,descripcion=prop.descripcion,actualizado_en=now() where p.id=prop.perfil_id and p.estado<>'Archivado';
     if not found then raise exception 'La ficha está archivada.'; end if;
   elsif datos->>'decision' is distinct from 'Rechazada' then raise exception 'Decisión inválida.'; end if;
   update mimo_v12_privado.propuestas set estado=datos->>'decision',revisado_en=now() where id=prop.id;
 else raise exception 'Operación inválida.';
 end if;
 return jsonb_build_object('ok',true);
end; $function$;
commit;
 or char_length(prof->>'nombre')>100 or char_length(prof->>'matricula')>80 or char_length((prof->>'jurisdiccion')||' · '||(prof->>'entidad'))>180 or char_length(prof->>'provincia')>100 or char_length(prof->>'localidad')>100 or char_length(coalesce(prof->>'cobertura',''))>300 or char_length(prof->>'especies')>300 or char_length(coalesce(prof->>'especialidades',''))>300 then raise exception 'Revisá la extensión de los campos profesionales'; end if;
   if pc and not mimo_v12_privado.vet_completo(clin,array['nombre','direccion','pais','provincia','localidad','servicios']) then raise exception 'Completá la clínica si solicitás publicarla'; end if;
   if pe and (not mimo_v12_privado.vet_completo(est,array['servicios','especies','tamanos','modalidad']) or not mimo_v12_privado.vet_completo(clin,array['nombre','direccion','pais','provincia','localidad'])) then raise exception 'Completá la estética y su establecimiento si solicitás publicarla'; end if;
  end if;
  if coalesce(clin->>'lat','')<>'' or coalesce(clin->>'lng','')<>'' then
   if coalesce(clin->>'lat','') !~ '^-?[0-9]+(\.[0-9]+)?$' or coalesce(clin->>'lng','') !~ '^-?[0-9]+(\.[0-9]+)?$' then raise exception 'Coordenadas inválidas'; end if;
   if abs((clin->>'lat')::numeric)>90 or abs((clin->>'lng')::numeric)>180 then raise exception 'Coordenadas inválidas'; end if;
  end if;
  insert into mimo_v12_privado.vet_personal(perfil_id,datos) values(p,personal) on conflict on constraint vet_personal_pkey do update set datos=excluded.datos;
  update mimo_v12_privado.vet_alta a set profesional=prof,solicita=pp,estado=case when enviar then 'pendiente' else 'borrador' end,verificado_en=null,actualizado_en=now() where a.perfil_id=p;
  -- Solo la ficha gestionada por este flujo pasa a revisión. No borra reservas ni datos históricos.
  update public.perfiles_especiales f set estado='Borrador',autorizado=false,actualizado_en=now() where f.id=p;
  insert into mimo_v12_privado.vet_clinicas(perfil_id,datos,activa,solicita,estado) values(p,clin,tc,pc,case when enviar and pc then 'pendiente' else 'borrador' end) on conflict on constraint vet_clinicas_perfil_id_key do update set datos=excluded.datos,activa=excluded.activa,solicita=excluded.solicita,estado=excluded.estado returning id into cid;
  insert into mimo_v12_privado.vet_esteticas(clinica_id,datos,activa,solicita,estado) values(cid,est,te,pe,case when enviar and pe then 'pendiente' else 'borrador' end) on conflict on constraint vet_esteticas_clinica_id_key do update set datos=excluded.datos,activa=excluded.activa,solicita=excluded.solicita,estado=excluded.estado;
  return mimo_v12_privado.vet_datos(p)||jsonb_build_object('correo',correo);
 elsif accion='revisar' then
  destino:=datos->>'entidad';decision:=datos->>'decision';nota:=btrim(coalesce(datos->>'nota',''));
  if destino not in ('profesional','clinica','estetica') or decision not in ('aprobado','rechazado','suspendido') or char_length(nota) not between 1 and 1200 then raise exception 'Decisión inválida o sin motivo'; end if;
  if v.titular is null or not exists(select 1 from mimo_v12_privado.responsables r where r.perfil_id=p and r.usuario_id=v.titular) or v.titular=u then raise exception 'No se puede revisar esta ficha'; end if;
  if destino='profesional' then
   if decision='aprobado' and (v.estado<>'pendiente' or coalesce((datos->>'matricula_comprobada')::boolean,false) is not true) then raise exception 'Requiere matrícula comprobada y ficha pendiente'; end if;
   prof:=v.profesional;
   update mimo_v12_privado.vet_alta a set estado=decision,verificado_en=case when decision='aprobado' then now() else null end,actualizado_en=now() where a.perfil_id=p;
   if decision='aprobado' then
    update public.perfiles_especiales f set nombre=prof->>'nombre',pais=prof->>'pais',provincia=prof->>'provincia',ciudad=prof->>'localidad',zona=coalesce(prof->>'cobertura',''),especies=prof->>'especies',matricula=prof->>'matricula',autoridad=(prof->>'jurisdiccion')||' · '||(prof->>'entidad'),especialidad=coalesce(prof->>'especialidades',''),descripcion=coalesce(prof->>'descripcion',''),estado=case when v.solicita then 'Publicado local' else 'Borrador' end,autorizado=v.solicita,actualizado_en=now() where f.id=p;
   else update public.perfiles_especiales f set estado='Borrador',autorizado=false,actualizado_en=now() where f.id=p; end if;
  elsif destino='clinica' then
   update mimo_v12_privado.vet_clinicas c set estado=decision where c.perfil_id=p and (decision<>'aprobado' or (c.estado='pendiente' and c.activa and c.solicita and mimo_v12_privado.vet_aprobado(p)));
   if not found then raise exception 'Clínica no pendiente o profesional no aprobado'; end if;
  else
   update mimo_v12_privado.vet_esteticas e set estado=decision from mimo_v12_privado.vet_clinicas c where c.perfil_id=p and e.clinica_id=c.id and (decision<>'aprobado' or (e.estado='pendiente' and e.activa and e.solicita and c.activa and mimo_v12_privado.vet_aprobado(p)));
   if not found then raise exception 'Estética no pendiente o profesional no aprobado'; end if;
  end if;
  insert into mimo_v12_privado.vet_auditoria(perfil_id,actor,accion,nota) values(p,u,destino||':'||decision,nota);
  return jsonb_build_object('ok',true);
 end if;
 raise exception 'Operación inválida';
end $$;
-- Evita publicación por el editor institucional anterior mientras no exista aprobación.
create or replace function mimo_v12_privado.vet_proteger_publicacion()
returns trigger language plpgsql security definer set search_path='' as $$
begin
 if new.estado='Publicado local' and exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=new.id) and not exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=new.id and a.solicita and mimo_v12_privado.vet_aprobado(new.id) and new.tipo='veterinario' and new.autorizado and a.profesional->>'matricula'=new.matricula and a.profesional->>'nombre'=new.nombre and ((a.profesional->>'jurisdiccion')||' · '||(a.profesional->>'entidad'))=new.autoridad and a.profesional->>'pais'=new.pais and a.profesional->>'provincia'=new.provincia and a.profesional->>'localidad'=new.ciudad and a.profesional->>'especies'=new.especies and coalesce(a.profesional->>'cobertura','')=new.zona and coalesce(a.profesional->>'especialidades','')=new.especialidad and coalesce(a.profesional->>'descripcion','')=new.descripcion) then raise exception 'La ficha veterinaria requiere revisión y consentimiento'; end if;
 return new;
end $$;
create trigger vet_proteger_publicacion before update on public.perfiles_especiales for each row execute function mimo_v12_privado.vet_proteger_publicacion();
-- Si se retira un responsable, retirar la ficha del directorio sin borrar sus datos.
create or replace function mimo_v12_privado.vet_retira_responsable()
returns trigger language plpgsql security definer set search_path='' as $
begin
 if exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=old.perfil_id and a.titular=old.usuario_id) then
  update mimo_v12_privado.vet_alta a set estado='suspendido',verificado_en=null,actualizado_en=now() where a.perfil_id=old.perfil_id;
  update public.perfiles_especiales f set estado='Borrador',autorizado=false where f.id=old.perfil_id and f.estado<>'Archivado';
  insert into mimo_v12_privado.vet_auditoria(perfil_id,actor,accion) select old.perfil_id,coalesce(auth.uid(),old.usuario_id),'retirar_responsable';
 end if;
 return old;
end $;
create trigger vet_retira_responsable after delete on mimo_v12_privado.responsables for each row execute function mimo_v12_privado.vet_retira_responsable();
revoke all on function mimo_v12_privado.vet_retira_responsable() from public,anon,authenticated;
create or replace function public.mimo_vet_v1(accion text,datos jsonb default '{}'::jsonb)
returns jsonb language sql set search_path='' as $$ select mimo_v12_privado.vet_operar(accion,datos) $$;
revoke all on function mimo_v12_privado.vet_confirmado(),mimo_v12_privado.vet_admin(),mimo_v12_privado.vet_titular(uuid),mimo_v12_privado.vet_aprobado(uuid),mimo_v12_privado.vet_campos(jsonb,text[]),mimo_v12_privado.vet_completo(jsonb,text[]),mimo_v12_privado.vet_datos(uuid),mimo_v12_privado.vet_operar(text,jsonb),mimo_v12_privado.vet_proteger_publicacion() from public,anon,authenticated;
revoke all on function public.mimo_vet_v1(text,jsonb) from public,anon;
grant execute on function mimo_v12_privado.vet_operar(text,jsonb),public.mimo_vet_v1(text,jsonb) to authenticated;
-- Conserva la API institucional y excluye el circuito veterinario de las operaciones antiguas.
CREATE OR REPLACE FUNCTION mimo_v12_privado.operar(accion text, datos jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
 u uuid := auth.uid();
 correo_actual text;
 admin boolean;
 perfil uuid;
 v_correo text;
 token text;
 inv mimo_v12_privado.invitaciones%rowtype;
 prop mimo_v12_privado.propuestas%rowtype;
 salida jsonb;
begin
 select lower(a.email) into correo_actual from auth.users a
 where a.id=u and a.email_confirmed_at is not null and a.deleted_at is null and a.is_anonymous is not true;
 if u is null or correo_actual is null then raise exception 'Necesitás una cuenta con correo confirmado.'; end if;
 select exists(select 1 from public.permisos p where p.usuario_id=u and p.rol in ('administrador','superadministrador')) into admin;
 if accion in ('crear','listar_admin','revocar','quitar','revisar','crear_ficha') and not admin then raise exception 'Acceso administrativo requerido.'; end if;
 if accion='crear_ficha' then
   insert into public.perfiles_especiales(tipo,nombre,pais,provincia,ciudad,organizacion)
   values(datos->>'tipo',trim(datos->>'nombre'),upper(trim(datos->>'pais')),trim(datos->>'provincia'),trim(datos->>'ciudad'),case when datos->>'tipo'='rescatista' then datos->>'organizacion' else '' end)
   returning id into perfil;
   insert into public.perfiles_especiales_privados(id,contacto,notas) values(perfil,'','');
   return jsonb_build_object('perfil_id',perfil);
 elsif accion='crear' then
   perfil := (datos->>'perfil_id')::uuid; v_correo := lower(trim(datos->>'correo')); token := datos->>'token';
   if v_correo is null or char_length(v_correo)>254 or v_correo !~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+ or token is null or token !~ '^[0-9a-f]{64} then raise exception 'Correo o invitación inválidos.'; end if;
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found then raise exception 'Ficha inexistente o archivada.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Usá el alta veterinaria'; end if;
   update mimo_v12_privado.invitaciones i set revocado_en=now() where i.perfil_id=perfil and i.correo=v_correo and i.usado_en is null and i.revocado_en is null;
   insert into mimo_v12_privado.invitaciones(perfil_id,correo,huella,creado_por) values(perfil,v_correo,sha256(convert_to(token,'UTF8')),u) returning * into inv;
   return jsonb_build_object('id',inv.id,'vence_en',inv.vence_en);
 elsif accion='aceptar' then
   token := datos->>'token';
   if token is null or token !~ '^[0-9a-f]{64} then raise exception 'Invitación inválida.'; end if;
   -- Bloqueo en el mismo orden que crear: primero ficha, luego invitación.
   select i.perfil_id into perfil from mimo_v12_privado.invitaciones i where i.huella=sha256(convert_to(token,'UTF8')) and i.finalidad='responsable';
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found then raise exception 'Invitación inválida, vencida o revocada.'; end if;
   update mimo_v12_privado.invitaciones i set usado_en=now(),usado_por=u
    where i.huella=sha256(convert_to(token,'UTF8')) and i.finalidad='responsable' and i.correo=correo_actual and i.usado_en is null and i.revocado_en is null and i.vence_en>now() returning * into inv;
   if not found then raise exception 'Invitación inválida, vencida, usada, revocada o destinada a otro correo.'; end if;
   insert into mimo_v12_privado.responsables(perfil_id,usuario_id) values(inv.perfil_id,u) on conflict do nothing;
   return jsonb_build_object('perfil_id',inv.perfil_id);
 elsif accion='mis_perfiles' then
   select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'nombre',p.nombre,'tipo',p.tipo,'estado',p.estado,'zona',p.zona,'especies',p.especies,'descripcion',p.descripcion) order by p.nombre),'[]'::jsonb) into salida
   from public.perfiles_especiales p join mimo_v12_privado.responsables r on r.perfil_id=p.id where r.usuario_id=u and p.estado<>'Archivado';
   return salida;
 elsif accion='proponer' then
   perfil := (datos->>'perfil_id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found or not exists(select 1 from mimo_v12_privado.responsables r where r.perfil_id=perfil and r.usuario_id=u) then raise exception 'No administrás esta ficha.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Editá la ficha desde el alta veterinaria'; end if;
   insert into mimo_v12_privado.propuestas(perfil_id,autor_id,zona,especies,descripcion) values(perfil,u,coalesce(datos->>'zona',''),coalesce(datos->>'especies',''),coalesce(datos->>'descripcion',''));
   return jsonb_build_object('ok',true);
 elsif accion='listar_admin' then
   return jsonb_build_object(
    'fichas',(select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'nombre',p.nombre,'tipo',p.tipo,'estado',p.estado) order by p.nombre),'[]'::jsonb) from public.perfiles_especiales p),
    'invitaciones',(select coalesce(jsonb_agg(jsonb_build_object('id',i.id,'perfil_id',i.perfil_id,'nombre',p.nombre,'correo',i.correo,'vence_en',i.vence_en,'estado',case when i.usado_en is not null then 'Usada' when i.revocado_en is not null then 'Revocada' when i.vence_en<=now() then 'Vencida' else 'Pendiente' end) order by i.creado_en desc),'[]'::jsonb) from mimo_v12_privado.invitaciones i join public.perfiles_especiales p on p.id=i.perfil_id where i.finalidad='responsable'),
    'responsables',(select coalesce(jsonb_agg(jsonb_build_object('perfil_id',r.perfil_id,'usuario_id',r.usuario_id,'nombre',p.nombre,'correo',a.email)),'[]'::jsonb) from mimo_v12_privado.responsables r join public.perfiles_especiales p on p.id=r.perfil_id join auth.users a on a.id=r.usuario_id),
    'propuestas',(select coalesce(jsonb_agg(jsonb_build_object('id',s.id,'nombre',p.nombre,'zona',s.zona,'especies',s.especies,'descripcion',s.descripcion,'estado',s.estado) order by s.creado_en desc),'[]'::jsonb) from mimo_v12_privado.propuestas s join public.perfiles_especiales p on p.id=s.perfil_id where s.estado='Pendiente'));
 elsif accion='revocar' then
   update mimo_v12_privado.invitaciones set revocado_en=now() where id=(datos->>'id')::uuid and finalidad='responsable' and usado_en is null and revocado_en is null;
   if not found then raise exception 'La invitación ya no está pendiente.'; end if;
 elsif accion='quitar' then
   perfil := (datos->>'perfil_id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil for update;
   delete from mimo_v12_privado.responsables r where r.perfil_id=perfil and r.usuario_id=(datos->>'usuario_id')::uuid;
   update mimo_v12_privado.invitaciones i set revocado_en=now() where i.perfil_id=perfil and i.usado_en is null and i.revocado_en is null and i.correo=(select lower(a.email) from auth.users a where a.id=(datos->>'usuario_id')::uuid);
   update mimo_v12_privado.propuestas s set estado='Rechazada',revisado_en=now() where s.perfil_id=perfil and s.autor_id=(datos->>'usuario_id')::uuid and s.estado='Pendiente';
 elsif accion='revisar' then
   select s.perfil_id into perfil from mimo_v12_privado.propuestas s where s.id=(datos->>'id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil for update;
   select * into prop from mimo_v12_privado.propuestas s where s.id=(datos->>'id')::uuid and s.estado='Pendiente' for update;
   if not found then raise exception 'Propuesta ya revisada o inexistente.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Revisá la ficha desde el alta veterinaria'; end if;
   if datos->>'decision'='Aprobada' then
     update public.perfiles_especiales p set zona=prop.zona,especies=prop.especies,descripcion=prop.descripcion,actualizado_en=now() where p.id=prop.perfil_id and p.estado<>'Archivado';
     if not found then raise exception 'La ficha está archivada.'; end if;
   elsif datos->>'decision' is distinct from 'Rechazada' then raise exception 'Decisión inválida.'; end if;
   update mimo_v12_privado.propuestas set estado=datos->>'decision',revisado_en=now() where id=prop.id;
 else raise exception 'Operación inválida.';
 end if;
 return jsonb_build_object('ok',true);
end; $function$;
commit;
) then raise exception 'Completá la clínica si solicitás publicarla'; end if;
   if pe and (not mimo_v12_privado.vet_completo(est,array['servicios','especies','tamanos','modalidad']) or not mimo_v12_privado.vet_completo(clin,array['nombre','direccion','pais','provincia','localidad'])) then raise exception 'Completá la estética y su establecimiento si solicitás publicarla'; end if;
  end if;
  if coalesce(clin->>'lat','')<>'' or coalesce(clin->>'lng','')<>'' then
   if coalesce(clin->>'lat','') !~ '^-?[0-9]+(\.[0-9]+)?$' or coalesce(clin->>'lng','') !~ '^-?[0-9]+(\.[0-9]+)?$' then raise exception 'Coordenadas inválidas'; end if;
   if abs((clin->>'lat')::numeric)>90 or abs((clin->>'lng')::numeric)>180 then raise exception 'Coordenadas inválidas'; end if;
  end if;
  insert into mimo_v12_privado.vet_personal(perfil_id,datos) values(p,personal) on conflict on constraint vet_personal_pkey do update set datos=excluded.datos;
  update mimo_v12_privado.vet_alta a set profesional=prof,solicita=pp,estado=case when enviar then 'pendiente' else 'borrador' end,verificado_en=null,actualizado_en=now() where a.perfil_id=p;
  -- Solo la ficha gestionada por este flujo pasa a revisión. No borra reservas ni datos históricos.
  update public.perfiles_especiales f set estado='Borrador',autorizado=false,actualizado_en=now() where f.id=p;
  insert into mimo_v12_privado.vet_clinicas(perfil_id,datos,activa,solicita,estado) values(p,clin,tc,pc,case when enviar and pc then 'pendiente' else 'borrador' end) on conflict on constraint vet_clinicas_perfil_id_key do update set datos=excluded.datos,activa=excluded.activa,solicita=excluded.solicita,estado=excluded.estado returning id into cid;
  insert into mimo_v12_privado.vet_esteticas(clinica_id,datos,activa,solicita,estado) values(cid,est,te,pe,case when enviar and pe then 'pendiente' else 'borrador' end) on conflict on constraint vet_esteticas_clinica_id_key do update set datos=excluded.datos,activa=excluded.activa,solicita=excluded.solicita,estado=excluded.estado;
  return mimo_v12_privado.vet_datos(p)||jsonb_build_object('correo',correo);
 elsif accion='revisar' then
  destino:=datos->>'entidad';decision:=datos->>'decision';nota:=btrim(coalesce(datos->>'nota',''));
  if destino not in ('profesional','clinica','estetica') or decision not in ('aprobado','rechazado','suspendido') or char_length(nota) not between 1 and 1200 then raise exception 'Decisión inválida o sin motivo'; end if;
  if v.titular is null or not exists(select 1 from mimo_v12_privado.responsables r where r.perfil_id=p and r.usuario_id=v.titular) or v.titular=u then raise exception 'No se puede revisar esta ficha'; end if;
  if destino='profesional' then
   if decision='aprobado' and (v.estado<>'pendiente' or coalesce((datos->>'matricula_comprobada')::boolean,false) is not true) then raise exception 'Requiere matrícula comprobada y ficha pendiente'; end if;
   prof:=v.profesional;
   update mimo_v12_privado.vet_alta a set estado=decision,verificado_en=case when decision='aprobado' then now() else null end,actualizado_en=now() where a.perfil_id=p;
   if decision='aprobado' then
    update public.perfiles_especiales f set nombre=prof->>'nombre',pais=prof->>'pais',provincia=prof->>'provincia',ciudad=prof->>'localidad',zona=coalesce(prof->>'cobertura',''),especies=prof->>'especies',matricula=prof->>'matricula',autoridad=(prof->>'jurisdiccion')||' · '||(prof->>'entidad'),especialidad=coalesce(prof->>'especialidades',''),descripcion=coalesce(prof->>'descripcion',''),estado=case when v.solicita then 'Publicado local' else 'Borrador' end,autorizado=v.solicita,actualizado_en=now() where f.id=p;
   else update public.perfiles_especiales f set estado='Borrador',autorizado=false,actualizado_en=now() where f.id=p; end if;
  elsif destino='clinica' then
   update mimo_v12_privado.vet_clinicas c set estado=decision where c.perfil_id=p and (decision<>'aprobado' or (c.estado='pendiente' and c.activa and c.solicita and mimo_v12_privado.vet_aprobado(p)));
   if not found then raise exception 'Clínica no pendiente o profesional no aprobado'; end if;
  else
   update mimo_v12_privado.vet_esteticas e set estado=decision from mimo_v12_privado.vet_clinicas c where c.perfil_id=p and e.clinica_id=c.id and (decision<>'aprobado' or (e.estado='pendiente' and e.activa and e.solicita and c.activa and mimo_v12_privado.vet_aprobado(p)));
   if not found then raise exception 'Estética no pendiente o profesional no aprobado'; end if;
  end if;
  insert into mimo_v12_privado.vet_auditoria(perfil_id,actor,accion,nota) values(p,u,destino||':'||decision,nota);
  return jsonb_build_object('ok',true);
 end if;
 raise exception 'Operación inválida';
end $$;
-- Evita publicación por el editor institucional anterior mientras no exista aprobación.
create or replace function mimo_v12_privado.vet_proteger_publicacion()
returns trigger language plpgsql security definer set search_path='' as $$
begin
 if new.estado='Publicado local' and exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=new.id) and not exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=new.id and a.solicita and mimo_v12_privado.vet_aprobado(new.id) and new.tipo='veterinario' and new.autorizado and a.profesional->>'matricula'=new.matricula and a.profesional->>'nombre'=new.nombre and ((a.profesional->>'jurisdiccion')||' · '||(a.profesional->>'entidad'))=new.autoridad and a.profesional->>'pais'=new.pais and a.profesional->>'provincia'=new.provincia and a.profesional->>'localidad'=new.ciudad and a.profesional->>'especies'=new.especies and coalesce(a.profesional->>'cobertura','')=new.zona and coalesce(a.profesional->>'especialidades','')=new.especialidad and coalesce(a.profesional->>'descripcion','')=new.descripcion) then raise exception 'La ficha veterinaria requiere revisión y consentimiento'; end if;
 return new;
end $$;
create trigger vet_proteger_publicacion before update on public.perfiles_especiales for each row execute function mimo_v12_privado.vet_proteger_publicacion();
-- Si se retira un responsable, retirar la ficha del directorio sin borrar sus datos.
create or replace function mimo_v12_privado.vet_retira_responsable()
returns trigger language plpgsql security definer set search_path='' as $
begin
 if exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=old.perfil_id and a.titular=old.usuario_id) then
  update mimo_v12_privado.vet_alta a set estado='suspendido',verificado_en=null,actualizado_en=now() where a.perfil_id=old.perfil_id;
  update public.perfiles_especiales f set estado='Borrador',autorizado=false where f.id=old.perfil_id and f.estado<>'Archivado';
  insert into mimo_v12_privado.vet_auditoria(perfil_id,actor,accion) select old.perfil_id,coalesce(auth.uid(),old.usuario_id),'retirar_responsable';
 end if;
 return old;
end $;
create trigger vet_retira_responsable after delete on mimo_v12_privado.responsables for each row execute function mimo_v12_privado.vet_retira_responsable();
revoke all on function mimo_v12_privado.vet_retira_responsable() from public,anon,authenticated;
create or replace function public.mimo_vet_v1(accion text,datos jsonb default '{}'::jsonb)
returns jsonb language sql set search_path='' as $$ select mimo_v12_privado.vet_operar(accion,datos) $$;
revoke all on function mimo_v12_privado.vet_confirmado(),mimo_v12_privado.vet_admin(),mimo_v12_privado.vet_titular(uuid),mimo_v12_privado.vet_aprobado(uuid),mimo_v12_privado.vet_campos(jsonb,text[]),mimo_v12_privado.vet_completo(jsonb,text[]),mimo_v12_privado.vet_datos(uuid),mimo_v12_privado.vet_operar(text,jsonb),mimo_v12_privado.vet_proteger_publicacion() from public,anon,authenticated;
revoke all on function public.mimo_vet_v1(text,jsonb) from public,anon;
grant execute on function mimo_v12_privado.vet_operar(text,jsonb),public.mimo_vet_v1(text,jsonb) to authenticated;
-- Conserva la API institucional y excluye el circuito veterinario de las operaciones antiguas.
CREATE OR REPLACE FUNCTION mimo_v12_privado.operar(accion text, datos jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
 u uuid := auth.uid();
 correo_actual text;
 admin boolean;
 perfil uuid;
 v_correo text;
 token text;
 inv mimo_v12_privado.invitaciones%rowtype;
 prop mimo_v12_privado.propuestas%rowtype;
 salida jsonb;
begin
 select lower(a.email) into correo_actual from auth.users a
 where a.id=u and a.email_confirmed_at is not null and a.deleted_at is null and a.is_anonymous is not true;
 if u is null or correo_actual is null then raise exception 'Necesitás una cuenta con correo confirmado.'; end if;
 select exists(select 1 from public.permisos p where p.usuario_id=u and p.rol in ('administrador','superadministrador')) into admin;
 if accion in ('crear','listar_admin','revocar','quitar','revisar','crear_ficha') and not admin then raise exception 'Acceso administrativo requerido.'; end if;
 if accion='crear_ficha' then
   insert into public.perfiles_especiales(tipo,nombre,pais,provincia,ciudad,organizacion)
   values(datos->>'tipo',trim(datos->>'nombre'),upper(trim(datos->>'pais')),trim(datos->>'provincia'),trim(datos->>'ciudad'),case when datos->>'tipo'='rescatista' then datos->>'organizacion' else '' end)
   returning id into perfil;
   insert into public.perfiles_especiales_privados(id,contacto,notas) values(perfil,'','');
   return jsonb_build_object('perfil_id',perfil);
 elsif accion='crear' then
   perfil := (datos->>'perfil_id')::uuid; v_correo := lower(trim(datos->>'correo')); token := datos->>'token';
   if v_correo is null or char_length(v_correo)>254 or v_correo !~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+ or token is null or token !~ '^[0-9a-f]{64} then raise exception 'Correo o invitación inválidos.'; end if;
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found then raise exception 'Ficha inexistente o archivada.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Usá el alta veterinaria'; end if;
   update mimo_v12_privado.invitaciones i set revocado_en=now() where i.perfil_id=perfil and i.correo=v_correo and i.usado_en is null and i.revocado_en is null;
   insert into mimo_v12_privado.invitaciones(perfil_id,correo,huella,creado_por) values(perfil,v_correo,sha256(convert_to(token,'UTF8')),u) returning * into inv;
   return jsonb_build_object('id',inv.id,'vence_en',inv.vence_en);
 elsif accion='aceptar' then
   token := datos->>'token';
   if token is null or token !~ '^[0-9a-f]{64} then raise exception 'Invitación inválida.'; end if;
   -- Bloqueo en el mismo orden que crear: primero ficha, luego invitación.
   select i.perfil_id into perfil from mimo_v12_privado.invitaciones i where i.huella=sha256(convert_to(token,'UTF8')) and i.finalidad='responsable';
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found then raise exception 'Invitación inválida, vencida o revocada.'; end if;
   update mimo_v12_privado.invitaciones i set usado_en=now(),usado_por=u
    where i.huella=sha256(convert_to(token,'UTF8')) and i.finalidad='responsable' and i.correo=correo_actual and i.usado_en is null and i.revocado_en is null and i.vence_en>now() returning * into inv;
   if not found then raise exception 'Invitación inválida, vencida, usada, revocada o destinada a otro correo.'; end if;
   insert into mimo_v12_privado.responsables(perfil_id,usuario_id) values(inv.perfil_id,u) on conflict do nothing;
   return jsonb_build_object('perfil_id',inv.perfil_id);
 elsif accion='mis_perfiles' then
   select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'nombre',p.nombre,'tipo',p.tipo,'estado',p.estado,'zona',p.zona,'especies',p.especies,'descripcion',p.descripcion) order by p.nombre),'[]'::jsonb) into salida
   from public.perfiles_especiales p join mimo_v12_privado.responsables r on r.perfil_id=p.id where r.usuario_id=u and p.estado<>'Archivado';
   return salida;
 elsif accion='proponer' then
   perfil := (datos->>'perfil_id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found or not exists(select 1 from mimo_v12_privado.responsables r where r.perfil_id=perfil and r.usuario_id=u) then raise exception 'No administrás esta ficha.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Editá la ficha desde el alta veterinaria'; end if;
   insert into mimo_v12_privado.propuestas(perfil_id,autor_id,zona,especies,descripcion) values(perfil,u,coalesce(datos->>'zona',''),coalesce(datos->>'especies',''),coalesce(datos->>'descripcion',''));
   return jsonb_build_object('ok',true);
 elsif accion='listar_admin' then
   return jsonb_build_object(
    'fichas',(select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'nombre',p.nombre,'tipo',p.tipo,'estado',p.estado) order by p.nombre),'[]'::jsonb) from public.perfiles_especiales p),
    'invitaciones',(select coalesce(jsonb_agg(jsonb_build_object('id',i.id,'perfil_id',i.perfil_id,'nombre',p.nombre,'correo',i.correo,'vence_en',i.vence_en,'estado',case when i.usado_en is not null then 'Usada' when i.revocado_en is not null then 'Revocada' when i.vence_en<=now() then 'Vencida' else 'Pendiente' end) order by i.creado_en desc),'[]'::jsonb) from mimo_v12_privado.invitaciones i join public.perfiles_especiales p on p.id=i.perfil_id where i.finalidad='responsable'),
    'responsables',(select coalesce(jsonb_agg(jsonb_build_object('perfil_id',r.perfil_id,'usuario_id',r.usuario_id,'nombre',p.nombre,'correo',a.email)),'[]'::jsonb) from mimo_v12_privado.responsables r join public.perfiles_especiales p on p.id=r.perfil_id join auth.users a on a.id=r.usuario_id),
    'propuestas',(select coalesce(jsonb_agg(jsonb_build_object('id',s.id,'nombre',p.nombre,'zona',s.zona,'especies',s.especies,'descripcion',s.descripcion,'estado',s.estado) order by s.creado_en desc),'[]'::jsonb) from mimo_v12_privado.propuestas s join public.perfiles_especiales p on p.id=s.perfil_id where s.estado='Pendiente'));
 elsif accion='revocar' then
   update mimo_v12_privado.invitaciones set revocado_en=now() where id=(datos->>'id')::uuid and finalidad='responsable' and usado_en is null and revocado_en is null;
   if not found then raise exception 'La invitación ya no está pendiente.'; end if;
 elsif accion='quitar' then
   perfil := (datos->>'perfil_id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil for update;
   delete from mimo_v12_privado.responsables r where r.perfil_id=perfil and r.usuario_id=(datos->>'usuario_id')::uuid;
   update mimo_v12_privado.invitaciones i set revocado_en=now() where i.perfil_id=perfil and i.usado_en is null and i.revocado_en is null and i.correo=(select lower(a.email) from auth.users a where a.id=(datos->>'usuario_id')::uuid);
   update mimo_v12_privado.propuestas s set estado='Rechazada',revisado_en=now() where s.perfil_id=perfil and s.autor_id=(datos->>'usuario_id')::uuid and s.estado='Pendiente';
 elsif accion='revisar' then
   select s.perfil_id into perfil from mimo_v12_privado.propuestas s where s.id=(datos->>'id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil for update;
   select * into prop from mimo_v12_privado.propuestas s where s.id=(datos->>'id')::uuid and s.estado='Pendiente' for update;
   if not found then raise exception 'Propuesta ya revisada o inexistente.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Revisá la ficha desde el alta veterinaria'; end if;
   if datos->>'decision'='Aprobada' then
     update public.perfiles_especiales p set zona=prop.zona,especies=prop.especies,descripcion=prop.descripcion,actualizado_en=now() where p.id=prop.perfil_id and p.estado<>'Archivado';
     if not found then raise exception 'La ficha está archivada.'; end if;
   elsif datos->>'decision' is distinct from 'Rechazada' then raise exception 'Decisión inválida.'; end if;
   update mimo_v12_privado.propuestas set estado=datos->>'decision',revisado_en=now() where id=prop.id;
 else raise exception 'Operación inválida.';
 end if;
 return jsonb_build_object('ok',true);
end; $function$;
commit;
 or prof->>'pais' !~ '^[A-Z]{2} or char_length(prof->>'nombre')>100 or char_length(prof->>'matricula')>80 or char_length((prof->>'jurisdiccion')||' · '||(prof->>'entidad'))>180 or char_length(prof->>'provincia')>100 or char_length(prof->>'localidad')>100 or char_length(coalesce(prof->>'cobertura',''))>300 or char_length(prof->>'especies')>300 or char_length(coalesce(prof->>'especialidades',''))>300 then raise exception 'Revisá la extensión de los campos profesionales'; end if;
   if pc and not mimo_v12_privado.vet_completo(clin,array['nombre','direccion','pais','provincia','localidad','servicios']) then raise exception 'Completá la clínica si solicitás publicarla'; end if;
   if pe and (not mimo_v12_privado.vet_completo(est,array['servicios','especies','tamanos','modalidad']) or not mimo_v12_privado.vet_completo(clin,array['nombre','direccion','pais','provincia','localidad'])) then raise exception 'Completá la estética y su establecimiento si solicitás publicarla'; end if;
  end if;
  if coalesce(clin->>'lat','')<>'' or coalesce(clin->>'lng','')<>'' then
   if coalesce(clin->>'lat','') !~ '^-?[0-9]+(\.[0-9]+)?$' or coalesce(clin->>'lng','') !~ '^-?[0-9]+(\.[0-9]+)?$' then raise exception 'Coordenadas inválidas'; end if;
   if abs((clin->>'lat')::numeric)>90 or abs((clin->>'lng')::numeric)>180 then raise exception 'Coordenadas inválidas'; end if;
  end if;
  insert into mimo_v12_privado.vet_personal(perfil_id,datos) values(p,personal) on conflict on constraint vet_personal_pkey do update set datos=excluded.datos;
  update mimo_v12_privado.vet_alta a set profesional=prof,solicita=pp,estado=case when enviar then 'pendiente' else 'borrador' end,verificado_en=null,actualizado_en=now() where a.perfil_id=p;
  -- Solo la ficha gestionada por este flujo pasa a revisión. No borra reservas ni datos históricos.
  update public.perfiles_especiales f set estado='Borrador',autorizado=false,actualizado_en=now() where f.id=p;
  insert into mimo_v12_privado.vet_clinicas(perfil_id,datos,activa,solicita,estado) values(p,clin,tc,pc,case when enviar and pc then 'pendiente' else 'borrador' end) on conflict on constraint vet_clinicas_perfil_id_key do update set datos=excluded.datos,activa=excluded.activa,solicita=excluded.solicita,estado=excluded.estado returning id into cid;
  insert into mimo_v12_privado.vet_esteticas(clinica_id,datos,activa,solicita,estado) values(cid,est,te,pe,case when enviar and pe then 'pendiente' else 'borrador' end) on conflict on constraint vet_esteticas_clinica_id_key do update set datos=excluded.datos,activa=excluded.activa,solicita=excluded.solicita,estado=excluded.estado;
  return mimo_v12_privado.vet_datos(p)||jsonb_build_object('correo',correo);
 elsif accion='revisar' then
  destino:=datos->>'entidad';decision:=datos->>'decision';nota:=btrim(coalesce(datos->>'nota',''));
  if destino not in ('profesional','clinica','estetica') or decision not in ('aprobado','rechazado','suspendido') or char_length(nota) not between 1 and 1200 then raise exception 'Decisión inválida o sin motivo'; end if;
  if v.titular is null or not exists(select 1 from mimo_v12_privado.responsables r where r.perfil_id=p and r.usuario_id=v.titular) or v.titular=u then raise exception 'No se puede revisar esta ficha'; end if;
  if destino='profesional' then
   if decision='aprobado' and (v.estado<>'pendiente' or coalesce((datos->>'matricula_comprobada')::boolean,false) is not true) then raise exception 'Requiere matrícula comprobada y ficha pendiente'; end if;
   prof:=v.profesional;
   update mimo_v12_privado.vet_alta a set estado=decision,verificado_en=case when decision='aprobado' then now() else null end,actualizado_en=now() where a.perfil_id=p;
   if decision='aprobado' then
    update public.perfiles_especiales f set nombre=prof->>'nombre',pais=prof->>'pais',provincia=prof->>'provincia',ciudad=prof->>'localidad',zona=coalesce(prof->>'cobertura',''),especies=prof->>'especies',matricula=prof->>'matricula',autoridad=(prof->>'jurisdiccion')||' · '||(prof->>'entidad'),especialidad=coalesce(prof->>'especialidades',''),descripcion=coalesce(prof->>'descripcion',''),estado=case when v.solicita then 'Publicado local' else 'Borrador' end,autorizado=v.solicita,actualizado_en=now() where f.id=p;
   else update public.perfiles_especiales f set estado='Borrador',autorizado=false,actualizado_en=now() where f.id=p; end if;
  elsif destino='clinica' then
   update mimo_v12_privado.vet_clinicas c set estado=decision where c.perfil_id=p and (decision<>'aprobado' or (c.estado='pendiente' and c.activa and c.solicita and mimo_v12_privado.vet_aprobado(p)));
   if not found then raise exception 'Clínica no pendiente o profesional no aprobado'; end if;
  else
   update mimo_v12_privado.vet_esteticas e set estado=decision from mimo_v12_privado.vet_clinicas c where c.perfil_id=p and e.clinica_id=c.id and (decision<>'aprobado' or (e.estado='pendiente' and e.activa and e.solicita and c.activa and mimo_v12_privado.vet_aprobado(p)));
   if not found then raise exception 'Estética no pendiente o profesional no aprobado'; end if;
  end if;
  insert into mimo_v12_privado.vet_auditoria(perfil_id,actor,accion,nota) values(p,u,destino||':'||decision,nota);
  return jsonb_build_object('ok',true);
 end if;
 raise exception 'Operación inválida';
end $$;
-- Evita publicación por el editor institucional anterior mientras no exista aprobación.
create or replace function mimo_v12_privado.vet_proteger_publicacion()
returns trigger language plpgsql security definer set search_path='' as $$
begin
 if new.estado='Publicado local' and exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=new.id) and not exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=new.id and a.solicita and mimo_v12_privado.vet_aprobado(new.id) and new.tipo='veterinario' and new.autorizado and a.profesional->>'matricula'=new.matricula and a.profesional->>'nombre'=new.nombre and ((a.profesional->>'jurisdiccion')||' · '||(a.profesional->>'entidad'))=new.autoridad and a.profesional->>'pais'=new.pais and a.profesional->>'provincia'=new.provincia and a.profesional->>'localidad'=new.ciudad and a.profesional->>'especies'=new.especies and coalesce(a.profesional->>'cobertura','')=new.zona and coalesce(a.profesional->>'especialidades','')=new.especialidad and coalesce(a.profesional->>'descripcion','')=new.descripcion) then raise exception 'La ficha veterinaria requiere revisión y consentimiento'; end if;
 return new;
end $$;
create trigger vet_proteger_publicacion before update on public.perfiles_especiales for each row execute function mimo_v12_privado.vet_proteger_publicacion();
-- Si se retira un responsable, retirar la ficha del directorio sin borrar sus datos.
create or replace function mimo_v12_privado.vet_retira_responsable()
returns trigger language plpgsql security definer set search_path='' as $
begin
 if exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=old.perfil_id and a.titular=old.usuario_id) then
  update mimo_v12_privado.vet_alta a set estado='suspendido',verificado_en=null,actualizado_en=now() where a.perfil_id=old.perfil_id;
  update public.perfiles_especiales f set estado='Borrador',autorizado=false where f.id=old.perfil_id and f.estado<>'Archivado';
  insert into mimo_v12_privado.vet_auditoria(perfil_id,actor,accion) select old.perfil_id,coalesce(auth.uid(),old.usuario_id),'retirar_responsable';
 end if;
 return old;
end $;
create trigger vet_retira_responsable after delete on mimo_v12_privado.responsables for each row execute function mimo_v12_privado.vet_retira_responsable();
revoke all on function mimo_v12_privado.vet_retira_responsable() from public,anon,authenticated;
create or replace function public.mimo_vet_v1(accion text,datos jsonb default '{}'::jsonb)
returns jsonb language sql set search_path='' as $$ select mimo_v12_privado.vet_operar(accion,datos) $$;
revoke all on function mimo_v12_privado.vet_confirmado(),mimo_v12_privado.vet_admin(),mimo_v12_privado.vet_titular(uuid),mimo_v12_privado.vet_aprobado(uuid),mimo_v12_privado.vet_campos(jsonb,text[]),mimo_v12_privado.vet_completo(jsonb,text[]),mimo_v12_privado.vet_datos(uuid),mimo_v12_privado.vet_operar(text,jsonb),mimo_v12_privado.vet_proteger_publicacion() from public,anon,authenticated;
revoke all on function public.mimo_vet_v1(text,jsonb) from public,anon;
grant execute on function mimo_v12_privado.vet_operar(text,jsonb),public.mimo_vet_v1(text,jsonb) to authenticated;
-- Conserva la API institucional y excluye el circuito veterinario de las operaciones antiguas.
CREATE OR REPLACE FUNCTION mimo_v12_privado.operar(accion text, datos jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
 u uuid := auth.uid();
 correo_actual text;
 admin boolean;
 perfil uuid;
 v_correo text;
 token text;
 inv mimo_v12_privado.invitaciones%rowtype;
 prop mimo_v12_privado.propuestas%rowtype;
 salida jsonb;
begin
 select lower(a.email) into correo_actual from auth.users a
 where a.id=u and a.email_confirmed_at is not null and a.deleted_at is null and a.is_anonymous is not true;
 if u is null or correo_actual is null then raise exception 'Necesitás una cuenta con correo confirmado.'; end if;
 select exists(select 1 from public.permisos p where p.usuario_id=u and p.rol in ('administrador','superadministrador')) into admin;
 if accion in ('crear','listar_admin','revocar','quitar','revisar','crear_ficha') and not admin then raise exception 'Acceso administrativo requerido.'; end if;
 if accion='crear_ficha' then
   insert into public.perfiles_especiales(tipo,nombre,pais,provincia,ciudad,organizacion)
   values(datos->>'tipo',trim(datos->>'nombre'),upper(trim(datos->>'pais')),trim(datos->>'provincia'),trim(datos->>'ciudad'),case when datos->>'tipo'='rescatista' then datos->>'organizacion' else '' end)
   returning id into perfil;
   insert into public.perfiles_especiales_privados(id,contacto,notas) values(perfil,'','');
   return jsonb_build_object('perfil_id',perfil);
 elsif accion='crear' then
   perfil := (datos->>'perfil_id')::uuid; v_correo := lower(trim(datos->>'correo')); token := datos->>'token';
   if v_correo is null or char_length(v_correo)>254 or v_correo !~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+ or token is null or token !~ '^[0-9a-f]{64} then raise exception 'Correo o invitación inválidos.'; end if;
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found then raise exception 'Ficha inexistente o archivada.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Usá el alta veterinaria'; end if;
   update mimo_v12_privado.invitaciones i set revocado_en=now() where i.perfil_id=perfil and i.correo=v_correo and i.usado_en is null and i.revocado_en is null;
   insert into mimo_v12_privado.invitaciones(perfil_id,correo,huella,creado_por) values(perfil,v_correo,sha256(convert_to(token,'UTF8')),u) returning * into inv;
   return jsonb_build_object('id',inv.id,'vence_en',inv.vence_en);
 elsif accion='aceptar' then
   token := datos->>'token';
   if token is null or token !~ '^[0-9a-f]{64} then raise exception 'Invitación inválida.'; end if;
   -- Bloqueo en el mismo orden que crear: primero ficha, luego invitación.
   select i.perfil_id into perfil from mimo_v12_privado.invitaciones i where i.huella=sha256(convert_to(token,'UTF8')) and i.finalidad='responsable';
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found then raise exception 'Invitación inválida, vencida o revocada.'; end if;
   update mimo_v12_privado.invitaciones i set usado_en=now(),usado_por=u
    where i.huella=sha256(convert_to(token,'UTF8')) and i.finalidad='responsable' and i.correo=correo_actual and i.usado_en is null and i.revocado_en is null and i.vence_en>now() returning * into inv;
   if not found then raise exception 'Invitación inválida, vencida, usada, revocada o destinada a otro correo.'; end if;
   insert into mimo_v12_privado.responsables(perfil_id,usuario_id) values(inv.perfil_id,u) on conflict do nothing;
   return jsonb_build_object('perfil_id',inv.perfil_id);
 elsif accion='mis_perfiles' then
   select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'nombre',p.nombre,'tipo',p.tipo,'estado',p.estado,'zona',p.zona,'especies',p.especies,'descripcion',p.descripcion) order by p.nombre),'[]'::jsonb) into salida
   from public.perfiles_especiales p join mimo_v12_privado.responsables r on r.perfil_id=p.id where r.usuario_id=u and p.estado<>'Archivado';
   return salida;
 elsif accion='proponer' then
   perfil := (datos->>'perfil_id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found or not exists(select 1 from mimo_v12_privado.responsables r where r.perfil_id=perfil and r.usuario_id=u) then raise exception 'No administrás esta ficha.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Editá la ficha desde el alta veterinaria'; end if;
   insert into mimo_v12_privado.propuestas(perfil_id,autor_id,zona,especies,descripcion) values(perfil,u,coalesce(datos->>'zona',''),coalesce(datos->>'especies',''),coalesce(datos->>'descripcion',''));
   return jsonb_build_object('ok',true);
 elsif accion='listar_admin' then
   return jsonb_build_object(
    'fichas',(select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'nombre',p.nombre,'tipo',p.tipo,'estado',p.estado) order by p.nombre),'[]'::jsonb) from public.perfiles_especiales p),
    'invitaciones',(select coalesce(jsonb_agg(jsonb_build_object('id',i.id,'perfil_id',i.perfil_id,'nombre',p.nombre,'correo',i.correo,'vence_en',i.vence_en,'estado',case when i.usado_en is not null then 'Usada' when i.revocado_en is not null then 'Revocada' when i.vence_en<=now() then 'Vencida' else 'Pendiente' end) order by i.creado_en desc),'[]'::jsonb) from mimo_v12_privado.invitaciones i join public.perfiles_especiales p on p.id=i.perfil_id where i.finalidad='responsable'),
    'responsables',(select coalesce(jsonb_agg(jsonb_build_object('perfil_id',r.perfil_id,'usuario_id',r.usuario_id,'nombre',p.nombre,'correo',a.email)),'[]'::jsonb) from mimo_v12_privado.responsables r join public.perfiles_especiales p on p.id=r.perfil_id join auth.users a on a.id=r.usuario_id),
    'propuestas',(select coalesce(jsonb_agg(jsonb_build_object('id',s.id,'nombre',p.nombre,'zona',s.zona,'especies',s.especies,'descripcion',s.descripcion,'estado',s.estado) order by s.creado_en desc),'[]'::jsonb) from mimo_v12_privado.propuestas s join public.perfiles_especiales p on p.id=s.perfil_id where s.estado='Pendiente'));
 elsif accion='revocar' then
   update mimo_v12_privado.invitaciones set revocado_en=now() where id=(datos->>'id')::uuid and finalidad='responsable' and usado_en is null and revocado_en is null;
   if not found then raise exception 'La invitación ya no está pendiente.'; end if;
 elsif accion='quitar' then
   perfil := (datos->>'perfil_id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil for update;
   delete from mimo_v12_privado.responsables r where r.perfil_id=perfil and r.usuario_id=(datos->>'usuario_id')::uuid;
   update mimo_v12_privado.invitaciones i set revocado_en=now() where i.perfil_id=perfil and i.usado_en is null and i.revocado_en is null and i.correo=(select lower(a.email) from auth.users a where a.id=(datos->>'usuario_id')::uuid);
   update mimo_v12_privado.propuestas s set estado='Rechazada',revisado_en=now() where s.perfil_id=perfil and s.autor_id=(datos->>'usuario_id')::uuid and s.estado='Pendiente';
 elsif accion='revisar' then
   select s.perfil_id into perfil from mimo_v12_privado.propuestas s where s.id=(datos->>'id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil for update;
   select * into prop from mimo_v12_privado.propuestas s where s.id=(datos->>'id')::uuid and s.estado='Pendiente' for update;
   if not found then raise exception 'Propuesta ya revisada o inexistente.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Revisá la ficha desde el alta veterinaria'; end if;
   if datos->>'decision'='Aprobada' then
     update public.perfiles_especiales p set zona=prop.zona,especies=prop.especies,descripcion=prop.descripcion,actualizado_en=now() where p.id=prop.perfil_id and p.estado<>'Archivado';
     if not found then raise exception 'La ficha está archivada.'; end if;
   elsif datos->>'decision' is distinct from 'Rechazada' then raise exception 'Decisión inválida.'; end if;
   update mimo_v12_privado.propuestas set estado=datos->>'decision',revisado_en=now() where id=prop.id;
 else raise exception 'Operación inválida.';
 end if;
 return jsonb_build_object('ok',true);
end; $function$;
commit;
 or char_length(prof->>'nombre')>100 or char_length(prof->>'matricula')>80 or char_length((prof->>'jurisdiccion')||' · '||(prof->>'entidad'))>180 or char_length(prof->>'provincia')>100 or char_length(prof->>'localidad')>100 or char_length(coalesce(prof->>'cobertura',''))>300 or char_length(prof->>'especies')>300 or char_length(coalesce(prof->>'especialidades',''))>300 then raise exception 'Revisá la extensión de los campos profesionales'; end if;
   if pc and not mimo_v12_privado.vet_completo(clin,array['nombre','direccion','pais','provincia','localidad','servicios']) then raise exception 'Completá la clínica si solicitás publicarla'; end if;
   if pe and (not mimo_v12_privado.vet_completo(est,array['servicios','especies','tamanos','modalidad']) or not mimo_v12_privado.vet_completo(clin,array['nombre','direccion','pais','provincia','localidad'])) then raise exception 'Completá la estética y su establecimiento si solicitás publicarla'; end if;
  end if;
  if coalesce(clin->>'lat','')<>'' or coalesce(clin->>'lng','')<>'' then
   if coalesce(clin->>'lat','') !~ '^-?[0-9]+(\.[0-9]+)?$' or coalesce(clin->>'lng','') !~ '^-?[0-9]+(\.[0-9]+)?$' then raise exception 'Coordenadas inválidas'; end if;
   if abs((clin->>'lat')::numeric)>90 or abs((clin->>'lng')::numeric)>180 then raise exception 'Coordenadas inválidas'; end if;
  end if;
  insert into mimo_v12_privado.vet_personal(perfil_id,datos) values(p,personal) on conflict on constraint vet_personal_pkey do update set datos=excluded.datos;
  update mimo_v12_privado.vet_alta a set profesional=prof,solicita=pp,estado=case when enviar then 'pendiente' else 'borrador' end,verificado_en=null,actualizado_en=now() where a.perfil_id=p;
  -- Solo la ficha gestionada por este flujo pasa a revisión. No borra reservas ni datos históricos.
  update public.perfiles_especiales f set estado='Borrador',autorizado=false,actualizado_en=now() where f.id=p;
  insert into mimo_v12_privado.vet_clinicas(perfil_id,datos,activa,solicita,estado) values(p,clin,tc,pc,case when enviar and pc then 'pendiente' else 'borrador' end) on conflict on constraint vet_clinicas_perfil_id_key do update set datos=excluded.datos,activa=excluded.activa,solicita=excluded.solicita,estado=excluded.estado returning id into cid;
  insert into mimo_v12_privado.vet_esteticas(clinica_id,datos,activa,solicita,estado) values(cid,est,te,pe,case when enviar and pe then 'pendiente' else 'borrador' end) on conflict on constraint vet_esteticas_clinica_id_key do update set datos=excluded.datos,activa=excluded.activa,solicita=excluded.solicita,estado=excluded.estado;
  return mimo_v12_privado.vet_datos(p)||jsonb_build_object('correo',correo);
 elsif accion='revisar' then
  destino:=datos->>'entidad';decision:=datos->>'decision';nota:=btrim(coalesce(datos->>'nota',''));
  if destino not in ('profesional','clinica','estetica') or decision not in ('aprobado','rechazado','suspendido') or char_length(nota) not between 1 and 1200 then raise exception 'Decisión inválida o sin motivo'; end if;
  if v.titular is null or not exists(select 1 from mimo_v12_privado.responsables r where r.perfil_id=p and r.usuario_id=v.titular) or v.titular=u then raise exception 'No se puede revisar esta ficha'; end if;
  if destino='profesional' then
   if decision='aprobado' and (v.estado<>'pendiente' or coalesce((datos->>'matricula_comprobada')::boolean,false) is not true) then raise exception 'Requiere matrícula comprobada y ficha pendiente'; end if;
   prof:=v.profesional;
   update mimo_v12_privado.vet_alta a set estado=decision,verificado_en=case when decision='aprobado' then now() else null end,actualizado_en=now() where a.perfil_id=p;
   if decision='aprobado' then
    update public.perfiles_especiales f set nombre=prof->>'nombre',pais=prof->>'pais',provincia=prof->>'provincia',ciudad=prof->>'localidad',zona=coalesce(prof->>'cobertura',''),especies=prof->>'especies',matricula=prof->>'matricula',autoridad=(prof->>'jurisdiccion')||' · '||(prof->>'entidad'),especialidad=coalesce(prof->>'especialidades',''),descripcion=coalesce(prof->>'descripcion',''),estado=case when v.solicita then 'Publicado local' else 'Borrador' end,autorizado=v.solicita,actualizado_en=now() where f.id=p;
   else update public.perfiles_especiales f set estado='Borrador',autorizado=false,actualizado_en=now() where f.id=p; end if;
  elsif destino='clinica' then
   update mimo_v12_privado.vet_clinicas c set estado=decision where c.perfil_id=p and (decision<>'aprobado' or (c.estado='pendiente' and c.activa and c.solicita and mimo_v12_privado.vet_aprobado(p)));
   if not found then raise exception 'Clínica no pendiente o profesional no aprobado'; end if;
  else
   update mimo_v12_privado.vet_esteticas e set estado=decision from mimo_v12_privado.vet_clinicas c where c.perfil_id=p and e.clinica_id=c.id and (decision<>'aprobado' or (e.estado='pendiente' and e.activa and e.solicita and c.activa and mimo_v12_privado.vet_aprobado(p)));
   if not found then raise exception 'Estética no pendiente o profesional no aprobado'; end if;
  end if;
  insert into mimo_v12_privado.vet_auditoria(perfil_id,actor,accion,nota) values(p,u,destino||':'||decision,nota);
  return jsonb_build_object('ok',true);
 end if;
 raise exception 'Operación inválida';
end $$;
-- Evita publicación por el editor institucional anterior mientras no exista aprobación.
create or replace function mimo_v12_privado.vet_proteger_publicacion()
returns trigger language plpgsql security definer set search_path='' as $$
begin
 if new.estado='Publicado local' and exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=new.id) and not exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=new.id and a.solicita and mimo_v12_privado.vet_aprobado(new.id) and new.tipo='veterinario' and new.autorizado and a.profesional->>'matricula'=new.matricula and a.profesional->>'nombre'=new.nombre and ((a.profesional->>'jurisdiccion')||' · '||(a.profesional->>'entidad'))=new.autoridad and a.profesional->>'pais'=new.pais and a.profesional->>'provincia'=new.provincia and a.profesional->>'localidad'=new.ciudad and a.profesional->>'especies'=new.especies and coalesce(a.profesional->>'cobertura','')=new.zona and coalesce(a.profesional->>'especialidades','')=new.especialidad and coalesce(a.profesional->>'descripcion','')=new.descripcion) then raise exception 'La ficha veterinaria requiere revisión y consentimiento'; end if;
 return new;
end $$;
create trigger vet_proteger_publicacion before update on public.perfiles_especiales for each row execute function mimo_v12_privado.vet_proteger_publicacion();
-- Si se retira un responsable, retirar la ficha del directorio sin borrar sus datos.
create or replace function mimo_v12_privado.vet_retira_responsable()
returns trigger language plpgsql security definer set search_path='' as $
begin
 if exists(select 1 from mimo_v12_privado.vet_alta a where a.perfil_id=old.perfil_id and a.titular=old.usuario_id) then
  update mimo_v12_privado.vet_alta a set estado='suspendido',verificado_en=null,actualizado_en=now() where a.perfil_id=old.perfil_id;
  update public.perfiles_especiales f set estado='Borrador',autorizado=false where f.id=old.perfil_id and f.estado<>'Archivado';
  insert into mimo_v12_privado.vet_auditoria(perfil_id,actor,accion) select old.perfil_id,coalesce(auth.uid(),old.usuario_id),'retirar_responsable';
 end if;
 return old;
end $;
create trigger vet_retira_responsable after delete on mimo_v12_privado.responsables for each row execute function mimo_v12_privado.vet_retira_responsable();
revoke all on function mimo_v12_privado.vet_retira_responsable() from public,anon,authenticated;
create or replace function public.mimo_vet_v1(accion text,datos jsonb default '{}'::jsonb)
returns jsonb language sql set search_path='' as $$ select mimo_v12_privado.vet_operar(accion,datos) $$;
revoke all on function mimo_v12_privado.vet_confirmado(),mimo_v12_privado.vet_admin(),mimo_v12_privado.vet_titular(uuid),mimo_v12_privado.vet_aprobado(uuid),mimo_v12_privado.vet_campos(jsonb,text[]),mimo_v12_privado.vet_completo(jsonb,text[]),mimo_v12_privado.vet_datos(uuid),mimo_v12_privado.vet_operar(text,jsonb),mimo_v12_privado.vet_proteger_publicacion() from public,anon,authenticated;
revoke all on function public.mimo_vet_v1(text,jsonb) from public,anon;
grant execute on function mimo_v12_privado.vet_operar(text,jsonb),public.mimo_vet_v1(text,jsonb) to authenticated;
-- Conserva la API institucional y excluye el circuito veterinario de las operaciones antiguas.
CREATE OR REPLACE FUNCTION mimo_v12_privado.operar(accion text, datos jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
 u uuid := auth.uid();
 correo_actual text;
 admin boolean;
 perfil uuid;
 v_correo text;
 token text;
 inv mimo_v12_privado.invitaciones%rowtype;
 prop mimo_v12_privado.propuestas%rowtype;
 salida jsonb;
begin
 select lower(a.email) into correo_actual from auth.users a
 where a.id=u and a.email_confirmed_at is not null and a.deleted_at is null and a.is_anonymous is not true;
 if u is null or correo_actual is null then raise exception 'Necesitás una cuenta con correo confirmado.'; end if;
 select exists(select 1 from public.permisos p where p.usuario_id=u and p.rol in ('administrador','superadministrador')) into admin;
 if accion in ('crear','listar_admin','revocar','quitar','revisar','crear_ficha') and not admin then raise exception 'Acceso administrativo requerido.'; end if;
 if accion='crear_ficha' then
   insert into public.perfiles_especiales(tipo,nombre,pais,provincia,ciudad,organizacion)
   values(datos->>'tipo',trim(datos->>'nombre'),upper(trim(datos->>'pais')),trim(datos->>'provincia'),trim(datos->>'ciudad'),case when datos->>'tipo'='rescatista' then datos->>'organizacion' else '' end)
   returning id into perfil;
   insert into public.perfiles_especiales_privados(id,contacto,notas) values(perfil,'','');
   return jsonb_build_object('perfil_id',perfil);
 elsif accion='crear' then
   perfil := (datos->>'perfil_id')::uuid; v_correo := lower(trim(datos->>'correo')); token := datos->>'token';
   if v_correo is null or char_length(v_correo)>254 or v_correo !~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+ or token is null or token !~ '^[0-9a-f]{64} then raise exception 'Correo o invitación inválidos.'; end if;
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found then raise exception 'Ficha inexistente o archivada.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Usá el alta veterinaria'; end if;
   update mimo_v12_privado.invitaciones i set revocado_en=now() where i.perfil_id=perfil and i.correo=v_correo and i.usado_en is null and i.revocado_en is null;
   insert into mimo_v12_privado.invitaciones(perfil_id,correo,huella,creado_por) values(perfil,v_correo,sha256(convert_to(token,'UTF8')),u) returning * into inv;
   return jsonb_build_object('id',inv.id,'vence_en',inv.vence_en);
 elsif accion='aceptar' then
   token := datos->>'token';
   if token is null or token !~ '^[0-9a-f]{64} then raise exception 'Invitación inválida.'; end if;
   -- Bloqueo en el mismo orden que crear: primero ficha, luego invitación.
   select i.perfil_id into perfil from mimo_v12_privado.invitaciones i where i.huella=sha256(convert_to(token,'UTF8')) and i.finalidad='responsable';
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found then raise exception 'Invitación inválida, vencida o revocada.'; end if;
   update mimo_v12_privado.invitaciones i set usado_en=now(),usado_por=u
    where i.huella=sha256(convert_to(token,'UTF8')) and i.finalidad='responsable' and i.correo=correo_actual and i.usado_en is null and i.revocado_en is null and i.vence_en>now() returning * into inv;
   if not found then raise exception 'Invitación inválida, vencida, usada, revocada o destinada a otro correo.'; end if;
   insert into mimo_v12_privado.responsables(perfil_id,usuario_id) values(inv.perfil_id,u) on conflict do nothing;
   return jsonb_build_object('perfil_id',inv.perfil_id);
 elsif accion='mis_perfiles' then
   select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'nombre',p.nombre,'tipo',p.tipo,'estado',p.estado,'zona',p.zona,'especies',p.especies,'descripcion',p.descripcion) order by p.nombre),'[]'::jsonb) into salida
   from public.perfiles_especiales p join mimo_v12_privado.responsables r on r.perfil_id=p.id where r.usuario_id=u and p.estado<>'Archivado';
   return salida;
 elsif accion='proponer' then
   perfil := (datos->>'perfil_id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil and p.estado<>'Archivado' for update;
   if not found or not exists(select 1 from mimo_v12_privado.responsables r where r.perfil_id=perfil and r.usuario_id=u) then raise exception 'No administrás esta ficha.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Editá la ficha desde el alta veterinaria'; end if;
   insert into mimo_v12_privado.propuestas(perfil_id,autor_id,zona,especies,descripcion) values(perfil,u,coalesce(datos->>'zona',''),coalesce(datos->>'especies',''),coalesce(datos->>'descripcion',''));
   return jsonb_build_object('ok',true);
 elsif accion='listar_admin' then
   return jsonb_build_object(
    'fichas',(select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'nombre',p.nombre,'tipo',p.tipo,'estado',p.estado) order by p.nombre),'[]'::jsonb) from public.perfiles_especiales p),
    'invitaciones',(select coalesce(jsonb_agg(jsonb_build_object('id',i.id,'perfil_id',i.perfil_id,'nombre',p.nombre,'correo',i.correo,'vence_en',i.vence_en,'estado',case when i.usado_en is not null then 'Usada' when i.revocado_en is not null then 'Revocada' when i.vence_en<=now() then 'Vencida' else 'Pendiente' end) order by i.creado_en desc),'[]'::jsonb) from mimo_v12_privado.invitaciones i join public.perfiles_especiales p on p.id=i.perfil_id where i.finalidad='responsable'),
    'responsables',(select coalesce(jsonb_agg(jsonb_build_object('perfil_id',r.perfil_id,'usuario_id',r.usuario_id,'nombre',p.nombre,'correo',a.email)),'[]'::jsonb) from mimo_v12_privado.responsables r join public.perfiles_especiales p on p.id=r.perfil_id join auth.users a on a.id=r.usuario_id),
    'propuestas',(select coalesce(jsonb_agg(jsonb_build_object('id',s.id,'nombre',p.nombre,'zona',s.zona,'especies',s.especies,'descripcion',s.descripcion,'estado',s.estado) order by s.creado_en desc),'[]'::jsonb) from mimo_v12_privado.propuestas s join public.perfiles_especiales p on p.id=s.perfil_id where s.estado='Pendiente'));
 elsif accion='revocar' then
   update mimo_v12_privado.invitaciones set revocado_en=now() where id=(datos->>'id')::uuid and finalidad='responsable' and usado_en is null and revocado_en is null;
   if not found then raise exception 'La invitación ya no está pendiente.'; end if;
 elsif accion='quitar' then
   perfil := (datos->>'perfil_id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil for update;
   delete from mimo_v12_privado.responsables r where r.perfil_id=perfil and r.usuario_id=(datos->>'usuario_id')::uuid;
   update mimo_v12_privado.invitaciones i set revocado_en=now() where i.perfil_id=perfil and i.usado_en is null and i.revocado_en is null and i.correo=(select lower(a.email) from auth.users a where a.id=(datos->>'usuario_id')::uuid);
   update mimo_v12_privado.propuestas s set estado='Rechazada',revisado_en=now() where s.perfil_id=perfil and s.autor_id=(datos->>'usuario_id')::uuid and s.estado='Pendiente';
 elsif accion='revisar' then
   select s.perfil_id into perfil from mimo_v12_privado.propuestas s where s.id=(datos->>'id')::uuid;
   perform 1 from public.perfiles_especiales p where p.id=perfil for update;
   select * into prop from mimo_v12_privado.propuestas s where s.id=(datos->>'id')::uuid and s.estado='Pendiente' for update;
   if not found then raise exception 'Propuesta ya revisada o inexistente.'; end if;
   if exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id=perfil) then raise exception 'Revisá la ficha desde el alta veterinaria'; end if;
   if datos->>'decision'='Aprobada' then
     update public.perfiles_especiales p set zona=prop.zona,especies=prop.especies,descripcion=prop.descripcion,actualizado_en=now() where p.id=prop.perfil_id and p.estado<>'Archivado';
     if not found then raise exception 'La ficha está archivada.'; end if;
   elsif datos->>'decision' is distinct from 'Rechazada' then raise exception 'Decisión inválida.'; end if;
   update mimo_v12_privado.propuestas set estado=datos->>'decision',revisado_en=now() where id=prop.id;
 else raise exception 'Operación inválida.';
 end if;
 return jsonb_build_object('ok',true);
end; $function$;
commit;
