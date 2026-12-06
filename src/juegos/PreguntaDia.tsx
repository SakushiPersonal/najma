// Un juego agrupa sus dos componentes y su descripción en un solo archivo.
/* oxlint-disable react/only-export-components */
import { useState, type FormEvent } from 'react'
import { con } from '../i18n'
import type { Juego, PropsResumen, PropsRonda } from './tipos'

type Vista = {
  pregunta: string
  mi_respuesta: string | null
  pareja_respondio: boolean
  respuesta_pareja: string | null
}

function Ronda({ t, vista, terminada, nombrePareja, ocupado, jugar }: PropsRonda) {
  const v = vista as Vista
  const [texto, setTexto] = useState('')

  function enviar(e: FormEvent) {
    e.preventDefault()
    if (texto.trim()) jugar({ texto })
  }

  return (
    <>
      <div className="grupo">
        <span className="etiqueta">{t.juegoPreguntaDia}</span>
        <h1 className="pregunta">{v.pregunta}</h1>
      </div>

      {v.mi_respuesta == null ? (
        <form className="tarjeta" onSubmit={enviar}>
          {v.pareja_respondio && <p className="aviso">{con(t.parejaYaRespondio, { nombre: nombrePareja })}</p>}
          <div className="grupo">
            <label htmlFor="respuesta">{t.tuRespuesta}</label>
            <textarea id="respuesta" required rows={4} maxLength={1000} value={texto} onChange={(e) => setTexto(e.target.value)} />
          </div>
          <button type="submit" disabled={ocupado || !texto.trim()}>{t.enviar}</button>
          {!v.pareja_respondio && <p className="suave chico">{t.ocultaHasta}</p>}
        </form>
      ) : (
        <>
          <section className="tarjeta">
            <span className="etiqueta">{t.tu}</span>
            <p className="respuesta">{v.mi_respuesta}</p>
          </section>
          {terminada && v.respuesta_pareja != null ? (
            <section className="tarjeta invitacion">
              <span className="etiqueta">{nombrePareja}</span>
              <p className="respuesta">{v.respuesta_pareja}</p>
            </section>
          ) : (
            <p className="aviso" role="status">{con(t.esperandoRespuesta, { nombre: nombrePareja })}</p>
          )}
        </>
      )}
    </>
  )
}

type DatosResumen = { pregunta: Record<string, string>; respuestas: Record<string, string> }

function Resumen({ t, resumen, yo, nombrePareja, idioma }: PropsResumen) {
  const r = resumen as DatosResumen
  const pregunta = r.pregunta[idioma] ?? r.pregunta.es ?? Object.values(r.pregunta)[0]
  const mia = r.respuestas[yo]
  const otra = Object.entries(r.respuestas).find(([id]) => id !== yo)?.[1]

  return (
    <section className="tarjeta">
      <span className="etiqueta">{t.juegoPreguntaDia}</span>
      <h2 className="pregunta">{pregunta}</h2>
      {mia != null && (
        <div className="grupo">
          <span className="suave chico">{t.tu}</span>
          <p className="respuesta">{mia}</p>
        </div>
      )}
      {otra != null && (
        <div className="grupo">
          <span className="suave chico">{nombrePareja}</span>
          <p className="respuesta">{otra}</p>
        </div>
      )}
    </section>
  )
}

export const preguntaDia: Juego = {
  id: 'pregunta_dia',
  nombre: (t) => t.juegoPreguntaDia,
  descripcion: (t) => t.descPreguntaDia,
  Ronda,
  Resumen,
}
