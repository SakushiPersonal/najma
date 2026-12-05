-- Najma · migración 0002: nombre desde el registro, invitación personalizada y por enlace

-- Nombre de la persona invitada, para personalizar el mensaje de invitación.
alter table public.espacios
  add column nombre_invitado text check (char_length(nombre_invitado) <= 40);

-- El perfil toma el nombre del registro (formulario propio o cuenta de Google).
create or replace function privado.crear_perfil()
returns trigger
language plpgsql security definer set search_path = ''
as $$
begin
  insert into public.perfiles (id, nombre)
  values (
    new.id,
    nullif(left(trim(coalesce(
      new.raw_user_meta_data ->> 'nombre',
      new.raw_user_meta_data ->> 'full_name',
      new.raw_user_meta_data ->> 'name',
      ''
    )), 40), '')
  )
  on conflict (id) do nothing;
  return new;
end;
$$;

-- crear_espacio ahora recibe el nombre de la pareja invitada.
drop function public.crear_espacio(text);

create function public.crear_espacio(p_nombre_pareja text default null)
returns table (espacio_id uuid, codigo text, vence_en timestamptz)
language plpgsql security definer set search_path = ''
as $$
declare
  v_yo uuid := (select auth.uid());
  v_id uuid;
  v_codigo text;
  v_vence timestamptz := now() + interval '48 hours';
begin
  if v_yo is null then
    raise exception 'no_autenticado' using errcode = 'P0001';
  end if;
  if exists (select 1 from public.miembros m where m.perfil_id = v_yo) then
    raise exception 'ya_tiene_espacio' using errcode = 'P0001';
  end if;

  v_codigo := upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 10));

  insert into public.espacios (codigo_invitacion, codigo_vence_en, zona_horaria, creado_por, nombre_invitado)
  values (
    v_codigo, v_vence,
    coalesce((select p.zona_horaria from public.perfiles p where p.id = v_yo), 'UTC'),
    v_yo,
    nullif(left(trim(p_nombre_pareja), 40), '')
  )
  returning id into v_id;

  insert into public.miembros (espacio_id, perfil_id) values (v_id, v_yo);

  return query select v_id, v_codigo, v_vence;
end;
$$;

-- Genera un código nuevo cuando el anterior venció y la pareja aún no se une.
create function public.renovar_codigo()
returns table (codigo text, vence_en timestamptz)
language plpgsql security definer set search_path = ''
as $$
declare
  v_yo uuid := (select auth.uid());
  v_id uuid;
  v_codigo text := upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 10));
  v_vence timestamptz := now() + interval '48 hours';
begin
  if v_yo is null then
    raise exception 'no_autenticado' using errcode = 'P0001';
  end if;

  select m.espacio_id into v_id from public.miembros m where m.perfil_id = v_yo limit 1;
  if v_id is null then
    raise exception 'sin_espacio' using errcode = 'P0001';
  end if;

  perform 1 from public.espacios e where e.id = v_id for update;
  if (select count(*) from public.miembros m where m.espacio_id = v_id) >= 2 then
    raise exception 'espacio_completo' using errcode = 'P0001';
  end if;

  update public.espacios set codigo_invitacion = v_codigo, codigo_vence_en = v_vence where id = v_id;
  return query select v_codigo, v_vence;
end;
$$;

-- Datos mínimos de una invitación, para saludar a quien abre el enlace antes
-- de tener cuenta. Quien conoce el código solo ve dos nombres de pila.
create function public.ver_invitacion(p_codigo text)
returns table (valida boolean, invita text, invitado text)
language plpgsql stable security definer set search_path = ''
as $$
begin
  return query
    select true, p.nombre, e.nombre_invitado
    from public.espacios e
    left join public.perfiles p on p.id = e.creado_por
    where e.codigo_invitacion = upper(trim(p_codigo))
      and e.codigo_vence_en > now()
    limit 1;
  if not found then
    return query select false, null::text, null::text;
  end if;
end;
$$;

revoke execute on function public.crear_espacio(text) from public, anon;
revoke execute on function public.renovar_codigo() from public, anon;
revoke execute on function public.ver_invitacion(text) from public;
grant execute on function public.crear_espacio(text) to authenticated;
grant execute on function public.renovar_codigo() to authenticated;
grant execute on function public.ver_invitacion(text) to anon, authenticated;
