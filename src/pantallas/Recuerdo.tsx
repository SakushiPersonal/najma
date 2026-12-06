import { useState } from 'react'
import type { Textos } from '../i18n'
import { juegos } from '../juegos'
import { destacarActividad, fechaLarga, type Recuerdo as DatosRecuerdo } from '../lib/citas'

type Props = {
  t: Textos
  recuerdo: DatosRecuerdo
  yo: string
  nombrePareja: string
  idioma: string
  alCambiar: (destacados: number[]) => void
  alVolver: () => void
}

export function Recuerdo({ t, recuerdo, yo, nombrePareja, idioma, alCambiar, alVolver }: Props) {
  const [ocupado, setOcupado] = useState(false)
  const destacados = recuerdo.destacados ?? []

  async function alternar(indice: number) {
    setOcupado(true)
    try {
      alCambiar(await destacarActividad(recuerdo.id, indice, !destacados.includes(indice)))
    } catch {
      /* se queda como estaba; se puede volver a intentar */
    } finally {
      setOcupado(false)
    }
  }

  return (
    <main className="pantalla">
      <button type="button" className="texto" style={{ alignSelf: 'flex-start' }} onClick={alVolver}>
        {t.volverCielo}
      </button>

      <div className="grupo">
        <span className="etiqueta" style={{ color: 'var(--estrella)' }}>{t.estrellaDelDia}</span>
        <h1>{recuerdo.titulo ?? fechaLarga(recuerdo.fecha, idioma)}</h1>
      </div>

      {recuerdo.resumen_json.map((resumen, i) => {
        const Juego = juegos[String(resumen.juego)]
        if (!Juego) return null
        const activo = destacados.includes(i)
        return (
          <div key={i} className={`destacable${activo ? ' destacable--activo' : ''}`}>
            <Juego.Resumen t={t} resumen={resumen} yo={yo} nombrePareja={nombrePareja} idioma={idioma} />
            <button type="button" className="destacar" aria-pressed={activo} disabled={ocupado} onClick={() => void alternar(i)}>
              <svg width="14" height="14" viewBox="0 0 24 24" fill={activo ? 'currentColor' : 'none'} stroke="currentColor" strokeWidth="2" strokeLinejoin="round" aria-hidden="true">
                <path d="M12 3l2.7 5.6 6.1.8-4.5 4.3 1.1 6.1L12 16.9 6.6 19.8l1.1-6.1L3.2 9.4l6.1-.8z" />
              </svg>
              {activo ? t.destacado : t.destacar}
            </button>
          </div>
        )
      })}
    </main>
  )
}
