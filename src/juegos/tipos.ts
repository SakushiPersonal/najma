import type { ComponentType } from 'react'
import type { Textos } from '../i18n'

/** Lo que recibe la pantalla de una ronda en curso. */
export type PropsRonda = {
  t: Textos
  vista: Record<string, unknown>
  nombrePareja: string
  ocupado: boolean
  jugar: (turno: Record<string, unknown>) => void
}

/** Lo que recibe el fragmento de un juego dentro de un recuerdo. */
export type PropsResumen = {
  t: Textos
  resumen: Record<string, unknown>
  yo: string
  nombrePareja: string
  idioma: string
}

/**
 * Un juego en el cliente. Las reglas viven en el servidor; aquí solo está
 * cómo se muestra una ronda y cómo se ve dentro de un recuerdo.
 */
export type Juego = {
  id: string
  nombre: (t: Textos) => string
  Ronda: ComponentType<PropsRonda>
  Resumen: ComponentType<PropsResumen>
}
