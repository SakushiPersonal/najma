import { dibujoMedias } from './DibujoMedias'
import { preguntaDia } from './PreguntaDia'
import { quiz } from './Quiz'
import type { Juego } from './tipos'
import { verdadReto } from './VerdadReto'

/** Juegos disponibles, en el orden en que se ofrecen al armar una cita. */
export const listaJuegos: Juego[] = [preguntaDia, verdadReto, dibujoMedias, quiz]

/** Registro por id. */
export const juegos: Record<string, Juego> = Object.fromEntries(listaJuegos.map((j) => [j.id, j]))
