# Najma · nuestro cielo

Aplicación web para parejas a distancia. Juegan juntos en "citas" de varias rondas y cada cita
queda guardada como un recuerdo: una estrella nueva en el cielo de los dos.

Es una PWA: se abre desde un enlace, se puede instalar en el teléfono o el computador y no pasa
por las tiendas de aplicaciones.

## Estado

El día es la unidad: cada día tiene una estrella que se enciende con la primera actividad que la
pareja completa (la pregunta del día o una partida) y va sumando lo que hagan. Las estrellas de
un mes forman una constelación con forma propia para cada pareja. La pregunta del día vive en el
inicio; en la sección de juegos están verdad o reto (por turnos, con calificaciones y desglose),
frases dibujadas (cada uno dibuja la frase del otro, con pizarra de colores) y el quiz de
conocerse, además de afinidad (preguntas de formatos variados). Cada actividad se puede destacar
como momento, hay una pantalla de ajustes y los turnos escritos sin conexión se reintentan solos.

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
  lib/         cliente de Supabase, tipos y llamadas del motor de citas
  i18n/        textos en español e inglés
  juegos/      un archivo por juego: cómo se ve su ronda y su parte del recuerdo
  componentes/ piezas compartidas (cielo, pizarra de dibujo, selector de fecha)
  pantallas/   Bienvenida, Acceso, EsperaCorreo, NuevaClave, ConfigurarPerfil, Emparejar,
               Inicio, PreguntaDelDia, Juegos, Cita, Recuerdo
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

## Citas y juegos

Las reglas de los juegos corren en la base de datos, no en el navegador. Así las respuestas
ocultas nunca llegan al cliente antes de tiempo y los turnos simultáneos quedan ordenados.

El cliente usa cuatro funciones:

- `abrir_cita(p_rondas)` crea la cita a partir de una lista de 1 a 4 rondas, cada una con su juego
  y su configuración opcional: `[{"juego": "verdad_reto", "config": {"nivel": 2}}]`.
- `ver_cita(p_cita)` devuelve una partida como la puede ver quien pregunta.
- `partidas_abiertas()` devuelve todas las partidas sin terminar del espacio. Puede haber varias a
  la vez (hasta seis); el inicio las lista como pendientes.
- `jugar_turno(p_ronda, p_turno)` aplica un turno. Al terminar la última ronda la cita se cierra sola.
- `cerrar_cita(p_cita)` guarda lo jugado hasta ahí; si no se jugó nada, cancela la cita.

La tabla `citas` representa partidas de juego. Al cerrarse, una partida suma su resumen al
recuerdo del día (`recuerdos`, uno por espacio y fecha).

### El día y el cielo

- El día cambia a medianoche en la zona horaria del espacio, más `espacios.cambio_dia_hora`.
- `pregunta_de_hoy()` devuelve la pregunta del día y, si corresponde, la de ayer que la pareja
  ya respondió. `responder_pregunta(p_texto, p_fecha)` guarda la respuesta.
- La forma de la constelación de cada mes se calcula en el cliente (`src/lib/constelacion.ts`) a
  partir de la semilla de la pareja y del mes, con tantos puntos como días tenga el mes. Los días
  sin recuerdo se dibujan como puntos tenues, sin línea.

El cliente se entera de los cambios por Supabase Realtime sobre `citas`, `rondas` y `recuerdos`.
El aviso no trae datos: al recibirlo, la app vuelve a llamar a `ver_cita`. Si el aviso no llega,
una consulta periódica hace de respaldo.

### Cierre del MVP

- **Afinidad** (`afinidad`): seis preguntas de formatos distintos (sí/no, opción, escala 1 a 5, texto). En las de sí/no solo se revela lo que ambos quieren. Las cartas guardan pregunta y opciones separadas por `|`.
- **Momentos destacados**: `destacar_actividad(p_recuerdo, p_indice, p_activo)` marca una actividad del día; los índices quedan en `recuerdos.destacados`.
- **Ajustes**: nombre, idioma y hora de cambio del día (`configurar_espacio`, vale para los dos).
- **Sin conexión**: una banda avisa cuando no hay red; un turno enviado sin red queda en espera y se reintenta solo al volver (mientras la pantalla de la partida siga abierta).

- **Quiz del día** (`quiz_dia`): junto a la pregunta de texto, cada día sale una temática (`temas_quiz`) y cinco preguntas de dos opciones de su pool (`pregunta|A|B` en `cartas`, con el tema en `tipo`); el tema rota para no repetirse hasta pasar por todos. `pregunta_de_hoy()` lo trae en `quiz` y se responde con `responder_quiz(p_respuestas, p_fecha)`; al completarlo los dos se ve quién eligió qué y el porcentaje de coincidencia. Estado privado en `quiz_diarios`.
- **Foto y menú de perfil**: `perfiles.avatar` guarda la ruta en el bucket público `avatares` (cada persona solo escribe en su carpeta). La foto se recorta a 320 px en el dispositivo antes de subir. El menú de la cabecera lleva a configuración y cierre de sesión.

### Agregar un juego

1. En una migración, crea sus funciones en el esquema `privado`: `<juego>_crear`,
   `<juego>_aplicar`, `<juego>_terminada`, `<juego>_vista` y `<juego>_resumir`. La vista debe
   incluir `me_toca`. Si al terminar la ronda hay algo más que hacer (sumar al marcador, por
   ejemplo), agrega `<juego>_al_terminar`.
2. Agrega una rama en cada despachador (`juego_crear`, `juego_aplicar`, `juego_terminada`,
   `juego_vista`, `juego_resumir`, `juego_al_terminar`) y en `juego_familia`.
3. Carga sus cartas en `cartas`, con una `clave` compartida entre idiomas.
4. En `src/juegos/`, crea el archivo con sus componentes `Ronda` y `Resumen` y regístralo en
   `src/juegos/index.ts`.

## Reglas de producto

- Los niveles subidos de tono de los juegos solo están disponibles para personas de 18 años o
  más, según la fecha de nacimiento del perfil. La comprobación se hará en el servidor.

## Convenciones

- Los nombres de tablas, funciones y componentes van en español.
- Los textos de la interfaz viven en `src/i18n`, nunca dentro de los componentes.
- El CSS usa propiedades lógicas (`inline`, `block`) para admitir escritura de derecha a izquierda.
