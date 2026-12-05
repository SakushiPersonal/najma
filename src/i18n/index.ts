import { en } from './en'
import { es, type Textos } from './es'

const idiomas: Record<string, Textos> = { es, en }

export function idiomaInicial(): string {
  const base = navigator.language.slice(0, 2).toLowerCase()
  return base in idiomas ? base : 'es'
}

export function textos(idioma: string): Textos {
  return idiomas[idioma] ?? es
}

export type { Textos }

/** Reemplaza marcadores como {nombre} dentro de un texto. */
export function con(texto: string, valores: Record<string, string>): string {
  return texto.replace(/\{(\w+)\}/g, (_todo, clave: string) => valores[clave] ?? '')
}
