-- Najma · migración 0010: juego de afinidad, momentos destacados y ajustes
--
-- Afinidad: seis preguntas de formatos distintos que cada uno responde por
-- separado. Al final se revelan juntas con un porcentaje de coincidencia.
--   deseo   "¿Te gustaría...?" (0 no, 1 sí). Solo se muestra si ambos dijeron
--           que sí; lo que marcó uno solo nunca se revela.
--   opcion  selección entre tres alternativas (índice de la alternativa)
--   escala  del 1 al 5
--   texto   respuesta libre
-- En `cartas.texto` las partes van separadas por "|": pregunta y alternativas,
-- o pregunta y las etiquetas de los extremos de la escala.

-- -------------------------------------------------- momentos destacados

alter table public.recuerdos add column destacados integer[] not null default '{}';

-- Marca o desmarca una actividad del día como momento destacado.
create function public.destacar_actividad(p_recuerdo uuid, p_indice integer, p_activo boolean)
returns integer[] language plpgsql security definer set search_path = '' as $$
declare
  v_esp uuid := privado.mi_espacio();
  v_total integer;
  v_resultado integer[];
begin
  select jsonb_array_length(r.resumen_json) into v_total
  from public.recuerdos r
  where r.id = p_recuerdo and r.espacio_id = v_esp and r.cita_id is null
  for update;
  if not found then
    raise exception 'recuerdo_invalido' using errcode = 'P0001';
  end if;
  if p_indice is null or p_indice < 0 or p_indice >= v_total then
    raise exception 'indice_invalido' using errcode = 'P0001';
  end if;

  update public.recuerdos r
  set destacados = case
    when coalesce(p_activo, false) then (select array_agg(distinct x order by x) from unnest(r.destacados || p_indice) x)
    else array_remove(r.destacados, p_indice)
  end
  where r.id = p_recuerdo
  returning r.destacados into v_resultado;
  return v_resultado;
end;
$$;

-- ----------------------------------------------------------------- ajustes

-- Hora en que cambia el día para la pareja (0 a 23, en la zona horaria del espacio).
create function public.configurar_espacio(p_cambio_dia_hora integer)
returns integer language plpgsql security definer set search_path = '' as $$
declare
  v_esp uuid := privado.mi_espacio();
begin
  if v_esp is null then
    raise exception 'sin_espacio' using errcode = 'P0001';
  end if;
  if p_cambio_dia_hora is null or p_cambio_dia_hora not between 0 and 23 then
    raise exception 'hora_invalida' using errcode = 'P0001';
  end if;
  update public.espacios set cambio_dia_hora = p_cambio_dia_hora where id = v_esp;
  return p_cambio_dia_hora;
end;
$$;

revoke execute on function public.destacar_actividad(uuid, integer, boolean) from public, anon;
revoke execute on function public.configurar_espacio(integer) from public, anon;
grant execute on function public.destacar_actividad(uuid, integer, boolean) to authenticated;
grant execute on function public.configurar_espacio(integer) to authenticated;

-- --------------------------------------------------------- juego: afinidad

create function privado.afinidad_coincide(p_tipo text, p_a jsonb, p_b jsonb)
returns boolean language sql immutable set search_path = '' as $$
  select case p_tipo
    when 'deseo' then p_a = '1'::jsonb and p_b = '1'::jsonb
    when 'opcion' then p_a = p_b
    when 'escala' then abs((p_a #>> '{}')::numeric - (p_b #>> '{}')::numeric) <= 1
  end;
$$;

create function privado.afinidad_crear(p_espacio uuid, p_config jsonb)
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
  where r.espacio_id = p_espacio and r.juego_id = 'afinidad';

  v_claves := privado.elegir_claves('afinidad', 2, 'deseo', null, v_usadas)
    || privado.elegir_claves('afinidad', 2, 'opcion', null, v_usadas)
    || privado.elegir_claves('afinidad', 1, 'escala', null, v_usadas)
    || privado.elegir_claves('afinidad', 1, 'texto', null, v_usadas);
  if coalesce(cardinality(v_claves), 0) < 6 then
    raise exception 'sin_cartas' using errcode = 'P0001';
  end if;

  select jsonb_agg(jsonb_build_object(
    'clave', u.k,
    'tipo', (select c.tipo from public.cartas c where c.clave = u.k and c.espacio_id is null limit 1),
    'textos', privado.carta_textos(u.k)
  ) order by u.ord) into v_preguntas
  from unnest(v_claves) with ordinality as u(k, ord);

  return jsonb_build_object('preguntas', v_preguntas, 'respuestas', '{}'::jsonb);
end;
$$;

create function privado.afinidad_aplicar(p_estado jsonb, p_turno jsonb, p_autor uuid)
returns jsonb language plpgsql immutable set search_path = '' as $$
declare
  v_resp jsonb := p_turno -> 'respuestas';
  v_total integer := jsonb_array_length(p_estado -> 'preguntas');
  v_tipo text;
  v_valor jsonb;
  v_opciones integer;
  v_ok boolean;
begin
  if p_estado -> 'respuestas' ? p_autor::text then
    raise exception 'ya_respondio' using errcode = 'P0001';
  end if;
  if jsonb_typeof(v_resp) is distinct from 'array' or jsonb_array_length(v_resp) <> v_total then
    raise exception 'turno_invalido' using errcode = 'P0001';
  end if;

  for i in 0 .. v_total - 1 loop
    v_tipo := p_estado -> 'preguntas' -> i ->> 'tipo';
    v_valor := v_resp -> i;
    if v_tipo = 'texto' then
      v_ok := jsonb_typeof(v_valor) = 'string' and char_length(trim(v_valor #>> '{}')) between 1 and 300;
    elsif jsonb_typeof(v_valor) is distinct from 'number' or (v_valor #>> '{}') !~ '^[0-9]+$' then
      v_ok := false;
    elsif v_tipo = 'deseo' then
      v_ok := (v_valor #>> '{}')::integer in (0, 1);
    elsif v_tipo = 'escala' then
      v_ok := (v_valor #>> '{}')::integer between 1 and 5;
    else
      v_opciones := cardinality(string_to_array(p_estado -> 'preguntas' -> i -> 'textos' ->> 'es', '|')) - 1;
      v_ok := (v_valor #>> '{}')::integer between 0 and v_opciones - 1;
    end if;
    if not coalesce(v_ok, false) then
      raise exception 'turno_invalido' using errcode = 'P0001';
    end if;
  end loop;

  return jsonb_set(p_estado, array['respuestas', p_autor::text], v_resp);
end;
$$;

create function privado.afinidad_terminada(p_estado jsonb, p_miembros uuid[])
returns boolean language sql immutable set search_path = '' as $$
  select cardinality(p_miembros) >= 2
    and (select count(*) from unnest(p_miembros) m where p_estado -> 'respuestas' ? m::text) = cardinality(p_miembros);
$$;

-- Porcentaje de coincidencia sobre las preguntas comparables (todas menos las de texto).
create function privado.afinidad_porcentaje(p_estado jsonb, p_a text, p_b text)
returns integer language sql immutable set search_path = '' as $$
  select coalesce(round(100.0 * count(*) filter (
      where privado.afinidad_coincide(x.q ->> 'tipo',
        p_estado -> 'respuestas' -> p_a -> (x.ord - 1)::integer,
        p_estado -> 'respuestas' -> p_b -> (x.ord - 1)::integer)
    ) / nullif(count(*), 0))::integer, 0)
  from jsonb_array_elements(p_estado -> 'preguntas') with ordinality as x(q, ord)
  where x.q ->> 'tipo' <> 'texto';
$$;

create function privado.afinidad_vista(p_estado jsonb, p_quien uuid, p_idioma text, p_miembros uuid[])
returns jsonb language plpgsql immutable set search_path = '' as $$
declare
  v_yo text := p_quien::text;
  v_otro text;
  v_listo boolean := privado.afinidad_terminada(p_estado, p_miembros);
begin
  select m::text into v_otro from unnest(p_miembros) m where m <> p_quien limit 1;
  return jsonb_build_object(
    'preguntas', (
      select jsonb_agg(jsonb_build_object(
        'tipo', x.q ->> 'tipo',
        'pregunta', x.partes[1],
        'opciones', case when x.q ->> 'tipo' in ('opcion', 'escala') then to_jsonb(x.partes[2:]) end
      ) order by x.ord)
      from (
        select q, ord, string_to_array(coalesce(q -> 'textos' ->> p_idioma, q -> 'textos' ->> 'es'), '|') as partes
        from jsonb_array_elements(p_estado -> 'preguntas') with ordinality as y(q, ord)
      ) x
    ),
    'respondi', p_estado -> 'respuestas' ? v_yo,
    'pareja_respondio', coalesce(p_estado -> 'respuestas' ? v_otro, false),
    'me_toca', not (p_estado -> 'respuestas' ? v_yo),
    'afinidad', case when v_listo then privado.afinidad_porcentaje(p_estado, v_yo, v_otro) end,
    'resultado', case when v_listo then (
      select jsonb_agg(jsonb_build_object(
        'mia', z.mia,
        -- En las preguntas de deseo, la respuesta de la pareja solo sale si ambos dijeron que sí.
        'suya', case when z.tipo = 'deseo' and not coalesce(z.coincide, false) then null else z.suya end,
        'coincide', z.coincide
      ) order by z.ord)
      from (
        select y.ord, y.q ->> 'tipo' as tipo,
          p_estado -> 'respuestas' -> v_yo -> (y.ord - 1)::integer as mia,
          p_estado -> 'respuestas' -> v_otro -> (y.ord - 1)::integer as suya,
          privado.afinidad_coincide(y.q ->> 'tipo',
            p_estado -> 'respuestas' -> v_yo -> (y.ord - 1)::integer,
            p_estado -> 'respuestas' -> v_otro -> (y.ord - 1)::integer) as coincide
        from jsonb_array_elements(p_estado -> 'preguntas') with ordinality as y(q, ord)
      ) z
    ) end
  );
end;
$$;

-- El resumen queda legible para ambos, así que tampoco guarda los deseos sin coincidencia.
create function privado.afinidad_resumir(p_estado jsonb)
returns jsonb language plpgsql immutable set search_path = '' as $$
declare
  v_ids text[];
  a text;
  b text;
begin
  select array_agg(k order by k) into v_ids from jsonb_object_keys(p_estado -> 'respuestas') k;
  a := v_ids[1];
  b := v_ids[2];
  return jsonb_build_object(
    'juego', 'afinidad',
    'afinidad', privado.afinidad_porcentaje(p_estado, a, b),
    'preguntas', (
      select jsonb_agg(jsonb_build_object(
        'tipo', z.tipo,
        'textos', z.textos,
        'coincide', z.coincide,
        'respuestas', case when z.tipo = 'deseo' and not coalesce(z.coincide, false) then null
          else jsonb_build_object(a, z.ra, b, z.rb) end
      ) order by z.ord)
      from (
        select y.ord, y.q ->> 'tipo' as tipo, y.q -> 'textos' as textos,
          p_estado -> 'respuestas' -> a -> (y.ord - 1)::integer as ra,
          p_estado -> 'respuestas' -> b -> (y.ord - 1)::integer as rb,
          privado.afinidad_coincide(y.q ->> 'tipo',
            p_estado -> 'respuestas' -> a -> (y.ord - 1)::integer,
            p_estado -> 'respuestas' -> b -> (y.ord - 1)::integer) as coincide
        from jsonb_array_elements(p_estado -> 'preguntas') with ordinality as y(q, ord)
      ) z
    )
  );
end;
$$;

-- ----------------------------------------------------------- despachadores

create or replace function privado.juego_familia(p_juego text)
returns text language sql immutable set search_path = '' as $$
  select case p_juego
    when 'pregunta_dia' then 'preguntas'
    when 'verdad_reto' then 'preguntas'
    when 'afinidad' then 'preguntas'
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
    when 'afinidad' then return privado.afinidad_crear(p_espacio, coalesce(p_config, '{}'::jsonb));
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
    when 'afinidad' then return privado.afinidad_aplicar(p_estado, p_turno, p_autor);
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
    when 'afinidad' then return privado.afinidad_terminada(p_estado, p_miembros);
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
    when 'afinidad' then return privado.afinidad_vista(p_estado, p_quien, p_idioma, p_miembros);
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
    when 'afinidad' then return privado.afinidad_resumir(p_estado);
    else raise exception 'juego_desconocido' using errcode = 'P0001';
  end case;
end;
$$;

revoke execute on all functions in schema privado from public, anon;

-- ------------------------------------------------------------------- mazo

insert into public.cartas (juego_id, clave, tipo, nivel, idioma, texto)
select 'afinidad', v.clave, v.tipo, 1, i.idioma, case i.idioma when 'es' then v.es else v.en end
from (values
  ('af-d-01', 'deseo', '¿Te gustaría que tomáramos una clase de baile juntos?', 'Would you like us to take a dance class together?'),
  ('af-d-02', 'deseo', '¿Te gustaría que hiciéramos un viaje sin planear nada?', 'Would you like us to take a trip without planning anything?'),
  ('af-d-03', 'deseo', '¿Te gustaría que nos escribiéramos cartas en papel?', 'Would you like us to write each other paper letters?'),
  ('af-d-04', 'deseo', '¿Te gustaría que cocináramos el mismo plato por videollamada?', 'Would you like us to cook the same dish over a video call?'),
  ('af-d-05', 'deseo', '¿Te gustaría que tuviéramos una noche sin teléfonos cuando nos veamos?', 'Would you like us to have a phone-free night when we meet?'),
  ('af-d-06', 'deseo', '¿Te gustaría que aprendiéramos un idioma juntos?', 'Would you like us to learn a language together?'),
  ('af-d-07', 'deseo', '¿Te gustaría que viéramos el amanecer juntos alguna vez?', 'Would you like us to watch the sunrise together one day?'),
  ('af-d-08', 'deseo', '¿Te gustaría que tuviéramos una mascota en el futuro?', 'Would you like us to have a pet in the future?'),
  ('af-d-09', 'deseo', '¿Te gustaría que hiciéramos ejercicio al mismo tiempo, cada uno en su casa?', 'Would you like us to work out at the same time, each at home?'),
  ('af-d-10', 'deseo', '¿Te gustaría que leyéramos el mismo libro?', 'Would you like us to read the same book?'),
  ('af-d-11', 'deseo', '¿Te gustaría que nos hiciéramos una lista de canciones?', 'Would you like us to make each other a playlist?'),
  ('af-d-12', 'deseo', '¿Te gustaría que conociera a tus amigos por videollamada?', 'Would you like me to meet your friends over a video call?'),
  ('af-o-01', 'opcion', 'Tu plan ideal para un sábado|Salir a recorrer|Quedarse en casa|Juntarse con amigos', 'Your ideal Saturday plan|Go out exploring|Stay in|Meet friends'),
  ('af-o-02', 'opcion', 'Cuando estás mal, prefieres|Que te escuchen|Que te distraigan|Estar a solas un rato', 'When you feel down, you prefer|To be listened to|To be distracted|Some time alone'),
  ('af-o-03', 'opcion', 'La mejor forma de demostrar cariño|Palabras|Tiempo juntos|Detalles y regalos', 'The best way to show affection|Words|Time together|Small gifts'),
  ('af-o-04', 'opcion', 'Para unas vacaciones eliges|Playa|Ciudad|Naturaleza', 'For a holiday you choose|Beach|City|Nature'),
  ('af-o-05', 'opcion', 'Una discusión se resuelve mejor|Hablando al momento|Dejando pasar un rato|Por escrito', 'An argument is best solved|Talking right away|After some time|In writing'),
  ('af-o-06', 'opcion', 'Tu momento favorito del día|La mañana|La tarde|La noche', 'Your favourite time of day|Morning|Afternoon|Night'),
  ('af-o-07', 'opcion', 'En una cita prefieres|Algo tranquilo|Algo con aventura|Algo improvisado', 'On a date you prefer|Something calm|Something adventurous|Something improvised'),
  ('af-o-08', 'opcion', 'Lo que más valoras en una pareja|Humor|Lealtad|Ambición', 'What you value most in a partner|Humour|Loyalty|Ambition'),
  ('af-o-09', 'opcion', 'Un regalo perfecto es|Algo útil|Algo hecho a mano|Una experiencia', 'A perfect gift is|Something useful|Something handmade|An experience'),
  ('af-o-10', 'opcion', 'Para celebrar algo importante|Una cena especial|Una fiesta|Un viaje corto', 'To celebrate something big|A special dinner|A party|A short trip'),
  ('af-e-01', 'escala', '¿Cuánto te gusta que te sorprendan?|Nada|Muchísimo', 'How much do you like being surprised?|Not at all|A lot'),
  ('af-e-02', 'escala', '¿Qué tan importante es hablar todos los días?|Poco|Mucho', 'How important is talking every day?|A little|A lot'),
  ('af-e-03', 'escala', '¿Cuánto disfrutas los planes con mucha gente?|Nada|Muchísimo', 'How much do you enjoy plans with lots of people?|Not at all|A lot'),
  ('af-e-04', 'escala', '¿Qué tan ordenado u ordenada eres?|Nada|Muchísimo', 'How tidy are you?|Not at all|Very'),
  ('af-e-05', 'escala', '¿Cuánto te cuesta pedir ayuda?|Nada|Muchísimo', 'How hard is it for you to ask for help?|Not at all|Very'),
  ('af-e-06', 'escala', '¿Qué tan aventurero o aventurera te sientes este mes?|Nada|Muchísimo', 'How adventurous do you feel this month?|Not at all|Very'),
  ('af-t-01', 'texto', 'Describe en una frase cómo te sientes hoy.', 'Describe in one sentence how you feel today.'),
  ('af-t-02', 'texto', '¿Qué es lo mejor que te pasó esta semana?', 'What is the best thing that happened to you this week?'),
  ('af-t-03', 'texto', '¿Qué te gustaría que hiciéramos el próximo mes?', 'What would you like us to do next month?'),
  ('af-t-04', 'texto', '¿Qué pequeña cosa te alegró el día?', 'What small thing made your day?'),
  ('af-t-05', 'texto', '¿Qué estás esperando con ganas?', 'What are you looking forward to?'),
  ('af-t-06', 'texto', 'Dime algo que no te he preguntado y quieres contarme.', 'Tell me something I have not asked and you want to share.')
) as v(clave, tipo, es, en)
cross join (values ('es'), ('en')) as i(idioma);
