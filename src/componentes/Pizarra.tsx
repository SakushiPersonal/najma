import { useRef, useState, type PointerEvent } from 'react'
import type { Textos } from '../i18n'

/** Un trazo con color y grosor. `p` es una lista plana de coordenadas x,y entre 0 y 1000. */
export type TrazoColor = { c: number; w: number; p: number[] }

const LADO = 1000
const PASO_MINIMO = 8
const MAX_TRAZOS = 300
const MAX_PUNTOS_TRAZO = 600
const MAX_PUNTOS_TOTAL = 9000

/**
 * Paleta fija: lo que se guarda es el índice, así que los colores existentes no
 * se pueden reordenar ni quitar. Los nuevos se agregan al final (el servidor
 * acepta hasta el índice 15).
 */
const PALETA = [
  '#101329', '#c2452f', '#e08a1e', '#e6c229', '#2e9e6a', '#2f6fd0', '#8a4fd3', '#f3f1ff',
  '#f6d2b8', '#d9a074', '#8d5a3b', '#ee7fb0',
]
const BORRADOR = 7
/** Orden en que se muestran: tinta, tonos de piel, colores y, al final, el borrador. */
const ORDEN_VISIBLE = [0, 10, 9, 8, 1, 11, 2, 3, 4, 5, 6, BORRADOR]
// El servidor acepta hasta cuatro grosores; por ahora la pizarra ofrece tres.
const GROSORES = [8, 18, 40]

function Trazos({ trazos }: { trazos: TrazoColor[] }) {
  return (
    <g fill="none" strokeLinecap="round" strokeLinejoin="round">
      {trazos.map((trazo, i) => {
        const color = PALETA[trazo.c] ?? PALETA[0]
        const grosor = GROSORES[trazo.w - 1] ?? GROSORES[0]
        return trazo.p.length <= 2 ? (
          <circle key={i} cx={trazo.p[0]} cy={trazo.p[1]} r={grosor / 2} fill={color} />
        ) : (
          <polyline key={i} points={trazo.p.join(' ')} stroke={color} strokeWidth={grosor} />
        )
      })}
    </g>
  )
}

/** Dibujo terminado, sin edición. */
export function Lamina({ trazos, etiqueta }: { trazos: TrazoColor[]; etiqueta: string }) {
  return (
    <svg className="lienzo" viewBox={`0 0 ${LADO} ${LADO}`} role="img" aria-label={etiqueta}>
      <Trazos trazos={trazos} />
    </svg>
  )
}

type Props = { t: Textos; trazos: TrazoColor[]; alCambiar: (trazos: TrazoColor[]) => void }

/** Pizarra para dibujar con el dedo, el lápiz o el ratón, con colores, grosores y borrador. */
export function Pizarra({ t, trazos, alCambiar }: Props) {
  const svg = useRef<SVGSVGElement>(null)
  const [color, setColor] = useState(0)
  const [grosor, setGrosor] = useState(2)
  const [actual, setActual] = useState<TrazoColor | null>(null)
  const puntosUsados = trazos.reduce((suma, x) => suma + x.p.length / 2, 0)

  function punto(e: PointerEvent): [number, number] {
    const caja = svg.current!.getBoundingClientRect()
    const acotar = (v: number) => Math.max(0, Math.min(LADO, Math.round(v)))
    return [acotar(((e.clientX - caja.left) / caja.width) * LADO), acotar(((e.clientY - caja.top) / caja.height) * LADO)]
  }

  function empezar(e: PointerEvent<SVGSVGElement>) {
    if (trazos.length >= MAX_TRAZOS || puntosUsados >= MAX_PUNTOS_TOTAL) return
    e.currentTarget.setPointerCapture(e.pointerId)
    setActual({ c: color, w: grosor, p: punto(e) })
  }

  function mover(e: PointerEvent<SVGSVGElement>) {
    if (!actual) return
    const n = actual.p.length
    if (n / 2 >= MAX_PUNTOS_TRAZO || puntosUsados + n / 2 >= MAX_PUNTOS_TOTAL) return
    const [x, y] = punto(e)
    const dx = x - actual.p[n - 2]
    const dy = y - actual.p[n - 1]
    if (dx * dx + dy * dy < PASO_MINIMO * PASO_MINIMO) return
    setActual({ ...actual, p: [...actual.p, x, y] })
  }

  function terminar() {
    if (!actual) return
    alCambiar([...trazos, actual])
    setActual(null)
  }

  return (
    <div className="grupo">
      <svg
        ref={svg}
        className="lienzo lienzo--editable"
        viewBox={`0 0 ${LADO} ${LADO}`}
        role="img"
        aria-label={t.lienzo}
        onPointerDown={empezar}
        onPointerMove={mover}
        onPointerUp={terminar}
        onPointerCancel={terminar}
      >
        <Trazos trazos={actual ? [...trazos, actual] : trazos} />
      </svg>

      <div className="paleta" role="group" aria-label={t.colores}>
        {ORDEN_VISIBLE.map((i, posicion) => (
          <button
            type="button"
            key={i}
            className="paleta__color"
            aria-label={i === BORRADOR ? t.borrador : `${t.color} ${posicion + 1}`}
            aria-pressed={color === i}
            style={{ background: PALETA[i] }}
            onClick={() => setColor(i)}
          >
            {i === BORRADOR && (
              <svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="#101329" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true">
                <path d="M7 21h10M5 13l8-8 6 6-8 8H7z" />
              </svg>
            )}
          </button>
        ))}
      </div>

      <div className="fila">
        <div className="paleta" role="group" aria-label={t.grosor}>
          {GROSORES.map((px, i) => (
            <button type="button" key={px} className="paleta__grosor" aria-label={`${t.grosor} ${i + 1}`} aria-pressed={grosor === i + 1} onClick={() => setGrosor(i + 1)}>
              <span style={{ inlineSize: 6 + i * 7, blockSize: 6 + i * 7 }} />
            </button>
          ))}
        </div>
        <div className="paleta">
          <button type="button" className="secundario chico" disabled={trazos.length === 0} onClick={() => alCambiar(trazos.slice(0, -1))}>{t.deshacer}</button>
          <button type="button" className="secundario chico" disabled={trazos.length === 0} onClick={() => alCambiar([])}>{t.borrarTodo}</button>
        </div>
      </div>
    </div>
  )
}
