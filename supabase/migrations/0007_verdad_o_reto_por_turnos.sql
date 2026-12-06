-- Najma · migración 0007: verdad o reto como partida completa
--
-- La pareja elige nivel y cuántos turnos juega cada uno. En cada turno una
-- persona elige verdad o reto, responde, y la otra califica la respuesta en
-- tres niveles (bueno, medio, malo). Al final queda el desglose completo.

create or replace function privado.verdad_reto_crear(p_espacio uuid, p_config jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_nivel integer := coalesce(nullif(p_config ->> 'nivel', '')::integer, 1);
  v_rondas integer := coalesce(nullif(p_config ->> 'rondas', '')::integer, 3);
  v_orden jsonb;
begin
  if v_nivel not between 1 and 3 then
    raise exception 'nivel_invalido' using errcode = 'P0001';
  end if;
  if v_rondas not between 1 and 5 then
    raise exception 'rondas_invalidas' using errcode = 'P0001';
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
  return jsonb_build_object('espacio', p_espacio, 'nivel', v_nivel, 'rondas', v_rondas,
    'orden', v_orden, 'indice', 0, 'turnos', '[]'::jsonb);
end;
$$;

create or replace function privado.verdad_reto_aplicar(p_estado jsonb, p_turno jsonb, p_autor uuid)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_i integer := (p_estado ->> 'indice')::integer;
  v_total integer := 2 * coalesce((p_estado ->> 'rondas')::integer, 1);
  v_n integer := jsonb_array_length(p_estado -> 'turnos');
  v_accion text := p_turno ->> 'accion';
  v_de text := p_estado -> 'orden' ->> (v_i % 2);
  v_soy_autor boolean := v_de = p_autor::text;
  v_tipo text;
  v_clave text;
  v_usadas text[];
  v_texto text;
  v_nota text;
begin
  if v_i >= v_total or not (p_estado -> 'orden' ? p_autor::text) then
    raise exception 'no_es_tu_turno' using errcode = 'P0001';
  end if;

  if v_accion = 'elegir' then
    v_tipo := p_turno ->> 'tipo';
    if not v_soy_autor then
      raise exception 'no_es_tu_turno' using errcode = 'P0001';
    end if;
    if v_n <> v_i or v_tipo is null or v_tipo not in ('verdad', 'reto') then
      raise exception 'turno_invalido' using errcode = 'P0001';
    end if;
    -- Cartas ya vistas por la pareja, incluidas las de esta misma partida.
    select array_agg(u.k) into v_usadas from (
      select t ->> 'clave' as k
      from public.rondas r
      join public.rondas_estado e on e.ronda_id = r.id
      cross join lateral jsonb_array_elements(e.estado_json -> 'turnos') t
      where r.espacio_id = (p_estado ->> 'espacio')::uuid and r.juego_id = 'verdad_reto'
      union all
      select t ->> 'clave' from jsonb_array_elements(p_estado -> 'turnos') t
    ) u;
    v_clave := (privado.elegir_claves('verdad_reto', 1, v_tipo, (p_estado ->> 'nivel')::integer, v_usadas))[1];
    if v_clave is null then
      raise exception 'sin_cartas' using errcode = 'P0001';
    end if;
    return jsonb_set(p_estado, '{turnos}', (p_estado -> 'turnos') || jsonb_build_array(jsonb_build_object(
      'quien', p_autor, 'tipo', v_tipo, 'clave', v_clave,
      'carta', privado.carta_textos(v_clave), 'respuesta', null::text, 'nota', null::text
    )));

  elsif v_accion = 'responder' then
    v_texto := trim(coalesce(p_turno ->> 'texto', ''));
    if not v_soy_autor then
      raise exception 'no_es_tu_turno' using errcode = 'P0001';
    end if;
    if v_n <> v_i + 1 or (p_estado -> 'turnos' -> v_i ->> 'respuesta') is not null
      or char_length(v_texto) < 1 or char_length(v_texto) > 1000 then
      raise exception 'turno_invalido' using errcode = 'P0001';
    end if;
    return jsonb_set(p_estado, array['turnos', v_i::text, 'respuesta'], to_jsonb(v_texto));

  elsif v_accion = 'calificar' then
    v_nota := p_turno ->> 'nota';
    -- Califica quien no respondió.
    if v_soy_autor then
      raise exception 'no_es_tu_turno' using errcode = 'P0001';
    end if;
    if v_n <> v_i + 1 or (p_estado -> 'turnos' -> v_i ->> 'respuesta') is null
      or v_nota is null or v_nota not in ('bueno', 'medio', 'malo') then
      raise exception 'turno_invalido' using errcode = 'P0001';
    end if;
    return jsonb_set(
      jsonb_set(p_estado, array['turnos', v_i::text, 'nota'], to_jsonb(v_nota)),
      '{indice}', to_jsonb(v_i + 1)
    );
  end if;

  raise exception 'turno_invalido' using errcode = 'P0001';
end;
$$;

create or replace function privado.verdad_reto_vista(p_estado jsonb, p_quien uuid, p_idioma text, p_miembros uuid[])
returns jsonb language plpgsql immutable set search_path = '' as $$
declare
  v_i integer := (p_estado ->> 'indice')::integer;
  v_total integer := 2 * coalesce((p_estado ->> 'rondas')::integer, 1);
  v_n integer := jsonb_array_length(p_estado -> 'turnos');
  v_autor text := p_estado -> 'orden' ->> (v_i % 2);
  v_fase text;
  v_actua text;
begin
  if v_i >= v_total then
    v_fase := null;
  elsif v_n = v_i then
    v_fase := 'elegir';
  elsif (p_estado -> 'turnos' -> v_i ->> 'respuesta') is null then
    v_fase := 'responder';
  else
    v_fase := 'calificar';
  end if;

  -- En la calificación actúa la otra persona.
  v_actua := case
    when v_fase is null then null
    when v_fase = 'calificar' then (select m::text from unnest(p_miembros) m where m::text <> v_autor limit 1)
    else v_autor
  end;

  return jsonb_build_object(
    'nivel', p_estado -> 'nivel',
    'total', v_total,
    'indice', v_i,
    'turnos', coalesce((
      select jsonb_agg(jsonb_build_object(
        'quien', x.t -> 'quien',
        'tipo', x.t -> 'tipo',
        'carta', coalesce(x.t -> 'carta' ->> p_idioma, x.t -> 'carta' ->> 'es'),
        'respuesta', x.t -> 'respuesta',
        'nota', x.t -> 'nota'
      ) order by x.ord)
      from jsonb_array_elements(p_estado -> 'turnos') with ordinality as x(t, ord)
    ), '[]'::jsonb),
    'turno_de', v_actua,
    'fase', v_fase,
    'me_toca', coalesce(v_actua = p_quien::text, false)
  );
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
    else raise exception 'juego_desconocido' using errcode = 'P0001';
  end case;
end;
$$;

insert into public.cartas (juego_id, clave, tipo, nivel, idioma, texto)
select 'verdad_reto', v.clave, v.tipo, v.nivel, i.idioma, case i.idioma when 'es' then v.es else v.en end
from (values
  ('vr-v1-07', 'verdad', 1, '¿Qué canción te da vergüenza que te guste?', 'Which song are you embarrassed to like?'),
  ('vr-v1-08', 'verdad', 1, '¿Cuál es tu recuerdo más feliz de la niñez?', 'What is your happiest childhood memory?'),
  ('vr-v1-09', 'verdad', 1, '¿Qué es lo más raro que buscaste en internet esta semana?', 'What is the strangest thing you searched online this week?'),
  ('vr-v1-10', 'verdad', 1, '¿Qué cosa pequeña te pone de mal humor?', 'Which small thing puts you in a bad mood?'),
  ('vr-v1-11', 'verdad', 1, '¿Qué mentira piadosa me has dicho?', 'What white lie have you told me?'),
  ('vr-v1-12', 'verdad', 1, '¿Qué te gustaría aprender conmigo?', 'What would you like to learn with me?'),
  ('vr-r1-07', 'reto', 1, 'Mándame la última foto de tu galería y cuéntame su historia.', 'Send me the latest photo in your gallery and tell me its story.'),
  ('vr-r1-08', 'reto', 1, 'Háblame treinta segundos con acento de otro país.', 'Talk to me for thirty seconds in an accent from another country.'),
  ('vr-r1-09', 'reto', 1, 'Dibuja mi cara en un papel en un minuto y mándame la foto.', 'Draw my face on paper in one minute and send me the photo.'),
  ('vr-r1-10', 'reto', 1, 'Cuéntame un chiste malo por audio sin reírte.', 'Tell me a bad joke in a voice note without laughing.'),
  ('vr-r1-11', 'reto', 1, 'Muéstrame lo que hay en tu refrigerador ahora.', 'Show me what is in your fridge right now.'),
  ('vr-r1-12', 'reto', 1, 'Escríbeme un mensaje usando solo palabras que empiecen con la misma letra.', 'Write me a message using only words that start with the same letter.'),
  ('vr-v2-07', 'verdad', 2, '¿Qué pensaste la primera vez que escuchaste mi voz?', 'What did you think the first time you heard my voice?'),
  ('vr-v2-08', 'verdad', 2, '¿Qué foto mía es tu favorita?', 'Which photo of me is your favourite?'),
  ('vr-v2-09', 'verdad', 2, '¿Qué haces cuando me extrañas mucho?', 'What do you do when you miss me a lot?'),
  ('vr-v2-10', 'verdad', 2, '¿Qué es lo más romántico que has imaginado hacer conmigo?', 'What is the most romantic thing you have imagined doing with me?'),
  ('vr-v2-11', 'verdad', 2, '¿Qué olor te recuerda a mí?', 'Which scent reminds you of me?'),
  ('vr-v2-12', 'verdad', 2, '¿En qué momentos te pongo nervioso o nerviosa?', 'When do I make you nervous?'),
  ('vr-r2-07', 'reto', 2, 'Mándame un audio diciendo mi nombre de tres formas distintas.', 'Send me a voice note saying my name in three different ways.'),
  ('vr-r2-08', 'reto', 2, 'Escríbeme cómo sería nuestro primer abrazo después de mucho tiempo.', 'Write me what our first hug after a long time would be like.'),
  ('vr-r2-09', 'reto', 2, 'Envíame la canción que me dedicarías hoy y dime por qué.', 'Send me the song you would dedicate to me today and tell me why.'),
  ('vr-r2-10', 'reto', 2, 'Mándame una foto con la cara que pones cuando te gusto.', 'Send me a photo of the face you make when you like me.'),
  ('vr-r2-11', 'reto', 2, 'Dime tres cosas que te gustan de cómo me veo.', 'Tell me three things you like about how I look.'),
  ('vr-r2-12', 'reto', 2, 'Invítame a una cita por mensaje como si fuera la primera vez.', 'Ask me out by message as if it were the first time.'),
  ('vr-v3-06', 'verdad', 3, '¿Qué momento conmigo te dejó pensando en mí toda la noche?', 'Which moment with me kept you thinking about me all night?'),
  ('vr-v3-07', 'verdad', 3, '¿Qué prenda mía te gusta más verme puesta?', 'Which piece of my clothing do you most like seeing me in?'),
  ('vr-v3-08', 'verdad', 3, '¿Qué es lo primero que harías si despertáramos juntos mañana?', 'What is the first thing you would do if we woke up together tomorrow?'),
  ('vr-v3-09', 'verdad', 3, '¿Qué te gustaría que te susurrara al oído?', 'What would you like me to whisper in your ear?'),
  ('vr-v3-10', 'verdad', 3, '¿Dónde te gusta que te acaricien?', 'Where do you like to be caressed?'),
  ('vr-r3-06', 'reto', 3, 'Escríbeme cómo empezaría nuestra noche ideal juntos.', 'Write me how our ideal night together would begin.'),
  ('vr-r3-07', 'reto', 3, 'Mándame un audio diciéndome lo que más deseas de mí ahora.', 'Send me a voice note telling me what you want most from me right now.'),
  ('vr-r3-08', 'reto', 3, 'Descríbeme con detalle el abrazo más largo que me darías.', 'Describe in detail the longest hug you would give me.'),
  ('vr-r3-09', 'reto', 3, 'Dime qué te pondrías para sorprenderme.', 'Tell me what you would wear to surprise me.'),
  ('vr-r3-10', 'reto', 3, 'Envíame un mensaje que solo podría leer a solas.', 'Send me a message I could only read in private.')
) as v(clave, tipo, nivel, es, en)
cross join (values ('es'), ('en')) as i(idioma);
