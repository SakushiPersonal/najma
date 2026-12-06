-- Najma · migración 0009: varias partidas abiertas a la vez y paleta más amplia
--
-- Antes solo podía haber una partida abierta por espacio. Ahora cada uno puede
-- iniciar la suya y todas quedan pendientes en el inicio hasta terminarlas.

drop index public.citas_una_abierta_idx;
create index citas_abiertas_idx on public.citas (espacio_id, abierta_en) where estado <> 'cerrada';

create or replace function public.abrir_cita(p_rondas jsonb)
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
  -- Tope para que el inicio no se llene de partidas a medias.
  if (select count(*) from public.citas c where c.espacio_id = v_esp and c.estado <> 'cerrada') >= 6 then
    raise exception 'demasiadas_partidas' using errcode = 'P0001';
  end if;

  insert into public.citas (espacio_id, abierta_por, estado)
  values (v_esp, v_yo, 'en_curso') returning id into v_cita;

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

-- Todas las partidas abiertas del espacio, de la más antigua a la más nueva.
create function public.partidas_abiertas()
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  v_yo uuid := (select auth.uid());
  v_esp uuid := privado.mi_espacio();
begin
  if v_yo is null or v_esp is null then
    return '[]'::jsonb;
  end if;
  return coalesce((
    select jsonb_agg(privado.cita_json(c.id, v_yo) order by c.abierta_en)
    from public.citas c where c.espacio_id = v_esp and c.estado <> 'cerrada'
  ), '[]'::jsonb);
end;
$$;

revoke execute on function public.partidas_abiertas() from public, anon;
grant execute on function public.partidas_abiertas() to authenticated;

-- La paleta de la pizarra crece: se aceptan índices de color de 0 a 15.
create or replace function privado.trazos_color_validos(p_trazos jsonb)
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
      when (s ->> 'c')::numeric not between 0 and 15 or (s ->> 'w')::numeric not between 1 and 4 then true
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

revoke execute on all functions in schema privado from public, anon;
