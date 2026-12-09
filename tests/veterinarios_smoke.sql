-- SOLO en base aislada de pruebas, después de las dos migraciones.
-- Crear antes cuatro cuentas confirmadas FICTICIAS con Supabase Auth. Configurar:
-- select set_config('mimo.qa.admin','UUID_ADMIN',false);
-- select set_config('mimo.qa.vet','UUID_VET_SIN_ALTA',false);
-- select set_config('mimo.qa.cliente','UUID_CLIENTE',false);
-- select set_config('mimo.qa.otro','UUID_OTRO',false);
-- El administrador de prueba debe tener el rol en public.permisos.
-- No utilizar cuentas reales ni ejecutar en producción. La prueba revierte sus escrituras.
begin;
do $$
declare a uuid:=current_setting('mimo.qa.admin')::uuid; v uuid:=current_setting('mimo.qa.vet')::uuid;
 c uuid:=current_setting('mimo.qa.cliente')::uuid; otro uuid:=current_setting('mimo.qa.otro')::uuid;
 correo text; i jsonb; ficha jsonb; p uuid; h1 text:=encode(sha256(convert_to(gen_random_uuid()::text,'UTF8')),'hex');
 h2 text:=encode(sha256(convert_to(gen_random_uuid()::text,'UTF8')),'hex'); h3 text:=encode(sha256(convert_to(gen_random_uuid()::text,'UTF8')),'hex');
 h4 text:=encode(sha256(convert_to(gen_random_uuid()::text,'UTF8')),'hex');
 personal jsonb; profesional jsonb; clinica jsonb; estetica jsonb; payload jsonb; listado jsonb;
 fecha date:=(now() at time zone 'America/Argentina/Cordoba')::date+2; turno jsonb; guardia jsonb; g uuid; horario timestamptz;
begin
 if cardinality(array(select distinct x from unnest(array[a,v,c,otro]) x))<>4 then raise exception 'Usar cuatro cuentas distintas'; end if;
 select lower(u.email) into correo from auth.users u where u.id=v and u.email_confirmed_at is not null;
 if correo is null or exists(select 1 from mimo_v12_privado.vet_alta x where x.titular=v or x.correo_invitado=correo) then raise exception 'Cuenta veterinaria de ensayo no apta'; end if;
 if has_function_privilege('anon','public.mimo_vet_v1(text,jsonb)','EXECUTE') or has_function_privilege('anon','public.mimo_vet_guardias_v1(text,jsonb)','EXECUTE') then raise exception 'RPC accesible anónimamente'; end if;
 perform set_config('request.jwt.claim.sub',a::text,true);
 i:=public.mimo_vet_v1('invitar',jsonb_build_object('correo',correo,'huella',h1));
 update mimo_v12_privado.invitaciones x set vence_en=now()-interval '1 second' where x.id=(i->>'id')::uuid;
 perform set_config('request.jwt.claim.sub',v::text,true);
 begin perform public.mimo_vet_v1('aceptar',jsonb_build_object('huella',h1));raise exception 'QA: vencida aceptada'; exception when others then if sqlerrm like 'QA:%' then raise;end if;end;
 perform set_config('request.jwt.claim.sub',a::text,true);
 i:=public.mimo_vet_v1('invitar',jsonb_build_object('correo',correo,'huella',h2));
 perform public.mimo_vet_v1('revocar',jsonb_build_object('id',i->>'id'));
 perform set_config('request.jwt.claim.sub',v::text,true);
 begin perform public.mimo_vet_v1('aceptar',jsonb_build_object('huella',h2));raise exception 'QA: revocada aceptada'; exception when others then if sqlerrm like 'QA:%' then raise;end if;end;
 perform set_config('request.jwt.claim.sub',a::text,true);
 i:=public.mimo_vet_v1('invitar',jsonb_build_object('correo',correo,'huella',h3));
 perform set_config('request.jwt.claim.sub',otro::text,true);
 begin perform public.mimo_vet_v1('aceptar',jsonb_build_object('huella',h3));raise exception 'QA: correo incorrecto aceptado'; exception when others then if sqlerrm like 'QA:%' then raise;end if;end;
 perform set_config('request.jwt.claim.sub',v::text,true);
 ficha:=public.mimo_vet_v1('aceptar',jsonb_build_object('huella',h3));p:=(ficha->>'id')::uuid;
 begin perform public.mimo_vet_v1('aceptar',jsonb_build_object('huella',h3));raise exception 'QA: token reutilizado'; exception when others then if sqlerrm like 'QA:%' then raise;end if;end;
 personal:=jsonb_build_object('nombre','QA','apellido','Ficticia','telefono','+5400000000','pais','AR','provincia','Córdoba','localidad','QA','contacto','PRIVADO_QA');
 profesional:=jsonb_build_object('nombre','QA Veterinaria','matricula','QA-000','jurisdiccion','Córdoba','entidad','Entidad ficticia','pais','AR','provincia','Córdoba','localidad','QA','especies','Perros','atencion','Consultorio','telefono','+5400000000','servicios','Consulta','modalidad','Ambas');
 clinica:=jsonb_build_object('nombre','QA Clínica','direccion','Dirección ficticia','pais','AR','provincia','Córdoba','localidad','QA','servicios','Consulta');
 estetica:=jsonb_build_object('servicios','Baño','especies','Perros','tamanos','Todos','modalidad','Presencial');
 payload:=jsonb_build_object('id',p,'personal',personal,'profesional',profesional,'enviar',true,'solicita',true);
 ficha:=public.mimo_vet_v1('guardar',payload);
 if ficha->>'estado'<>'pendiente' or (ficha->>'tiene_clinica')::boolean then raise exception 'QA: alta sin clínica'; end if;
 ficha:=public.mimo_vet_v1('guardar',payload||jsonb_build_object('tiene_clinica',true,'clinica',clinica));
 if not (ficha->>'tiene_clinica')::boolean or (ficha->>'tiene_estetica')::boolean then raise exception 'QA: clínica sin estética';end if;
 ficha:=public.mimo_vet_v1('guardar',payload||jsonb_build_object('tiene_clinica',true,'clinica',clinica,'tiene_estetica',true,'estetica',estetica,'publicar_clinica',false,'publicar_estetica',true));
 if ficha->>'estado_estetica'<>'pendiente' or ficha->>'estado_clinica'<>'borrador' then raise exception 'QA: visibilidad independiente';end if;
 perform public.mimo_turnos('configurar',jsonb_build_object('perfil',p::text,'tipo','veterinaria','dias',jsonb_build_array(1,2,3,4,5,6,7),'apertura','09:00','cierre','20:00','minutos',30,'servicios',jsonb_build_array('Consulta')));
 perform public.mimo_turnos('habilitar',jsonb_build_object('perfil',p::text,'tipo','veterinaria','habilitada',true));
 if (public.mimo_turnos('listar',jsonb_build_object('perfil',p::text,'tipo','veterinaria','fecha',fecha))->>'activa')::boolean then raise exception 'QA: agenda pública sin aprobar';end if;
 begin perform public.mimo_vet_v1('revisar',jsonb_build_object('id',p,'entidad','profesional','decision','aprobado','matricula_comprobada',true,'nota','QA'));raise exception 'QA: autoaprobación';exception when others then if sqlerrm like 'QA:%' then raise;end if;end;
 perform set_config('request.jwt.claim.sub',a::text,true);
 perform public.mimo_vet_v1('revisar',jsonb_build_object('id',p,'entidad','profesional','decision','aprobado','matricula_comprobada',true,'nota','QA ficticio'));
 perform public.mimo_vet_v1('revisar',jsonb_build_object('id',p,'entidad','estetica','decision','aprobado','nota','QA ficticio'));
 perform set_config('request.jwt.claim.sub',c::text,true);
 select x into listado from jsonb_array_elements(public.mimo_vet_v1('publico')) x where x->>'id'=p::text;
 if listado is null or listado->'profesional'='null'::jsonb or listado->'clinica'<>'null'::jsonb or listado->'estetica'='null'::jsonb or listado::text like '%PRIVADO_QA%' then raise exception 'QA: publicación o fuga de datos';end if;
 horario:=(fecha+time '10:00') at time zone 'America/Argentina/Cordoba';
 turno:=public.mimo_turnos('reservar',jsonb_build_object('perfil',p::text,'tipo','veterinaria','fecha',fecha,'inicio',horario,'mascota','QA','servicio','Consulta'));
 perform public.mimo_turnos('cancelar',jsonb_build_object('perfil',p::text,'tipo','veterinaria','fecha',fecha,'id',turno->>'id'));
 perform set_config('request.jwt.claim.sub',v::text,true);
 guardia:=public.mimo_vet_guardias_v1('guardar',jsonb_build_object('inicio',fecha::text||'T23:30','fin',(fecha+1)::text||'T01:00','zona_horaria','America/Argentina/Cordoba','localidad','QA','lugar','Lugar ficticio','modalidad','Presencial','telefono','+5400000000'));
 -- La RPC devuelve ID o respuesta de guardado según la versión; recuperar por titular.
 select x.id into g from mimo_v12_privado.vet_guardias x where x.perfil_id=p order by x.confirmada_en desc limit 1;
 if g is null then raise exception 'QA: guardia no creada';end if;
 if not exists(select 1 from mimo_v12_privado.vet_guardias x where x.id=g and x.fin-x.inicio=interval '90 minutes') then raise exception 'QA: cruce medianoche';end if;
 -- Simular reloj solo en los datos ficticios de esta transacción.
 update mimo_v12_privado.vet_guardias x set inicio=now()+interval '30 minutes',fin=now()+interval '90 minutes' where x.id=g;
 perform set_config('request.jwt.claim.sub',c::text,true);
 select x into listado from jsonb_array_elements(public.mimo_vet_guardias_v1('publico',jsonb_build_object('localidad','QA'))) x where x->>'id'=g::text;
 if listado is null or listado->>'estado'<>'proxima' or listado->>'telefono' is not null or listado->>'whatsapp' is not null then raise exception 'QA: contacto anticipado';end if;
 begin perform public.mimo_vet_guardias_v1('estado',jsonb_build_object('id',g,'estado','cancelada'));raise exception 'QA: edición ajena';exception when others then if sqlerrm like 'QA:%' then raise;end if;end;
 update mimo_v12_privado.vet_guardias x set inicio=now()-interval '1 minute' where x.id=g;
 select x into listado from jsonb_array_elements(public.mimo_vet_guardias_v1('publico',jsonb_build_object('localidad','QA'))) x where x->>'id'=g::text;
 if listado is null or listado->>'estado'<>'vigente' or listado->>'telefono' is null then raise exception 'QA: contacto vigente';end if;
 perform set_config('request.jwt.claim.sub',v::text,true);
 perform public.mimo_vet_guardias_v1('estado',jsonb_build_object('id',g,'estado','cancelada'));
 if exists(select 1 from jsonb_array_elements(public.mimo_vet_guardias_v1('publico',jsonb_build_object('localidad','QA'))) x where x->>'id'=g::text) then raise exception 'QA: guardia cancelada visible';end if;
 raise notice 'QA veterinaria: escenarios de servidor completados';
end $$;
rollback;
