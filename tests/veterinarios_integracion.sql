-- EJECUTAR SOLO en un entorno aislado con las tres migraciones aplicadas.
-- Identidades ficticias, sin envío de correos; ROL postgres simula claims de Auth.
-- ROLLBACK final. No sustituye pruebas por HTTP con sesiones reales.
begin;
create function pg_temp.vet_assert(ok boolean,etiqueta text) returns void language plpgsql as $$
begin if ok is distinct from true then raise exception 'FALLÓ: %',etiqueta; end if; end $$;
create function pg_temp.vet_denegado(sql text,etiqueta text) returns void language plpgsql as $$
declare fallo boolean:=false;
begin begin execute sql; exception when others then fallo:=true;end;
 if not fallo then raise exception 'FALLÓ (debía denegarse): %',etiqueta;end if;
end $$;
create function pg_temp.vet_identidad(u uuid) returns void language plpgsql as $$
begin perform set_config('request.jwt.claim.sub',u::text,true);perform set_config('request.jwt.claims',jsonb_build_object('sub',u,'role','authenticated')::text,true);end $$;
do $$
declare
 admin uuid:=gen_random_uuid(); titular uuid:=gen_random_uuid(); otro uuid:=gen_random_uuid(); nuevo uuid:=gen_random_uuid();
 email_v text:='vet-'||titular::text||'@example.invalid'; email_n text:='vet-'||nuevo::text||'@example.invalid';
 hash1 text:=encode(sha256(convert_to(repeat('a',64),'UTF8')),'hex'); hash2 text:=encode(sha256(convert_to(repeat('b',64),'UTF8')),'hex'); hash3 text:=encode(sha256(convert_to(repeat('c',64),'UTF8')),'hex'); hash4 text:=encode(sha256(convert_to(repeat('d',64),'UTF8')),'hex');
 p uuid; p2 uuid; i uuid; r jsonb; ficha jsonb; datos jsonb; idt uuid; idg uuid;
 manana date:=(now() at time zone 'America/Argentina/Cordoba')::date+1;
 ini text; fin text; inicio_turno timestamptz; guard_ini timestamp; guard_fin timestamp;
begin
 insert into auth.users(id,email,email_confirmed_at,raw_user_meta_data,raw_app_meta_data,created_at,updated_at,aud,role)
 values(admin,'admin-'||admin::text||'@example.invalid',now(),'{}','{}',now(),now(),'authenticated','authenticated'),
 (titular,email_v,now(),'{}','{}',now(),now(),'authenticated','authenticated'),
 (otro,'otro-'||otro::text||'@example.invalid',now(),'{}','{}',now(),now(),'authenticated','authenticated');
 insert into public.permisos(usuario_id,rol) values(admin,'administrador') on conflict(usuario_id) do update set rol=excluded.rol;
 perform pg_temp.vet_identidad(otro);
 perform pg_temp.vet_denegado(format('select public.mimo_vet_v1(%L,%L::jsonb)','invitar',jsonb_build_object('correo',email_v,'huella',hash1)::text),'usuario común no invita');
 perform pg_temp.vet_identidad(admin);
 r:=public.mimo_vet_v1('invitar',jsonb_build_object('correo',email_v,'huella',hash1));i:=(r->>'id')::uuid;
 perform pg_temp.vet_assert((r->>'vence_en')::timestamptz=now()+interval '48 hours','48 horas');
 perform public.mimo_vet_v1('revocar',jsonb_build_object('id',i));
 perform pg_temp.vet_identidad(titular);
 perform pg_temp.vet_denegado(format('select public.mimo_vet_v1(%L,%L::jsonb)','aceptar',jsonb_build_object('huella',hash1)::text),'revocada');
 perform pg_temp.vet_identidad(admin);
 r:=public.mimo_vet_v1('invitar',jsonb_build_object('correo',email_v,'huella',hash2));
 update mimo_v12_privado.invitaciones set vence_en=now()-interval '1 second' where id=(r->>'id')::uuid;
 perform pg_temp.vet_identidad(titular);
 perform pg_temp.vet_denegado(format('select public.mimo_vet_v1(%L,%L::jsonb)','aceptar',jsonb_build_object('huella',hash2)::text),'vencida');
 perform pg_temp.vet_identidad(admin);
 perform public.mimo_vet_v1('invitar',jsonb_build_object('correo',email_v,'huella',hash3));
 perform public.mimo_vet_v1('invitar',jsonb_build_object('correo',email_n,'huella',hash4));
 perform pg_temp.vet_identidad(otro);
 perform pg_temp.vet_denegado(format('select public.mimo_vet_v1(%L,%L::jsonb)','aceptar',jsonb_build_object('huella',hash3)::text),'correo diferente');
 perform pg_temp.vet_identidad(titular);
 r:=public.mimo_vet_v1('aceptar',jsonb_build_object('huella',hash3));p:=(r->>'id')::uuid;
 perform pg_temp.vet_denegado(format('select public.mimo_vet_v1(%L,%L::jsonb)','aceptar',jsonb_build_object('huella',hash3)::text),'reutilizada');
 perform pg_temp.vet_assert(not exists(select 1 from public.permisos where usuario_id=titular and rol in ('administrador','superadministrador')),'sin escalación');
 insert into auth.users(id,email,email_confirmed_at,raw_user_meta_data,raw_app_meta_data,created_at,updated_at,aud,role) values(nuevo,email_n,null,'{}','{}',now(),now(),'authenticated','authenticated');
 perform pg_temp.vet_identidad(nuevo);
 perform pg_temp.vet_denegado(format('select public.mimo_vet_v1(%L,%L::jsonb)','aceptar',jsonb_build_object('huella',hash4)::text),'correo sin confirmar');
 update auth.users set email_confirmed_at=now() where id=nuevo;
 p2:=(public.mimo_vet_v1('aceptar',jsonb_build_object('huella',hash4))->>'id')::uuid;
 perform pg_temp.vet_assert(p<>p2,'alta de cuenta nueva');
 perform pg_temp.vet_identidad(titular);
 datos:=jsonb_build_object('id',p,'personal',jsonb_build_object('nombre','Ana','apellido','Ejemplo','telefono','+543472111111','pais','AR','provincia','Córdoba','localidad','Marcos Juárez'),'profesional',jsonb_build_object('nombre','Veterinaria ficticia','matricula','TEST-001','jurisdiccion','Córdoba','entidad','Entidad de prueba','pais','AR','provincia','Córdoba','localidad','Marcos Juárez','especies','Perros y gatos','atencion','Consultorio','telefono','+543472222222','servicios','Consulta','modalidad','Turnos programados'),'solicita',true,'enviar',true);
 ficha:=public.mimo_vet_v1('guardar',datos);
 perform pg_temp.vet_assert(ficha->>'estado'='pendiente' and not (ficha->>'tiene_clinica')::boolean,'formulario sin clínica');
 perform pg_temp.vet_denegado(format('select public.mimo_vet_v1(%L,%L::jsonb)','revisar',jsonb_build_object('id',p,'entidad','profesional','decision','aprobado','matricula_comprobada',true,'nota','autoaprobación')::text),'autoaprobación');
 perform pg_temp.vet_assert(not exists(select 1 from jsonb_array_elements(public.mimo_vet_v1('publico')) v where v->>'id'=p::text),'matrícula pendiente no publicada');
 datos:=datos||jsonb_build_object('tiene_clinica',true,'clinica',jsonb_build_object('nombre','Clínica ficticia','direccion','Calle de prueba','pais','AR','provincia','Córdoba','localidad','Marcos Juárez','servicios','Consultas'),'publicar_clinica',false);
 ficha:=public.mimo_vet_v1('guardar',datos);perform pg_temp.vet_assert((ficha->>'tiene_clinica')::boolean and not(ficha->>'tiene_estetica')::boolean,'clínica sin estética');
 datos:=datos||jsonb_build_object('tiene_estetica',true,'estetica',jsonb_build_object('servicios','Baño','especies','Perros','tamanos','Todos','modalidad','Presencial'),'publicar_estetica',true);
 ficha:=public.mimo_vet_v1('guardar',datos);perform pg_temp.vet_assert((ficha->>'tiene_estetica')::boolean,'clínica con estética');
 perform public.mimo_turnos('configurar',jsonb_build_object('perfil',p,'tipo','veterinaria','dias',jsonb_build_array(1,2,3,4,5,6,7),'apertura','09:00','cierre','12:00','minutos',30,'servicios',jsonb_build_array('Consulta')));
 perform public.mimo_turnos('habilitar',jsonb_build_object('perfil',p,'tipo','veterinaria','habilitada',true));
 r:=public.mimo_turnos('listar',jsonb_build_object('perfil',p,'tipo','veterinaria','fecha',manana));
 perform pg_temp.vet_assert((r->>'habilitada')::boolean and not(r->>'activa')::boolean,'agenda pendiente preparada sin reservas');
 perform pg_temp.vet_identidad(admin);
 perform public.mimo_vet_v1('revisar',jsonb_build_object('id',p,'entidad','profesional','decision','aprobado','matricula_comprobada',true,'nota','Matrícula ficticia de prueba'));
 perform public.mimo_vet_v1('revisar',jsonb_build_object('id',p,'entidad','estetica','decision','aprobado','nota','Estética ficticia de prueba'));
 perform pg_temp.vet_identidad(otro);
 select v into r from jsonb_array_elements(public.mimo_vet_v1('publico')) v where v->>'id'=p::text;
 perform pg_temp.vet_assert(r->'profesional' is not null and r->'clinica'='null'::jsonb and r->'estetica'<>'null'::jsonb and not(r?'personal') and not(r?'correo'),'perfil público aprobado, clínica privada, estética independiente');
 r:=public.mimo_turnos('listar',jsonb_build_object('perfil',p,'tipo','veterinaria','fecha',manana));perform pg_temp.vet_assert((r->>'activa')::boolean and jsonb_array_length(r->'slots')=6,'agenda aprobada');
 inicio_turno:=(r->'slots'->>0)::timestamptz;
 r:=public.mimo_turnos('reservar',jsonb_build_object('perfil',p,'tipo','veterinaria','fecha',manana,'inicio',inicio_turno,'mascota','Mascota ficticia','servicio','Consulta'));
 idt:=(r->>'id')::uuid;
 perform pg_temp.vet_denegado(format('select public.mimo_turnos(%L,%L::jsonb)','reservar',jsonb_build_object('perfil',p,'tipo','veterinaria','fecha',manana,'inicio',inicio_turno,'mascota','Duplicada','servicio','Consulta')::text),'reserva superpuesta');
 perform pg_temp.vet_identidad(titular);
 perform public.mimo_turnos('reprogramar',jsonb_build_object('perfil',p,'tipo','veterinaria','id',idt,'inicio',manana::text||'T10:00'));
 perform public.mimo_turnos('bloquear',jsonb_build_object('perfil',p,'tipo','veterinaria','inicio',manana::text||'T11:00','fin',manana::text||'T12:00'));
 perform pg_temp.vet_identidad(otro);
 perform public.mimo_turnos('cancelar',jsonb_build_object('perfil',p,'tipo','veterinaria','id',idt,'fecha',manana));
 perform pg_temp.vet_assert(exists(select 1 from mimo_turnos_privado.turnos t where t.id=idt and t.estado='cancelado'),'cancelación conservada');
 perform pg_temp.vet_identidad(titular);
 perform public.mimo_turnos('configurar',jsonb_build_object('perfil',p,'tipo','peluqueria','dias',jsonb_build_array(1,2,3,4,5,6,7),'apertura','13:00','cierre','16:00','minutos',60,'servicios',jsonb_build_array('Baño')));
 perform public.mimo_turnos('habilitar',jsonb_build_object('perfil',p,'tipo','peluqueria','habilitada',true));
 guard_ini:=date_trunc('minute',now() at time zone 'America/Argentina/Cordoba')+interval '30 minutes';guard_fin:=guard_ini+interval '30 minutes';
 ini:=to_char(guard_ini,'YYYY-MM-DD"T"HH24:MI');fin:=to_char(guard_fin,'YYYY-MM-DD"T"HH24:MI');
 r:=public.mimo_vet_guardias_v1('guardar',jsonb_build_object('inicio',ini,'fin',fin,'localidad','Marcos Juárez','lugar','Clínica de prueba','modalidad','Presencial','telefono','+543472333333'));
 idg:=(r->>'id')::uuid;
 perform pg_temp.vet_identidad(otro);
 select v into r from jsonb_array_elements(public.mimo_vet_guardias_v1('publico',jsonb_build_object('localidad','Marcos Juárez'))) v where v->>'id'=idg::text;
 perform pg_temp.vet_assert(r->>'estado'='proxima' and r->'telefono'='null'::jsonb and r->'whatsapp'='null'::jsonb,'anticipada sin contacto');
 perform pg_temp.vet_denegado(format('select public.mimo_vet_guardias_v1(%L,%L::jsonb)','estado',jsonb_build_object('id',idg,'estado','cancelada')::text),'tercero no cancela');
 perform pg_temp.vet_identidad(titular);
 perform public.mimo_vet_guardias_v1('estado',jsonb_build_object('id',idg,'estado','cancelada'));
 perform pg_temp.vet_assert(not exists(select 1 from jsonb_array_elements(public.mimo_vet_guardias_v1('publico')) v where v->>'id'=idg::text),'guardia cancelada retirada');
 r:=public.mimo_vet_guardias_v1('guardar',jsonb_build_object('inicio',manana::text||'T23:30','fin',(manana+1)::text||'T01:30','localidad','Marcos Juárez','lugar','Clínica de prueba','modalidad','Telefónica','whatsapp','543472333333'));
 perform pg_temp.vet_assert(exists(select 1 from mimo_v12_privado.vet_guardias g where g.id=(r->>'id')::uuid and g.fin-g.inicio=interval '2 hours'),'guardia cruza medianoche');
 perform pg_temp.vet_assert(not has_function_privilege('anon','public.mimo_vet_v1(text,jsonb)','execute') and not has_function_privilege('anon','public.mimo_vet_guardias_v1(text,jsonb)','execute'),'sin RPC anónima');
 perform pg_temp.vet_assert(not has_table_privilege('authenticated','mimo_v12_privado.vet_personal','select'),'sin lectura directa de personales');
 raise notice 'Pruebas SQL de alta, privacidad, agenda y guardias completadas';
end $$;
rollback;
