import { useMemo, useState } from 'react'
import type { Textos } from '../i18n'

type Props = {
  id: string
  /** Fecha como AAAA-MM-DD, o vacío si no se ha elegido. */
  valor: string
  alCambiar: (fecha: string) => void
  idioma: string
  t: Textos
}

type Paso = 'anio' | 'mes' | 'dia'

const dos = (n: number) => String(n).padStart(2, '0')

/**
 * Selector de fecha propio, con el estilo de la app. Va por pasos (año, mes,
 * día) porque para una fecha de nacimiento es más rápido que recorrer un calendario.
 */
export function SelectorFecha({ id, valor, alCambiar, idioma, t }: Props) {
  const [hoy] = useState(() => new Date())
  const [abierto, setAbierto] = useState(false)
  const [paso, setPaso] = useState<Paso>('anio')
  const [anio, setAnio] = useState<number | null>(valor ? Number(valor.slice(0, 4)) : null)
  const [mes, setMes] = useState<number | null>(valor ? Number(valor.slice(5, 7)) : null)
  const dia = valor ? Number(valor.slice(8, 10)) : null

  const anios = useMemo(() => Array.from({ length: 101 }, (_, i) => hoy.getFullYear() - i), [hoy])
  const meses = useMemo(() => {
    const formato = new Intl.DateTimeFormat(idioma, { month: 'short', timeZone: 'UTC' })
    return Array.from({ length: 12 }, (_, i) => formato.format(new Date(Date.UTC(2024, i, 1))))
  }, [idioma])

  const esteAnio = anio === hoy.getFullYear()
  const mesesDisponibles = esteAnio ? hoy.getMonth() + 1 : 12
  const diasDelMes = anio && mes ? new Date(anio, mes, 0).getDate() : 31
  const diasDisponibles = esteAnio && mes === hoy.getMonth() + 1 ? hoy.getDate() : diasDelMes

  const etiqueta = valor
    ? new Intl.DateTimeFormat(idioma, { day: 'numeric', month: 'long', year: 'numeric', timeZone: 'UTC' }).format(
        new Date(`${valor}T00:00:00Z`),
      )
    : t.elegirFecha

  function abrir() {
    setPaso(anio ? (mes ? 'dia' : 'mes') : 'anio')
    setAbierto((a) => !a)
  }

  function elegirAnio(a: number) {
    setAnio(a)
    // Si el mes ya elegido no existe todavía en ese año, se vuelve a pedir.
    if (a === hoy.getFullYear() && mes && mes > hoy.getMonth() + 1) setMes(null)
    setPaso('mes')
  }

  function elegirMes(m: number) {
    setMes(m)
    setPaso('dia')
  }

  function elegirDia(d: number) {
    if (!anio || !mes) return
    alCambiar(`${anio}-${dos(mes)}-${dos(d)}`)
    setAbierto(false)
  }

  return (
    <div className="fecha">
      <button
        type="button"
        id={id}
        className={`fecha__campo${valor ? '' : ' fecha__campo--vacio'}`}
        aria-expanded={abierto}
        aria-controls={`${id}-panel`}
        onClick={abrir}
      >
        {etiqueta}
      </button>

      {abierto && (
        <div id={`${id}-panel`} className="fecha__panel" role="group" aria-label={t.elegirFecha}>
          <div className="fecha__pasos">
            <button type="button" className={paso === 'anio' ? 'activo' : ''} onClick={() => setPaso('anio')}>
              {anio ?? t.anio}
            </button>
            <button type="button" className={paso === 'mes' ? 'activo' : ''} disabled={!anio} onClick={() => setPaso('mes')}>
              {mes ? meses[mes - 1] : t.mes}
            </button>
            <button type="button" className={paso === 'dia' ? 'activo' : ''} disabled={!anio || !mes} onClick={() => setPaso('dia')}>
              {dia && paso !== 'dia' ? dia : t.dia}
            </button>
          </div>

          {paso === 'anio' && (
            <div className="fecha__rejilla fecha__rejilla--anios">
              {anios.map((a) => (
                <button type="button" key={a} className={a === anio ? 'elegido' : ''} onClick={() => elegirAnio(a)}>
                  {a}
                </button>
              ))}
            </div>
          )}

          {paso === 'mes' && (
            <div className="fecha__rejilla fecha__rejilla--meses">
              {meses.map((nombre, i) => (
                <button
                  type="button"
                  key={nombre}
                  className={i + 1 === mes ? 'elegido' : ''}
                  disabled={i + 1 > mesesDisponibles}
                  onClick={() => elegirMes(i + 1)}
                >
                  {nombre}
                </button>
              ))}
            </div>
          )}

          {paso === 'dia' && (
            <div className="fecha__rejilla fecha__rejilla--dias">
              {Array.from({ length: diasDelMes }, (_, i) => i + 1).map((d) => (
                <button
                  type="button"
                  key={d}
                  className={d === dia && valor.startsWith(`${anio}-${dos(mes ?? 0)}`) ? 'elegido' : ''}
                  disabled={d > diasDisponibles}
                  onClick={() => elegirDia(d)}
                >
                  {d}
                </button>
              ))}
            </div>
          )}
        </div>
      )}
    </div>
  )
}
