-- Fase B: protección contra JPEG manipulados/EXIF enviados fuera del cliente.
-- El sanitizado de canvas es útil pero no garantía del lado del servidor.
-- La publicación requiere saneada_en; ninguna RPC del navegador puede establecerlo.
alter table mimo_rescates_privado.medios
  add column if not exists saneada_en timestamptz;

create or replace function mimo_rescates_privado.verificar_publicacion_foto()
returns trigger language plpgsql security definer set search_path='' as $gate$
begin
  if new.estado='publico' and old.estado is distinct from 'publico' and new.saneada_en is null then
    raise exception 'La publicación pública de fotos requiere verificación de privacidad en servidor.';
  end if;
  return new;
end $gate$;
drop trigger if exists rescates_foto_publica_saneada on mimo_rescates_privado.medios;
create trigger rescates_foto_publica_saneada
before update of estado on mimo_rescates_privado.medios
for each row execute function mimo_rescates_privado.verificar_publicacion_foto();
