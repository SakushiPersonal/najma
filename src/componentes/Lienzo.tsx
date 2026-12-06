import { useRef, useState, type PointerEvent } from 'react'

/** Un trazo es una lista plana de coordenadas x,y entre 0 y 1000. */
export type Trazo = number[]

const LADO = 1000
const PASO_MINIMO = 8
const MAX_TRAZOS = 300
const MAX_PUNTOS_TRAZO = 600
const MAX_PUNTOS_TOTAL = 9000

export const TINTA_PRIMERO = '#101329'
export const TINTA_SEGUNDO = '#c2452f'

function Capa({ trazos, color }: { trazos: Trazo[]; color: string }) {
  return (
    <g fill="none" stroke={color} strokeWidth="10" strokeLinecap="round" strokeLinejoin="round">
      {trazos.map((trazo, i) =>
        trazo.length <= 2 ? (
          <circle key={i} cx={trazo[0]} cy={trazo[1]} r="6" fill={color} stroke="none" />
        ) : (
          <polyline key={i} points={trazo.join(' ')} />
        ),
      )}
    </g>
  )
}

/** Dibujo terminado o en espera, sin edición. */
export function Dibujo({ capas, etiqueta }: { capas: Trazo[][]; etiqueta: string }) {
  return (
    <svg className="lienzo" viewBox={`0 0 ${LADO} ${LADO}`} role="img" aria-label={etiqueta}>
      {capas[0] && <Capa trazos={capas[0]} color={TINTA_PRIMERO} />}
      {capas[1] && <Capa trazos={capas[1]} color={TINTA_SEGUNDO} />}
    </svg>
  )
}

type Props = {
  /** Lo que ya dibujó la otra persona, si le tocó empezar. */
  base: Trazo[] | null
  trazos: Trazo[]
  alCambiar: (trazos: Trazo[]) => void
  etiqueta: string
}

/** Lienzo editable con el dedo, el lápiz o el ratón. */
export function Lienzo({ base, trazos, alCambiar, etiqueta }: Props) {
  const svg = useRef<SVGSVGElement>(null)
  const [actual, setActual] = useState<Trazo | null>(null)
  const color = base ? TINTA_SEGUNDO : TINTA_PRIMERO
  const puntosUsados = trazos.reduce((suma, t) => suma + t.length / 2, 0)

  function punto(e: PointerEvent): [number, number] {
    const caja = svg.current!.getBoundingClientRect()
    const acotar = (v: number) => Math.max(0, Math.min(LADO, Math.round(v)))
    return [acotar(((e.clientX - caja.left) / caja.width) * LADO), acotar(((e.clientY - caja.top) / caja.height) * LADO)]
  }

  function empezar(e: PointerEvent<SVGSVGElement>) {
    if (trazos.length >= MAX_TRAZOS || puntosUsados >= MAX_PUNTOS_TOTAL) return
    e.currentTarget.setPointerCapture(e.pointerId)
    setActual(punto(e))
  }

  function mover(e: PointerEvent<SVGSVGElement>) {
    if (!actual) return
    if (actual.length / 2 >= MAX_PUNTOS_TRAZO || puntosUsados + actual.length / 2 >= MAX_PUNTOS_TOTAL) return
    const [x, y] = punto(e)
    const dx = x - actual[actual.length - 2]
    const dy = y - actual[actual.length - 1]
    if (dx * dx + dy * dy < PASO_MINIMO * PASO_MINIMO) return
    setActual([...actual, x, y])
  }

  function terminar() {
    if (!actual) return
    alCambiar([...trazos, actual])
    setActual(null)
  }

  return (
    <svg
      ref={svg}
      className="lienzo lienzo--editable"
      viewBox={`0 0 ${LADO} ${LADO}`}
      role="img"
      aria-label={etiqueta}
      onPointerDown={empezar}
      onPointerMove={mover}
      onPointerUp={terminar}
      onPointerCancel={terminar}
    >
      {base && <Capa trazos={base} color={TINTA_PRIMERO} />}
      <Capa trazos={actual ? [...trazos, actual] : trazos} color={color} />
    </svg>
  )
}
