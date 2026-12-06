-- Najma · migración 0003: datos del perfil inicial

alter table public.perfiles
  add column fecha_nacimiento date check (fecha_nacimiento >= date '1900-01-01'),
  add column sexo text check (sexo in ('mujer', 'hombre', 'otro', 'prefiero_no_decir')),
  -- Nulo mientras la persona no haya pasado por la pantalla de perfil inicial.
  add column configurado_en timestamptz;

alter table public.perfiles
  add constraint perfiles_nombre_largo check (nombre is null or char_length(nombre) between 1 and 40);
