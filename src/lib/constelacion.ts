export type Punto = { x: number; y: number }

/** Generador de números al azar repetible: la misma semilla da siempre la misma serie. */
function azar(semilla: number): () => number {
  let a = semilla >>> 0
  return () => {
    a = (a + 0x6d2b79f5) | 0
    let t = Math.imul(a ^ (a >>> 15), 1 | a)
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296
  }
}

export function diasDelMes(anio: number, mes: number): number {
  return new Date(anio, mes, 0).getDate()
}

/**
 * Forma de la constelación de un mes (versión 1): un camino que serpentea, con
 * un punto por cada día. Depende solo de la semilla de la pareja y del mes, así
 * que cada pareja tiene una figura distinta cada mes y siempre la misma.
 *
 * Si algún día cambia el algoritmo, debe hacerse como versión nueva para que
 * los meses ya vividos conserven su forma (ver `estrella_json.v`).
 *
 * Devuelve las posiciones dentro de un rectángulo de `ancho` por `alto`.
 */
export function formaDelMes(semilla: number, anio: number, mes: number, ancho: number, alto: number, margen: number): Punto[] {
  const dias = diasDelMes(anio, mes)
  const r = azar(semilla * 31 + anio * 12 + mes)
  const giro = (r() - 0.5) * 0.5
  let angulo = r() * Math.PI * 2
  let x = 0
  let y = 0
  const crudos: Punto[] = []
  for (let d = 0; d < dias; d++) {
    crudos.push({ x, y })
    angulo += giro + (r() - 0.5) * 1.9
    const paso = 0.8 + r() * 0.5
    x += Math.cos(angulo) * paso
    y += Math.sin(angulo) * paso
  }

  // Se ajusta al rectángulo conservando las proporciones.
  const xs = crudos.map((p) => p.x)
  const ys = crudos.map((p) => p.y)
  const minX = Math.min(...xs)
  const minY = Math.min(...ys)
  const anchoCrudo = Math.max(...xs) - minX || 1
  const altoCrudo = Math.max(...ys) - minY || 1
  const escala = Math.min((ancho - margen * 2) / anchoCrudo, (alto - margen * 2) / altoCrudo)
  const sobraX = (ancho - anchoCrudo * escala) / 2
  const sobraY = (alto - altoCrudo * escala) / 2
  return crudos.map((p) => ({ x: sobraX + (p.x - minX) * escala, y: sobraY + (p.y - minY) * escala }))
}
