-- Acceso temporal para que un administrador pruebe el alta veterinaria desde Administración.
-- Conserva el modelo de invitaciones: registra una autorización interna de un solo uso,
-- ligada a la cuenta administradora, sin publicar ni verificar el borrador.
create or replace function public.mimo_vet_admin_temporal_v1()
returns jsonb
language plpgsql security definer set search_path='' as $mimo_admin$
declare
  u uuid := auth.uid();
  correo_confirmado text;
  perfil uuid;
  ficha mimo_v12_privado.vet_registros%rowtype;
begin
  if u is null then raise exception 'Iniciá sesión para continuar.'; end if;
  select lower(email) into correo_confirmado
    from auth.users where id=u and email_confirmed_at is not null
      and deleted_at is null and is_anonymous is not true;
  if correo_confirmado is null then raise exception 'Confirmá el correo de tu cuenta Mimos.'; end if;

  if not exists (
    select 1 from public.permisos p where p.usuario_id=u
      and p.rol in ('administrador','superadministrador')
  ) then
    raise exception 'Solo Administración puede habilitar esta prueba del registro profesional.';
  end if;

  -- Si ya se comenzó la inscripción, abrir el mismo perfil, no crear otro.
  select * into ficha from mimo_v12_privado.vet_registros v
    where v.titular=u limit 1;
  if found then
    return jsonb_build_object('id',ficha.perfil_id,'estado',ficha.estado,'existente',true);
  end if;

  -- Se reutilizan perfiles especiales, responsables e invitaciones de Mimos.
  insert into public.perfiles_especiales(tipo,nombre,pais,provincia,ciudad)
    values('veterinario','Inscripción profesional en preparación','AR','Pendiente','Pendiente')
    returning id into perfil;
  insert into public.perfiles_especiales_privados(id,contacto,notas)
    values(perfil,'','');
  insert into mimo_v12_privado.responsables(perfil_id,usuario_id)
    values(perfil,u);
  insert into mimo_v12_privado.vet_registros(perfil_id,titular,estado)
    values(perfil,u,'borrador');
  -- Huella aleatoria de un permiso consumido administrativamente; no se crea
  -- ningún enlace ni token reutilizable o expuesto al navegador.
  insert into mimo_v12_privado.invitaciones
    (perfil_id,correo,huella,creado_por,finalidad,usado_en,usado_por)
    values(perfil,correo_confirmado,extensions.gen_random_bytes(32),u,'veterinario',now(),u);
  return jsonb_build_object('id',perfil,'estado','borrador','existente',false);
end;
$mimo_admin$;
revoke all on function public.mimo_vet_admin_temporal_v1() from public,anon,authenticated;
grant execute on function public.mimo_vet_admin_temporal_v1() to authenticated;
