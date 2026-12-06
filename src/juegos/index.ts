import { preguntaDia } from './PreguntaDia'
import type { Juego } from './tipos'

/** Registro de juegos disponibles en el cliente, por id. */
export const juegos: Record<string, Juego> = {
  [preguntaDia.id]: preguntaDia,
}

/** Rondas que se abren al empezar una cita mientras no exista la pantalla para armarla. */
export const rondasPorDefecto = [preguntaDia.id]
