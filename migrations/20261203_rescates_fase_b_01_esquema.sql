-- MIMOS · Rescates y avistamientos · Fase B · estructura privada (03-12-2026)
-- No modifica ni migra avisos locales ni datos existentes.
create schema if not exists mimo_rescates_privado;
revoke all on schema mimo_rescates_privado from public, anon, authenticated;

create table if not exists mimo_rescates_privado.casos (
 id uuid primary key default gen_random_uuid(),
 creador_id uuid not null references auth.users(id),
 mascota_id uuid,
 tipo text not null check(tipo in ('rescate','perdido','encontrado')),
 situacion text not null check(situacion in ('peligro','perdido_abandonado','a_salvo_necesita_ayuda','no_se')),
 custodia text not null check(custodia in ('en_el_lugar','conmigo','con_tercero','desconocida')),
 especie text not null check(length(btrim(especie)) between 2 and 90),
 descripcion jsonb not null default '{}'::jsonb check(jsonb_typeof(descripcion)='object'),
 necesidad text not null check(length(btrim(necesidad)) between 2 and 160),
 localidad_publica text not null check(length(btrim(localidad_publica)) between 2 and 120),
 zona_publica text not null default '' check(length(zona_publica)<=160),
 ubicacion_privada text not null default '' check(length(ubicacion_privada)<=800),
 precision_publica text not null default 'textual' check(precision_publica in ('textual','aproximada','exacta')),
 latitud_privada numeric(9,6) check(latitud_privada between -90 and 90),
 longitud_privada numeric(9,6) check(longitud_privada between -180 and 180),
 ubicacion_sensible boolean not null default true,
 apodo_contacto text not null default '' check(length(apodo_contacto)<=80),
 estado text not null default 'necesita_ayuda' check(estado in ('necesita_ayuda','ayuda_en_camino','a_salvo','cerrado')),
 cierre_tipo text check(cierre_tipo in ('familia_recuperada','resguardado','derivado','final_no_feliz')),
 visible boolean not null default true,
 creado_en timestamptz not null default now(),
 actualizado_en timestamptz not null default now(),
 publicado_en timestamptz,
 cerrado_en timestamptz,
 constraint cierre_coherente check(
   (estado='cerrado' and cierre_tipo is not null and cerrado_en is not null)
   or (estado<>'cerrado' and cierre_tipo is null and cerrado_en is null)
 ),
 constraint ubicacion_par check((latitud_privada is null)=(longitud_privada is null))
);
create index if not exists rescates_casos_publicos on mimo_rescates_privado.casos(publicado_en desc)
 where publicado_en is not null and visible and estado<>'cerrado';
create index if not exists rescates_casos_autor on mimo_rescates_privado.casos(creador_id,creado_en desc);

create table if not exists mimo_rescates_privado.colaboradores(
 caso_id uuid not null references mimo_rescates_privado.casos(id) on delete cascade,
 usuario_id uuid not null references auth.users(id),
 invitado_por uuid not null references auth.users(id),
 alcances text[] not null default '{}'::text[] check(
   alcances <@ array['novedades','editar','avistamientos','revisar','estado','cerrar']::text[]
   and cardinality(alcances)>0
 ),
 invitado_en timestamptz not null default now(),
 aceptado_en timestamptz,
 revocado_en timestamptz,
 primary key(caso_id,usuario_id)
);
create index if not exists rescates_colaboradores_usuario on mimo_rescates_privado.colaboradores(usuario_id,caso_id)
 where revocado_en is null and aceptado_en is not null;

create table if not exists mimo_rescates_privado.avistamientos(
 id uuid primary key default gen_random_uuid(),
 caso_id uuid not null references mimo_rescates_privado.casos(id) on delete cascade,
 informante_id uuid not null references auth.users(id),
 observado_en timestamptz not null,
 informado_en timestamptz not null default now(),
 localidad_publica text not null check(length(btrim(localidad_publica)) between 2 and 120),
 zona_publica text not null default '' check(length(zona_publica)<=160),
 ubicacion_privada text not null default '' check(length(ubicacion_privada)<=800),
 latitud_privada numeric(9,6) check(latitud_privada between -90 and 90),
 longitud_privada numeric(9,6) check(longitud_privada between -180 and 180),
 precision_publica text not null default 'textual' check(precision_publica in ('textual','aproximada','exacta')),
 consentir_exacta boolean not null default false,
 notas text not null default '' check(length(notas)<=1200),
 revision text not null default 'sin_verificar' check(revision in ('sin_verificar','confirmado','descartado')),
 revisado_por uuid references auth.users(id),
 revisado_en timestamptz,
 motivo_revision text not null default '',
 visible boolean not null default true,
 constraint ubicacion_par check((latitud_privada is null)=(longitud_privada is null))
);
create index if not exists rescates_avistamientos_caso on mimo_rescates_privado.avistamientos(caso_id,observado_en desc,informado_en desc);
create index if not exists rescates_avistamientos_reportador on mimo_rescates_privado.avistamientos(informante_id,informado_en desc);

create table if not exists mimo_rescates_privado.medios(
 id uuid primary key default gen_random_uuid(),
 caso_id uuid not null references mimo_rescates_privado.casos(id) on delete cascade,
 avistamiento_id uuid references mimo_rescates_privado.avistamientos(id) on delete cascade,
 autor_id uuid not null references auth.users(id),
 ruta text not null unique,
 autoriza_publicacion boolean not null default false,
 estado text not null default 'reservado' check(estado in ('reservado','privado','publico','oculto')),
 mime text not null default 'image/jpeg' check(mime='image/jpeg'),
 creado_en timestamptz not null default now(),
 confirmado_en timestamptz
);
create index if not exists rescates_medios_caso on mimo_rescates_privado.medios(caso_id,creado_en);
create index if not exists rescates_medios_avistamiento on mimo_rescates_privado.medios(avistamiento_id) where avistamiento_id is not null;

create table if not exists mimo_rescates_privado.novedades(
 id uuid primary key default gen_random_uuid(),
 caso_id uuid not null references mimo_rescates_privado.casos(id) on delete cascade,
 autor_id uuid not null references auth.users(id),
 contenido text not null check(length(btrim(contenido)) between 2 and 2000),
 estado_anterior text,
 estado_nuevo text,
 creado_en timestamptz not null default now(),
 editado_en timestamptz
);
create index if not exists rescates_novedades_caso on mimo_rescates_privado.novedades(caso_id,creado_en desc);

create table if not exists mimo_rescates_privado.seguidores(
 caso_id uuid not null references mimo_rescates_privado.casos(id) on delete cascade,
 usuario_id uuid not null references auth.users(id),
 notificacion_interna boolean not null default true,
 push_autorizado boolean not null default false,
 creado_en timestamptz not null default now(),
 silenciado_en timestamptz,
 primary key(caso_id,usuario_id)
);
create index if not exists rescates_seguidores_usuario on mimo_rescates_privado.seguidores(usuario_id,creado_en desc);

create table if not exists mimo_rescates_privado.notificaciones(
 id uuid primary key default gen_random_uuid(),
 receptor_id uuid not null references auth.users(id),
 caso_id uuid not null references mimo_rescates_privado.casos(id) on delete cascade,
 avistamiento_id uuid references mimo_rescates_privado.avistamientos(id) on delete set null,
 tipo text not null check(tipo in ('avistamiento','novedad','estado','colaboracion')),
 contenido text not null default '' check(length(contenido)<=300),
 creado_en timestamptz not null default now(),
 leido_en timestamptz
);
create index if not exists rescates_notificaciones_destino on mimo_rescates_privado.notificaciones(receptor_id,creado_en desc);

create table if not exists mimo_rescates_privado.denuncias(
 id uuid primary key default gen_random_uuid(),
 caso_id uuid not null references mimo_rescates_privado.casos(id) on delete cascade,
 avistamiento_id uuid references mimo_rescates_privado.avistamientos(id),
 denunciante_id uuid not null references auth.users(id),
 motivo text not null check(motivo in ('privacidad','falso','maltrato','spam','otro')),
 detalle text not null default '' check(length(detalle)<=1200),
 estado text not null default 'pendiente' check(estado in ('pendiente','revisada','descartada')),
 creado_en timestamptz not null default now(),
 unique(caso_id,denunciante_id,avistamiento_id)
);
create unique index if not exists rescates_denuncias_caso_unico on mimo_rescates_privado.denuncias(caso_id,denunciante_id) where avistamiento_id is null;
create index if not exists rescates_denuncias_pendientes on mimo_rescates_privado.denuncias(creado_en desc) where estado='pendiente';

create table if not exists mimo_rescates_privado.auditoria(
 id bigint generated always as identity primary key,
 caso_id uuid references mimo_rescates_privado.casos(id) on delete set null,
 actor_id uuid references auth.users(id),
 evento text not null,
 objetivo_id uuid,
 antes jsonb,
 despues jsonb,
 creado_en timestamptz not null default now()
);
create index if not exists rescates_auditoria_caso on mimo_rescates_privado.auditoria(caso_id,creado_en desc);

-- Ninguna de estas tablas se expone directamente al navegador.
do $block$ declare tabla text; begin
  foreach tabla in array array['casos','colaboradores','avistamientos','medios','novedades','seguidores','notificaciones','denuncias','auditoria'] loop
    execute format('alter table mimo_rescates_privado.%I enable row level security',tabla);
    execute format('revoke all on mimo_rescates_privado.%I from public,anon,authenticated',tabla);
  end loop;
end $block$;

create or replace function mimo_rescates_privado.prohibir_alterar_auditoria()
returns trigger language plpgsql set search_path='' as $audit$
begin raise exception 'La auditoría es de solo anexado'; end
$audit$;
drop trigger if exists rescates_auditoria_inmutable on mimo_rescates_privado.auditoria;
create trigger rescates_auditoria_inmutable before update or delete
on mimo_rescates_privado.auditoria for each row execute function mimo_rescates_privado.prohibir_alterar_auditoria();
