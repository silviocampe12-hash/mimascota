begin;
alter table mimo_v13_privado.alertas_fauna add column if not exists caracteristicas text not null default '';
alter table mimo_v13_privado.alertas_fauna add column if not exists consejos text not null default '';
alter table mimo_v13_privado.alertas_fauna add column if not exists hacer text not null default '';
alter table mimo_v13_privado.alertas_fauna add column if not exists evitar text not null default '';
alter table mimo_v13_privado.alertas_fauna add column if not exists foto text not null default '';
create or replace function public.mimo_fauna_v2(accion text,datos jsonb default '{}'::jsonb)
returns jsonb language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid(); z text; v_id uuid; especie text; lugar text; detalle text; caracteristicas text; consejos text; hacer text; evitar text; foto text;
begin
 if u is null or not exists(select 1 from auth.users a where a.id=u and a.email_confirmed_at is not null and a.deleted_at is null and not coalesce(a.is_anonymous,false)) then raise exception 'Iniciá sesión'; end if;
 select mimo_v13_privado.clave_zona(d.contenido->'ubicacion') into z from public.mimo_cuenta_datos d where d.propietario=u and d.clave='mimo_persona_v1' and d.contenido->>'creado'='true';
 if z is null then raise exception 'Completá tu ciudad en Mi perfil'; end if;
 if accion='listar' then
 return coalesce((select jsonb_agg(to_jsonb(t) order by t.creado desc) from (
 select a.id,a.especie,a.lugar,a.detalle,a.caracteristicas,a.consejos,a.hacer,a.evitar,a.foto,a.creado,a.autor=u as propio
 from mimo_v13_privado.alertas_fauna a where a.zona=z and not a.cerrado and a.creado>now()-interval '7 days'
 and not exists(select 1 from mimo_v13_privado.bloqueos b where (b.origen=u and b.destino=a.autor) or (b.origen=a.autor and b.destino=u))
 order by a.creado desc limit 100) t),'[]'::jsonb);
 elsif accion='crear' then
 especie:=btrim(coalesce(datos->>'especie','')); lugar:=btrim(coalesce(datos->>'lugar','')); detalle:=btrim(coalesce(datos->>'detalle',''));
 if char_length(especie) not between 1 and 100 or char_length(lugar) not between 1 and 180 or char_length(detalle) not between 1 and 1000 then raise exception 'Completá los datos del aviso'; end if;
 caracteristicas:=btrim(coalesce(datos->>'caracteristicas','')); consejos:=btrim(coalesce(datos->>'consejos','')); hacer:=btrim(coalesce(datos->>'hacer','')); evitar:=btrim(coalesce(datos->>'evitar','')); foto:=coalesce(datos->>'foto','');
 if greatest(char_length(caracteristicas),char_length(consejos),char_length(hacer),char_length(evitar))>1000 then raise exception 'Hasta 1000 caracteres por apartado'; end if;
 if char_length(foto)>180000 or (foto<>'' and foto !~ '^data:image/jpeg;base64,[A-Za-z0-9+/]+={0,2}(hashtextextended(u::text,33));
 if (select count(*) from mimo_v13_privado.alertas_fauna a where a.autor=u and a.creado>now()-interval '1 day')>=10 then raise exception 'Límite diario de alertas alcanzado'; end if;
 insert into mimo_v13_privado.alertas_fauna(autor,zona,especie,lugar,detalle,caracteristicas,consejos,hacer,evitar,foto) values(u,z,especie,lugar,detalle,caracteristicas,consejos,hacer,evitar,foto) returning id into v_id;
 return jsonb_build_object('id',v_id);
 elsif accion='cerrar' then
 update mimo_v13_privado.alertas_fauna a set cerrado=true where a.id=(datos->>'id')::uuid and (a.autor=u or exists(select 1 from public.permisos p where p.usuario_id=u and p.rol in ('administrador','superadministrador')));
 if not found then raise exception 'Alerta no disponible'; end if;
 return jsonb_build_object('ok',true);
 end if;
 raise exception 'Acción inválida';
end $$;
revoke all on function public.mimo_fauna_v2(text,jsonb) from public,anon;
grant execute on function public.mimo_fauna_v2(text,jsonb) to authenticated;
) then raise exception 'Foto inválida'; end if;
 perform pg_advisory_xact_lock(hashtextextended(u::text,33));
 if (select count(*) from mimo_v13_privado.alertas_fauna a where a.autor=u and a.creado>now()-interval '1 day')>=10 then raise exception 'Límite diario de alertas alcanzado'; end if;
 insert into mimo_v13_privado.alertas_fauna(autor,zona,especie,lugar,detalle) values(u,z,especie,lugar,detalle) returning id into v_id;
 return jsonb_build_object('id',v_id);
 elsif accion='cerrar' then
 update mimo_v13_privado.alertas_fauna a set cerrado=true where a.id=(datos->>'id')::uuid and (a.autor=u or exists(select 1 from public.permisos p where p.usuario_id=u and p.rol in ('administrador','superadministrador')));
 if not found then raise exception 'Alerta no disponible'; end if;
 return jsonb_build_object('ok',true);
 end if;
 raise exception 'Acción inválida';
end $$;
revoke all on function public.mimo_fauna_v2(text,jsonb) from public,anon;
grant execute on function public.mimo_fauna_v2(text,jsonb) to authenticated;

commit;
