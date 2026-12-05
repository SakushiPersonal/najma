-- Najma · migración 0001: modelo base, reglas de acceso y emparejamiento
-- Todo dato cuelga de un espacio de pareja. El cliente solo lee lo que le
-- corresponde; el estado privado de las rondas y los turnos nunca se exponen.

create schema if not exists privado;

-- ---------------------------------------------------------------- tablas

create table public.perfiles (
  id uuid primary key references auth.users (id) on delete cascade,
  nombre text,
  idioma text not null default 'es',
  zona_horaria text not null default 'UTC',
  creado_en timestamptz not null default now()
);

create table public.espacios (
  id uuid primary key default gen_random_uuid(),
  nombre text,
  codigo_invitacion text unique,
  codigo_vence_en timestamptz,
  zona_horaria text not null default 'UTC',
  semilla integer not null default (floor(random() * 2147483647))::integer,
  creado_por uuid references public.perfiles (id) on delete set null,
  creado_en timestamptz not null default now()
);

create table public.miembros (
  espacio_id uuid not null references public.espacios (id) on delete cascade,
  perfil_id uuid not null references public.perfiles (id) on delete cascade,
  unido_en timestamptz not null default now(),
  primary key (espacio_id, perfil_id)
);
create index miembros_perfil_idx on public.miembros (perfil_id);

create table public.citas (
  id uuid primary key default gen_random_uuid(),
  espacio_id uuid not null references public.espacios (id) on delete cascade,
  estado text not null default 'abierta' check (estado in ('abierta', 'en_curso', 'cerrada')),
  titulo text,
  abierta_por uuid references public.perfiles (id) on delete set null,
  abierta_en timestamptz not null default now(),
  cerrada_en timestamptz
);
create index citas_espacio_idx on public.citas (espacio_id, abierta_en desc);
create index citas_abierta_por_idx on public.citas (abierta_por);
-- Una sola cita sin cerrar por espacio.
create unique index citas_una_abierta_idx on public.citas (espacio_id) where estado <> 'cerrada';

create table public.rondas (
  id uuid primary key default gen_random_uuid(),
  cita_id uuid not null references public.citas (id) on delete cascade,
  espacio_id uuid not null references public.espacios (id) on delete cascade,
  juego_id text not null,
  orden smallint not null,
  terminada boolean not null default false,
  actualizada_en timestamptz not null default now(),
  unique (cita_id, orden)
);
create index rondas_espacio_idx on public.rondas (espacio_id);

-- Estado privado del módulo de juego. Sin políticas: solo el servidor lo lee.
create table public.rondas_estado (
  ronda_id uuid primary key references public.rondas (id) on delete cascade,
  estado_json jsonb not null default '{}'::jsonb
);

-- Registro inmutable de turnos. Sin políticas: contiene respuestas ocultas.
create table public.turnos (
  id uuid primary key default gen_random_uuid(),
  ronda_id uuid not null references public.rondas (id) on delete cascade,
  espacio_id uuid not null references public.espacios (id) on delete cascade,
  autor_id uuid references public.perfiles (id) on delete set null,
  contenido_json jsonb not null,
  creado_en timestamptz not null default now()
);
create index turnos_ronda_idx on public.turnos (ronda_id, creado_en);
create index turnos_espacio_idx on public.turnos (espacio_id);
create index turnos_autor_idx on public.turnos (autor_id);

create table public.momentos (
  id uuid primary key default gen_random_uuid(),
  cita_id uuid not null references public.citas (id) on delete cascade,
  ronda_id uuid references public.rondas (id) on delete set null,
  espacio_id uuid not null references public.espacios (id) on delete cascade,
  autor_id uuid references public.perfiles (id) on delete set null,
  referencia_json jsonb not null default '{}'::jsonb,
  nota text,
  creado_en timestamptz not null default now()
);
create index momentos_cita_idx on public.momentos (cita_id);
create index momentos_ronda_idx on public.momentos (ronda_id);
create index momentos_espacio_idx on public.momentos (espacio_id);
create index momentos_autor_idx on public.momentos (autor_id);

create table public.recuerdos (
  id uuid primary key default gen_random_uuid(),
  cita_id uuid not null unique references public.citas (id) on delete cascade,
  espacio_id uuid not null references public.espacios (id) on delete cascade,
  fecha date not null,
  titulo text,
  resumen_json jsonb not null default '{}'::jsonb,
  -- Posición, tamaño y tipo de la estrella: se fijan al nacer y no cambian.
  estrella_json jsonb not null default '{}'::jsonb,
  creado_en timestamptz not null default now()
);
create index recuerdos_espacio_idx on public.recuerdos (espacio_id, fecha desc);

create table public.cartas (
  id uuid primary key default gen_random_uuid(),
  juego_id text not null,
  idioma text not null default 'es',
  nivel smallint not null default 1 check (nivel between 1 and 3),
  texto text not null check (char_length(texto) between 1 and 500),
  -- espacio_id nulo = carta del mazo general.
  espacio_id uuid references public.espacios (id) on delete cascade,
  autor_id uuid references public.perfiles (id) on delete set null,
  creado_en timestamptz not null default now()
);
create index cartas_juego_idx on public.cartas (juego_id, idioma, nivel);
create index cartas_espacio_idx on public.cartas (espacio_id);
create index cartas_autor_idx on public.cartas (autor_id);

create table public.marcadores (
  espacio_id uuid not null references public.espacios (id) on delete cascade,
  juego_id text not null,
  perfil_id uuid not null references public.perfiles (id) on delete cascade,
  victorias integer not null default 0,
  primary key (espacio_id, juego_id, perfil_id)
);
create index marcadores_perfil_idx on public.marcadores (perfil_id);

create table public.vistas_recuerdo (
  id uuid primary key default gen_random_uuid(),
  recuerdo_id uuid not null references public.recuerdos (id) on delete cascade,
  espacio_id uuid not null references public.espacios (id) on delete cascade,
  perfil_id uuid not null references public.perfiles (id) on delete cascade,
  visto_en timestamptz not null default now()
);
create index vistas_recuerdo_idx on public.vistas_recuerdo (recuerdo_id, visto_en);
create index vistas_espacio_idx on public.vistas_recuerdo (espacio_id);
create index vistas_perfil_idx on public.vistas_recuerdo (perfil_id);

-- ------------------------------------------------------ funciones privadas

create function privado.es_miembro(p_espacio uuid)
returns boolean
language sql stable security definer set search_path = ''
as $$
  select exists (
    select 1 from public.miembros m
    where m.espacio_id = p_espacio and m.perfil_id = (select auth.uid())
  );
$$;

create function privado.comparte_espacio(p_otro uuid)
returns boolean
language sql stable security definer set search_path = ''
as $$
  select exists (
    select 1
    from public.miembros yo
    join public.miembros otro on otro.espacio_id = yo.espacio_id
    where yo.perfil_id = (select auth.uid()) and otro.perfil_id = p_otro
  );
$$;

-- Máximo dos miembros por espacio, también ante inserciones simultáneas.
create function privado.limitar_miembros()
returns trigger
language plpgsql security definer set search_path = ''
as $$
begin
  perform 1 from public.espacios e where e.id = new.espacio_id for update;
  if (select count(*) from public.miembros m where m.espacio_id = new.espacio_id) >= 2 then
    raise exception 'espacio_completo' using errcode = 'P0001';
  end if;
  return new;
end;
$$;

create trigger miembros_limite
before insert on public.miembros
for each row execute function privado.limitar_miembros();

-- Crea el perfil al registrarse.
create function privado.crear_perfil()
returns trigger
language plpgsql security definer set search_path = ''
as $$
begin
  insert into public.perfiles (id) values (new.id) on conflict (id) do nothing;
  return new;
end;
$$;

create trigger auth_usuario_creado
after insert on auth.users
for each row execute function privado.crear_perfil();

revoke all on schema privado from public, anon;
grant usage on schema privado to authenticated, service_role;
revoke execute on all functions in schema privado from public, anon;
grant execute on function privado.es_miembro(uuid) to authenticated, service_role;
grant execute on function privado.comparte_espacio(uuid) to authenticated, service_role;

-- ------------------------------------------------------- reglas de acceso

alter table public.perfiles enable row level security;
alter table public.espacios enable row level security;
alter table public.miembros enable row level security;
alter table public.citas enable row level security;
alter table public.rondas enable row level security;
alter table public.rondas_estado enable row level security;
alter table public.turnos enable row level security;
alter table public.momentos enable row level security;
alter table public.recuerdos enable row level security;
alter table public.cartas enable row level security;
alter table public.marcadores enable row level security;
alter table public.vistas_recuerdo enable row level security;

-- Nadie anónimo toca nada. El estado privado y los turnos, ni autenticados.
revoke all on all tables in schema public from anon;
revoke all on public.rondas_estado, public.turnos from authenticated;

create policy perfiles_leer on public.perfiles for select to authenticated
  using (id = (select auth.uid()) or privado.comparte_espacio(id));
create policy perfiles_editar on public.perfiles for update to authenticated
  using (id = (select auth.uid())) with check (id = (select auth.uid()));

create policy espacios_leer on public.espacios for select to authenticated
  using (privado.es_miembro(id));

create policy miembros_leer on public.miembros for select to authenticated
  using (privado.es_miembro(espacio_id));

create policy citas_leer on public.citas for select to authenticated
  using (privado.es_miembro(espacio_id));

create policy rondas_leer on public.rondas for select to authenticated
  using (privado.es_miembro(espacio_id));

create policy recuerdos_leer on public.recuerdos for select to authenticated
  using (privado.es_miembro(espacio_id));

create policy marcadores_leer on public.marcadores for select to authenticated
  using (privado.es_miembro(espacio_id));

create policy momentos_leer on public.momentos for select to authenticated
  using (privado.es_miembro(espacio_id));
create policy momentos_crear on public.momentos for insert to authenticated
  with check (
    autor_id = (select auth.uid())
    and privado.es_miembro(espacio_id)
    and exists (select 1 from public.citas c where c.id = cita_id and c.espacio_id = momentos.espacio_id)
  );
create policy momentos_borrar on public.momentos for delete to authenticated
  using (autor_id = (select auth.uid()));

create policy cartas_leer on public.cartas for select to authenticated
  using (espacio_id is null or privado.es_miembro(espacio_id));
create policy cartas_crear on public.cartas for insert to authenticated
  with check (espacio_id is not null and autor_id = (select auth.uid()) and privado.es_miembro(espacio_id));
create policy cartas_editar on public.cartas for update to authenticated
  using (espacio_id is not null and autor_id = (select auth.uid()))
  with check (espacio_id is not null and autor_id = (select auth.uid()) and privado.es_miembro(espacio_id));
create policy cartas_borrar on public.cartas for delete to authenticated
  using (espacio_id is not null and autor_id = (select auth.uid()));

create policy vistas_leer on public.vistas_recuerdo for select to authenticated
  using (privado.es_miembro(espacio_id));
create policy vistas_crear on public.vistas_recuerdo for insert to authenticated
  with check (
    perfil_id = (select auth.uid())
    and privado.es_miembro(espacio_id)
    and exists (select 1 from public.recuerdos r where r.id = recuerdo_id and r.espacio_id = vistas_recuerdo.espacio_id)
  );

-- El cliente no puede cambiar su propio id ni crear perfiles ajenos.
revoke insert, delete on public.perfiles from authenticated;
revoke insert, update, delete on public.espacios, public.miembros, public.citas,
  public.rondas, public.recuerdos, public.marcadores from authenticated;

-- ---------------------------------------------------------- emparejamiento

create function public.crear_espacio(p_nombre text default null)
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

  insert into public.espacios (nombre, codigo_invitacion, codigo_vence_en, zona_horaria, creado_por)
  values (
    nullif(trim(p_nombre), ''), v_codigo, v_vence,
    coalesce((select p.zona_horaria from public.perfiles p where p.id = v_yo), 'UTC'),
    v_yo
  )
  returning id into v_id;

  insert into public.miembros (espacio_id, perfil_id) values (v_id, v_yo);

  return query select v_id, v_codigo, v_vence;
end;
$$;

create function public.unirse_espacio(p_codigo text)
returns uuid
language plpgsql security definer set search_path = ''
as $$
declare
  v_yo uuid := (select auth.uid());
  v_id uuid;
begin
  if v_yo is null then
    raise exception 'no_autenticado' using errcode = 'P0001';
  end if;
  if exists (select 1 from public.miembros m where m.perfil_id = v_yo) then
    raise exception 'ya_tiene_espacio' using errcode = 'P0001';
  end if;

  select e.id into v_id
  from public.espacios e
  where e.codigo_invitacion = upper(trim(p_codigo))
    and e.codigo_vence_en > now()
  for update;

  if v_id is null then
    raise exception 'codigo_invalido' using errcode = 'P0001';
  end if;

  insert into public.miembros (espacio_id, perfil_id) values (v_id, v_yo);

  -- Un solo uso: el código deja de servir cuando el espacio está completo.
  update public.espacios set codigo_invitacion = null, codigo_vence_en = null where id = v_id;

  return v_id;
end;
$$;

revoke execute on function public.crear_espacio(text) from public, anon;
revoke execute on function public.unirse_espacio(text) from public, anon;
grant execute on function public.crear_espacio(text) to authenticated;
grant execute on function public.unirse_espacio(text) to authenticated;
