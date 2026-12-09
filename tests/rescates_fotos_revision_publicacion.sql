-- Fotografía: consentimiento, revisión humana y RLS; test reversible sin archivo físico.
select set_config('test.photo_owner',(select id::text from auth.users where email_confirmed_at is not null order by created_at limit 1 offset 0),true);
select set_config('test.photo_author',(select id::text from auth.users where email_confirmed_at is not null order by created_at limit 1 offset 1),true);
select set_config('test.photo_viewer',(select id::text from auth.users where email_confirmed_at is not null order by created_at limit 1 offset 2),true);
set local role authenticated;
select set_config('request.jwt.claim.sub',current_setting('test.photo_owner'),true);
select set_config('test.photo_case',(public.mimo_rescates_v1('crear_caso',jsonb_build_object(
 'tipo','rescate','situacion','a_salvo_necesita_ayuda','custodia','conmigo',
 'especie','Gato','necesidad','Ayuda veterinaria','localidad','Marcos Juárez',
 'confirmar_publicacion',true))->>'id'),true);
select set_config('request.jwt.claim.sub',current_setting('test.photo_author'),true);
select set_config('test.photo_sighting',(public.mimo_rescates_v1('agregar_avistamiento',jsonb_build_object(
 'caso_id',current_setting('test.photo_case')::uuid,'localidad','Marcos Juárez',
 'observado_en',now()-interval '10 minutes','confirmar',true))->>'id'),true);
select set_config('test.photo_id',(public.mimo_rescates_v1('reservar_foto',jsonb_build_object(
 'caso_id',current_setting('test.photo_case')::uuid,'avistamiento_id',current_setting('test.photo_sighting')::uuid,
 'autoriza_publicacion',true))->>'id'),true);
reset role;
-- Solo simula que el JPEG fue cargado y saneado por un servicio confiable.
-- No añade ningún registro real: la transacción se revierte completa.
update mimo_rescates_privado.medios set estado='privado',confirmado_en=now(),saneada_en=now()
 where id=current_setting('test.photo_id')::uuid;
set local role authenticated;
select set_config('request.jwt.claim.sub',current_setting('test.photo_owner'),true);
DO $check$
begin
  begin
    perform public.mimo_rescates_v1('publicar_foto',jsonb_build_object(
      'caso_id',current_setting('test.photo_case')::uuid,'id',current_setting('test.photo_id')::uuid,
      'confirmar_publicacion',true));
    raise exception 'FAIL foto de avistamiento sin revisión publicada';
  exception when others then if SQLERRM like 'FAIL %' then raise;end if;end;
  perform public.mimo_rescates_v1('revisar_avistamiento',jsonb_build_object(
    'caso_id',current_setting('test.photo_case')::uuid,'avistamiento_id',current_setting('test.photo_sighting')::uuid,
    'revision','confirmado'));
  if (public.mimo_rescates_v1('publicar_foto',jsonb_build_object(
    'caso_id',current_setting('test.photo_case')::uuid,'id',current_setting('test.photo_id')::uuid,
    'confirmar_publicacion',true))->>'estado')<>'publico' then
     raise exception 'FAIL foto revisada autorizada no publicada';end if;
end $check$;
select set_config('request.jwt.claim.sub',current_setting('test.photo_viewer'),true);
DO $visible$
declare ruta text;foto jsonb;
begin
 foto:=public.mimo_rescates_v1('listar_fotos',jsonb_build_object('caso_id',current_setting('test.photo_case')::uuid));
 if jsonb_array_length(foto)<>1 or foto->0->>'estado'<>'publico' then
  raise exception 'FAIL foto pública no accesible en lista';end if;
 ruta:=foto->0->>'ruta';
 if not public.mimo_rescates_archivo_acceso(ruta,'leer') then
  raise exception 'FAIL foto revisada no visible para tercero';end if;
end $visible$;
reset role;