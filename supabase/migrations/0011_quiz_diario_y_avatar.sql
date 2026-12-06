-- Quiz del día (esto o aquello) junto a la pregunta de texto, y foto de perfil.

-- ------------------------------------------------------------ foto de perfil
-- Ruta dentro del bucket "avatares"; siempre bajo la carpeta de la propia persona.
alter table public.perfiles
  add column avatar text check (avatar is null or avatar like id::text || '/%');

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('avatares', 'avatares', true, 1048576, array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do nothing;

create policy avatares_ver on storage.objects for select to authenticated
  using (bucket_id = 'avatares' and (storage.foldername(name))[1] = (select auth.uid())::text);
create policy avatares_subir on storage.objects for insert to authenticated
  with check (bucket_id = 'avatares' and (storage.foldername(name))[1] = (select auth.uid())::text);
create policy avatares_borrar on storage.objects for delete to authenticated
  using (bucket_id = 'avatares' and (storage.foldername(name))[1] = (select auth.uid())::text);

-- ------------------------------------------------------------- quiz del día
-- Estado privado, igual que la pregunta del día: solo se lee por RPC.
create table public.quiz_diarios (
  espacio_id uuid not null references public.espacios (id) on delete cascade,
  fecha date not null,
  -- {claves: [..], preguntas: [{es, en}], respuestas: {perfil: [0|1, ...]}}
  estado_json jsonb not null,
  completa boolean not null default false,
  creado_en timestamptz not null default now(),
  primary key (espacio_id, fecha)
);
alter table public.quiz_diarios enable row level security;
revoke all on public.quiz_diarios from anon, authenticated;

create function privado.asegurar_quiz(p_espacio uuid, p_fecha date)
returns void language plpgsql security definer set search_path = '' as $$
declare
  v_usadas text[];
  v_claves text[];
begin
  if exists (select 1 from public.quiz_diarios d where d.espacio_id = p_espacio and d.fecha = p_fecha) then
    return;
  end if;

  select array_agg(k) into v_usadas
  from public.quiz_diarios d cross join lateral jsonb_array_elements_text(d.estado_json -> 'claves') as k
  where d.espacio_id = p_espacio;

  v_claves := privado.elegir_claves('quiz_dia', 5, null, null, v_usadas);
  if coalesce(array_length(v_claves, 1), 0) < 5 then
    raise exception 'sin_cartas' using errcode = 'P0001';
  end if;

  insert into public.quiz_diarios (espacio_id, fecha, estado_json)
  values (p_espacio, p_fecha, jsonb_build_object(
    'claves', to_jsonb(v_claves),
    'preguntas', (select jsonb_agg(privado.carta_textos(c.clave) order by c.ord) from unnest(v_claves) with ordinality as c(clave, ord)),
    'respuestas', '{}'::jsonb))
  on conflict do nothing;
end;
$$;

-- Cuántas respuestas coinciden, como porcentaje.
create function privado.quiz_dia_match(p_estado jsonb, p_miembros uuid[])
returns integer language sql immutable set search_path = '' as $$
  select round(100.0 * count(*) filter (where a.v = b.v) / count(*))::integer
  from jsonb_array_elements(p_estado -> 'respuestas' -> p_miembros[1]::text) with ordinality as a(v, i)
  join jsonb_array_elements(p_estado -> 'respuestas' -> p_miembros[2]::text) with ordinality as b(v, i) using (i);
$$;

-- Lo que puede ver una persona: las respuestas de la pareja solo cuando están las dos.
create function privado.quiz_dia_vista(p_estado jsonb, p_quien uuid, p_idioma text, p_miembros uuid[])
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  v_otro uuid := (select m from unnest(p_miembros) as m where m <> p_quien limit 1);
  v_mias jsonb := p_estado -> 'respuestas' -> p_quien::text;
  v_suyas jsonb := p_estado -> 'respuestas' -> v_otro::text;
  v_fin boolean := v_mias is not null and v_suyas is not null;
begin
  return jsonb_build_object(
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

-- La pregunta de hoy ahora trae también el quiz del día.
create or replace function public.pregunta_de_hoy()
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_yo uuid := (select auth.uid());
  v_esp uuid := privado.mi_espacio();
  v_hoy date;
  v_idioma text;
  v_miembros uuid[];
  v_fila public.preguntas_diarias;
  v_ayer public.preguntas_diarias;
  v_quiz public.quiz_diarios;
  v_quiz_ayer public.quiz_diarios;
  v_cambia timestamptz;
begin
  if v_yo is null or v_esp is null then
    return null;
  end if;
  v_hoy := privado.dia_actual(v_esp);
  perform privado.asegurar_pregunta(v_esp, v_hoy);
  perform privado.asegurar_quiz(v_esp, v_hoy);

  select p.idioma into v_idioma from public.perfiles p where p.id = v_yo;
  select array_agg(m.perfil_id order by m.unido_en) into v_miembros from public.miembros m where m.espacio_id = v_esp;
  select * into v_fila from public.preguntas_diarias d where d.espacio_id = v_esp and d.fecha = v_hoy;
  select * into v_ayer from public.preguntas_diarias d
  where d.espacio_id = v_esp and d.fecha = v_hoy - 1 and not d.completa
    and d.estado_json -> 'respuestas' <> '{}'::jsonb
    and not (d.estado_json -> 'respuestas' ? v_yo::text);
  select * into v_quiz from public.quiz_diarios d where d.espacio_id = v_esp and d.fecha = v_hoy;
  select * into v_quiz_ayer from public.quiz_diarios d
  where d.espacio_id = v_esp and d.fecha = v_hoy - 1 and not d.completa
    and d.estado_json -> 'respuestas' <> '{}'::jsonb
    and not (d.estado_json -> 'respuestas' ? v_yo::text);

  select ((v_hoy + 1)::timestamp + make_interval(hours => e.cambio_dia_hora)) at time zone e.zona_horaria
  into v_cambia from public.espacios e where e.id = v_esp;

  return jsonb_build_object(
    'fecha', v_hoy,
    'cambia_en', v_cambia,
    'completa', v_fila.completa,
    'recuerdo_id', (select r.id from public.recuerdos r where r.espacio_id = v_esp and r.fecha = v_hoy and r.cita_id is null),
    'vista', privado.pregunta_dia_vista(v_fila.estado_json, v_yo, v_idioma, v_miembros),
    'pendiente', case when v_ayer.fecha is not null then jsonb_build_object(
      'fecha', v_ayer.fecha,
      'vista', privado.pregunta_dia_vista(v_ayer.estado_json, v_yo, v_idioma, v_miembros)
    ) end,
    'quiz', jsonb_build_object(
      'completa', v_quiz.completa,
      'vista', privado.quiz_dia_vista(v_quiz.estado_json, v_yo, v_idioma, v_miembros),
      'pendiente', case when v_quiz_ayer.fecha is not null then jsonb_build_object(
        'fecha', v_quiz_ayer.fecha,
        'vista', privado.quiz_dia_vista(v_quiz_ayer.estado_json, v_yo, v_idioma, v_miembros)
      ) end
    )
  );
end;
$$;

-- p_respuestas: arreglo con un 0 o un 1 por pregunta. Sin fecha responde el de hoy.
create function public.responder_quiz(p_respuestas jsonb, p_fecha date default null)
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
      'match', privado.quiz_dia_match(v_estado, v_miembros),
      'preguntas', v_estado -> 'preguntas',
      'respuestas', v_estado -> 'respuestas'
    )), v_fecha);
  end if;

  return public.pregunta_de_hoy();
end;
$$;

revoke execute on all functions in schema privado from public, anon;
revoke execute on function public.pregunta_de_hoy() from public, anon;
revoke execute on function public.responder_quiz(jsonb, date) from public, anon;
grant execute on function public.pregunta_de_hoy() to authenticated;
grant execute on function public.responder_quiz(jsonb, date) to authenticated;

-- Mazo: pregunta|opción A|opción B
insert into public.cartas (juego_id, clave, tipo, nivel, idioma, texto)
select 'quiz_dia', v.clave, 'dilema', 1, i.idioma, case i.idioma when 'es' then v.es else v.en end
from (values
  ('qd-01', '¿Playa o montaña?|Playa|Montaña', 'Beach or mountains?|Beach|Mountains'),
  ('qd-02', '¿Madrugar o trasnochar?|Madrugar|Trasnochar', 'Early bird or night owl?|Early bird|Night owl'),
  ('qd-03', '¿Dulce o salado?|Dulce|Salado', 'Sweet or savoury?|Sweet|Savoury'),
  ('qd-04', '¿Llamada o mensaje?|Llamada|Mensaje', 'Call or text?|Call|Text'),
  ('qd-05', '¿Película en casa o salir al cine?|En casa|En el cine', 'Movie at home or at the cinema?|At home|At the cinema'),
  ('qd-06', '¿Planear todo o improvisar?|Planear|Improvisar', 'Plan everything or improvise?|Plan|Improvise'),
  ('qd-07', '¿Café o té?|Café|Té', 'Coffee or tea?|Coffee|Tea'),
  ('qd-08', '¿Perros o gatos?|Perros|Gatos', 'Dogs or cats?|Dogs|Cats'),
  ('qd-09', '¿Frío o calor?|Frío|Calor', 'Cold or heat?|Cold|Heat'),
  ('qd-10', '¿Ciudad grande o pueblo tranquilo?|Ciudad grande|Pueblo tranquilo', 'Big city or quiet town?|Big city|Quiet town'),
  ('qd-11', '¿Cocinar o pedir comida?|Cocinar|Pedir', 'Cook or order in?|Cook|Order in'),
  ('qd-12', '¿Regalo sorpresa o regalo elegido?|Sorpresa|Elegido', 'Surprise gift or one you picked?|Surprise|Picked'),
  ('qd-13', '¿Una cena larga o un paseo largo?|Cena larga|Paseo largo', 'A long dinner or a long walk?|Long dinner|Long walk'),
  ('qd-14', '¿Hablar de inmediato o dejar enfriar?|De inmediato|Dejar enfriar', 'Talk right away or cool off first?|Right away|Cool off first'),
  ('qd-15', '¿Serie corta o película larga?|Serie|Película', 'A short series or a long film?|Series|Film'),
  ('qd-16', '¿Bailar o cantar?|Bailar|Cantar', 'Dance or sing?|Dance|Sing'),
  ('qd-17', '¿Viaje de aventura o de descanso?|Aventura|Descanso', 'Adventure trip or relaxing trip?|Adventure|Relaxing'),
  ('qd-18', '¿Desayuno o cena?|Desayuno|Cena', 'Breakfast or dinner?|Breakfast|Dinner'),
  ('qd-19', '¿Carta escrita a mano o audio largo?|Carta|Audio', 'Handwritten letter or long voice note?|Letter|Voice note'),
  ('qd-20', '¿Fiesta grande o reunión chica?|Fiesta grande|Reunión chica', 'Big party or small gathering?|Big party|Small gathering'),
  ('qd-21', '¿Museo o parque?|Museo|Parque', 'Museum or park?|Museum|Park'),
  ('qd-22', '¿Lluvia o sol?|Lluvia|Sol', 'Rain or sunshine?|Rain|Sunshine'),
  ('qd-23', '¿Ahorrar para algo grande o darse gustos chicos?|Algo grande|Gustos chicos', 'Save for something big or enjoy small treats?|Something big|Small treats'),
  ('qd-24', '¿Tren o avión?|Tren|Avión', 'Train or plane?|Train|Plane'),
  ('qd-25', '¿Comedia o suspenso?|Comedia|Suspenso', 'Comedy or thriller?|Comedy|Thriller'),
  ('qd-26', '¿Fotos de todo o guardar el momento?|Fotos de todo|Guardar el momento', 'Photos of everything or just live it?|Photos|Just live it'),
  ('qd-27', '¿Dormir abrazados o cada uno con su espacio?|Abrazados|Cada uno su espacio', 'Sleep cuddled up or each with your own space?|Cuddled up|Own space'),
  ('qd-28', '¿Juego de mesa o videojuego?|Juego de mesa|Videojuego', 'Board game or video game?|Board game|Video game'),
  ('qd-29', '¿Probar un lugar nuevo o volver al favorito?|Lugar nuevo|El favorito', 'Try a new place or go back to the favourite?|New place|The favourite'),
  ('qd-30', '¿Domingo con planes o sin planes?|Con planes|Sin planes', 'Sunday with plans or without?|With plans|No plans'),
  ('qd-31', '¿Música mientras cocinas o silencio?|Música|Silencio', 'Music while cooking or silence?|Music|Silence'),
  ('qd-32', '¿Decirlo con palabras o con gestos?|Palabras|Gestos', 'Say it with words or with gestures?|Words|Gestures'),
  ('qd-33', '¿Helado o chocolate?|Helado|Chocolate', 'Ice cream or chocolate?|Ice cream|Chocolate'),
  ('qd-34', '¿Amanecer o atardecer?|Amanecer|Atardecer', 'Sunrise or sunset?|Sunrise|Sunset'),
  ('qd-35', '¿Casa ordenada o casa vivida?|Ordenada|Vivida', 'Tidy home or lived-in home?|Tidy|Lived-in'),
  ('qd-36', '¿Leer el libro o ver la película?|El libro|La película', 'Read the book or watch the film?|The book|The film'),
  ('qd-37', '¿Picante o suave?|Picante|Suave', 'Spicy or mild?|Spicy|Mild'),
  ('qd-38', '¿Llegar temprano o justo a la hora?|Temprano|Justo a la hora', 'Arrive early or right on time?|Early|Right on time'),
  ('qd-39', '¿Acampar o hotel?|Acampar|Hotel', 'Camping or hotel?|Camping|Hotel'),
  ('qd-40', '¿Escuchar primero o hablar primero?|Escuchar|Hablar', 'Listen first or speak first?|Listen|Speak')
) as v(clave, es, en)
cross join (values ('es'), ('en')) as i(idioma);
