// Un juego agrupa sus dos componentes y su descripción en un solo archivo.
/* oxlint-disable react/only-export-components */
import { useState, type FormEvent } from 'react'
import { con, type Textos } from '../i18n'
import type { Juego, PropsResumen, PropsRonda } from './tipos'

type Nota = 'bueno' | 'medio' | 'malo'
type Turno = { quien: string; tipo: 'verdad' | 'reto'; carta: string; respuesta: string | null; nota?: Nota | null }
type Vista = {
  nivel: number
  total?: number
  indice?: number
  turnos: Turno[]
  fase: 'elegir' | 'responder' | 'calificar' | null
  me_toca: boolean
}

const NOTAS: Nota[] = ['bueno', 'medio', 'malo']
const textoNota = (t: Textos, nota: Nota) => ({ bueno: t.notaBueno, medio: t.notaMedio, malo: t.notaMalo })[nota]

function TarjetaTurno({ t, turno, mio, nombrePareja }: { t: Textos; turno: Turno; mio: boolean; nombrePareja: string }) {
  const titulo = mio
    ? turno.tipo === 'verdad' ? t.elegisteVerdad : t.elegisteReto
    : con(turno.tipo === 'verdad' ? t.eligioVerdad : t.eligioReto, { nombre: nombrePareja })
  return (
    <section className="tarjeta">
      <span className="etiqueta">{titulo}</span>
      <h2 className="pregunta">{turno.carta}</h2>
      {turno.respuesta != null && <p className="respuesta">{turno.respuesta}</p>}
      {turno.nota && <span className={`nota nota--${turno.nota}`}>{textoNota(t, turno.nota)}</span>}
    </section>
  )
}

/** Cuántas calificaciones de cada tipo recibió cada persona. */
function Desglose({ t, turnos, yo, nombrePareja }: { t: Textos; turnos: Turno[]; yo: string; nombrePareja: string }) {
  const contar = (mias: boolean, nota: Nota) => turnos.filter((x) => (x.quien === yo) === mias && x.nota === nota).length
  if (!turnos.some((x) => x.nota)) return null
  return (
    <section className="tarjeta invitacion">
      <span className="etiqueta">{t.desglose}</span>
      <div className="desglose">
        {[true, false].map((mias) => (
          <div className="grupo" key={String(mias)}>
            <strong>{mias ? t.tu : nombrePareja}</strong>
            <dl>
              {NOTAS.map((nota) => (
                <div key={nota} style={{ display: 'contents' }}>
                  <dt className={`nota--${nota}`}>{textoNota(t, nota)}</dt>
                  <dd>{contar(mias, nota)}</dd>
                </div>
              ))}
            </dl>
          </div>
        ))}
      </div>
    </section>
  )
}

function Ronda({ t, vista, terminada, yo, nombrePareja, ocupado, jugar }: PropsRonda) {
  const v = vista as Vista
  const [texto, setTexto] = useState('')
  const total = v.total ?? v.turnos.length
  const enCurso = !terminada && v.fase !== null && v.fase !== 'elegir' ? v.turnos[v.turnos.length - 1] : null
  const anteriores = (enCurso ? v.turnos.slice(0, -1) : v.turnos).slice().reverse()
  const esMio = enCurso?.quien === yo

  function responder(e: FormEvent) {
    e.preventDefault()
    if (!texto.trim()) return
    jugar({ accion: 'responder', texto })
    setTexto('')
  }

  if (terminada) {
    return (
      <>
        <span className="etiqueta">{t.juegoVerdadReto} · {[t.nivel1, t.nivel2, t.nivel3][v.nivel - 1]}</span>
        <Desglose t={t} turnos={v.turnos} yo={yo} nombrePareja={nombrePareja} />
        {v.turnos.map((turno, i) => (
          <TarjetaTurno key={i} t={t} turno={turno} mio={turno.quien === yo} nombrePareja={nombrePareja} />
        ))}
      </>
    )
  }

  return (
    <>
      <div className="fila">
        <span className="etiqueta">{t.juegoVerdadReto} · {[t.nivel1, t.nivel2, t.nivel3][v.nivel - 1]}</span>
        <span className="suave chico">{con(t.vrTurno, { n: String(Math.min((v.indice ?? 0) + 1, total)), total: String(total) })}</span>
      </div>

      {enCurso && <TarjetaTurno t={t} turno={enCurso} mio={esMio} nombrePareja={nombrePareja} />}

      {v.me_toca && v.fase === 'elegir' && (
        <section className="tarjeta invitacion">
          <h2>{t.eligeVerdadReto}</h2>
          <div className="par">
            <button type="button" disabled={ocupado} onClick={() => jugar({ accion: 'elegir', tipo: 'verdad' })}>{t.verdad}</button>
            <button type="button" className="secundario" disabled={ocupado} onClick={() => jugar({ accion: 'elegir', tipo: 'reto' })}>{t.reto}</button>
          </div>
        </section>
      )}

      {v.me_toca && v.fase === 'responder' && enCurso && (
        <form className="tarjeta" onSubmit={responder}>
          <div className="grupo">
            <label htmlFor="vr-respuesta">{enCurso.tipo === 'reto' ? t.cuentaReto : t.tuRespuesta}</label>
            <textarea id="vr-respuesta" required rows={3} maxLength={1000} value={texto} onChange={(e) => setTexto(e.target.value)} />
          </div>
          <button type="submit" disabled={ocupado || !texto.trim()}>{t.enviar}</button>
        </form>
      )}

      {v.me_toca && v.fase === 'calificar' && (
        <section className="tarjeta invitacion">
          <h2>{t.califica}</h2>
          <div className="trio">
            {NOTAS.map((nota) => (
              <button type="button" key={nota} className="opcion" disabled={ocupado} onClick={() => jugar({ accion: 'calificar', nota })}>
                {textoNota(t, nota)}
              </button>
            ))}
          </div>
        </section>
      )}

      {!v.me_toca && (
        <p className="aviso" role="status">
          {con(v.fase === 'calificar' ? t.esperandoNota : v.fase === 'responder' ? t.esperandoRespuestaVr : t.esperandoEleccion, {
            nombre: nombrePareja,
          })}
        </p>
      )}

      {anteriores.length > 0 && (
        <>
          <span className="etiqueta">{t.turnosAnteriores}</span>
          {anteriores.map((turno, i) => (
            <TarjetaTurno key={i} t={t} turno={turno} mio={turno.quien === yo} nombrePareja={nombrePareja} />
          ))}
        </>
      )}
    </>
  )
}

type DatosResumen = { turnos: (Omit<Turno, 'carta'> & { carta: Record<string, string> })[] }

function Resumen({ t, resumen, yo, nombrePareja, idioma }: PropsResumen) {
  const r = resumen as DatosResumen
  const turnos: Turno[] = r.turnos.map((x) => ({ ...x, carta: x.carta[idioma] ?? x.carta.es ?? Object.values(x.carta)[0] }))
  return (
    <>
      <Desglose t={t} turnos={turnos} yo={yo} nombrePareja={nombrePareja} />
      {turnos.map((turno, i) => (
        <TarjetaTurno key={i} t={t} turno={turno} mio={turno.quien === yo} nombrePareja={nombrePareja} />
      ))}
    </>
  )
}

export const verdadReto: Juego = {
  id: 'verdad_reto',
  nombre: (t) => t.juegoVerdadReto,
  descripcion: (t) => t.descVerdadReto,
  Ronda,
  Resumen,
}
