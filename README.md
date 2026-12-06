# Najma · nuestro cielo

Aplicación web para parejas a distancia. Juegan juntos en "citas" de varias rondas y cada cita
queda guardada como un recuerdo: una estrella nueva en el cielo de los dos.

Es una PWA: se abre desde un enlace, se puede instalar en el teléfono o el computador y no pasa
por las tiendas de aplicaciones.

## Estado

Semana 1 del MVP: base de datos, reglas de acceso, cuentas con correo y contraseña, e invitación
de la pareja por enlace o código. Todavía no hay citas ni juegos.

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
(`http://localhost:5173`) y la de producción a las URL de redirección. Sin eso los enlaces de
confirmación de cuenta y de recuperación de contraseña no vuelven a la app.

### Acceso con Google

1. Crea credenciales OAuth en Google Cloud y actívalas en Supabase, en Authentication → Providers → Google.
2. El botón se muestra por defecto. Para ocultarlo, pon `VITE_GOOGLE=0` en `.env.local`.

## Flujo de acceso

1. La pantalla de bienvenida presenta la app y ofrece crear cuenta o entrar.
2. La primera vez, cada persona confirma su perfil: nombre o apodo, fecha de nacimiento y,
   si quiere, sexo. El nombre viene rellenado desde el registro o desde la cuenta de Google.
3. Quien no tiene pareja conectada empieza un cielo y recibe un enlace de invitación
   (`/?invitacion=CÓDIGO`) y el código. Cada persona escribe solo su propio nombre.
4. Al crear una cuenta con correo, la app muestra una pantalla de espera hasta que se confirma
   el correo. Avanza sola si el enlace se abre en el mismo navegador; si se abre en otro
   dispositivo, basta tocar "Ya confirmé mi correo".
5. Quien abre el enlace de invitación ve quién lo invitó. Si no tiene sesión, crea su cuenta o entra; el código
   se conserva y al volver solo confirma que quiere unirse.

## Estructura

```
src/
  lib/         cliente de Supabase y tipos
  i18n/        textos en español e inglés
  pantallas/   Bienvenida, Acceso, EsperaCorreo, NuevaClave, ConfigurarPerfil, Emparejar, Inicio
supabase/
  migrations/  esquema de la base, en orden
```

## Base de datos

`supabase/migrations/` contiene el esquema en orden. Las funciones de emparejamiento son:

- `crear_espacio(p_nombre_pareja)` crea el espacio de la pareja y devuelve un código de 10
  caracteres, de un solo uso, válido por 48 horas.
- `unirse_espacio(p_codigo)` une la cuenta al espacio y anula el código.
- `renovar_codigo()` genera un código nuevo si el anterior venció.
- `ver_invitacion(p_codigo)` devuelve los nombres de quien invita y de la persona invitada. Es la
  única función que se puede llamar sin sesión.

Principios del esquema:

- Todo dato pertenece a un espacio de pareja con dos miembros como máximo.
- El cliente solo lee filas de su propio espacio.
- `rondas_estado` y `turnos` no se leen desde el cliente: guardan respuestas que aún no deben
  verse. Las escribe y las lee solo el servidor.

## Reglas de producto

- Los niveles subidos de tono de los juegos solo están disponibles para personas de 18 años o
  más, según la fecha de nacimiento del perfil. La comprobación se hará en el servidor.

## Convenciones

- Los nombres de tablas, funciones y componentes van en español.
- Los textos de la interfaz viven en `src/i18n`, nunca dentro de los componentes.
- El CSS usa propiedades lógicas (`inline`, `block`) para admitir escritura de derecha a izquierda.
