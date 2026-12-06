import { useState } from 'react'
import type { Textos } from '../i18n'
import { juegos } from '../juegos'
import { fechaLarga } from '../lib/citas'

type Props = {
  t: Textos
  fecha: string
  vista: Record<string, unknown>
  completa: boolean
  yo: string
  nombrePareja: string
  idioma: string
  alResponder: (texto: string) => Promise<void>
  alVolver: () => void
}

/** La pregunta del día, o la que quedó pendiente de ayer. */
export function PreguntaDelDia({ t, fecha, vista, completa, yo, nombrePareja, idioma, alResponder, alVolver }: Props) {
  const [ocupado, setOcupado] = useState(false)
  const [error, setError] = useState(false)
  const Ronda = juegos.pregunta_dia.Ronda

  async function jugar(turno: Record<string, unknown>) {
    setOcupado(true)
    setError(false)
    try {
      await alResponder(String(turno.texto ?? ''))
    } catch {
      setError(true)
    } finally {
      setOcupado(false)
    }
  }

  return (
    <main className="pantalla">
      <div className="fila">
        <button type="button" className="texto" onClick={alVolver}>{t.volver}</button>
        <span className="chico suave">{fechaLarga(fecha, idioma)}</span>
      </div>
      <Ronda t={t} rondaId={fecha} vista={vista} terminada={completa} yo={yo} nombrePareja={nombrePareja} ocupado={ocupado} jugar={(turno) => void jugar(turno)} />
      {error && <p className="error" role="alert">{t.errorGenerico}</p>}
    </main>
  )
}
