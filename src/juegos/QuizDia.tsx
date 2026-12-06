// Un juego agrupa sus dos componentes y su descripción en un solo archivo.
/* oxlint-disable react/only-export-components */
import { useState } from 'react'
import { con, type Textos } from '../i18n'
import type { Juego, PropsResumen, PropsRonda } from './tipos'

type Pregunta = { pregunta: string; opciones: string[] }
type Vista = { tema: string | null; preguntas: Pregunta[]; respondi: boolean; mias: number[] | null; suyas: number[] | null; match: number | null }

function Resultado({ t, tema, preguntas, mias, suyas, match, nombrePareja }: { t: Textos; tema: string | null; preguntas: Pregunta[]; mias: number[]; suyas: number[]; match: number; nombrePareja: string }) {
  return (
    <>
      <section className="tarjeta invitacion">
        <span className="etiqueta">{tema ? con(t.quizTema, { tema }) : t.quizHoy}</span>
        <h2>{con(t.matchPct, { n: String(match) })}</h2>
      </section>
      <section className="tarjeta">
        {preguntas.map((p, i) => (
          <div className="grupo" key={i}>
            <strong>{p.pregunta}</strong>
            <div className="par">
              {p.opciones.map((opcion, k) => {
                const quienes = [mias[i] === k ? t.tu : null, suyas[i] === k ? nombrePareja : null].filter(Boolean)
                return (
                  <div key={k} className={`eleccion${quienes.length ? ' eleccion--elegida' : ''}${quienes.length === 2 ? ' eleccion--ambos' : ''}`}>
                    <span>{opcion}</span>
                    <span className="eleccion__quien">{quienes.join(' · ')}</span>
                  </div>
                )
              })}
            </div>
          </div>
        ))}
      </section>
    </>
  )
}

function Ronda({ t, vista, nombrePareja, ocupado, jugar }: PropsRonda) {
  const v = vista as Vista
  const [valores, setValores] = useState<(number | null)[]>(() => v.preguntas.map(() => null))

  if (v.mias && v.suyas && v.match != null) {
    return <Resultado t={t} tema={v.tema} preguntas={v.preguntas} mias={v.mias} suyas={v.suyas} match={v.match} nombrePareja={nombrePareja} />
  }
  if (v.respondi) {
    return (
      <>
        <span className="etiqueta">{t.quizHoy}</span>
        <p className="aviso" role="status">{con(t.quizDiaEsperando, { nombre: nombrePareja })}</p>
      </>
    )
  }
  return (
    <>
      <div className="grupo">
        <span className="etiqueta">{t.quizHoy}</span>
        {v.tema && <h1>{v.tema}</h1>}
      </div>
      {v.preguntas.map((p, i) => (
        <section className="tarjeta" key={i}>
          <strong>{p.pregunta}</strong>
          <div className="par">
            {p.opciones.map((opcion, k) => (
              <button type="button" key={k} className="opcion" aria-pressed={valores[i] === k} onClick={() => setValores(valores.map((x, j) => (j === i ? k : x)))}>
                {opcion}
              </button>
            ))}
          </div>
        </section>
      ))}
      <button type="button" disabled={ocupado || valores.includes(null)} onClick={() => jugar({ respuestas: valores })}>{t.quizEnviar}</button>
    </>
  )
}

type DatosResumen = { tema?: Record<string, string> | null; match: number; preguntas: Record<string, string>[]; respuestas: Record<string, number[]> }

function Resumen({ t, resumen, yo, nombrePareja, idioma }: PropsResumen) {
  const r = resumen as DatosResumen
  const otro = Object.keys(r.respuestas).find((id) => id !== yo)
  const preguntas = r.preguntas.map((textos) => {
    const partes = (textos[idioma] ?? textos.es ?? Object.values(textos)[0]).split('|')
    return { pregunta: partes[0], opciones: partes.slice(1, 3) }
  })
  return <Resultado t={t} tema={r.tema?.[idioma] ?? r.tema?.es ?? null} preguntas={preguntas} mias={r.respuestas[yo] ?? []} suyas={otro ? r.respuestas[otro] : []} match={r.match} nombrePareja={nombrePareja} />
}

export const quizDia: Juego = {
  id: 'quiz_dia',
  nombre: (t) => t.quizHoy,
  descripcion: (t) => t.quizHoy,
  Ronda,
  Resumen,
}
