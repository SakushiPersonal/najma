import { con, type Textos } from '../i18n'
import { fechaLarga, type Recuerdo } from '../lib/citas'

type Props = { t: Textos; recuerdos: Recuerdo[]; idioma: string; alAbrir: (r: Recuerdo) => void }

const ANCHO = 350
const ALTO = 260
const MARGEN = 34

/** El cielo de la pareja: una estrella por recuerdo, en la posición con la que nació. */
export function Cielo({ t, recuerdos, idioma, alAbrir }: Props) {
  if (recuerdos.length === 0) {
    return (
      <div className="cielo">
        <p className="suave">{t.cieloVacio}</p>
      </div>
    )
  }

  // Las posiciones están en unidades propias; el dibujo se aleja a medida que el cielo crece.
  const alcance = Math.max(1.6, ...recuerdos.map((r) => Math.max(Math.abs(r.estrella_json.x), Math.abs(r.estrella_json.y))))
  const escala = Math.min(ANCHO, ALTO) / 2 - MARGEN
  const px = (x: number) => ANCHO / 2 + (x / alcance) * escala * (ANCHO / ALTO)
  const py = (y: number) => ALTO / 2 + (y / alcance) * escala
  const orden = [...recuerdos].sort((a, b) => a.estrella_json.n - b.estrella_json.n)
  const ultima = orden[orden.length - 1]
  const trazo = orden.map((r) => `${px(r.estrella_json.x).toFixed(1)},${py(r.estrella_json.y).toFixed(1)}`).join(' ')

  return (
    <div className="cielo cielo--vivo">
      <svg viewBox={`0 0 ${ANCHO} ${ALTO}`} role="group" aria-label={con(t.cieloAria, { n: String(recuerdos.length) })}>
        {orden.length > 1 && <polyline points={trazo} fill="none" stroke="var(--borde)" strokeWidth="1.5" />}
        {orden.map((r) => {
          const x = px(r.estrella_json.x)
          const y = py(r.estrella_json.y)
          const radio = 3 + r.estrella_json.tam * 1.2
          const esUltima = r.id === ultima.id
          return (
            <g
              key={r.id}
              className="estrella"
              role="button"
              tabIndex={0}
              aria-label={con(t.abrirRecuerdo, { fecha: fechaLarga(r.fecha, idioma) })}
              onClick={() => alAbrir(r)}
              onKeyDown={(e) => {
                if (e.key === 'Enter' || e.key === ' ') {
                  e.preventDefault()
                  alAbrir(r)
                }
              }}
            >
              {/* Zona de toque amplia alrededor de la estrella. */}
              <circle cx={x} cy={y} r="22" fill="transparent" />
              {esUltima && <circle cx={x} cy={y} r={radio + 7} fill="none" stroke="var(--acento)" strokeWidth="2" />}
              <circle cx={x} cy={y} r={radio} fill={esUltima ? 'var(--acento)' : 'var(--estrella)'} />
            </g>
          )
        })}
      </svg>
      <span className="cielo__pie suave chico">{t.tocaEstrella}</span>
    </div>
  )
}
