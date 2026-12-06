import { ErrorCita } from './citas'
import { supabase } from './supabase'

export type PreguntaHoy = {
  /** Día en curso para la pareja, como AAAA-MM-DD. */
  fecha: string
  /** Momento en que cambia el día. */
  cambia_en: string
  completa: boolean
  recuerdo_id: string | null
  vista: Record<string, unknown>
  /** Pregunta de ayer que la pareja respondió y esta persona todavía no. */
  pendiente: { fecha: string; vista: Record<string, unknown> } | null
  /** Quiz del día: preguntas de dos opciones. */
  quiz: {
    completa: boolean
    vista: Record<string, unknown>
    pendiente: { fecha: string; vista: Record<string, unknown> } | null
  }
}

async function llamar(funcion: string, args?: Record<string, unknown>): Promise<PreguntaHoy | null> {
  const { data, error } = await supabase.rpc(funcion, args)
  if (error) throw new ErrorCita(/^[a-z_]+$/.test(error.message) ? error.message : 'error')
  return (data as PreguntaHoy | null) ?? null
}

export const preguntaDeHoy = () => llamar('pregunta_de_hoy')

/** Sin fecha responde la de hoy; con fecha, la que quedó pendiente de ayer. */
export const responderPregunta = (texto: string, fecha?: string) =>
  llamar('responder_pregunta', fecha ? { p_texto: texto, p_fecha: fecha } : { p_texto: texto })

export const responderQuiz = (respuestas: number[], fecha?: string) =>
  llamar('responder_quiz', fecha ? { p_respuestas: respuestas, p_fecha: fecha } : { p_respuestas: respuestas })

/** Fecha local del dispositivo, usada solo mientras el servidor no responde. */
export function fechaLocal(): string {
  const d = new Date()
  return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`
}
