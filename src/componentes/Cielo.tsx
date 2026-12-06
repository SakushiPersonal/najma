import { useState } from 'react'
import { con, type Textos } from '../i18n'
import { fechaLarga, type Recuerdo } from '../lib/citas'
import { diasDelMes, formaDelMes } from '../lib/constelacion'

type Props = {
  t: Textos
  recuerdos: Recuerdo[]
  semilla: number
  /** Día en curso para la pareja, como AAAA-MM-DD. */
  hoy: string
  idioma: string
  alAbrir: (r: Recuerdo) => void
}

const ANCHO = 350
const ALTO = 250
const MARGEN = 30
const dos = (n: number) => String(n).padStart(2, '0')

/**
 * El cielo de la pareja, una constelación por mes. Cada día con actividad es
 * una estrella unida a la anterior; los días sin actividad quedan como puntos
 * tenues, sin línea.
 */
export function Cielo({ t, recuerdos, semilla, hoy, idioma, alAbrir }: Props) {
  const mesActual = hoy.slice(0, 7)
  const [mesVisto, setMesVisto] = useState<string | null>(null)
  const visto = mesVisto ?? mesActual
  const anio = Number(visto.slice(0, 4))
  const mes = Number(visto.slice(5, 7))
  const primerMes = recuerdos[0]?.fecha.slice(0, 7) ?? mesActual

  const porFecha = new Map(recuerdos.map((r) => [r.fecha, r]))
  const forma = formaDelMes(semilla, anio, mes, ANCHO, ALTO, MARGEN)
  const dias = Array.from({ length: diasDelMes(anio, mes) }, (_, i) => {
    const fecha = `${visto}-${dos(i + 1)}`
    return { fecha, punto: forma[i], recuerdo: porFecha.get(fecha) }
  })
  const encendidos = dias.filter((d) => d.recuerdo)
  const trazo = encendidos.map((d) => `${d.punto.x.toFixed(1)},${d.punto.y.toFixed(1)}`).join(' ')

  const mesCrudo = new Intl.DateTimeFormat(idioma, { month: 'long', year: 'numeric', timeZone: 'UTC' }).format(
    new Date(Date.UTC(anio, mes - 1, 1)),
  )
  const nombreMes = mesCrudo.charAt(0).toUpperCase() + mesCrudo.slice(1)
  const cuenta =
    encendidos.length === 0 ? t.sinEstrellas : encendidos.length === 1 ? t.unaEstrella : con(t.estrellasMes, { n: String(encendidos.length) })

  function mover(delta: number) {
    const d = new Date(Date.UTC(anio, mes - 1 + delta, 1))
    setMesVisto(`${d.getUTCFullYear()}-${dos(d.getUTCMonth() + 1)}`)
  }

  return (
    <div className="cielo cielo--vivo">
      <div className="cielo__cabeza">
        <button type="button" className="cielo__flecha" aria-label={t.mesAnterior} disabled={visto <= primerMes} onClick={() => mover(-1)}>
          <svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.5" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true"><path d="M15 5l-7 7 7 7" /></svg>
        </button>
        <div className="grupo" style={{ gap: 0, textAlign: 'center' }}>
          <strong className="cielo__mes">{nombreMes}</strong>
          <span className="suave chico">{cuenta}</span>
        </div>
        <button type="button" className="cielo__flecha" aria-label={t.mesSiguiente} disabled={visto >= mesActual} onClick={() => mover(1)}>
          <svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.5" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true"><path d="M9 5l7 7-7 7" /></svg>
        </button>
      </div>

      <svg viewBox={`0 0 ${ANCHO} ${ALTO}`} role="group" aria-label={con(t.cieloAria, { mes: nombreMes, n: String(encendidos.length) })}>
        {encendidos.length > 1 && <polyline points={trazo} fill="none" stroke="var(--borde)" strokeWidth="1.5" />}
        {dias.map(({ fecha, punto, recuerdo }) => {
          const esHoy = fecha === hoy
          if (!recuerdo) {
            // Los días que aún no llegan no se dibujan.
            if (fecha > hoy) return null
            return esHoy ? (
              <circle key={fecha} cx={punto.x} cy={punto.y} r="7" fill="none" stroke="var(--acento)" strokeWidth="1.5" strokeDasharray="3 3">
                <title>{t.hoy}</title>
              </circle>
            ) : (
              <circle key={fecha} cx={punto.x} cy={punto.y} r="2" fill="var(--borde)">
                <title>{t.diaSinEstrella}</title>
              </circle>
            )
          }
          const radio = 3 + recuerdo.estrella_json.tam * 1.3
          return (
            <g
              key={fecha}
              className="estrella"
              role="button"
              tabIndex={0}
              aria-label={con(t.abrirRecuerdo, { fecha: fechaLarga(fecha, idioma) })}
              onClick={() => alAbrir(recuerdo)}
              onKeyDown={(e) => {
                if (e.key === 'Enter' || e.key === ' ') {
                  e.preventDefault()
                  alAbrir(recuerdo)
                }
              }}
            >
              {/* Zona de toque amplia alrededor de la estrella. */}
              <circle cx={punto.x} cy={punto.y} r="20" fill="transparent" />
              {esHoy && <circle cx={punto.x} cy={punto.y} r={radio + 6} fill="none" stroke="var(--acento)" strokeWidth="2" />}
              <circle cx={punto.x} cy={punto.y} r={radio} fill={esHoy ? 'var(--acento)' : 'var(--estrella)'} />
            </g>
          )
        })}
      </svg>

      <span className="cielo__pie suave chico">{recuerdos.length === 0 ? t.cieloVacio : t.tocaEstrella}</span>
    </div>
  )
}
