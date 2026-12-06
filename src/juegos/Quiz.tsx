// Un juego agrupa sus dos componentes y su descripción en un solo archivo.
/* oxlint-disable react/only-export-components */
import { useState } from 'react'
import { con, type Textos } from '../i18n'
import type { Juego, PropsResumen, PropsRonda } from './tipos'

type Opciones = [string, string]
type Resultado = {
  mias: number[]
  suyas: number[]
  mi_apuesta: number[]
  puntos: { yo: number; pareja: number }
  marcador: { yo: number; pareja: number }
}
type Vista = { preguntas: Opciones[]; respondi: boolean; resultado: Resultado | null }

function Tablero({ t, preguntas, resultado, nombrePareja }: { t: Textos; preguntas: Opciones[]; resultado: Resultado; nombrePareja: string }) {
  const { puntos, marcador } = resultado
  const veredicto =
    puntos.yo > puntos.pareja ? t.quizGanaste : puntos.yo < puntos.pareja ? con(t.quizPerdiste, { nombre: nombrePareja }) : t.quizEmpate
  return (
    <>
      <section className="tarjeta invitacion">
        <span className="etiqueta">{t.juegoQuiz}</span>
        <h2>{veredicto}</h2>
        <p>{con(t.quizPuntos, { yo: String(puntos.yo), nombre: nombrePareja, pareja: String(puntos.pareja) })}</p>
        <div className="fila">
          <span className="suave chico">{t.marcadorHistorico}</span>
          <span className="marcador">{marcador.yo} · {marcador.pareja}</span>
        </div>
      </section>
      <section className="tarjeta">
        {preguntas.map((opciones, i) => {
          const acerte = resultado.mi_apuesta[i] === resultado.suyas[i]
          return (
            <div className="grupo" key={i}>
              <span className="suave chico">{opciones[0]} / {opciones[1]}</span>
              <span>
                {con(t.eligio, { nombre: t.tu, opcion: opciones[resultado.mias[i]] })} ·{' '}
                {con(t.eligio, { nombre: nombrePareja, opcion: opciones[resultado.suyas[i]] })}
              </span>
              <span className={`chico ${acerte ? 'bien' : 'mal'}`}>{acerte ? t.acertaste : t.fallaste}</span>
            </div>
          )
        })}
      </section>
    </>
  )
}

function Fila({ etiqueta, opciones, valor, alElegir }: { etiqueta: string; opciones: Opciones; valor: number | null; alElegir: (v: number) => void }) {
  return (
    <div className="grupo">
      <span className="suave chico">{etiqueta}</span>
      <div className="par">
        {opciones.map((opcion, i) => (
          <button type="button" key={i} className="opcion" aria-pressed={valor === i} onClick={() => alElegir(i)}>
            {opcion}
          </button>
        ))}
      </div>
    </div>
  )
}

function Ronda({ t, vista, nombrePareja, ocupado, jugar }: PropsRonda) {
  const v = vista as Vista
  const [propias, setPropias] = useState<(number | null)[]>(() => v.preguntas.map(() => null))
  const [adivina, setAdivina] = useState<(number | null)[]>(() => v.preguntas.map(() => null))
  const completo = [...propias, ...adivina].every((x) => x !== null)
  const poner = (lista: (number | null)[], i: number, valor: number) => lista.map((x, j) => (j === i ? valor : x))

  if (v.resultado) return <Tablero t={t} preguntas={v.preguntas} resultado={v.resultado} nombrePareja={nombrePareja} />

  if (v.respondi) {
    return (
      <>
        <span className="etiqueta">{t.juegoQuiz}</span>
        <p className="aviso" role="status">{con(t.quizEsperando, { nombre: nombrePareja })}</p>
      </>
    )
  }

  return (
    <>
      <span className="etiqueta">{t.juegoQuiz}</span>
      {v.preguntas.map((opciones, i) => (
        <section className="tarjeta" key={i}>
          <Fila etiqueta={t.quizTu} opciones={opciones} valor={propias[i]} alElegir={(x) => setPropias(poner(propias, i, x))} />
          <Fila
            etiqueta={con(t.quizPareja, { nombre: nombrePareja })}
            opciones={opciones}
            valor={adivina[i]}
            alElegir={(x) => setAdivina(poner(adivina, i, x))}
          />
        </section>
      ))}
      <button type="button" disabled={ocupado || !completo} onClick={() => jugar({ propias, adivina })}>{t.quizEnviar}</button>
    </>
  )
}

type DatosResumen = {
  preguntas: Record<string, Opciones>[]
  respuestas: Record<string, { propias: number[]; adivina: number[] }>
  puntos: Record<string, number>
  marcador: Record<string, number>
}

function Resumen({ t, resumen, yo, nombrePareja, idioma }: PropsResumen) {
  const r = resumen as DatosResumen
  const otro = Object.keys(r.respuestas).find((id) => id !== yo)
  if (!otro || !r.respuestas[yo]) return null
  const preguntas = r.preguntas.map((p) => p[idioma] ?? p.es ?? Object.values(p)[0])
  const resultado: Resultado = {
    mias: r.respuestas[yo].propias,
    suyas: r.respuestas[otro].propias,
    mi_apuesta: r.respuestas[yo].adivina,
    puntos: { yo: r.puntos[yo] ?? 0, pareja: r.puntos[otro] ?? 0 },
    marcador: { yo: r.marcador?.[yo] ?? 0, pareja: r.marcador?.[otro] ?? 0 },
  }
  return <Tablero t={t} preguntas={preguntas} resultado={resultado} nombrePareja={nombrePareja} />
}

export const quiz: Juego = {
  id: 'quiz',
  nombre: (t) => t.juegoQuiz,
  descripcion: (t) => t.descQuiz,
  Ronda,
  Resumen,
}
