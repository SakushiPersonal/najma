import { useEffect, useState } from 'react'
import { con, type Textos } from '../i18n'
import { juegos } from '../juegos'
import { cerrarCita, ErrorCita, jugarTurno, rondaActual, verCita, type Cita as DatosCita } from '../lib/citas'

type Props = {
  t: Textos
  inicial: DatosCita
  yo: string
  nombrePareja: string
  /** Cambia cada vez que el servidor avisa de un cambio en el espacio. */
  pulso: number
  /** La cita terminó o se canceló. Recibe el recuerdo creado, si lo hubo. */
  alTerminar: (recuerdoId: string | null) => void
  alSalir: () => void
}

export function Cita({ t, inicial, yo, nombrePareja, pulso, alTerminar, alSalir }: Props) {
  const [cita, setCita] = useState(inicial)
  // Ronda que se está mirando. Nulo significa la ronda en curso.
  const [verId, setVerId] = useState<string | null>(null)
  const [ocupado, setOcupado] = useState(false)
  const [error, setError] = useState(false)
  const [armado, setArmado] = useState(false)
  // Turno que no se pudo enviar por falta de conexión; se reintenta al volver.
  const [pendiente, setPendiente] = useState<{ ronda: string; turno: Record<string, unknown> } | null>(null)
  const actual = rondaActual(cita)
  const mostrada = cita.rondas.find((r) => r.id === verId) ?? actual
  const hechas = cita.rondas.filter((r) => r.terminada).length

  function recibir(nueva: DatosCita | null) {
    if (!nueva) alTerminar(null)
    else if (nueva.estado === 'cerrada') alTerminar(nueva.recuerdo_id)
    else setCita(nueva)
  }

  // Se lee al entrar, cuando el servidor avisa de un cambio y, por si el aviso
  // no llega, cada cierto tiempo.
  useEffect(() => {
    const consultar = () => {
      verCita(cita.id).then(recibir, () => undefined)
    }
    consultar()
    const id = window.setInterval(consultar, 15000)
    return () => window.clearInterval(id)
    // Depende solo de qué cita está abierta y de los avisos del servidor.
    // oxlint-disable-next-line react-hooks/exhaustive-deps
  }, [cita.id, pulso])

  async function ejecutar(accion: () => Promise<DatosCita | null>, rondaJugada?: string, turnoJugado?: Record<string, unknown>) {
    setOcupado(true)
    setError(false)
    setPendiente(null)
    try {
      const nueva = await accion()
      // Si mi turno cerró la ronda, me quedo viéndola para leer el resultado.
      if (rondaJugada && nueva?.estado !== 'cerrada' && nueva?.rondas.find((r) => r.id === rondaJugada)?.terminada) {
        setVerId(rondaJugada)
      }
      recibir(nueva)
    } catch (e) {
      // Si la cita cambió por detrás (la pareja la cerró), se vuelve a leer.
      if (e instanceof ErrorCita && e.codigo !== 'error') recibir(await verCita(cita.id).catch(() => cita))
      else if (!navigator.onLine && rondaJugada && turnoJugado) setPendiente({ ronda: rondaJugada, turno: turnoJugado })
      else setError(true)
    } finally {
      setOcupado(false)
    }
  }

  // Al volver la conexión se envía el turno que quedó esperando.
  useEffect(() => {
    if (!pendiente) return
    const reintentar = () => void ejecutar(() => jugarTurno(pendiente.ronda, pendiente.turno), pendiente.ronda, pendiente.turno)
    window.addEventListener('online', reintentar)
    return () => window.removeEventListener('online', reintentar)
    // Solo cambia cuando hay un turno nuevo en espera.
    // oxlint-disable-next-line react-hooks/exhaustive-deps
  }, [pendiente])

  function cerrar() {
    if (!armado) {
      setArmado(true)
      return
    }
    void ejecutar(() => cerrarCita(cita.id))
  }

  const Juego = mostrada ? juegos[mostrada.juego_id] : undefined

  return (
    <main className="pantalla">
      <div className="fila">
        <button type="button" className="texto" onClick={alSalir}>{t.volver}</button>
        <span className="chico">{mostrada ? juegos[mostrada.juego_id]?.nombre(t) : ''}</span>
      </div>

      {cita.rondas.length > 1 && (
      <div className="grupo">
        <div className="progreso">
          {cita.rondas.map((r) => (
            <button
              type="button"
              key={r.id}
              disabled={!r.terminada && !r.actual}
              aria-label={`${con(t.rondaDe, { n: String(r.orden), total: String(cita.rondas.length) })}: ${juegos[r.juego_id]?.nombre(t) ?? ''}`}
              aria-current={r.id === mostrada?.id ? 'step' : undefined}
              onClick={() => setVerId(r.actual ? null : r.id)}
            >
              <span className={r.terminada ? 'hecha' : r.actual ? 'actual' : ''} />
            </button>
          ))}
        </div>
        {mostrada && (
          <span className="suave chico">
            {con(t.rondaDe, { n: String(mostrada.orden), total: String(cita.rondas.length) })}
            {mostrada.terminada ? ` · ${t.rondaLista}` : ''}
          </span>
        )}
      </div>
      )}

      {mostrada?.vista && Juego && (
        <Juego.Ronda
          key={mostrada.id}
          t={t}
          rondaId={mostrada.id}
          vista={mostrada.vista}
          terminada={mostrada.terminada}
          yo={yo}
          nombrePareja={nombrePareja}
          ocupado={ocupado}
          jugar={(turno) => void ejecutar(() => jugarTurno(mostrada.id, turno), mostrada.id, turno)}
        />
      )}

      {mostrada?.terminada && actual && (
        <button type="button" onClick={() => setVerId(null)}>{t.siguienteRonda}</button>
      )}

      {error && <p className="error" role="alert">{t.errorGenerico}</p>}
      {pendiente && <p className="aviso" role="status">{t.pendienteEnvio}</p>}

      <button type="button" className="texto empuja" onClick={cerrar} disabled={ocupado}>
        {armado ? t.confirmarToque : hechas > 0 ? t.cerrarAqui : t.cancelarCita}
      </button>
    </main>
  )
}
