-- Compatibilidad con los endpoints históricos: impedir saltarse revisión, sin borrar datos.
begin;
create or replace function mimo_v12_privado.vet_v12_dispatch(accion text,datos jsonb)
returns jsonb language plpgsql security definer set search_path='' as $$
declare p uuid; d jsonb; k text; a jsonb;
begin
 if mimo_v12_privado.vet_confirmado() is null then raise exception 'Iniciá sesión con correo confirmado'; end if;
 if accion in ('crear','quitar','proponer') then p:=(datos->>'perfil_id')::uuid;
 elsif accion='aceptar' then
  if coalesce(datos->>'token','') ~ '^[0-9a-f]{64}$' then select i.perfil_id into p from mimo_v12_privado.invitaciones i where i.huella=sha256(convert_to(datos->>'token','UTF8')); end if;
 elsif accion='revocar' then select i.perfil_id into p from mimo_v12_privado.invitaciones i where i.id=(datos->>'id')::uuid;
 elsif accion='revisar' then select x.perfil_id into p from mimo_v12_privado.propuestas x where x.id=(datos->>'id')::uuid;
 end if;
 if p is not null and exists(select 1 from mimo_v12_privado.vet_alta x where x.perfil_id=p) then raise exception 'Esta ficha se gestiona en el alta veterinaria'; end if;
 d:=mimo_v12_privado.operar(accion,datos);
 if accion='mis_perfiles' then
  return coalesce((select jsonb_agg(e.value order by e.ord) from jsonb_array_elements(d) with ordinality e(value,ord) where not exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id::text=e.value->>'id' and v.titular is not null)),'[]');
 elsif accion='listar_admin' then
  foreach k in array array['fichas','invitaciones','responsables','propuestas'] loop
   select coalesce(jsonb_agg(e.value order by e.ord),'[]') into a from jsonb_array_elements(coalesce(d->k,'[]')) with ordinality e(value,ord)
   where not exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id::text=case when k='fichas' then e.value->>'id' when k='propuestas' then (select x.perfil_id::text from mimo_v12_privado.propuestas x where x.id::text=e.value->>'id') else e.value->>'perfil_id' end);
   d:=jsonb_set(d,array[k],a);
  end loop;
 end if;
 return d;
end $$;
create or replace function public.mimo_v12(accion text,datos jsonb default '{}'::jsonb)
returns jsonb language sql set search_path='' as $$ select mimo_v12_privado.vet_v12_dispatch(accion,datos) $$;
revoke all on function mimo_v12_privado.operar(text,jsonb),mimo_v12_privado.vet_v12_dispatch(text,jsonb),public.mimo_v12(text,jsonb) from public,anon,authenticated;
grant execute on function mimo_v12_privado.vet_v12_dispatch(text,jsonb),public.mimo_v12(text,jsonb) to authenticated;
create or replace function mimo_v17_privado.vet_v17_dispatch(accion text,datos jsonb)
returns jsonb language plpgsql security definer set search_path='' as $$
begin
 if mimo_v12_privado.vet_confirmado() is null then raise exception 'Iniciá sesión con correo confirmado'; end if;
 if datos ? 'perfil_id' and exists(select 1 from mimo_v12_privado.vet_alta v where v.perfil_id::text=datos->>'perfil_id' and v.titular is not null) then raise exception 'Usá la ficha veterinaria integrada'; end if;
 return mimo_v17_privado.operar(accion,datos);
end $$;
create or replace function public.mimo_v17(accion text,datos jsonb default '{}'::jsonb)
returns jsonb language sql set search_path='' as $$ select mimo_v17_privado.vet_v17_dispatch(accion,datos) $$;
revoke all on function mimo_v17_privado.operar(text,jsonb),mimo_v17_privado.vet_v17_dispatch(text,jsonb),public.mimo_v17(text,jsonb) from public,anon,authenticated;
grant execute on function mimo_v17_privado.vet_v17_dispatch(text,jsonb),public.mimo_v17(text,jsonb) to authenticated;
commit;
