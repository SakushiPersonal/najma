import { afinidad } from './Afinidad'
import { dibujoFrases } from './DibujoFrases'
import { dibujoMedias } from './DibujoMedias'
import { preguntaDia } from './PreguntaDia'
import { quiz } from './Quiz'
import { quizDia } from './QuizDia'
import type { Juego } from './tipos'
import { verdadReto } from './VerdadReto'

/** Juegos que se ofrecen en la sección de juegos, en orden. La pregunta y el quiz del día viven en el inicio. */
export const listaJuegos: Juego[] = [verdadReto, dibujoFrases, quiz, afinidad]

/**
 * Registro por id. Incluye juegos que ya no se ofrecen (dibujo a medias) para
 * que los recuerdos antiguos se sigan viendo.
 */
export const juegos: Record<string, Juego> = Object.fromEntries(
  [preguntaDia, quizDia, ...listaJuegos, dibujoMedias].map((j) => [j.id, j]),
)
