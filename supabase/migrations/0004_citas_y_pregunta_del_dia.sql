-- Najma · migración 0004: motor de citas y primer juego (pregunta del día)
--
-- Cada juego es un grupo de funciones privadas con el mismo contrato:
--   <juego>_crear(espacio)                        -> estado inicial
--   <juego>_aplicar(estado, turno, autor)         -> estado nuevo (valida el turno)
--   <juego>_terminada(estado, miembros)           -> boolean
--   <juego>_vista(estado, quien, idioma, miembros)-> lo que esa persona puede ver
--   <juego>_resumir(estado)                       -> fragmento para el recuerdo
-- El motor (abrir_cita, jugar_turno, ver_cita, cerrar_cita) no conoce las reglas
-- de ningún juego: solo despacha. Agregar un juego es agregar sus funciones y
-- una rama en cada despachador.

-- Las cartas del mazo general comparten una clave entre idiomas.
alter table public.cartas add column clave text;
create unique index cartas_clave_idioma_idx on public.cartas (clave, idioma) where espacio_id is null;

-- ------------------------------------------------------------- utilidades

create function privado.mi_espacio()
returns uuid
language sql stable security definer set search_path = ''
as $$
  select m.espacio_id from public.miembros m where m.perfil_id = (select auth.uid()) limit 1;
$$;

create function privado.juego_familia(p_juego text)
returns text
language sql immutable set search_path = ''
as $$
  select case p_juego when 'pregunta_dia' then 'preguntas' end;
$$;

-- ------------------------------------------------- juego: pregunta del día

create function privado.pregunta_dia_crear(p_espacio uuid)
returns jsonb
language plpgsql security definer set search_path = ''
as $$
declare
  v_clave text;
  v_pregunta jsonb;
begin
  -- Primero una pregunta que esta pareja no haya tenido.
  select c.clave into v_clave
  from (
    select distinct ca.clave from public.cartas ca
    where ca.juego_id = 'pregunta_dia' and ca.espacio_id is null and ca.clave is not null
  ) c
  where not exists (
    select 1
    from public.rondas r
    join public.rondas_estado e on e.ronda_id = r.id
    where r.espacio_id = p_espacio and r.juego_id = 'pregunta_dia' and e.estado_json ->> 'clave' = c.clave
  )
  order by random()
  limit 1;

  -- Si ya pasaron por todas, se repite una al azar.
  if v_clave is null then
    select ca.clave into v_clave from public.cartas ca
    where ca.juego_id = 'pregunta_dia' and ca.espacio_id is null and ca.clave is not null
    order by random() limit 1;
  end if;

  if v_clave is null then
    raise exception 'sin_cartas' using errcode = 'P0001';
  end if;

  select jsonb_object_agg(ca.idioma, ca.texto) into v_pregunta
  from public.cartas ca where ca.clave = v_clave and ca.espacio_id is null;

  return jsonb_build_object('clave', v_clave, 'pregunta', v_pregunta, 'respuestas', '{}'::jsonb);
end;
$$;

create function privado.pregunta_dia_aplicar(p_estado jsonb, p_turno jsonb, p_autor uuid)
returns jsonb
language plpgsql immutable set search_path = ''
as $$
declare
  v_texto text := trim(coalesce(p_turno ->> 'texto', ''));
begin
  if char_length(v_texto) < 1 or char_length(v_texto) > 1000 then
    raise exception 'turno_invalido' using errcode = 'P0001';
  end if;
  if p_estado -> 'respuestas' ? p_autor::text then
    raise exception 'ya_respondio' using errcode = 'P0001';
  end if;
  return jsonb_set(p_estado, array['respuestas', p_autor::text], to_jsonb(v_texto));
end;
$$;

create function privado.pregunta_dia_terminada(p_estado jsonb, p_miembros uuid[])
returns boolean
language sql immutable set search_path = ''
as $$
  select cardinality(p_miembros) >= 2
    and (select count(*) from unnest(p_miembros) m where p_estado -> 'respuestas' ? m::text) = cardinality(p_miembros);
$$;

create function privado.pregunta_dia_vista(p_estado jsonb, p_quien uuid, p_idioma text, p_miembros uuid[])
returns jsonb
language plpgsql immutable set search_path = ''
as $$
declare
  v_ambos boolean := privado.pregunta_dia_terminada(p_estado, p_miembros);
  v_otro uuid;
begin
  select m into v_otro from unnest(p_miembros) m where m <> p_quien limit 1;
  return jsonb_build_object(
    'pregunta', coalesce(
      p_estado -> 'pregunta' ->> p_idioma,
      p_estado -> 'pregunta' ->> 'es',
      (select j.value from jsonb_each_text(p_estado -> 'pregunta') j limit 1)
    ),
    'mi_respuesta', p_estado -> 'respuestas' ->> p_quien::text,
    'pareja_respondio', coalesce(p_estado -> 'respuestas' ? v_otro::text, false),
    -- La respuesta de la pareja solo sale cuando ambos contestaron.
    'respuesta_pareja', case when v_ambos then p_estado -> 'respuestas' ->> v_otro::text end,
    'me_toca', not (p_estado -> 'respuestas' ? p_quien::text)
  );
end;
$$;

create function privado.pregunta_dia_resumir(p_estado jsonb)
returns jsonb
language sql immutable set search_path = ''
as $$
  select jsonb_build_object(
    'juego', 'pregunta_dia',
    'pregunta', p_estado -> 'pregunta',
    'respuestas', p_estado -> 'respuestas'
  );
$$;

-- ----------------------------------------------------------- despachadores

create function privado.juego_crear(p_juego text, p_espacio uuid)
returns jsonb language plpgsql security definer set search_path = '' as $$
begin
  case p_juego
    when 'pregunta_dia' then return privado.pregunta_dia_crear(p_espacio);
    else raise exception 'juego_desconocido' using errcode = 'P0001';
  end case;
end;
$$;

create function privado.juego_aplicar(p_juego text, p_estado jsonb, p_turno jsonb, p_autor uuid)
returns jsonb language plpgsql set search_path = '' as $$
begin
  case p_juego
    when 'pregunta_dia' then return privado.pregunta_dia_aplicar(p_estado, p_turno, p_autor);
    else raise exception 'juego_desconocido' using errcode = 'P0001';
  end case;
end;
$$;

create function privado.juego_terminada(p_juego text, p_estado jsonb, p_miembros uuid[])
returns boolean language plpgsql set search_path = '' as $$
begin
  case p_juego
    when 'pregunta_dia' then return privado.pregunta_dia_terminada(p_estado, p_miembros);
    else raise exception 'juego_desconocido' using errcode = 'P0001';
  end case;
end;
$$;

create function privado.juego_vista(p_juego text, p_estado jsonb, p_quien uuid, p_idioma text, p_miembros uuid[])
returns jsonb language plpgsql set search_path = '' as $$
begin
  case p_juego
    when 'pregunta_dia' then return privado.pregunta_dia_vista(p_estado, p_quien, p_idioma, p_miembros);
    else raise exception 'juego_desconocido' using errcode = 'P0001';
  end case;
end;
$$;

create function privado.juego_resumir(p_juego text, p_estado jsonb)
returns jsonb language plpgsql set search_path = '' as $$
begin
  case p_juego
    when 'pregunta_dia' then return privado.pregunta_dia_resumir(p_estado);
    else raise exception 'juego_desconocido' using errcode = 'P0001';
  end case;
end;
$$;

-- ------------------------------------------------------------------ motor

-- La cita tal como la puede ver una persona: nunca incluye el estado privado.
create function privado.cita_json(p_cita uuid, p_quien uuid)
returns jsonb
language plpgsql stable security definer set search_path = ''
as $$
declare
  v_cita public.citas;
  v_miembros uuid[];
  v_idioma text;
  v_actual uuid;
  v_rondas jsonb;
begin
  select * into v_cita from public.citas c where c.id = p_cita;
  if not found then
    return null;
  end if;

  select array_agg(m.perfil_id order by m.unido_en) into v_miembros
  from public.miembros m where m.espacio_id = v_cita.espacio_id;
  select p.idioma into v_idioma from public.perfiles p where p.id = p_quien;
  select r.id into v_actual from public.rondas r
  where r.cita_id = p_cita and not r.terminada order by r.orden limit 1;

  select coalesce(jsonb_agg(jsonb_build_object(
    'id', r.id,
    'juego_id', r.juego_id,
    'orden', r.orden,
    'terminada', r.terminada,
    'actual', coalesce(r.id = v_actual, false),
    -- Las rondas futuras no muestran nada todavía.
    'vista', case when r.terminada or r.id = v_actual
      then privado.juego_vista(r.juego_id, e.estado_json, p_quien, v_idioma, v_miembros) end
  ) order by r.orden), '[]'::jsonb) into v_rondas
  from public.rondas r
  join public.rondas_estado e on e.ronda_id = r.id
  where r.cita_id = p_cita;

  return jsonb_build_object(
    'id', v_cita.id,
    'estado', v_cita.estado,
    'abierta_por', v_cita.abierta_por,
    'abierta_en', v_cita.abierta_en,
    'cerrada_en', v_cita.cerrada_en,
    'rondas', v_rondas,
    'recuerdo_id', (select re.id from public.recuerdos re where re.cita_id = p_cita)
  );
end;
$$;

-- Cierra la cita y crea su recuerdo y su estrella. Si no se jugó ninguna
-- ronda, la cita se cancela sin dejar rastro. Devuelve el id del recuerdo.
create function privado.cerrar_cita_interno(p_cita uuid)
returns uuid
language plpgsql security definer set search_path = ''
as $$
declare
  v_cita public.citas;
  v_esp public.espacios;
  v_hechas integer;
  v_n integer;
  v_resumen jsonb;
  v_tipo text;
  v_angulo double precision;
  v_radio double precision;
  v_jx double precision;
  v_jy double precision;
  v_recuerdo uuid;
begin
  select * into v_cita from public.citas c where c.id = p_cita for update;
  if not found then
    return null;
  end if;
  if v_cita.estado = 'cerrada' then
    return (select re.id from public.recuerdos re where re.cita_id = p_cita);
  end if;

  select count(*) into v_hechas from public.rondas r where r.cita_id = p_cita and r.terminada;
  if v_hechas = 0 then
    delete from public.citas c where c.id = p_cita;
    return null;
  end if;

  delete from public.rondas r where r.cita_id = p_cita and not r.terminada;

  select * into v_esp from public.espacios e where e.id = v_cita.espacio_id for update;
  select count(*) into v_n from public.recuerdos re where re.espacio_id = v_esp.id;

  select jsonb_agg(privado.juego_resumir(r.juego_id, e.estado_json) order by r.orden) into v_resumen
  from public.rondas r join public.rondas_estado e on e.ronda_id = r.id
  where r.cita_id = p_cita;

  select privado.juego_familia(r.juego_id) into v_tipo
  from public.rondas r where r.cita_id = p_cita
  group by 1 order by count(*) desc, 1 limit 1;

  -- La estrella nace en una espiral que crece hacia afuera, girada y movida
  -- según la semilla de la pareja. Su posición no cambia nunca más.
  v_angulo := radians(v_n * 137.508 + (v_esp.semilla % 360));
  v_radio := sqrt(v_n + 0.6);
  v_jx := (((hashtext(v_esp.semilla::text || ':' || v_n::text || ':x')::bigint & 2147483647) % 1000) / 1000.0 - 0.5) * 0.5;
  v_jy := (((hashtext(v_esp.semilla::text || ':' || v_n::text || ':y')::bigint & 2147483647) % 1000) / 1000.0 - 0.5) * 0.5;

  update public.citas set estado = 'cerrada', cerrada_en = now() where id = p_cita;

  insert into public.recuerdos (cita_id, espacio_id, fecha, resumen_json, estrella_json)
  values (
    p_cita,
    v_esp.id,
    (now() at time zone v_esp.zona_horaria)::date,
    v_resumen,
    jsonb_build_object(
      'n', v_n,
      'x', round((v_radio * cos(v_angulo) + v_jx)::numeric, 3),
      'y', round((v_radio * sin(v_angulo) + v_jy)::numeric, 3),
      'tam', least(v_hechas, 4),
      'tipo', v_tipo
    )
  )
  returning id into v_recuerdo;

  return v_recuerdo;
end;
$$;

create function public.abrir_cita(p_juegos text[])
returns jsonb
language plpgsql security definer set search_path = ''
as $$
declare
  v_yo uuid := (select auth.uid());
  v_esp uuid;
  v_cita uuid;
  v_ronda uuid;
  v_juego text;
  v_orden integer := 0;
begin
  if v_yo is null then
    raise exception 'no_autenticado' using errcode = 'P0001';
  end if;
  v_esp := privado.mi_espacio();
  if v_esp is null then
    raise exception 'sin_espacio' using errcode = 'P0001';
  end if;
  if (select count(*) from public.miembros m where m.espacio_id = v_esp) < 2 then
    raise exception 'falta_pareja' using errcode = 'P0001';
  end if;
  if p_juegos is null or cardinality(p_juegos) not between 1 and 4 then
    raise exception 'rondas_invalidas' using errcode = 'P0001';
  end if;

  begin
    insert into public.citas (espacio_id, abierta_por, estado)
    values (v_esp, v_yo, 'en_curso') returning id into v_cita;
  exception when unique_violation then
    raise exception 'cita_abierta' using errcode = 'P0001';
  end;

  foreach v_juego in array p_juegos loop
    v_orden := v_orden + 1;
    insert into public.rondas (cita_id, espacio_id, juego_id, orden)
    values (v_cita, v_esp, v_juego, v_orden) returning id into v_ronda;
    insert into public.rondas_estado (ronda_id, estado_json)
    values (v_ronda, privado.juego_crear(v_juego, v_esp));
  end loop;

  return privado.cita_json(v_cita, v_yo);
end;
$$;

-- Sin argumento devuelve la cita abierta del espacio, o null si no hay.
create function public.ver_cita(p_cita uuid default null)
returns jsonb
language plpgsql stable security definer set search_path = ''
as $$
declare
  v_yo uuid := (select auth.uid());
  v_esp uuid := privado.mi_espacio();
  v_id uuid;
begin
  if v_yo is null or v_esp is null then
    return null;
  end if;
  if p_cita is null then
    select c.id into v_id from public.citas c where c.espacio_id = v_esp and c.estado <> 'cerrada' limit 1;
  else
    select c.id into v_id from public.citas c where c.id = p_cita and c.espacio_id = v_esp;
  end if;
  if v_id is null then
    return null;
  end if;
  return privado.cita_json(v_id, v_yo);
end;
$$;

create function public.jugar_turno(p_ronda uuid, p_turno jsonb)
returns jsonb
language plpgsql security definer set search_path = ''
as $$
declare
  v_yo uuid := (select auth.uid());
  v_esp uuid := privado.mi_espacio();
  v_ronda public.rondas;
  v_cita public.citas;
  v_estado jsonb;
  v_miembros uuid[];
  v_fin boolean;
begin
  if v_yo is null then
    raise exception 'no_autenticado' using errcode = 'P0001';
  end if;
  if p_turno is null or length(p_turno::text) > 20000 then
    raise exception 'turno_invalido' using errcode = 'P0001';
  end if;

  select * into v_ronda from public.rondas r where r.id = p_ronda and r.espacio_id = v_esp;
  if not found then
    raise exception 'ronda_invalida' using errcode = 'P0001';
  end if;

  -- El candado sobre la cita ordena los turnos simultáneos de los dos.
  select * into v_cita from public.citas c where c.id = v_ronda.cita_id for update;
  if v_cita.estado = 'cerrada' then
    raise exception 'cita_cerrada' using errcode = 'P0001';
  end if;
  if (select r.terminada from public.rondas r where r.id = p_ronda) then
    raise exception 'ronda_terminada' using errcode = 'P0001';
  end if;
  if exists (
    select 1 from public.rondas r
    where r.cita_id = v_cita.id and r.orden < v_ronda.orden and not r.terminada
  ) then
    raise exception 'ronda_no_actual' using errcode = 'P0001';
  end if;

  select e.estado_json into v_estado from public.rondas_estado e where e.ronda_id = p_ronda for update;
  select array_agg(m.perfil_id order by m.unido_en) into v_miembros
  from public.miembros m where m.espacio_id = v_esp;

  v_estado := privado.juego_aplicar(v_ronda.juego_id, v_estado, p_turno, v_yo);
  v_fin := privado.juego_terminada(v_ronda.juego_id, v_estado, v_miembros);

  insert into public.turnos (ronda_id, espacio_id, autor_id, contenido_json)
  values (p_ronda, v_esp, v_yo, p_turno);
  update public.rondas_estado set estado_json = v_estado where ronda_id = p_ronda;
  update public.rondas set terminada = v_fin, actualizada_en = now() where id = p_ronda;

  -- Al terminar la última ronda la cita se cierra sola.
  if v_fin and not exists (select 1 from public.rondas r where r.cita_id = v_cita.id and not r.terminada) then
    perform privado.cerrar_cita_interno(v_cita.id);
  end if;

  return privado.cita_json(v_cita.id, v_yo);
end;
$$;

-- "Cerrar aquí": guarda lo jugado. Si no se jugó nada, cancela la cita y devuelve null.
create function public.cerrar_cita(p_cita uuid)
returns jsonb
language plpgsql security definer set search_path = ''
as $$
declare
  v_yo uuid := (select auth.uid());
  v_esp uuid := privado.mi_espacio();
begin
  if v_yo is null then
    raise exception 'no_autenticado' using errcode = 'P0001';
  end if;
  if not exists (select 1 from public.citas c where c.id = p_cita and c.espacio_id = v_esp) then
    raise exception 'cita_invalida' using errcode = 'P0001';
  end if;
  perform privado.cerrar_cita_interno(p_cita);
  return privado.cita_json(p_cita, v_yo);
end;
$$;

revoke execute on all functions in schema privado from public, anon;
revoke execute on function public.abrir_cita(text[]) from public, anon;
revoke execute on function public.ver_cita(uuid) from public, anon;
revoke execute on function public.jugar_turno(uuid, jsonb) from public, anon;
revoke execute on function public.cerrar_cita(uuid) from public, anon;
grant execute on function public.abrir_cita(text[]) to authenticated;
grant execute on function public.ver_cita(uuid) to authenticated;
grant execute on function public.jugar_turno(uuid, jsonb) to authenticated;
grant execute on function public.cerrar_cita(uuid) to authenticated;

-- ------------------------------------------------------------ mazo inicial

insert into public.cartas (juego_id, clave, idioma, nivel, texto)
select 'pregunta_dia', v.clave, i.idioma, 1, case i.idioma when 'es' then v.es else v.en end
from (values
  ('pd-001', '¿Qué momento conmigo volverías a vivir mañana?', 'Which moment with me would you live again tomorrow?'),
  ('pd-002', '¿Qué fue lo primero que pensaste de mí?', 'What was the very first thing you thought about me?'),
  ('pd-003', '¿Qué canción te hace pensar en nosotros?', 'Which song makes you think of us?'),
  ('pd-004', '¿Qué es lo que más extrañas de mí cuando no hablamos?', 'What do you miss most about me when we are not talking?'),
  ('pd-005', '¿Qué lugar te gustaría mostrarme algún día?', 'Which place would you love to show me one day?'),
  ('pd-006', '¿Cuál ha sido tu día favorito desde que estamos juntos?', 'What has been your favourite day since we got together?'),
  ('pd-007', '¿Qué costumbre mía te da ternura?', 'Which habit of mine do you find endearing?'),
  ('pd-008', '¿Qué te gustaría que hiciéramos la próxima vez que nos veamos?', 'What would you like us to do the next time we see each other?'),
  ('pd-009', '¿Qué has aprendido de mí?', 'What have you learned from me?'),
  ('pd-010', '¿Qué comida te gustaría cocinarme?', 'Which meal would you like to cook for me?'),
  ('pd-011', '¿Cuál fue la última vez que te hice reír mucho?', 'When was the last time I really made you laugh?'),
  ('pd-012', '¿Qué plan pequeño te haría feliz este mes?', 'Which small plan would make you happy this month?'),
  ('pd-013', '¿Qué te da miedo y casi nunca dices?', 'What scares you that you almost never say out loud?'),
  ('pd-014', '¿Qué parte de tu día te gustaría compartir conmigo en persona?', 'Which part of your day do you wish you could share with me in person?'),
  ('pd-015', '¿Qué sueño tuyo te gustaría que yo conociera mejor?', 'Which dream of yours would you like me to know better?'),
  ('pd-016', '¿Qué tradición te gustaría que tuviéramos como pareja?', 'Which tradition would you like us to have as a couple?'),
  ('pd-017', '¿Qué fue lo más valiente que has hecho por alguien?', 'What is the bravest thing you have done for someone?'),
  ('pd-018', '¿Qué película o serie quieres que veamos juntos?', 'Which film or series do you want us to watch together?'),
  ('pd-019', '¿Qué cosa de tu infancia te gustaría contarme?', 'What from your childhood would you like to tell me about?'),
  ('pd-020', '¿En qué momento sentiste que esto iba en serio?', 'When did you feel that this was becoming serious?'),
  ('pd-021', '¿Qué te gustaría que te preguntara más seguido?', 'What do you wish I asked you more often?'),
  ('pd-022', '¿Qué te calma cuando tienes un mal día?', 'What calms you down when you are having a bad day?'),
  ('pd-023', '¿Qué palabra de tu idioma te gustaría enseñarme?', 'Which word from your language would you like to teach me?'),
  ('pd-024', '¿Cómo te imaginas un domingo perfecto conmigo?', 'What does a perfect Sunday with me look like to you?'),
  ('pd-025', '¿Qué detalle mío crees que nadie más nota?', 'Which detail about me do you think nobody else notices?'),
  ('pd-026', '¿Qué te gustaría celebrar conmigo este año?', 'What would you like to celebrate with me this year?'),
  ('pd-027', '¿Qué es algo que siempre quisiste probar y aún no haces?', 'What is something you always wanted to try and still have not?'),
  ('pd-028', '¿Qué te hace sentir querido o querida?', 'What makes you feel loved?'),
  ('pd-029', '¿Qué viaje te gustaría que hiciéramos primero?', 'Which trip would you like us to take first?'),
  ('pd-030', '¿Qué agradeces de esta semana?', 'What are you grateful for this week?')
) as v(clave, es, en)
cross join (values ('es'), ('en')) as i(idioma);
