-- Fase E: avisos internos y push cuando cambia el estado o se reabre un caso.
-- Se ejecuta en el mismo commit de estado; no genera avisos para usuarios que silenciaron la búsqueda.
create or replace function mimo_rescates_privado.avisar_cambio_estado()
returns trigger language plpgsql security definer set search_path='' as $estado$
declare autor uuid:=auth.uid();
begin
 if old.estado is not distinct from new.estado then return new;end if;
 if new.publicado_en is null or not new.visible then return new;end if;
 insert into mimo_rescates_privado.notificaciones(receptor_id,caso_id,tipo,contenido)
 select distinct receptor,new.id,'estado','El estado de una búsqueda que seguís cambió.'
 from (
  select new.creador_id as receptor
  union
  select col.usuario_id from mimo_rescates_privado.colaboradores col
    where col.caso_id=new.id and col.aceptado_en is not null and col.revocado_en is null
  union
  select g.usuario_id from mimo_rescates_privado.seguidores g
    where g.caso_id=new.id and g.notificacion_interna and g.silenciado_en is null
 ) r
 where receptor is distinct from autor and not exists(
  select 1 from mimo_v13_privado.bloqueos b
    where (b.origen=autor and b.destino=receptor)
       or (b.destino=autor and b.origen=receptor));
 insert into mimo_rescates_privado.push_entregas(
  caso_id,usuario_id,dispositivo_id,fuente_id,tipo,ventana)
 select new.id,g.usuario_id,d.id,new.id,'novedad',
   floor(extract(epoch from now())/600)::bigint
 from mimo_rescates_privado.seguidores g
 join mimo_rescates_privado.push_dispositivos d on d.usuario_id=g.usuario_id and d.activo
 where g.caso_id=new.id and g.push_autorizado and g.silenciado_en is null
   and g.usuario_id is distinct from autor
   and not exists(select 1 from mimo_v13_privado.bloqueos b
     where (b.origen=autor and b.destino=g.usuario_id)
        or (b.destino=autor and b.origen=g.usuario_id))
 on conflict(caso_id,dispositivo_id,ventana) do nothing;
 return new;
end $estado$;
drop trigger if exists rescates_estado_notificar on mimo_rescates_privado.casos;
create trigger rescates_estado_notificar
after update of estado on mimo_rescates_privado.casos
for each row execute function mimo_rescates_privado.avisar_cambio_estado();
