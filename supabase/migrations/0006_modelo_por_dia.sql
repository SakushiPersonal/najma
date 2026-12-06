-- Najma · migración 0006: el día como unidad
--
-- Ya no hay "citas" que la pareja abre y cierra para guardar un recuerdo. Cada
-- día tiene un solo recuerdo (su estrella), que se enciende con la primera
-- actividad completada entre los dos y va sumando lo que hagan ese día:
--   * la pregunta del día, que el sistema propone y vive en el inicio
--   * las partidas de juegos (la tabla `citas` pasa a representar partidas)
-- El día cambia a medianoche en la zona horaria del espacio, más un
-- desplazamiento en horas que la pareja podrá configurar.

alter table public.espacios
  add column cambio_dia_hora smallint not null default 0 check (cambio_dia_hora between 0 and 23);

alter table public.recuerdos alter column cita_id drop not null;
alter table public.citas add column recuerdo_id uuid references public.recuerdos (id) on delete set null;
create index citas_recuerdo_idx on public.citas (recuerdo_id);

-- Un recuerdo por día y espacio. Los recuerdos antiguos (uno por cita) conservan
-- su cita_id y quedan como historial; los del día son los que tienen cita_id nulo.
create unique index recuerdos_dia_idx on public.recuerdos (espacio_id, fecha) where cita_id is null;

insert into public.recuerdos (espacio_id, fecha, resumen_json, estrella_json, creado_en)
select r.espacio_id, r.fecha,
  jsonb_agg(e.elem order by r.creado_en, r.id, e.ord),
  jsonb_build_object('v', 1, 'tam', least(count(*)::integer, 4)),
  min(r.creado_en)
from public.recuerdos r
cross join lateral jsonb_array_elements(r.resumen_json) with ordinality as e(elem, ord)
where r.cita_id is not null
group by r.espacio_id, r.fecha;

update public.citas c set recuerdo_id = d.id
from public.recuerdos v
join public.recuerdos d on d.espacio_id = v.espacio_id and d.fecha = v.fecha and d.cita_id is null
where v.cita_id = c.id;

-- Pregunta del día: una por espacio y fecha. Sin políticas, porque guarda
-- respuestas que aún no deben verse; el cliente la lee con pregunta_de_hoy().
create table public.preguntas_diarias (
  espacio_id uuid not null references public.espacios (id) on delete cascade,
  fecha date not null,
  estado_json jsonb not null,
  completa boolean not null default false,
  creado_en timestamptz not null default now(),
  primary key (espacio_id, fecha)
);
alter table public.preguntas_diarias enable row level security;
revoke all on public.preguntas_diarias from anon, authenticated;

-- ------------------------------------------------------------- utilidades

create function privado.dia_actual(p_espacio uuid)
returns date language sql stable security definer set search_path = '' as $$
  select ((now() at time zone e.zona_horaria) - make_interval(hours => e.cambio_dia_hora))::date
  from public.espacios e where e.id = p_espacio;
$$;

-- Agrega actividades al recuerdo de un día, creándolo si es la primera.
create function privado.sumar_al_dia(p_espacio uuid, p_items jsonb, p_fecha date)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
  v_id uuid;
begin
  insert into public.recuerdos as r (espacio_id, fecha, resumen_json, estrella_json)
  values (p_espacio, p_fecha, p_items, jsonb_build_object('v', 1, 'tam', least(jsonb_array_length(p_items), 4)))
  on conflict (espacio_id, fecha) where cita_id is null do update
    set resumen_json = r.resumen_json || excluded.resumen_json,
        estrella_json = jsonb_build_object('v', 1, 'tam', least(jsonb_array_length(r.resumen_json || excluded.resumen_json), 4))
  returning r.id into v_id;
  return v_id;
end;
$$;

-- ---------------------------------------------------------------- partidas

create or replace function privado.cerrar_cita_interno(p_cita uuid)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
  v_cita public.citas;
  v_resumen jsonb;
  v_recuerdo uuid;
begin
  select * into v_cita from public.citas c where c.id = p_cita for update;
  if not found then
    return null;
  end if;
  if v_cita.estado = 'cerrada' then
    return v_cita.recuerdo_id;
  end if;

  -- Una partida sin ninguna ronda terminada se cancela sin dejar rastro.
  if not exists (select 1 from public.rondas r where r.cita_id = p_cita and r.terminada) then
    delete from public.citas c where c.id = p_cita;
    return null;
  end if;

  delete from public.rondas r where r.cita_id = p_cita and not r.terminada;

  select jsonb_agg(privado.juego_resumir(r.juego_id, e.estado_json) order by r.orden) into v_resumen
  from public.rondas r join public.rondas_estado e on e.ronda_id = r.id
  where r.cita_id = p_cita;

  v_recuerdo := privado.sumar_al_dia(v_cita.espacio_id, v_resumen, privado.dia_actual(v_cita.espacio_id));
  update public.citas set estado = 'cerrada', cerrada_en = now(), recuerdo_id = v_recuerdo where id = p_cita;
  return v_recuerdo;
end;
$$;

create or replace function privado.cita_json(p_cita uuid, p_quien uuid)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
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
    'recuerdo_id', v_cita.recuerdo_id
  );
end;
$$;

-- -------------------------------------------------------- pregunta del día

create function privado.asegurar_pregunta(p_espacio uuid, p_fecha date)
returns void language plpgsql security definer set search_path = '' as $$
declare
  v_usadas text[];
  v_clave text;
begin
  if exists (select 1 from public.preguntas_diarias d where d.espacio_id = p_espacio and d.fecha = p_fecha) then
    return;
  end if;

  select array_agg(u.k) into v_usadas from (
    select d.estado_json ->> 'clave' as k from public.preguntas_diarias d where d.espacio_id = p_espacio
    union all
    select e.estado_json ->> 'clave' from public.rondas r join public.rondas_estado e on e.ronda_id = r.id
    where r.espacio_id = p_espacio and r.juego_id = 'pregunta_dia'
  ) u;

  v_clave := (privado.elegir_claves('pregunta_dia', 1, null, null, v_usadas))[1];
  if v_clave is null then
    raise exception 'sin_cartas' using errcode = 'P0001';
  end if;

  insert into public.preguntas_diarias (espacio_id, fecha, estado_json)
  values (p_espacio, p_fecha, jsonb_build_object('clave', v_clave, 'pregunta', privado.carta_textos(v_clave), 'respuestas', '{}'::jsonb))
  on conflict do nothing;
end;
$$;

-- La pregunta de hoy tal como la ve quien pregunta. Incluye la de ayer si la
-- pareja ya la respondió y esta persona todavía no: por la diferencia horaria
-- es común que uno conteste cuando el otro duerme.
create function public.pregunta_de_hoy()
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_yo uuid := (select auth.uid());
  v_esp uuid := privado.mi_espacio();
  v_hoy date;
  v_idioma text;
  v_miembros uuid[];
  v_fila public.preguntas_diarias;
  v_ayer public.preguntas_diarias;
  v_cambia timestamptz;
begin
  if v_yo is null or v_esp is null then
    return null;
  end if;
  v_hoy := privado.dia_actual(v_esp);
  perform privado.asegurar_pregunta(v_esp, v_hoy);

  select p.idioma into v_idioma from public.perfiles p where p.id = v_yo;
  select array_agg(m.perfil_id order by m.unido_en) into v_miembros from public.miembros m where m.espacio_id = v_esp;
  select * into v_fila from public.preguntas_diarias d where d.espacio_id = v_esp and d.fecha = v_hoy;
  select * into v_ayer from public.preguntas_diarias d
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
    ) end
  );
end;
$$;

-- Responde la pregunta de hoy o, con p_fecha, la que quedó pendiente de ayer.
create function public.responder_pregunta(p_texto text, p_fecha date default null)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_yo uuid := (select auth.uid());
  v_esp uuid := privado.mi_espacio();
  v_hoy date;
  v_fecha date;
  v_fila public.preguntas_diarias;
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
    perform privado.asegurar_pregunta(v_esp, v_hoy);
  end if;

  select * into v_fila from public.preguntas_diarias d where d.espacio_id = v_esp and d.fecha = v_fecha for update;
  if not found then
    raise exception 'fecha_invalida' using errcode = 'P0001';
  end if;

  select array_agg(m.perfil_id order by m.unido_en) into v_miembros from public.miembros m where m.espacio_id = v_esp;
  v_estado := privado.pregunta_dia_aplicar(v_fila.estado_json, jsonb_build_object('texto', p_texto), v_yo);
  v_fin := privado.pregunta_dia_terminada(v_estado, v_miembros);

  update public.preguntas_diarias set estado_json = v_estado, completa = v_fin
  where espacio_id = v_esp and fecha = v_fecha;

  -- Cuando ambos contestaron, la pregunta entra al recuerdo de su día y lo enciende.
  if v_fin then
    perform privado.sumar_al_dia(v_esp, jsonb_build_array(privado.pregunta_dia_resumir(v_estado)), v_fecha);
  end if;

  return public.pregunta_de_hoy();
end;
$$;

revoke execute on all functions in schema privado from public, anon;
revoke execute on function public.pregunta_de_hoy() from public, anon;
revoke execute on function public.responder_pregunta(text, date) from public, anon;
grant execute on function public.pregunta_de_hoy() to authenticated;
grant execute on function public.responder_pregunta(text, date) to authenticated;
