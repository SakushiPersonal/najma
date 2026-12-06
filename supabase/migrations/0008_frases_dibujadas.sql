-- Najma · migración 0008: frases dibujadas y hora de cada actividad
--
-- Juego nuevo, adaptación para dos del "teléfono dibujado": en cada ronda cada
-- persona escribe una frase, dibuja la frase de la otra, y los dos dibujos se
-- revelan juntos. Al final queda un álbum con frase y dibujo lado a lado.
--
-- Un trazo es {"c": color, "w": grosor, "p": [x, y, x, y, ...]}: c es un índice
-- de la paleta del cliente (0 a 9), w un grosor (1 a 4) y p coordenadas entre 0 y 1000.

-- Cada actividad guarda cuándo se completó, para poder ordenar y agrupar el
-- contenido de una estrella más adelante.
create or replace function privado.sumar_al_dia(p_espacio uuid, p_items jsonb, p_fecha date)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
  v_id uuid;
  v_items jsonb;
begin
  select jsonb_agg(e.elem || jsonb_build_object('hecho_en', now()) order by e.ord) into v_items
  from jsonb_array_elements(p_items) with ordinality as e(elem, ord);

  insert into public.recuerdos as r (espacio_id, fecha, resumen_json, estrella_json)
  values (p_espacio, p_fecha, v_items, jsonb_build_object('v', 1, 'tam', least(jsonb_array_length(v_items), 4)))
  on conflict (espacio_id, fecha) where cita_id is null do update
    set resumen_json = r.resumen_json || excluded.resumen_json,
        estrella_json = jsonb_build_object('v', 1, 'tam', least(jsonb_array_length(r.resumen_json || excluded.resumen_json), 4))
  returning r.id into v_id;
  return v_id;
end;
$$;

create function privado.trazos_color_validos(p_trazos jsonb)
returns boolean language plpgsql immutable set search_path = '' as $$
begin
  if jsonb_typeof(p_trazos) is distinct from 'array' or jsonb_array_length(p_trazos) not between 1 and 300 then
    return false;
  end if;
  if exists (
    select 1 from jsonb_array_elements(p_trazos) s
    where case
      when jsonb_typeof(s) <> 'object' then true
      when jsonb_typeof(s -> 'c') is distinct from 'number' or jsonb_typeof(s -> 'w') is distinct from 'number' then true
      when (s ->> 'c')::numeric not between 0 and 9 or (s ->> 'w')::numeric not between 1 and 4 then true
      when jsonb_typeof(s -> 'p') is distinct from 'array' then true
      else jsonb_array_length(s -> 'p') < 2 or jsonb_array_length(s -> 'p') > 1200 or jsonb_array_length(s -> 'p') % 2 = 1
    end
  ) then
    return false;
  end if;
  return not exists (
    select 1 from jsonb_array_elements(p_trazos) s cross join lateral jsonb_array_elements(s -> 'p') n
    where case when jsonb_typeof(n) <> 'number' then true else (n #>> '{}')::numeric not between 0 and 1000 end
  );
end;
$$;

create function privado.dibujo_frases_crear(p_espacio uuid, p_config jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_rondas integer := coalesce(nullif(p_config ->> 'rondas', '')::integer, 1);
  v_ideas jsonb;
begin
  if v_rondas not between 1 and 3 then
    raise exception 'rondas_invalidas' using errcode = 'P0001';
  end if;
  -- Ideas de frase para quien no sepa qué escribir.
  select jsonb_agg(privado.carta_textos(k)) into v_ideas
  from unnest(privado.elegir_claves('dibujo_medias', 4, null, null, null)) k;
  return jsonb_build_object(
    'rondas', v_rondas, 'indice', 0, 'ideas', coalesce(v_ideas, '[]'::jsonb),
    'albumes', jsonb_build_array(jsonb_build_object('frases', '{}'::jsonb, 'dibujos', '{}'::jsonb))
  );
end;
$$;

create function privado.dibujo_frases_aplicar(p_estado jsonb, p_turno jsonb, p_autor uuid)
returns jsonb language plpgsql immutable set search_path = '' as $$
declare
  v_i integer := (p_estado ->> 'indice')::integer;
  v_rondas integer := (p_estado ->> 'rondas')::integer;
  v_album jsonb := p_estado -> 'albumes' -> v_i;
  v_yo text := p_autor::text;
  v_accion text := p_turno ->> 'accion';
  v_texto text;
  v_estado jsonb;
begin
  if v_i >= v_rondas or v_album is null then
    raise exception 'no_es_tu_turno' using errcode = 'P0001';
  end if;

  if v_accion = 'frase' then
    v_texto := trim(coalesce(p_turno ->> 'texto', ''));
    if v_album -> 'frases' ? v_yo then
      raise exception 'ya_respondio' using errcode = 'P0001';
    end if;
    if char_length(v_texto) < 1 or char_length(v_texto) > 80 then
      raise exception 'turno_invalido' using errcode = 'P0001';
    end if;
    return jsonb_set(p_estado, array['albumes', v_i::text, 'frases', v_yo], to_jsonb(v_texto));

  elsif v_accion = 'dibujo' then
    -- Solo se dibuja cuando ya están las dos frases.
    if (select count(*) from jsonb_object_keys(v_album -> 'frases')) < 2 then
      raise exception 'turno_invalido' using errcode = 'P0001';
    end if;
    if v_album -> 'dibujos' ? v_yo then
      raise exception 'ya_respondio' using errcode = 'P0001';
    end if;
    if not privado.trazos_color_validos(p_turno -> 'trazos') then
      raise exception 'turno_invalido' using errcode = 'P0001';
    end if;
    v_estado := jsonb_set(p_estado, array['albumes', v_i::text, 'dibujos', v_yo], p_turno -> 'trazos');
    -- Con los dos dibujos la ronda se cierra y, si quedan, empieza la siguiente.
    if (select count(*) from jsonb_object_keys(v_estado -> 'albumes' -> v_i -> 'dibujos')) >= 2 then
      v_estado := jsonb_set(v_estado, '{indice}', to_jsonb(v_i + 1));
      if v_i + 1 < v_rondas then
        v_estado := jsonb_set(v_estado, '{albumes}',
          (v_estado -> 'albumes') || jsonb_build_array(jsonb_build_object('frases', '{}'::jsonb, 'dibujos', '{}'::jsonb)));
      end if;
    end if;
    return v_estado;
  end if;

  raise exception 'turno_invalido' using errcode = 'P0001';
end;
$$;

create function privado.dibujo_frases_vista(p_estado jsonb, p_quien uuid, p_idioma text, p_miembros uuid[])
returns jsonb language plpgsql immutable set search_path = '' as $$
declare
  v_i integer := (p_estado ->> 'indice')::integer;
  v_rondas integer := (p_estado ->> 'rondas')::integer;
  v_yo text := p_quien::text;
  v_otro text;
  v_album jsonb;
  v_fase text;
begin
  select m::text into v_otro from unnest(p_miembros) m where m <> p_quien limit 1;
  if v_i < v_rondas then
    v_album := p_estado -> 'albumes' -> v_i;
    v_fase := case when (select count(*) from jsonb_object_keys(v_album -> 'frases')) < 2 then 'frases' else 'dibujos' end;
  end if;

  return jsonb_build_object(
    'rondas', v_rondas,
    'ronda', least(v_i + 1, v_rondas),
    'fase', v_fase,
    'mi_frase', v_album -> 'frases' ->> v_yo,
    'pareja_escribio', coalesce(v_album -> 'frases' ? v_otro, false),
    -- La frase de la pareja se muestra cuando ya están las dos.
    'frase_a_dibujar', case when v_fase = 'dibujos' then v_album -> 'frases' ->> v_otro end,
    'dibuje', coalesce(v_album -> 'dibujos' ? v_yo, false),
    'pareja_dibujo', coalesce(v_album -> 'dibujos' ? v_otro, false),
    'ideas', coalesce((
      select jsonb_agg(coalesce(x.idea ->> p_idioma, x.idea ->> 'es') order by x.ord)
      from jsonb_array_elements(p_estado -> 'ideas') with ordinality as x(idea, ord)
    ), '[]'::jsonb),
    -- Rondas ya completas: los dibujos se revelan juntos.
    'album', coalesce((
      select jsonb_agg(jsonb_build_object(
        'mi_frase', x.a -> 'frases' ->> v_yo,
        'su_frase', x.a -> 'frases' ->> v_otro,
        'mi_dibujo', x.a -> 'dibujos' -> v_yo,
        'su_dibujo', x.a -> 'dibujos' -> v_otro
      ) order by x.ord)
      from jsonb_array_elements(p_estado -> 'albumes') with ordinality as x(a, ord)
      where x.ord <= v_i
    ), '[]'::jsonb),
    'me_toca', case
      when v_fase = 'frases' then not (v_album -> 'frases' ? v_yo)
      when v_fase = 'dibujos' then not (v_album -> 'dibujos' ? v_yo)
      else false
    end
  );
end;
$$;

create function privado.dibujo_frases_resumir(p_estado jsonb)
returns jsonb language sql immutable set search_path = '' as $$
  select jsonb_build_object(
    'juego', 'dibujo_frases',
    'albumes', coalesce((
      select jsonb_agg(x.a order by x.ord)
      from jsonb_array_elements(p_estado -> 'albumes') with ordinality as x(a, ord)
      where x.ord <= (p_estado ->> 'indice')::integer
    ), '[]'::jsonb)
  );
$$;

-- ----------------------------------------------------------- despachadores

create or replace function privado.juego_familia(p_juego text)
returns text language sql immutable set search_path = '' as $$
  select case p_juego
    when 'pregunta_dia' then 'preguntas'
    when 'verdad_reto' then 'preguntas'
    when 'dibujo_medias' then 'creativo'
    when 'dibujo_frases' then 'creativo'
    when 'quiz' then 'competencia'
  end;
$$;

create or replace function privado.juego_crear(p_juego text, p_espacio uuid, p_config jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
begin
  case p_juego
    when 'pregunta_dia' then return privado.pregunta_dia_crear(p_espacio);
    when 'verdad_reto' then return privado.verdad_reto_crear(p_espacio, coalesce(p_config, '{}'::jsonb));
    when 'quiz' then return privado.quiz_crear(p_espacio, coalesce(p_config, '{}'::jsonb));
    when 'dibujo_medias' then return privado.dibujo_medias_crear(p_espacio, coalesce(p_config, '{}'::jsonb));
    when 'dibujo_frases' then return privado.dibujo_frases_crear(p_espacio, coalesce(p_config, '{}'::jsonb));
    else raise exception 'juego_desconocido' using errcode = 'P0001';
  end case;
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
    when 'dibujo_frases' then return privado.dibujo_frases_aplicar(p_estado, p_turno, p_autor);
    else raise exception 'juego_desconocido' using errcode = 'P0001';
  end case;
end;
$$;

create or replace function privado.juego_terminada(p_juego text, p_estado jsonb, p_miembros uuid[])
returns boolean language plpgsql set search_path = '' as $$
begin
  case p_juego
    when 'pregunta_dia' then return privado.pregunta_dia_terminada(p_estado, p_miembros);
    when 'verdad_reto' then
      return (p_estado ->> 'indice')::integer >= 2 * coalesce((p_estado ->> 'rondas')::integer, 1);
    when 'quiz' then return privado.quiz_terminada(p_estado, p_miembros);
    when 'dibujo_medias' then return jsonb_array_length(p_estado -> 'trazos') >= 2;
    when 'dibujo_frases' then return (p_estado ->> 'indice')::integer >= (p_estado ->> 'rondas')::integer;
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
    when 'dibujo_frases' then return privado.dibujo_frases_vista(p_estado, p_quien, p_idioma, p_miembros);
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
    when 'dibujo_frases' then return privado.dibujo_frases_resumir(p_estado);
    else raise exception 'juego_desconocido' using errcode = 'P0001';
  end case;
end;
$$;

revoke execute on all functions in schema privado from public, anon;
