-- Alta veterinaria guiada: reutiliza perfiles_especiales, invitaciones y responsables ya existentes.
-- No altera la autenticación, no publica matrículas verificadas ni habilita turneros/guardias.
alter table mimo_v12_privado.invitaciones
  add column if not exists finalidad text not null default 'responsable';
alter table mimo_v12_privado.invitaciones
  drop constraint if exists invitaciones_finalidad_check;
alter table mimo_v12_privado.invitaciones
  add constraint invitaciones_finalidad_check check(finalidad in ('responsable','veterinario'));
create table if not exists mimo_v12_privado.vet_registros (
  perfil_id uuid primary key references public.perfiles_especiales(id) on delete cascade,
  titular uuid not null unique references auth.users(id) on delete cascade,
  estado text not null default 'borrador' check (estado in ('borrador','pendiente','verificado','observado','rechazado')),
  datos jsonb not null default '{}'::jsonb,
  enviado_en timestamptz,
  verificado_en timestamptz,
  observacion text not null default '',
  actualizado_en timestamptz not null default now(),
  constraint vet_registros_datos_objeto check (jsonb_typeof(datos)='object')
);
alter table mimo_v12_privado.vet_registros enable row level security;
revoke all on mimo_v12_privado.vet_registros from public,anon,authenticated;
create index if not exists vet_registros_estado_idx on mimo_v12_privado.vet_registros(estado) where enviado_en is not null;
create or replace function public.mimo_vet_registro_v1(accion text, datos jsonb default '{}'::jsonb)
returns jsonb language plpgsql security definer set search_path='' as $mimos$
declare
  u uuid := auth.uid();
  correo_actual text;
  p uuid;
  i mimo_v12_privado.invitaciones%rowtype;
  v mimo_v12_privado.vet_registros%rowtype;
  payload jsonb;
  documento jsonb;
  bloque jsonb;
  clinica jsonb;
  limpia_clinicas jsonb:='[]'::jsonb;
  c jsonb;
  t text;
  permitido boolean:=false;
  adm boolean:=false;
  viejo jsonb;
  n integer;
begin
  if u is null then raise exception 'Iniciá sesión para continuar.'; end if;
  select lower(email) into correo_actual from auth.users
    where id=u and email_confirmed_at is not null and deleted_at is null and is_anonymous is not true;
  if correo_actual is null then raise exception 'Primero confirmá el correo de tu cuenta Mimos.'; end if;
  select exists(select 1 from public.permisos where usuario_id=u and rol in ('administrador','superadministrador')) into adm;
  if accion='aceptar' then
    t:=datos->>'token';
    if t is null or t !~ '^[0-9a-f]{64}$' then raise exception 'El enlace de invitación no es válido.'; end if;
    select invit.perfil_id into p from mimo_v12_privado.invitaciones invit
      where invit.huella=sha256(convert_to(t,'UTF8')) and invit.finalidad='veterinario';
    if p is null then raise exception 'No encontramos una invitación veterinaria válida.'; end if;
    perform 1 from public.perfiles_especiales f where f.id=p and f.tipo='veterinario' and f.estado<>'Archivado' for update;
    if not found then raise exception 'El perfil invitado no está disponible.'; end if;
    update mimo_v12_privado.invitaciones invit set usado_en=now(),usado_por=u
      where invit.huella=sha256(convert_to(t,'UTF8')) and invit.finalidad='veterinario'
        and invit.correo=correo_actual and invit.usado_en is null and invit.revocado_en is null and invit.vence_en>now()
      returning * into i;
    if not found then raise exception 'La invitación venció, ya se utilizó o pertenece a otro correo.'; end if;
    if exists(select 1 from mimo_v12_privado.vet_registros where titular=u or perfil_id=p) then
      raise exception 'Esta cuenta o ficha ya tiene una inscripción veterinaria.'; end if;
    insert into mimo_v12_privado.responsables(perfil_id,usuario_id) values(p,u) on conflict do nothing;
    insert into mimo_v12_privado.vet_registros(perfil_id,titular) values(p,u);
    return jsonb_build_object('id',p,'estado','borrador');
  end if;
  if accion='mi' then
    return (select jsonb_build_object('id',a.perfil_id,'estado',a.estado,'datos',a.datos,
      'verificado_en',a.verificado_en,'observacion',a.observacion,'enviado_en',a.enviado_en,
      'correo',correo_actual) from mimo_v12_privado.vet_registros a
      where a.titular=u and exists(select 1 from mimo_v12_privado.responsables r
        where r.perfil_id=a.perfil_id and r.usuario_id=u)
      and exists(select 1 from public.perfiles_especiales f where f.id=a.perfil_id and f.tipo='veterinario' and f.estado<>'Archivado'));
  end if;
  if accion in ('guardar','enviar') then
    select * into v from mimo_v12_privado.vet_registros a
      where a.titular=u and exists(select 1 from mimo_v12_privado.responsables r where r.perfil_id=a.perfil_id and r.usuario_id=u)
      for update;
    if not found then raise exception 'Necesitás una invitación profesional aceptada para registrar la ficha.'; end if;
    if not exists(select 1 from mimo_v12_privado.invitaciones invit
      where invit.perfil_id=v.perfil_id and invit.usado_por=u and invit.finalidad='veterinario'
      and invit.usado_en is not null and invit.revocado_en is null) then
      raise exception 'Tu habilitación de inscripción profesional no está disponible.'; end if;
    if v.estado='verificado' then
      raise exception 'Los cambios a un perfil verificado requieren revisión. Contactá al equipo de Mimos.';
    end if;
    payload:=datos->'formulario';
    if payload is null or jsonb_typeof(payload)<>'object' or length(payload::text)>75000 then
      raise exception 'No se pudo interpretar el formulario.'; end if;
    if jsonb_typeof(coalesce(payload->'personal','{}'::jsonb))<>'object'
     or jsonb_typeof(coalesce(payload->'matricula','{}'::jsonb))<>'object'
     or jsonb_typeof(coalesce(payload->'contactos','{}'::jsonb))<>'object'
     or jsonb_typeof(coalesce(payload->'consultorios','[]'::jsonb))<>'array'
     or jsonb_typeof(coalesce(payload->'modalidades','[]'::jsonb))<>'array'
     or jsonb_typeof(coalesce(payload->'animales','[]'::jsonb))<>'array'
     or jsonb_typeof(coalesce(payload->'servicios','[]'::jsonb))<>'array' then
       raise exception 'Revisá las opciones seleccionadas y los lugares de atención.';
    end if;
    if jsonb_array_length(coalesce(payload->'consultorios','[]'::jsonb))>12 then raise exception 'Podés registrar hasta 12 establecimientos.'; end if;
    if length(coalesce(payload->'presentacion'->>0,payload->>'presentacion',''))>1200 then raise exception 'La presentación es demasiado extensa.'; end if;
    if coalesce(payload->>'foto_path','')<>'' and payload->>'foto_path'<>u::text||'/'||v.perfil_id::text||'.jpg' then
      raise exception 'La foto seleccionada no pertenece a tu perfil.';
    end if;
    if accion='enviar' then
      if length(trim(coalesce(payload->'personal'->>'nombre','')))=0 or length(trim(coalesce(payload->'personal'->>'apellido','')))=0
       or length(trim(coalesce(payload->'matricula'->>'numero','')))=0
       or length(trim(coalesce(payload->'matricula'->>'jurisdiccion','')))=0 then
         raise exception 'Completá nombre, apellido, matrícula y jurisdicción.'; end if;
      if length(payload->'personal'->>'nombre')>100 or length(payload->'personal'->>'apellido')>100
       or length(payload->'matricula'->>'numero')>80 or length(payload->'matricula'->>'jurisdiccion')>100 then
         raise exception 'Alguno de los datos personales o de matrícula es demasiado largo.'; end if;
      if length(coalesce(payload->'contactos'->>'correoPublico',''))>254 or
        (coalesce(payload->'contactos'->>'correoPublico','')<>'' and payload->'contactos'->>'correoPublico' !~ '^[^[:space:]@]+@[^[:space:]@]+[.][^[:space:]@]+
      if jsonb_array_length(coalesce(payload->'modalidades','[]'::jsonb))<1 then raise exception 'Elegí al menos una modalidad de atención.'; end if;
      if jsonb_array_length(coalesce(payload->'animales','[]'::jsonb))<1 or jsonb_array_length(coalesce(payload->'servicios','[]'::jsonb))<1 then
        raise exception 'Indicá qué animales atendés y qué servicios ofrecés.'; end if;
      if coalesce(payload->'modalidades','[]'::jsonb) ? 'consultorio' and jsonb_array_length(coalesce(payload->'consultorios','[]'::jsonb))<1 then
        raise exception 'Agregá un consultorio o quitá esa modalidad.'; end if;
      if payload->'modalidades' ? 'consultorio' then
        for clinica in select value from jsonb_array_elements(payload->'consultorios') loop
          if length(trim(coalesce(clinica->>'nombre','')))=0 or length(trim(coalesce(clinica->>'calle','')))=0
           or length(trim(coalesce(clinica->>'ciudad','')))=0 or length(trim(coalesce(clinica->>'provincia','')))=0 then
            raise exception 'Completá nombre, dirección, ciudad y provincia de cada consultorio.'; end if;
          if jsonb_typeof(clinica->'horarios')<>'object' or coalesce(clinica->'horarios'->>'modo','') not in ('franjas','coordinar','variables') then
            raise exception 'Revisá los horarios del consultorio.'; end if;
        end loop;
      end if;
    end if;
) then
        raise exception 'Revisá el correo profesional público.'; end if;
      if exists(select 1 from jsonb_array_elements_text(payload->'modalidades') v where v not in ('consultorio','domicilio','distancia','guardias')) then
        raise exception 'Hay una modalidad desconocida.'; end if;
      if exists(select 1 from jsonb_array_elements_text(payload->'animales') v where v not in ('perros','gatos','aves','exoticos','equinos','granja','otros')) then
        raise exception 'Hay una categoría de animales desconocida.'; end if;
      if exists(select 1 from jsonb_array_elements_text(payload->'servicios') v where v not in ('clinica','vacunacion','diagnostico','odontologia','cirugia','rehabilitacion','nutricion','otros')) then
        raise exception 'Hay una categoría de servicios desconocida.'; end if;
      if coalesce((payload->>'acepta')::boolean,false) is not true then raise exception 'Necesitamos tu aceptación expresa de las condiciones.'; end if;
      if jsonb_array_length(coalesce(payload->'modalidades','[]'::jsonb))<1 then raise exception 'Elegí al menos una modalidad de atención.'; end if;
      if jsonb_array_length(coalesce(payload->'animales','[]'::jsonb))<1 or jsonb_array_length(coalesce(payload->'servicios','[]'::jsonb))<1 then
        raise exception 'Indicá qué animales atendés y qué servicios ofrecés.'; end if;
      if coalesce(payload->'modalidades','[]'::jsonb) ? 'consultorio' and jsonb_array_length(coalesce(payload->'consultorios','[]'::jsonb))<1 then
        raise exception 'Agregá un consultorio o quitá esa modalidad.'; end if;
      if payload->'modalidades' ? 'consultorio' then
        for clinica in select value from jsonb_array_elements(payload->'consultorios') loop
          if length(trim(coalesce(clinica->>'nombre','')))=0 or length(trim(coalesce(clinica->>'calle','')))=0
           or length(trim(coalesce(clinica->>'ciudad','')))=0 or length(trim(coalesce(clinica->>'provincia','')))=0 then
            raise exception 'Completá nombre, dirección, ciudad y provincia de cada consultorio.'; end if;
        end loop;
      end if;
    end if;
    -- Estado controlado exclusivamente por el servidor, nunca tomado del JSON del cliente.
    update mimo_v12_privado.vet_registros a
      set datos=payload-'acepta',estado=case when accion='enviar' then 'pendiente' else 'borrador' end,
      enviado_en=case when accion='enviar' then now() else null end,
      verificado_en=null, observacion='',actualizado_en=now()
      where a.perfil_id=v.perfil_id;
    -- Las fichas ordinarias no se convierten en publicadas/verificadas por enviar el formulario.
    update public.perfiles_especiales f set autorizado=false,estado='Borrador',actualizado_en=now()
      where f.id=v.perfil_id and f.tipo='veterinario';
    return jsonb_build_object('id',v.perfil_id,'estado',case when accion='enviar' then 'pendiente' else 'borrador' end,
      'datos',payload-'acepta','correo',correo_actual);
  end if;
  if accion='publico' then
    return coalesce((select jsonb_agg(jsonb_build_object(
      'id',a.perfil_id,'registroNuevo',true,'estado',a.estado,'verificado_en',a.verificado_en,
      'nombre',trim(coalesce(a.datos->'personal'->>'nombre','')||' '||coalesce(a.datos->'personal'->>'apellido','')),
      'matricula',a.datos->'matricula','animales',a.datos->'animales','servicios',a.datos->'servicios',
      'otrosAnimales',a.datos->>'otrosAnimales','otrosServicios',a.datos->>'otrosServicios',
      'modalidades',a.datos->'modalidades','presentacion',a.datos->>'presentacion',
      'foto_path',a.datos->>'foto_path',
      'contactos',jsonb_build_object(
        'whatsapp',case when a.datos->'contactos'->>'publicarWhatsapp'='true' then a.datos->'contactos'->>'whatsapp' else '' end,
        'telefono',case when a.datos->'contactos'->>'publicarTelefono'='true' then a.datos->'contactos'->>'telefono' else '' end,
        'correoPublico',coalesce(a.datos->'contactos'->>'correoPublico','')),
      'consultorios',coalesce((
        select jsonb_agg(jsonb_build_object('nombre',c.value->>'nombre','calle',c.value->>'calle',
          'ciudad',c.value->>'ciudad','provincia',c.value->>'provincia',
          'horarios',c.value->'horarios','contactos',
          case when c.value->>'usarGenerales'='true' then jsonb_build_object(
            'whatsapp',case when a.datos->'contactos'->>'publicarWhatsapp'='true' then a.datos->'contactos'->>'whatsapp' else '' end,
            'telefono',case when a.datos->'contactos'->>'publicarTelefono'='true' then a.datos->'contactos'->>'telefono' else '' end)
          else jsonb_build_object(
            'whatsapp',case when c.value->'contactos'->>'publicarWhatsapp'='true' then c.value->'contactos'->>'whatsapp' else '' end,
            'telefono',case when c.value->'contactos'->>'publicarTelefono'='true' then c.value->'contactos'->>'telefono' else '' end) end))
        from jsonb_array_elements(coalesce(a.datos->'consultorios','[]'::jsonb)) c
      ),'[]'::jsonb),
      'domicilio',jsonb_build_object('localidades',a.datos->'domicilio'->>'localidades','zonas',a.datos->'domicilio'->>'zonas',
        'horarios',a.datos->'domicilio'->'horarios'),
      'distancia',jsonb_build_object('medios',a.datos->'distancia'->'medios',
        'otro',a.datos->'distancia'->>'otro','horarios',a.datos->'distancia'->'horarios')
    ) order by a.enviado_en desc)
    from mimo_v12_privado.vet_registros a
    join public.perfiles_especiales f on f.id=a.perfil_id
    where a.enviado_en is not null and a.estado in ('pendiente','verificado','observado')
      and f.tipo='veterinario' and f.estado<>'Archivado'), '[]'::jsonb);
  end if;
  if accion='revisar_estado' then
    if not adm then raise exception 'Revisión reservada al administrador.'; end if;
    p:=(datos->>'id')::uuid;
    t:=datos->>'decision';
    if t not in ('verificado','observado','rechazado') then raise exception 'Decisión no válida.'; end if;
    if trim(coalesce(datos->>'nota',''))='' then raise exception 'La revisión requiere una justificación.'; end if;
    if t='verificado' and coalesce(datos->>'matricula_comprobada','false')<>'true' then
      raise exception 'No se puede verificar un profesional sin confirmar su matrícula mediante el procedimiento administrativo.';
    end if;
    update mimo_v12_privado.vet_registros set estado=t,
      verificado_en=case when t='verificado' then now() else null end,
      observacion=left(datos->>'nota',1200),actualizado_en=now()
      where perfil_id=p and enviado_en is not null and titular<>u;
    if not found then raise exception 'No se encontró una inscripción pendiente de otra persona.'; end if;
    return jsonb_build_object('id',p,'estado',t);
  end if;
  raise exception 'Operación veterinaria desconocida.';
end;
$mimos$;
revoke all on function public.mimo_vet_registro_v1(text,jsonb) from public,anon,authenticated;
grant execute on function public.mimo_vet_registro_v1(text,jsonb) to authenticated;
