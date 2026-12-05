# Najma · nuestro cielo

Aplicación web para parejas a distancia. Juegan juntos en "citas" de varias rondas y cada cita
queda guardada como un recuerdo: una estrella nueva en el cielo de los dos.

Es una PWA: se abre desde un enlace, se puede instalar en el teléfono o el computador y no pasa
por las tiendas de aplicaciones.

## Estado

Semana 1 del MVP: base de datos, reglas de acceso, entrar con enlace mágico y emparejar con código.
Todavía no hay citas ni juegos.

## Stack

- React 19, Vite y TypeScript
- Supabase: autenticación, Postgres con seguridad a nivel de fila
- `vite-plugin-pwa` para la instalación y el service worker

## Cómo correrlo

```bash
npm install
cp .env.example .env.local   # y completa los dos valores
npm run dev
```

Los dos valores de `.env.local` son públicos por diseño. La protección de los datos está en las
reglas de la base, no en esconder la clave.

En Supabase, en Authentication → URL Configuration, agrega la dirección local
(`http://localhost:5173`) y la de producción a las URL de redirección. Sin eso el enlace mágico
no vuelve a la app.

## Estructura

```
src/
  lib/         cliente de Supabase y tipos
  i18n/        textos en español e inglés
  pantallas/   Entrar, Emparejar, Inicio
supabase/
  migrations/  esquema de la base, en orden
```

## Base de datos

`supabase/migrations/0001_base.sql` crea las tablas, las reglas de acceso y las dos funciones de
emparejamiento:

- `crear_espacio(p_nombre)` crea el espacio de la pareja y devuelve un código de 10 caracteres,
  de un solo uso, válido por 48 horas.
- `unirse_espacio(p_codigo)` une la cuenta al espacio y anula el código.

Principios del esquema:

- Todo dato pertenece a un espacio de pareja con dos miembros como máximo.
- El cliente solo lee filas de su propio espacio.
- `rondas_estado` y `turnos` no se leen desde el cliente: guardan respuestas que aún no deben
  verse. Las escribe y las lee solo el servidor.

## Convenciones

- Los nombres de tablas, funciones y componentes van en español.
- Los textos de la interfaz viven en `src/i18n`, nunca dentro de los componentes.
- El CSS usa propiedades lógicas (`inline`, `block`) para admitir escritura de derecha a izquierda.
