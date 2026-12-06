// Un juego agrupa sus dos componentes y su descripción en un solo archivo.
/* oxlint-disable react/only-export-components */
import { useState } from 'react'
import { con, type Textos } from '../i18n'
import type { Juego, PropsResumen, PropsRonda } from './tipos'

type Tipo = 'deseo' | 'opcion' | 'escala' | 'texto'
type Valor = number | string | null
type Pregunta = { tipo: Tipo; pregunta: string; opciones: string[] | null }
type Fila = Pregunta & { mia: Valor; suya: Valor; coincide: boolean | null }
type Vista = {
  preguntas: Pregunta[]
  respondi: boolean
  afinidad: number | null
  resultado: { mia: Valor; suya: Valor; coincide: boolean | null }[] | null
}

/** Texto legible de una respuesta según el tipo de pregunta. */
function leer(t: Textos, fila: Pregunta, valor: Valor): string {
  if (valor == null) return ''
  if (fila.tipo === 'deseo') return valor === 1 ? t.si : t.no
  if (fila.tipo === 'opcion') return fila.opciones?.[Number(valor)] ?? ''
  return String(valor)
}

function Resultados({ t, filas, afinidad, nombrePareja }: { t: Textos; filas: Fila[]; afinidad: number | null; nombrePareja: string }) {
  return (
    <>
      <section className="tarjeta invitacion">
        <span className="etiqueta">{t.juegoAfinidad}</span>
        <h2>{con(t.afinidadPct, { n: String(afinidad ?? 0) })}</h2>
        <p className="suave chico">{t.afinidadNota}</p>
      </section>
      <section className="tarjeta">
        {filas.map((fila, i) => (
          <div className="grupo" key={i}>
            <strong>{fila.pregunta}</strong>
            {fila.tipo === 'deseo' ? (
              <span className={fila.coincide ? 'bien' : 'suave chico'}>{fila.coincide ? t.ambosQuieren : t.sinCoincidencia}</span>
            ) : fila.tipo === 'texto' ? (
              <>
                <span className="respuesta">{con(t.eligio, { nombre: t.tu, opcion: leer(t, fila, fila.mia) })}</span>
                <span className="respuesta">{con(t.eligio, { nombre: nombrePareja, opcion: leer(t, fila, fila.suya) })}</span>
              </>
            ) : (
              <>
                <span>
                  {con(t.eligio, { nombre: t.tu, opcion: leer(t, fila, fila.mia) })} · {con(t.eligio, { nombre: nombrePareja, opcion: leer(t, fila, fila.suya) })}
                </span>
                <span className={`chico ${fila.coincide ? 'bien' : 'suave'}`}>{fila.coincide ? t.coinciden : t.distintos}</span>
              </>
            )}
          </div>
        ))}
      </section>
    </>
  )
}

function Ronda({ t, vista, nombrePareja, ocupado, jugar }: PropsRonda) {
  const v = vista as Vista
  const [valores, setValores] = useState<Valor[]>(() => v.preguntas.map(() => null))
  const poner = (i: number, valor: Valor) => setValores(valores.map((x, j) => (j === i ? valor : x)))
  const completo = valores.every((x) => x !== null && (typeof x !== 'string' || x.trim() !== ''))

  if (v.resultado) {
    const filas = v.preguntas.map((p, i) => ({ ...p, ...v.resultado![i] }))
    return <Resultados t={t} filas={filas} afinidad={v.afinidad} nombrePareja={nombrePareja} />
  }

  if (v.respondi) {
    return (
      <>
        <span className="etiqueta">{t.juegoAfinidad}</span>
        <p className="aviso" role="status">{con(t.afinidadEsperando, { nombre: nombrePareja })}</p>
      </>
    )
  }

  return (
    <>
      <span className="etiqueta">{t.juegoAfinidad}</span>
      {v.preguntas.map((p, i) => (
        <section className="tarjeta" key={i}>
          {p.tipo === 'texto' ? (
            <label htmlFor={`af-${i}`}><strong style={{ color: 'var(--texto)' }}>{p.pregunta}</strong></label>
          ) : (
            <strong>{p.pregunta}</strong>
          )}

          {p.tipo === 'deseo' && (
            <div className="par">
              {[t.si, t.no].map((texto, k) => (
                <button type="button" key={texto} className="opcion" aria-pressed={valores[i] === 1 - k} onClick={() => poner(i, 1 - k)}>{texto}</button>
              ))}
            </div>
          )}

          {p.tipo === 'opcion' && (
            <div className="grupo">
              {(p.opciones ?? []).map((texto, k) => (
                <button type="button" key={texto} className="opcion" aria-pressed={valores[i] === k} onClick={() => poner(i, k)}>{texto}</button>
              ))}
            </div>
          )}

          {p.tipo === 'escala' && (
            <div className="grupo">
              <div className="escala">
                {[1, 2, 3, 4, 5].map((n) => (
                  <button type="button" key={n} className="opcion" aria-pressed={valores[i] === n} onClick={() => poner(i, n)}>{n}</button>
                ))}
              </div>
              <div className="escala__extremos"><span>{p.opciones?.[0]}</span><span>{p.opciones?.[1]}</span></div>
            </div>
          )}

          {p.tipo === 'texto' && (
            <textarea id={`af-${i}`} rows={2} maxLength={300} value={typeof valores[i] === 'string' ? (valores[i] as string) : ''} onChange={(e) => poner(i, e.target.value)} />
          )}
        </section>
      ))}
      <button type="button" disabled={ocupado || !completo} onClick={() => jugar({ respuestas: valores })}>{t.quizEnviar}</button>
    </>
  )
}

type DatosResumen = {
  afinidad: number
  preguntas: { tipo: Tipo; textos: Record<string, string>; coincide: boolean | null; respuestas: Record<string, Valor> | null }[]
}

function Resumen({ t, resumen, yo, nombrePareja, idioma }: PropsResumen) {
  const r = resumen as DatosResumen
  const filas: Fila[] = r.preguntas.map((p) => {
    const partes = (p.textos[idioma] ?? p.textos.es ?? Object.values(p.textos)[0]).split('|')
    const otro = p.respuestas ? Object.keys(p.respuestas).find((id) => id !== yo) : undefined
    return {
      tipo: p.tipo,
      pregunta: partes[0],
      opciones: partes.slice(1),
      mia: p.respuestas?.[yo] ?? null,
      suya: otro ? (p.respuestas?.[otro] ?? null) : null,
      coincide: p.coincide,
    }
  })
  return <Resultados t={t} filas={filas} afinidad={r.afinidad} nombrePareja={nombrePareja} />
}

export const afinidad: Juego = {
  id: 'afinidad',
  nombre: (t) => t.juegoAfinidad,
  descripcion: (t) => t.descAfinidad,
  Ronda,
  Resumen,
}
