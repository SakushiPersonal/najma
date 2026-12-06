// Un juego agrupa sus dos componentes y su descripción en un solo archivo.
/* oxlint-disable react/only-export-components */
import { useState, type FormEvent } from 'react'
import { con, type Textos } from '../i18n'
import type { Juego, PropsResumen, PropsRonda } from './tipos'

type Turno = { quien: string; tipo: 'verdad' | 'reto'; carta: string; respuesta: string | null }
type Vista = { nivel: number; turnos: Turno[]; fase: 'elegir' | 'responder' | null; me_toca: boolean }

function TarjetaTurno({ t, turno, mio, nombrePareja }: { t: Textos; turno: Turno; mio: boolean; nombrePareja: string }) {
  const titulo = mio
    ? turno.tipo === 'verdad' ? t.elegisteVerdad : t.elegisteReto
    : con(turno.tipo === 'verdad' ? t.eligioVerdad : t.eligioReto, { nombre: nombrePareja })
  return (
    <section className="tarjeta">
      <span className="etiqueta">{titulo}</span>
      <h2 className="pregunta">{turno.carta}</h2>
      {turno.respuesta != null && <p className="respuesta">{turno.respuesta}</p>}
    </section>
  )
}

function Ronda({ t, vista, terminada, yo, nombrePareja, ocupado, jugar }: PropsRonda) {
  const v = vista as Vista
  const [texto, setTexto] = useState('')
  const pendiente = v.fase === 'responder' ? v.turnos[v.turnos.length - 1] : null

  function responder(e: FormEvent) {
    e.preventDefault()
    if (!texto.trim()) return
    jugar({ accion: 'responder', texto })
    setTexto('')
  }

  return (
    <>
      <span className="etiqueta">{t.juegoVerdadReto} · {[t.nivel1, t.nivel2, t.nivel3][v.nivel - 1]}</span>

      {v.turnos.map((turno, i) => (
        <TarjetaTurno key={i} t={t} turno={turno} mio={turno.quien === yo} nombrePareja={nombrePareja} />
      ))}

      {!terminada && v.me_toca && v.fase === 'elegir' && (
        <section className="tarjeta invitacion">
          <h2>{t.eligeVerdadReto}</h2>
          <div className="par">
            <button type="button" disabled={ocupado} onClick={() => jugar({ accion: 'elegir', tipo: 'verdad' })}>{t.verdad}</button>
            <button type="button" className="secundario" disabled={ocupado} onClick={() => jugar({ accion: 'elegir', tipo: 'reto' })}>{t.reto}</button>
          </div>
        </section>
      )}

      {!terminada && v.me_toca && pendiente && (
        <form className="tarjeta" onSubmit={responder}>
          <div className="grupo">
            <label htmlFor="vr-respuesta">{pendiente.tipo === 'reto' ? t.cuentaReto : t.tuRespuesta}</label>
            <textarea id="vr-respuesta" required rows={3} maxLength={1000} value={texto} onChange={(e) => setTexto(e.target.value)} />
          </div>
          <button type="submit" disabled={ocupado || !texto.trim()}>{t.enviar}</button>
        </form>
      )}

      {!terminada && !v.me_toca && <p className="aviso" role="status">{con(t.esperandoA, { nombre: nombrePareja })}</p>}
    </>
  )
}

type DatosResumen = { turnos: (Omit<Turno, 'carta'> & { carta: Record<string, string> })[] }

function Resumen({ t, resumen, yo, nombrePareja, idioma }: PropsResumen) {
  const r = resumen as DatosResumen
  return (
    <>
      {r.turnos.map((turno, i) => (
        <TarjetaTurno
          key={i}
          t={t}
          mio={turno.quien === yo}
          nombrePareja={nombrePareja}
          turno={{ ...turno, carta: turno.carta[idioma] ?? turno.carta.es ?? Object.values(turno.carta)[0] }}
        />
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
