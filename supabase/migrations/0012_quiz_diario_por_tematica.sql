-- El quiz del día sale por temática: cada día un tema y cinco preguntas de su pool.
-- La temática de una carta de quiz_dia es su columna "tipo".

create table public.temas_quiz (
  clave text primary key,
  nombre jsonb not null
);
alter table public.temas_quiz enable row level security;
revoke all on public.temas_quiz from anon, authenticated;

insert into public.temas_quiz (clave, nombre) values
  ('comida', '{"es": "Comida y antojos", "en": "Food and cravings"}'),
  ('viajes', '{"es": "Viajes y escapadas", "en": "Trips and getaways"}'),
  ('rutina', '{"es": "El día a día", "en": "Everyday life"}'),
  ('ocio', '{"es": "Pelis, música y juegos", "en": "Films, music and games"}'),
  ('nosotros', '{"es": "Nosotros dos", "en": "The two of us"}'),
  ('planes', '{"es": "Citas y planes", "en": "Dates and plans"}'),
  ('hogar', '{"es": "Hogar", "en": "Home"}');

update public.cartas c set tipo = m.tema
from (values
  ('qd-03','comida'),('qd-07','comida'),('qd-11','comida'),('qd-18','comida'),('qd-33','comida'),('qd-37','comida'),
  ('qd-01','viajes'),('qd-10','viajes'),('qd-17','viajes'),('qd-24','viajes'),('qd-39','viajes'),('qd-26','viajes'),
  ('qd-02','rutina'),('qd-09','rutina'),('qd-22','rutina'),('qd-34','rutina'),('qd-38','rutina'),('qd-30','rutina'),
  ('qd-05','ocio'),('qd-15','ocio'),('qd-16','ocio'),('qd-25','ocio'),('qd-28','ocio'),('qd-36','ocio'),('qd-21','ocio'),
  ('qd-04','nosotros'),('qd-12','nosotros'),('qd-14','nosotros'),('qd-19','nosotros'),('qd-27','nosotros'),('qd-32','nosotros'),('qd-40','nosotros'),
  ('qd-06','planes'),('qd-13','planes'),('qd-20','planes'),('qd-29','planes'),
  ('qd-08','hogar'),('qd-23','hogar'),('qd-31','hogar'),('qd-35','hogar')
) as m(clave, tema)
where c.juego_id = 'quiz_dia' and c.clave = m.clave;

insert into public.cartas (juego_id, clave, tipo, nivel, idioma, texto)
select 'quiz_dia', v.clave, v.tema, 1, i.idioma, case i.idioma when 'es' then v.es else v.en end
from (values
  ('qd-41', 'comida', '¿Pizza o hamburguesa?|Pizza|Hamburguesa', 'Pizza or burger?|Pizza|Burger'),
  ('qd-42', 'comida', '¿Postre siempre o solo a veces?|Siempre|Solo a veces', 'Dessert always or only sometimes?|Always|Only sometimes'),
  ('qd-43', 'viajes', '¿Maleta lista con días de sobra o a última hora?|Con días de sobra|A última hora', 'Packed days ahead or at the last minute?|Days ahead|Last minute'),
  ('qd-44', 'viajes', '¿Itinerario completo o perderse por ahí?|Itinerario completo|Perderse por ahí', 'Full itinerary or wander around?|Full itinerary|Wander around'),
  ('qd-45', 'rutina', '¿Ducha en la mañana o en la noche?|En la mañana|En la noche', 'Shower in the morning or at night?|Morning|Night'),
  ('qd-46', 'rutina', '¿Siesta o seguir de largo?|Siesta|Seguir de largo', 'Nap or power through?|Nap|Power through'),
  ('qd-47', 'ocio', '¿Música nueva o las de siempre?|Música nueva|Las de siempre', 'New music or the old favourites?|New music|Old favourites'),
  ('qd-48', 'nosotros', '¿Un buenos días largo o un buenas noches largo?|Buenos días|Buenas noches', 'A long good morning or a long good night?|Good morning|Good night'),
  ('qd-49', 'planes', '¿Cita de día o de noche?|De día|De noche', 'Daytime date or night date?|Daytime|Night'),
  ('qd-50', 'planes', '¿Picnic o restaurante?|Picnic|Restaurante', 'Picnic or restaurant?|Picnic|Restaurant'),
  ('qd-51', 'planes', '¿Karaoke o noche de juegos?|Karaoke|Noche de juegos', 'Karaoke or game night?|Karaoke|Game night'),
  ('qd-52', 'planes', '¿Salir arreglados o cómodos?|Arreglados|Cómodos', 'Go out dressed up or comfy?|Dressed up|Comfy'),
  ('qd-53', 'hogar', '¿Departamento en el centro o casa con patio?|Departamento|Casa con patio', 'Flat downtown or house with a yard?|Flat|House with a yard'),
  ('qd-54', 'hogar', '¿Muchas plantas o pocas cosas?|Muchas plantas|Pocas cosas', 'Lots of plants or few things?|Lots of plants|Few things'),
  ('qd-55', 'hogar', '¿Lavar los platos o cocinar?|Lavar los platos|Cocinar', 'Do the dishes or cook?|Dishes|Cook'),
  ('qd-56', 'hogar', '¿Sofá grande o cama grande?|Sofá grande|Cama grande', 'Big sofa or big bed?|Big sofa|Big bed')
) as v(clave, tema, es, en)
cross join (values ('es'), ('en')) as i(idioma);

-- Elige el tema que la pareja lleva más tiempo sin ver y cinco preguntas de su pool.
-- Un quiz antiguo sin tema que nadie respondió se reemplaza.
create or replace function privado.asegurar_quiz(p_espacio uuid, p_fecha date)
returns void language plpgsql security definer set search_path = '' as $$
declare
  v_usadas text[];
  v_claves text[];
  v_tema text;
  v_estado jsonb;
begin
  if exists (select 1 from public.quiz_diarios d where d.espacio_id = p_espacio and d.fecha = p_fecha
             and (d.estado_json ? 'tema' or d.estado_json -> 'respuestas' <> '{}'::jsonb)) then
    return;
  end if;

  select t.clave into v_tema
  from public.temas_quiz t
  left join (
    select d.estado_json ->> 'tema' as k, max(d.fecha) as f from public.quiz_diarios d
    where d.espacio_id = p_espacio and d.fecha <> p_fecha group by 1
  ) u on u.k = t.clave
  order by u.f nulls first, random()
  limit 1;

  select array_agg(k) into v_usadas
  from public.quiz_diarios d cross join lateral jsonb_array_elements_text(d.estado_json -> 'claves') as k
  where d.espacio_id = p_espacio and d.fecha <> p_fecha;

  v_claves := privado.elegir_claves('quiz_dia', 5, v_tema, null, v_usadas);
  if coalesce(array_length(v_claves, 1), 0) < 5 then
    raise exception 'sin_cartas' using errcode = 'P0001';
  end if;

  v_estado := jsonb_build_object(
    'tema', v_tema,
    'tema_nombre', (select t.nombre from public.temas_quiz t where t.clave = v_tema),
    'claves', to_jsonb(v_claves),
    'preguntas', (select jsonb_agg(privado.carta_textos(c.clave) order by c.ord) from unnest(v_claves) with ordinality as c(clave, ord)),
    'respuestas', '{}'::jsonb);

  insert into public.quiz_diarios as q (espacio_id, fecha, estado_json)
  values (p_espacio, p_fecha, v_estado)
  on conflict (espacio_id, fecha) do update set estado_json = excluded.estado_json
    where not (q.estado_json ? 'tema') and q.estado_json -> 'respuestas' = '{}'::jsonb;
end;
$$;

create or replace function privado.quiz_dia_vista(p_estado jsonb, p_quien uuid, p_idioma text, p_miembros uuid[])
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  v_otro uuid := (select m from unnest(p_miembros) as m where m <> p_quien limit 1);
  v_mias jsonb := p_estado -> 'respuestas' -> p_quien::text;
  v_suyas jsonb := p_estado -> 'respuestas' -> v_otro::text;
  v_fin boolean := v_mias is not null and v_suyas is not null;
begin
  return jsonb_build_object(
    'tema', coalesce(p_estado -> 'tema_nombre' ->> p_idioma, p_estado -> 'tema_nombre' ->> 'es'),
    'preguntas', (
      select jsonb_agg(jsonb_build_object(
        'pregunta', split_part(x.txt, '|', 1),
        'opciones', jsonb_build_array(split_part(x.txt, '|', 2), split_part(x.txt, '|', 3))
      ) order by x.ord)
      from (
        select coalesce(e.elem ->> p_idioma, e.elem ->> 'es') as txt, e.ord
        from jsonb_array_elements(p_estado -> 'preguntas') with ordinality as e(elem, ord)
      ) x),
    'respondi', v_mias is not null,
    'pareja_respondio', v_suyas is not null,
    'me_toca', v_mias is null,
    'mias', v_mias,
    'suyas', case when v_fin then v_suyas end,
    'match', case when v_fin then privado.quiz_dia_match(p_estado, p_miembros) end
  );
end;
$$;

-- Igual que en 0011, pero el resumen guarda también el tema.
create or replace function public.responder_quiz(p_respuestas jsonb, p_fecha date default null)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_yo uuid := (select auth.uid());
  v_esp uuid := privado.mi_espacio();
  v_hoy date;
  v_fecha date;
  v_fila public.quiz_diarios;
  v_estado jsonb;
  v_miembros uuid[];
  v_fin boolean;
begin
  if v_yo is null then
    raise exception 'no_autenticado' using errcode = 'P0001';
  end if;
  if v_esp is null then
    raise exception 'sin_espacio' using errcode = 'P0001';
  end if;
  v_hoy := privado.dia_actual(v_esp);
  v_fecha := coalesce(p_fecha, v_hoy);
  if v_fecha <> v_hoy and v_fecha <> v_hoy - 1 then
    raise exception 'fecha_invalida' using errcode = 'P0001';
  end if;
  if v_fecha = v_hoy then
    perform privado.asegurar_quiz(v_esp, v_hoy);
  end if;

  select * into v_fila from public.quiz_diarios d where d.espacio_id = v_esp and d.fecha = v_fecha for update;
  if not found then
    raise exception 'fecha_invalida' using errcode = 'P0001';
  end if;
  select array_agg(m.perfil_id order by m.unido_en) into v_miembros from public.miembros m where m.espacio_id = v_esp;
  if coalesce(array_length(v_miembros, 1), 0) <> 2 then
    raise exception 'sin_pareja' using errcode = 'P0001';
  end if;
  if v_fila.estado_json -> 'respuestas' ? v_yo::text then
    raise exception 'ya_respondiste' using errcode = 'P0001';
  end if;
  if p_respuestas is null or jsonb_typeof(p_respuestas) <> 'array'
     or jsonb_array_length(p_respuestas) <> jsonb_array_length(v_fila.estado_json -> 'preguntas')
     or exists (select 1 from jsonb_array_elements(p_respuestas) as e(v) where e.v not in ('0'::jsonb, '1'::jsonb)) then
    raise exception 'turno_invalido' using errcode = 'P0001';
  end if;

  v_estado := jsonb_set(v_fila.estado_json, array['respuestas', v_yo::text], p_respuestas);
  v_fin := (v_estado -> 'respuestas' ? v_miembros[1]::text) and (v_estado -> 'respuestas' ? v_miembros[2]::text);

  update public.quiz_diarios set estado_json = v_estado, completa = v_fin
  where espacio_id = v_esp and fecha = v_fecha;

  if v_fin then
    perform privado.sumar_al_dia(v_esp, jsonb_build_array(jsonb_build_object(
      'juego', 'quiz_dia',
      'tema', v_estado -> 'tema_nombre',
      'match', privado.quiz_dia_match(v_estado, v_miembros),
      'preguntas', v_estado -> 'preguntas',
      'respuestas', v_estado -> 'respuestas'
    )), v_fecha);
  end if;

  return public.pregunta_de_hoy();
end;
$$;

revoke execute on all functions in schema privado from public, anon;
revoke execute on function public.responder_quiz(jsonb, date) from public, anon;
grant execute on function public.responder_quiz(jsonb, date) to authenticated;
