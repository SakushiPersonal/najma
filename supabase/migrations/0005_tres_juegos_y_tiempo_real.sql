-- Najma · migración 0005: verdad o reto, quiz de conocerse, dibujo a medias,
-- configuración por ronda, marcador histórico y tiempo real.

alter table public.cartas add column tipo text;

-- ------------------------------------------------------------- utilidades

create or replace function privado.juego_familia(p_juego text)
returns text language sql immutable set search_path = '' as $$
  select case p_juego
    when 'pregunta_dia' then 'preguntas'
    when 'verdad_reto' then 'preguntas'
    when 'dibujo_medias' then 'creativo'
    when 'quiz' then 'competencia'
  end;
$$;

create function privado.carta_textos(p_clave text)
returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_object_agg(c.idioma, c.texto) from public.cartas c where c.clave = p_clave and c.espacio_id is null;
$$;

-- Elige claves del mazo, primero las que la pareja no ha usado.
create function privado.elegir_claves(p_juego text, p_cuantas integer, p_tipo text, p_nivel integer, p_usadas text[])
returns text[] language sql volatile security definer set search_path = '' as $$
  select array_agg(x.clave) from (
    select c.clave
    from (
      select distinct ca.clave from public.cartas ca
      where ca.juego_id = p_juego and ca.espacio_id is null and ca.clave is not null
        and (p_tipo is null or ca.tipo = p_tipo)
        and (p_nivel is null or ca.nivel = p_nivel)
    ) c
    order by (c.clave = any (coalesce(p_usadas, '{}'::text[]))), random()
    limit p_cuantas
  ) x;
$$;

-- ---------------------------------------------------- juego: verdad o reto
-- Cada persona tiene un turno: elige verdad o reto, recibe una carta y responde.

create function privado.verdad_reto_crear(p_espacio uuid, p_config jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_nivel integer := coalesce(nullif(p_config ->> 'nivel', '')::integer, 1);
  v_orden jsonb;
begin
  if v_nivel not between 1 and 3 then
    raise exception 'nivel_invalido' using errcode = 'P0001';
  end if;
  -- El nivel 3 exige que las dos personas tengan 18 años o más.
  if v_nivel = 3 and exists (
    select 1 from public.miembros m join public.perfiles p on p.id = m.perfil_id
    where m.espacio_id = p_espacio
      and (p.fecha_nacimiento is null or p.fecha_nacimiento > (current_date - interval '18 years')::date)
  ) then
    raise exception 'nivel_no_permitido' using errcode = 'P0001';
  end if;
  select jsonb_agg(m.perfil_id order by random()) into v_orden from public.miembros m where m.espacio_id = p_espacio;
  return jsonb_build_object('espacio', p_espacio, 'nivel', v_nivel, 'orden', v_orden, 'indice', 0, 'turnos', '[]'::jsonb);
end;
$$;

create function privado.verdad_reto_aplicar(p_estado jsonb, p_turno jsonb, p_autor uuid)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_i integer := (p_estado ->> 'indice')::integer;
  v_n integer := jsonb_array_length(p_estado -> 'turnos');
  v_accion text := p_turno ->> 'accion';
  v_tipo text;
  v_clave text;
  v_usadas text[];
  v_texto text;
begin
  if v_i >= 2 or (p_estado -> 'orden' ->> v_i) is distinct from p_autor::text then
    raise exception 'no_es_tu_turno' using errcode = 'P0001';
  end if;

  if v_accion = 'elegir' then
    v_tipo := p_turno ->> 'tipo';
    if v_n <> v_i or v_tipo is null or v_tipo not in ('verdad', 'reto') then
      raise exception 'turno_invalido' using errcode = 'P0001';
    end if;
    select array_agg(t ->> 'clave') into v_usadas
    from public.rondas r
    join public.rondas_estado e on e.ronda_id = r.id
    cross join lateral jsonb_array_elements(e.estado_json -> 'turnos') t
    where r.espacio_id = (p_estado ->> 'espacio')::uuid and r.juego_id = 'verdad_reto';
    v_clave := (privado.elegir_claves('verdad_reto', 1, v_tipo, (p_estado ->> 'nivel')::integer, v_usadas))[1];
    if v_clave is null then
      raise exception 'sin_cartas' using errcode = 'P0001';
    end if;
    return jsonb_set(p_estado, '{turnos}', (p_estado -> 'turnos') || jsonb_build_array(jsonb_build_object(
      'quien', p_autor, 'tipo', v_tipo, 'clave', v_clave,
      'carta', privado.carta_textos(v_clave), 'respuesta', null::text
    )));
  elsif v_accion = 'responder' then
    v_texto := trim(coalesce(p_turno ->> 'texto', ''));
    if v_n <> v_i + 1 or char_length(v_texto) < 1 or char_length(v_texto) > 1000 then
      raise exception 'turno_invalido' using errcode = 'P0001';
    end if;
    return jsonb_set(
      jsonb_set(p_estado, array['turnos', v_i::text, 'respuesta'], to_jsonb(v_texto)),
      '{indice}', to_jsonb(v_i + 1)
    );
  end if;

  raise exception 'turno_invalido' using errcode = 'P0001';
end;
$$;

create function privado.verdad_reto_vista(p_estado jsonb, p_quien uuid, p_idioma text, p_miembros uuid[])
returns jsonb language plpgsql immutable set search_path = '' as $$
declare
  v_i integer := (p_estado ->> 'indice')::integer;
  v_n integer := jsonb_array_length(p_estado -> 'turnos');
  v_de text := p_estado -> 'orden' ->> v_i;
begin
  return jsonb_build_object(
    'nivel', p_estado -> 'nivel',
    'turnos', coalesce((
      select jsonb_agg(jsonb_build_object(
        'quien', x.t -> 'quien',
        'tipo', x.t -> 'tipo',
        'carta', coalesce(x.t -> 'carta' ->> p_idioma, x.t -> 'carta' ->> 'es'),
        'respuesta', x.t -> 'respuesta'
      ) order by x.ord)
      from jsonb_array_elements(p_estado -> 'turnos') with ordinality as x(t, ord)
    ), '[]'::jsonb),
    'turno_de', v_de,
    'fase', case when v_i >= 2 then null when v_n = v_i then 'elegir' else 'responder' end,
    'me_toca', coalesce(v_de = p_quien::text, false)
  );
end;
$$;

create function privado.verdad_reto_resumir(p_estado jsonb)
returns jsonb language sql immutable set search_path = '' as $$
  select jsonb_build_object(
    'juego', 'verdad_reto',
    'nivel', p_estado -> 'nivel',
    'turnos', coalesce((
      select jsonb_agg(x.t - 'clave' order by x.ord)
      from jsonb_array_elements(p_estado -> 'turnos') with ordinality as x(t, ord)
    ), '[]'::jsonb)
  );
$$;

-- ------------------------------------------------- juego: quiz de conocerse
-- Cinco preguntas de dos opciones. Cada persona responde por sí misma y
-- apuesta qué respondió su pareja. Gana quien acierta más.

create function privado.lista_binaria(p_lista jsonb, p_largo integer)
returns boolean language sql immutable set search_path = '' as $$
  select case
    when jsonb_typeof(p_lista) <> 'array' then false
    when jsonb_array_length(p_lista) <> p_largo then false
    else (select bool_and(e in ('0'::jsonb, '1'::jsonb)) from jsonb_array_elements(p_lista) e)
  end;
$$;

create function privado.quiz_crear(p_espacio uuid, p_config jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_usadas text[];
  v_claves text[];
  v_preguntas jsonb;
begin
  select array_agg(q ->> 'clave') into v_usadas
  from public.rondas r
  join public.rondas_estado e on e.ronda_id = r.id
  cross join lateral jsonb_array_elements(e.estado_json -> 'preguntas') q
  where r.espacio_id = p_espacio and r.juego_id = 'quiz';

  v_claves := privado.elegir_claves('quiz', 5, null, null, v_usadas);
  if coalesce(cardinality(v_claves), 0) < 5 then
    raise exception 'sin_cartas' using errcode = 'P0001';
  end if;

  select jsonb_agg(jsonb_build_object(
    'clave', u.k,
    'opciones', (
      select jsonb_object_agg(c.idioma, to_jsonb(string_to_array(c.texto, '|')))
      from public.cartas c where c.clave = u.k and c.espacio_id is null
    )
  ) order by u.ord) into v_preguntas
  from unnest(v_claves) with ordinality as u(k, ord);

  return jsonb_build_object('preguntas', v_preguntas, 'respuestas', '{}'::jsonb);
end;
$$;

create function privado.quiz_aplicar(p_estado jsonb, p_turno jsonb, p_autor uuid)
returns jsonb language plpgsql immutable set search_path = '' as $$
begin
  if p_estado -> 'respuestas' ? p_autor::text then
    raise exception 'ya_respondio' using errcode = 'P0001';
  end if;
  if not privado.lista_binaria(p_turno -> 'propias', 5) or not privado.lista_binaria(p_turno -> 'adivina', 5) then
    raise exception 'turno_invalido' using errcode = 'P0001';
  end if;
  return jsonb_set(p_estado, array['respuestas', p_autor::text],
    jsonb_build_object('propias', p_turno -> 'propias', 'adivina', p_turno -> 'adivina'));
end;
$$;

create function privado.quiz_terminada(p_estado jsonb, p_miembros uuid[])
returns boolean language sql immutable set search_path = '' as $$
  select cardinality(p_miembros) >= 2
    and (select count(*) from unnest(p_miembros) m where p_estado -> 'respuestas' ? m::text) = cardinality(p_miembros);
$$;

-- Calcula puntos, suma la victoria al marcador histórico y guarda una foto del marcador.
create function privado.quiz_al_terminar(p_estado jsonb, p_espacio uuid)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_ids text[];
  a text;
  b text;
  pa integer;
  pb integer;
  v_ganador text;
  v_marcador jsonb;
begin
  select array_agg(k order by k) into v_ids from jsonb_object_keys(p_estado -> 'respuestas') k;
  a := v_ids[1];
  b := v_ids[2];

  select
    count(*) filter (where p_estado -> 'respuestas' -> a -> 'adivina' -> i = p_estado -> 'respuestas' -> b -> 'propias' -> i),
    count(*) filter (where p_estado -> 'respuestas' -> b -> 'adivina' -> i = p_estado -> 'respuestas' -> a -> 'propias' -> i)
  into pa, pb
  from generate_series(0, 4) i;

  v_ganador := case when pa > pb then a when pb > pa then b end;

  insert into public.marcadores (espacio_id, juego_id, perfil_id, victorias)
  values (p_espacio, 'quiz', a::uuid, 0), (p_espacio, 'quiz', b::uuid, 0)
  on conflict do nothing;
  if v_ganador is not null then
    update public.marcadores set victorias = victorias + 1
    where espacio_id = p_espacio and juego_id = 'quiz' and perfil_id = v_ganador::uuid;
  end if;

  select jsonb_object_agg(m.perfil_id::text, m.victorias) into v_marcador
  from public.marcadores m where m.espacio_id = p_espacio and m.juego_id = 'quiz';

  return p_estado || jsonb_build_object(
    'puntos', jsonb_build_object(a, pa, b, pb),
    'ganador', v_ganador,
    'marcador', v_marcador
  );
end;
$$;

create function privado.quiz_vista(p_estado jsonb, p_quien uuid, p_idioma text, p_miembros uuid[])
returns jsonb language plpgsql immutable set search_path = '' as $$
declare
  v_yo text := p_quien::text;
  v_otro text;
begin
  select m::text into v_otro from unnest(p_miembros) m where m <> p_quien limit 1;
  return jsonb_build_object(
    'preguntas', (
      select jsonb_agg(coalesce(x.q -> 'opciones' -> p_idioma, x.q -> 'opciones' -> 'es') order by x.ord)
      from jsonb_array_elements(p_estado -> 'preguntas') with ordinality as x(q, ord)
    ),
    'respondi', p_estado -> 'respuestas' ? v_yo,
    'pareja_respondio', coalesce(p_estado -> 'respuestas' ? v_otro, false),
    'me_toca', not (p_estado -> 'respuestas' ? v_yo),
    -- Las respuestas de cada uno solo salen cuando la ronda terminó.
    'resultado', case when p_estado ? 'puntos' then jsonb_build_object(
      'mias', p_estado -> 'respuestas' -> v_yo -> 'propias',
      'suyas', p_estado -> 'respuestas' -> v_otro -> 'propias',
      'mi_apuesta', p_estado -> 'respuestas' -> v_yo -> 'adivina',
      'su_apuesta', p_estado -> 'respuestas' -> v_otro -> 'adivina',
      'puntos', jsonb_build_object('yo', p_estado -> 'puntos' -> v_yo, 'pareja', p_estado -> 'puntos' -> v_otro),
      'marcador', jsonb_build_object(
        'yo', coalesce(p_estado -> 'marcador' -> v_yo, '0'::jsonb),
        'pareja', coalesce(p_estado -> 'marcador' -> v_otro, '0'::jsonb)
      )
    ) end
  );
end;
$$;

create function privado.quiz_resumir(p_estado jsonb)
returns jsonb language sql immutable set search_path = '' as $$
  select jsonb_build_object(
    'juego', 'quiz',
    'preguntas', (
      select jsonb_agg(x.q -> 'opciones' order by x.ord)
      from jsonb_array_elements(p_estado -> 'preguntas') with ordinality as x(q, ord)
    ),
    'respuestas', p_estado -> 'respuestas',
    'puntos', p_estado -> 'puntos',
    'ganador', p_estado -> 'ganador',
    'marcador', p_estado -> 'marcador'
  );
$$;

-- --------------------------------------------------- juego: dibujo a medias
-- Una persona empieza un dibujo a partir de una consigna y la otra lo termina.
-- Un trazo es una lista plana de coordenadas x,y entre 0 y 1000.

create function privado.dibujo_medias_crear(p_espacio uuid, p_config jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_usadas text[];
  v_clave text;
  v_orden jsonb;
begin
  select array_agg(e.estado_json ->> 'clave') into v_usadas
  from public.rondas r join public.rondas_estado e on e.ronda_id = r.id
  where r.espacio_id = p_espacio and r.juego_id = 'dibujo_medias';

  v_clave := (privado.elegir_claves('dibujo_medias', 1, null, null, v_usadas))[1];
  if v_clave is null then
    raise exception 'sin_cartas' using errcode = 'P0001';
  end if;
  select jsonb_agg(m.perfil_id order by random()) into v_orden from public.miembros m where m.espacio_id = p_espacio;
  return jsonb_build_object('clave', v_clave, 'consigna', privado.carta_textos(v_clave), 'orden', v_orden, 'trazos', '[]'::jsonb);
end;
$$;

create function privado.dibujo_medias_aplicar(p_estado jsonb, p_turno jsonb, p_autor uuid)
returns jsonb language plpgsql immutable set search_path = '' as $$
declare
  v_i integer := jsonb_array_length(p_estado -> 'trazos');
  v_trazos jsonb := p_turno -> 'trazos';
begin
  if v_i >= 2 or (p_estado -> 'orden' ->> v_i) is distinct from p_autor::text then
    raise exception 'no_es_tu_turno' using errcode = 'P0001';
  end if;
  if jsonb_typeof(v_trazos) is distinct from 'array' or jsonb_array_length(v_trazos) not between 1 and 300 then
    raise exception 'turno_invalido' using errcode = 'P0001';
  end if;
  if exists (
    select 1 from jsonb_array_elements(v_trazos) s
    where case when jsonb_typeof(s) <> 'array' then true
      else jsonb_array_length(s) < 2 or jsonb_array_length(s) > 1200 or jsonb_array_length(s) % 2 = 1 end
  ) then
    raise exception 'turno_invalido' using errcode = 'P0001';
  end if;
  if exists (
    select 1 from jsonb_array_elements(v_trazos) s cross join lateral jsonb_array_elements(s) n
    where case when jsonb_typeof(n) <> 'number' then true else (n #>> '{}')::numeric not between 0 and 1000 end
  ) then
    raise exception 'turno_invalido' using errcode = 'P0001';
  end if;
  return jsonb_set(p_estado, '{trazos}', (p_estado -> 'trazos') || jsonb_build_array(v_trazos));
end;
$$;

create function privado.dibujo_medias_vista(p_estado jsonb, p_quien uuid, p_idioma text, p_miembros uuid[])
returns jsonb language plpgsql immutable set search_path = '' as $$
declare
  v_i integer := jsonb_array_length(p_estado -> 'trazos');
  v_de text := p_estado -> 'orden' ->> v_i;
begin
  return jsonb_build_object(
    'consigna', coalesce(p_estado -> 'consigna' ->> p_idioma, p_estado -> 'consigna' ->> 'es'),
    'primero', p_estado -> 'orden' -> 0,
    'trazos', p_estado -> 'trazos',
    'turno_de', v_de,
    'me_toca', coalesce(v_de = p_quien::text, false)
  );
end;
$$;

create function privado.dibujo_medias_resumir(p_estado jsonb)
returns jsonb language sql immutable set search_path = '' as $$
  select jsonb_build_object(
    'juego', 'dibujo_medias',
    'consigna', p_estado -> 'consigna',
    'primero', p_estado -> 'orden' -> 0,
    'trazos', p_estado -> 'trazos'
  );
$$;

-- ----------------------------------------------------------- despachadores

create function privado.juego_crear(p_juego text, p_espacio uuid, p_config jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
begin
  case p_juego
    when 'pregunta_dia' then return privado.pregunta_dia_crear(p_espacio);
    when 'verdad_reto' then return privado.verdad_reto_crear(p_espacio, coalesce(p_config, '{}'::jsonb));
    when 'quiz' then return privado.quiz_crear(p_espacio, coalesce(p_config, '{}'::jsonb));
    when 'dibujo_medias' then return privado.dibujo_medias_crear(p_espacio, coalesce(p_config, '{}'::jsonb));
    else raise exception 'juego_desconocido' using errcode = 'P0001';
  end case;
end;
$$;

create or replace function privado.juego_crear(p_juego text, p_espacio uuid)
returns jsonb language plpgsql security definer set search_path = '' as $$
begin
  return privado.juego_crear(p_juego, p_espacio, '{}'::jsonb);
end;
$$;

create or replace function privado.juego_aplicar(p_juego text, p_estado jsonb, p_turno jsonb, p_autor uuid)
returns jsonb language plpgsql set search_path = '' as $$
begin
  case p_juego
    when 'pregunta_dia' then return privado.pregunta_dia_aplicar(p_estado, p_turno, p_autor);
    when 'verdad_reto' then return privado.verdad_reto_aplicar(p_estado, p_turno, p_autor);
    when 'quiz' then return privado.quiz_aplicar(p_estado, p_turno, p_autor);
    when 'dibujo_medias' then return privado.dibujo_medias_aplicar(p_estado, p_turno, p_autor);
    else raise exception 'juego_desconocido' using errcode = 'P0001';
  end case;
end;
$$;

create or replace function privado.juego_terminada(p_juego text, p_estado jsonb, p_miembros uuid[])
returns boolean language plpgsql set search_path = '' as $$
begin
  case p_juego
    when 'pregunta_dia' then return privado.pregunta_dia_terminada(p_estado, p_miembros);
    when 'verdad_reto' then return (p_estado ->> 'indice')::integer >= 2;
    when 'quiz' then return privado.quiz_terminada(p_estado, p_miembros);
    when 'dibujo_medias' then return jsonb_array_length(p_estado -> 'trazos') >= 2;
    else raise exception 'juego_desconocido' using errcode = 'P0001';
  end case;
end;
$$;

create or replace function privado.juego_vista(p_juego text, p_estado jsonb, p_quien uuid, p_idioma text, p_miembros uuid[])
returns jsonb language plpgsql set search_path = '' as $$
begin
  case p_juego
    when 'pregunta_dia' then return privado.pregunta_dia_vista(p_estado, p_quien, p_idioma, p_miembros);
    when 'verdad_reto' then return privado.verdad_reto_vista(p_estado, p_quien, p_idioma, p_miembros);
    when 'quiz' then return privado.quiz_vista(p_estado, p_quien, p_idioma, p_miembros);
    when 'dibujo_medias' then return privado.dibujo_medias_vista(p_estado, p_quien, p_idioma, p_miembros);
    else raise exception 'juego_desconocido' using errcode = 'P0001';
  end case;
end;
$$;

create or replace function privado.juego_resumir(p_juego text, p_estado jsonb)
returns jsonb language plpgsql set search_path = '' as $$
begin
  case p_juego
    when 'pregunta_dia' then return privado.pregunta_dia_resumir(p_estado);
    when 'verdad_reto' then return privado.verdad_reto_resumir(p_estado);
    when 'quiz' then return privado.quiz_resumir(p_estado);
    when 'dibujo_medias' then return privado.dibujo_medias_resumir(p_estado);
    else raise exception 'juego_desconocido' using errcode = 'P0001';
  end case;
end;
$$;

-- Paso opcional al terminar una ronda (por ejemplo, sumar al marcador).
create function privado.juego_al_terminar(p_juego text, p_estado jsonb, p_espacio uuid)
returns jsonb language plpgsql security definer set search_path = '' as $$
begin
  case p_juego
    when 'quiz' then return privado.quiz_al_terminar(p_estado, p_espacio);
    else return p_estado;
  end case;
end;
$$;

-- ------------------------------------------------------------------ motor

-- Abre una cita a partir de una lista de rondas: [{"juego": "...", "config": {...}}]
create function public.abrir_cita(p_rondas jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_yo uuid := (select auth.uid());
  v_esp uuid;
  v_cita uuid;
  v_ronda uuid;
  v_item jsonb;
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
  if jsonb_typeof(p_rondas) is distinct from 'array' or jsonb_array_length(p_rondas) not between 1 and 4 then
    raise exception 'rondas_invalidas' using errcode = 'P0001';
  end if;

  begin
    insert into public.citas (espacio_id, abierta_por, estado)
    values (v_esp, v_yo, 'en_curso') returning id into v_cita;
  exception when unique_violation then
    raise exception 'cita_abierta' using errcode = 'P0001';
  end;

  for v_item in select * from jsonb_array_elements(p_rondas) loop
    v_orden := v_orden + 1;
    insert into public.rondas (cita_id, espacio_id, juego_id, orden)
    values (v_cita, v_esp, coalesce(v_item ->> 'juego', ''), v_orden) returning id into v_ronda;
    insert into public.rondas_estado (ronda_id, estado_json)
    values (v_ronda, privado.juego_crear(v_item ->> 'juego', v_esp, v_item -> 'config'));
  end loop;

  return privado.cita_json(v_cita, v_yo);
end;
$$;

create or replace function public.abrir_cita(p_juegos text[])
returns jsonb language plpgsql security definer set search_path = '' as $$
begin
  return public.abrir_cita((select jsonb_agg(jsonb_build_object('juego', j)) from unnest(p_juegos) j));
end;
$$;

create or replace function public.jugar_turno(p_ronda uuid, p_turno jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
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
  -- El límite deja espacio para un dibujo; el cliente simplifica los trazos antes de enviar.
  if p_turno is null or length(p_turno::text) > 150000 then
    raise exception 'turno_invalido' using errcode = 'P0001';
  end if;

  select * into v_ronda from public.rondas r where r.id = p_ronda and r.espacio_id = v_esp;
  if not found then
    raise exception 'ronda_invalida' using errcode = 'P0001';
  end if;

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
  if v_fin then
    v_estado := privado.juego_al_terminar(v_ronda.juego_id, v_estado, v_esp);
  end if;

  insert into public.turnos (ronda_id, espacio_id, autor_id, contenido_json)
  values (p_ronda, v_esp, v_yo, p_turno);
  update public.rondas_estado set estado_json = v_estado where ronda_id = p_ronda;
  update public.rondas set terminada = v_fin, actualizada_en = now() where id = p_ronda;

  if v_fin and not exists (select 1 from public.rondas r where r.cita_id = v_cita.id and not r.terminada) then
    perform privado.cerrar_cita_interno(v_cita.id);
  end if;

  return privado.cita_json(v_cita.id, v_yo);
end;
$$;

revoke execute on all functions in schema privado from public, anon;
revoke execute on function public.abrir_cita(jsonb) from public, anon;
grant execute on function public.abrir_cita(jsonb) to authenticated;

-- ------------------------------------------------------------ tiempo real
-- El cliente escucha cambios en estas tablas; las reglas de acceso siguen aplicando.

do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    alter publication supabase_realtime add table public.citas, public.rondas, public.recuerdos;
  end if;
end;
$$;

-- ------------------------------------------------------------------ mazos

insert into public.cartas (juego_id, clave, tipo, nivel, idioma, texto)
select v.juego, v.clave, v.tipo, v.nivel, i.idioma, case i.idioma when 'es' then v.es else v.en end
from (values
  ('verdad_reto', 'vr-v1-01', 'verdad', 1, '¿Cuál fue tu primera impresión de mí que resultó equivocada?', 'What first impression of me turned out to be wrong?'),
  ('verdad_reto', 'vr-v1-02', 'verdad', 1, '¿Qué es lo más cursi que has hecho por amor?', 'What is the cheesiest thing you have done for love?'),
  ('verdad_reto', 'vr-v1-03', 'verdad', 1, '¿Qué manía tuya crees que me cuesta más?', 'Which habit of yours do you think is hardest for me?'),
  ('verdad_reto', 'vr-v1-04', 'verdad', 1, '¿Qué mensaje mío guardas o relees?', 'Which message of mine do you keep or reread?'),
  ('verdad_reto', 'vr-v1-05', 'verdad', 1, '¿Qué te da vergüenza admitir que te gusta?', 'What are you embarrassed to admit you like?'),
  ('verdad_reto', 'vr-v1-06', 'verdad', 1, '¿Cuándo fue la última vez que lloraste y por qué?', 'When did you last cry, and why?'),
  ('verdad_reto', 'vr-r1-01', 'reto', 1, 'Envíame un audio cantando diez segundos de una canción que te recuerde a mí.', 'Send me a voice note singing ten seconds of a song that reminds you of me.'),
  ('verdad_reto', 'vr-r1-02', 'reto', 1, 'Mándame una foto de lo que estás viendo ahora mismo.', 'Send me a photo of what you are looking at right now.'),
  ('verdad_reto', 'vr-r1-03', 'reto', 1, 'Escríbeme un poema de cuatro versos, sin borrar nada.', 'Write me a four-line poem without deleting anything.'),
  ('verdad_reto', 'vr-r1-04', 'reto', 1, 'Imita por audio cómo hablo cuando tengo sueño.', 'Send a voice note imitating how I talk when I am sleepy.'),
  ('verdad_reto', 'vr-r1-05', 'reto', 1, 'Cuéntame tu día usando solo emojis y yo lo adivino.', 'Tell me about your day using only emojis and I will guess.'),
  ('verdad_reto', 'vr-r1-06', 'reto', 1, 'Dime tres cosas que te gustan de mí en menos de un minuto.', 'Tell me three things you like about me in under a minute.'),
  ('verdad_reto', 'vr-v2-01', 'verdad', 2, '¿Qué fue lo primero que te atrajo de mí?', 'What first attracted you to me?'),
  ('verdad_reto', 'vr-v2-02', 'verdad', 2, '¿Con qué ropa te gusta más cómo me veo?', 'Which outfit do you like best on me?'),
  ('verdad_reto', 'vr-v2-03', 'verdad', 2, '¿En qué momento te dieron más ganas de besarme?', 'When did you most want to kiss me?'),
  ('verdad_reto', 'vr-v2-04', 'verdad', 2, '¿Qué gesto mío te desarma?', 'Which gesture of mine disarms you?'),
  ('verdad_reto', 'vr-v2-05', 'verdad', 2, '¿Qué apodo te gustaría que te dijera solo yo?', 'Which nickname would you like only me to call you?'),
  ('verdad_reto', 'vr-v2-06', 'verdad', 2, '¿Qué es lo más coqueto que has pensado decirme y no dijiste?', 'What is the most flirtatious thing you thought of telling me and did not?'),
  ('verdad_reto', 'vr-r2-01', 'reto', 2, 'Envíame una selfie con tu mejor mirada coqueta.', 'Send me a selfie with your most flirtatious look.'),
  ('verdad_reto', 'vr-r2-02', 'reto', 2, 'Mándame un audio diciéndome algo bonito en voz baja.', 'Send me a voice note saying something sweet in a low voice.'),
  ('verdad_reto', 'vr-r2-03', 'reto', 2, 'Descríbeme en tres frases nuestra próxima cita ideal.', 'Describe our ideal next date in three sentences.'),
  ('verdad_reto', 'vr-r2-04', 'reto', 2, 'Escríbeme el piropo más exagerado que se te ocurra.', 'Write me the most over-the-top compliment you can think of.'),
  ('verdad_reto', 'vr-r2-05', 'reto', 2, 'Cámbiame el nombre en tu teléfono por uno coqueto y mándame la captura.', 'Change my contact name to something flirty and send me a screenshot.'),
  ('verdad_reto', 'vr-r2-06', 'reto', 2, 'Cuéntame qué harías si estuviera a tu lado ahora mismo.', 'Tell me what you would do if I were next to you right now.'),
  ('verdad_reto', 'vr-v3-01', 'verdad', 3, '¿Qué es lo que más te gusta de mi cuerpo?', 'What do you like most about my body?'),
  ('verdad_reto', 'vr-v3-02', 'verdad', 3, '¿Qué fantasía conmigo todavía no me has contado?', 'Which fantasy about me have you not told me yet?'),
  ('verdad_reto', 'vr-v3-03', 'verdad', 3, '¿Qué te enciende de mí sin que yo me dé cuenta?', 'What about me turns you on without my noticing?'),
  ('verdad_reto', 'vr-v3-04', 'verdad', 3, '¿Dónde te gustaría que te besara primero cuando nos veamos?', 'Where would you like me to kiss you first when we meet?'),
  ('verdad_reto', 'vr-v3-05', 'verdad', 3, '¿Qué es lo más atrevido que te gustaría que hiciéramos juntos?', 'What is the boldest thing you would like us to do together?'),
  ('verdad_reto', 'vr-r3-01', 'reto', 3, 'Describe con detalle cómo será nuestro beso al reencontrarnos.', 'Describe in detail what our kiss will be like when we meet again.'),
  ('verdad_reto', 'vr-r3-02', 'reto', 3, 'Mándame un audio susurrando lo que más extrañas de estar cerca de mí.', 'Send me a voice note whispering what you miss most about being close to me.'),
  ('verdad_reto', 'vr-r3-03', 'reto', 3, 'Escríbeme el mensaje más atrevido que te animes a mandar.', 'Write me the boldest message you dare to send.'),
  ('verdad_reto', 'vr-r3-04', 'reto', 3, 'Cuéntame qué te pondrías para una noche especial conmigo.', 'Tell me what you would wear for a special night with me.'),
  ('verdad_reto', 'vr-r3-05', 'reto', 3, 'Dime por audio qué harías conmigo esta noche.', 'Tell me in a voice note what you would do with me tonight.'),
  ('quiz', 'qz-01', null, 1, 'Playa|Montaña', 'Beach|Mountains'),
  ('quiz', 'qz-02', null, 1, 'Dulce|Salado', 'Sweet|Savoury'),
  ('quiz', 'qz-03', null, 1, 'Madrugar|Trasnochar', 'Early bird|Night owl'),
  ('quiz', 'qz-04', null, 1, 'Café|Té', 'Coffee|Tea'),
  ('quiz', 'qz-05', null, 1, 'Perros|Gatos', 'Dogs|Cats'),
  ('quiz', 'qz-06', null, 1, 'Película|Serie', 'Film|Series'),
  ('quiz', 'qz-07', null, 1, 'Llamada|Mensaje', 'Call|Text'),
  ('quiz', 'qz-08', null, 1, 'Cocinar|Pedir comida', 'Cook|Order in'),
  ('quiz', 'qz-09', null, 1, 'Verano|Invierno', 'Summer|Winter'),
  ('quiz', 'qz-10', null, 1, 'Ciudad|Campo', 'City|Countryside'),
  ('quiz', 'qz-11', null, 1, 'Planear|Improvisar', 'Plan ahead|Improvise'),
  ('quiz', 'qz-12', null, 1, 'Bailar|Cantar', 'Dancing|Singing'),
  ('quiz', 'qz-13', null, 1, 'Pizza|Hamburguesa', 'Pizza|Burger'),
  ('quiz', 'qz-14', null, 1, 'Libro|Pódcast', 'Book|Podcast'),
  ('quiz', 'qz-15', null, 1, 'Ducha de mañana|Ducha de noche', 'Morning shower|Evening shower'),
  ('quiz', 'qz-16', null, 1, 'Ahorrar|Darse un gusto', 'Save|Treat yourself'),
  ('quiz', 'qz-17', null, 1, 'Fiesta grande|Reunión pequeña', 'Big party|Small gathering'),
  ('quiz', 'qz-18', null, 1, 'Terror|Comedia', 'Horror|Comedy'),
  ('quiz', 'qz-19', null, 1, 'Avión|Viaje por tierra', 'Flying|Road trip'),
  ('quiz', 'qz-20', null, 1, 'Chocolate|Vainilla', 'Chocolate|Vanilla'),
  ('quiz', 'qz-21', null, 1, 'Decirlo de frente|Escribirlo', 'Say it in person|Write it down'),
  ('quiz', 'qz-22', null, 1, 'Sorpresa|Saberlo antes', 'Surprise|Know in advance'),
  ('quiz', 'qz-23', null, 1, 'Desayuno|Cena', 'Breakfast|Dinner'),
  ('quiz', 'qz-24', null, 1, 'Escribir primero|Esperar el mensaje', 'Text first|Wait for the text'),
  ('dibujo_medias', 'dm-01', null, 1, 'Un animal con un trabajo de oficina', 'An animal with an office job'),
  ('dibujo_medias', 'dm-02', null, 1, 'La casa donde vivirían en otro planeta', 'The house you two would live in on another planet'),
  ('dibujo_medias', 'dm-03', null, 1, 'Un monstruo que le teme a algo diminuto', 'A monster that is afraid of something tiny'),
  ('dibujo_medias', 'dm-04', null, 1, 'El vehículo perfecto para ir a verse', 'The perfect vehicle for visiting each other'),
  ('dibujo_medias', 'dm-05', null, 1, 'Una comida que cobró vida', 'A meal that came to life'),
  ('dibujo_medias', 'dm-06', null, 1, 'El mapa de un tesoro escondido en tu barrio', 'A treasure map hidden in your neighbourhood'),
  ('dibujo_medias', 'dm-07', null, 1, 'Un superhéroe con un poder inútil', 'A superhero with a useless power'),
  ('dibujo_medias', 'dm-08', null, 1, 'La mascota que adoptarían juntos', 'The pet you two would adopt together'),
  ('dibujo_medias', 'dm-09', null, 1, 'Un día de lluvia visto desde tu ventana', 'A rainy day seen from your window'),
  ('dibujo_medias', 'dm-10', null, 1, 'Un robot haciendo algo romántico', 'A robot doing something romantic'),
  ('dibujo_medias', 'dm-11', null, 1, 'El invento que acortaría la distancia', 'The invention that would shorten the distance'),
  ('dibujo_medias', 'dm-12', null, 1, 'Una planta con mucha personalidad', 'A plant with a big personality'),
  ('dibujo_medias', 'dm-13', null, 1, 'Un picnic en un lugar imposible', 'A picnic in an impossible place'),
  ('dibujo_medias', 'dm-14', null, 1, 'El afiche de una película sobre ustedes', 'The poster for a film about the two of you'),
  ('dibujo_medias', 'dm-15', null, 1, 'Un pez que quiere volar', 'A fish that wants to fly'),
  ('dibujo_medias', 'dm-16', null, 1, 'El regalo más raro del mundo', 'The strangest gift in the world')
) as v(juego, clave, tipo, nivel, es, en)
cross join (values ('es'), ('en')) as i(idioma);
