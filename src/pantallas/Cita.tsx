import { useEffect, useState } from 'react'
import { con, type Textos } from '../i18n'
import { juegos } from '../juegos'
import { cerrarCita, ErrorCita, fechaLarga, jugarTurno, rondaActual, verCita, type Cita as DatosCita } from '../lib/citas'

type Props = {
  t: Textos
  inicial: DatosCita
  nombrePareja: string
  idioma: string
  /** La cita terminó o se canceló. Recibe el recuerdo creado, si lo hubo. */
  alTerminar: (recuerdoId: string | null) => void
  alSalir: () => void
}

export function Cita({ t, inicial, nombrePareja, idioma, alTerminar, alSalir }: Props) {
  const [cita, setCita] = useState(inicial)
  const [ocupado, setOcupado] = useState(false)
  const [error, setError] = useState(false)
  const [armado, setArmado] = useState(false)
  const actual = rondaActual(cita)
  const hechas = cita.rondas.filter((r) => r.terminada).length

  function recibir(nueva: DatosCita | null) {
    if (!nueva) alTerminar(null)
    else if (nueva.estado === 'cerrada') alTerminar(nueva.recuerdo_id)
    else setCita(nueva)
  }

  // Mientras la cita está abierta, se consulta cada pocos segundos si la pareja jugó.
  // Se lee al entrar, por si cambió mientras se miraba el cielo.
  useEffect(() => {
    const consultar = () => {
      verCita(cita.id).then(recibir, () => undefined)
    }
    consultar()
    const id = window.setInterval(consultar, 6000)
    return () => window.clearInterval(id)
    // El intervalo depende solo de qué cita está abierta.
    // oxlint-disable-next-line react-hooks/exhaustive-deps
  }, [cita.id])

  async function ejecutar(accion: () => Promise<DatosCita | null>) {
    setOcupado(true)
    setError(false)
    try {
      recibir(await accion())
    } catch (e) {
      // Si la cita cambió por detrás (la pareja la cerró), se vuelve a leer.
      if (e instanceof ErrorCita && e.codigo !== 'error') recibir(await verCita(cita.id).catch(() => cita))
      else setError(true)
    } finally {
      setOcupado(false)
    }
  }

  function cerrar() {
    if (!armado) {
      setArmado(true)
      return
    }
    void ejecutar(() => cerrarCita(cita.id))
  }

  const Juego = actual ? juegos[actual.juego_id] : undefined

  return (
    <main className="pantalla">
      <div className="fila">
        <button type="button" className="texto" onClick={alSalir}>{t.volver}</button>
        <span className="chico">{con(t.citaDel, { fecha: fechaLarga(cita.abierta_en, idioma) })}</span>
      </div>

      <div className="grupo">
        <div className="progreso" aria-hidden="true">
          {cita.rondas.map((r) => (
            <span key={r.id} className={r.terminada ? 'hecha' : r.actual ? 'actual' : ''} />
          ))}
        </div>
        {actual && (
          <span className="suave chico">
            {con(t.rondaDe, { n: String(actual.orden), total: String(cita.rondas.length) })}
          </span>
        )}
      </div>

      {actual?.vista && Juego && (
        <Juego.Ronda
          key={actual.id}
          t={t}
          vista={actual.vista}
          nombrePareja={nombrePareja}
          ocupado={ocupado}
          jugar={(turno) => void ejecutar(() => jugarTurno(actual.id, turno))}
        />
      )}

      {error && <p className="error" role="alert">{t.errorGenerico}</p>}

      <button type="button" className="texto empuja" onClick={cerrar} disabled={ocupado}>
        {armado ? t.confirmarToque : hechas > 0 ? t.cerrarAqui : t.cancelarCita}
      </button>
    </main>
  )
}
