import { useState } from 'react'
import type { Textos } from '../i18n'
import { listaJuegos } from '../juegos'
import type { RondaNueva } from '../lib/citas'

type Props = {
  t: Textos
  /** Ambos tienen 18 años o más; habilita el nivel atrevido. */
  adultos: boolean
  ocupado: boolean
  error: string | null
  alComenzar: (rondas: RondaNueva[]) => void
  alVolver: () => void
}

const MAX_RONDAS = 4

export function ArmarCita({ t, adultos, ocupado, error, alComenzar, alVolver }: Props) {
  const [elegidos, setElegidos] = useState<string[]>([])
  const [nivel, setNivel] = useState(1)
  const niveles = [t.nivel1, t.nivel2, t.nivel3]

  function alternar(id: string) {
    setElegidos((actuales) =>
      actuales.includes(id) ? actuales.filter((x) => x !== id) : actuales.length < MAX_RONDAS ? [...actuales, id] : actuales,
    )
  }

  function rondas(ids: string[]): RondaNueva[] {
    return ids.map((juego) => (juego === 'verdad_reto' ? { juego, config: { nivel } } : { juego }))
  }

  function sorpresa() {
    const mezclados = [...listaJuegos].sort(() => Math.random() - 0.5).slice(0, 3)
    alComenzar(rondas(mezclados.map((j) => j.id)))
  }

  return (
    <main className="pantalla">
      <button type="button" className="texto" style={{ alignSelf: 'flex-start' }} onClick={alVolver}>{t.volver}</button>
      <div className="grupo">
        <h1>{t.armarTitulo}</h1>
        <p className="suave">{t.armarTexto}</p>
      </div>

      <div className="grupo">
        {listaJuegos.map((juego) => {
          const orden = elegidos.indexOf(juego.id)
          return (
            <button type="button" key={juego.id} className="juego" aria-pressed={orden >= 0} onClick={() => alternar(juego.id)}>
              <span className="juego__orden" aria-hidden="true">{orden >= 0 ? orden + 1 : ''}</span>
              <span className="grupo" style={{ gap: 2 }}>
                <strong>{juego.nombre(t)}</strong>
                <span className="suave chico">{juego.descripcion(t)}</span>
              </span>
            </button>
          )
        })}
      </div>

      {elegidos.includes('verdad_reto') && (
        <section className="tarjeta">
          <span className="etiqueta">{t.juegoVerdadReto} · {t.nivel}</span>
          <div className="trio">
            {niveles.map((nombre, i) => (
              <button
                type="button"
                key={nombre}
                className="opcion"
                aria-pressed={nivel === i + 1}
                disabled={i === 2 && !adultos}
                onClick={() => setNivel(i + 1)}
              >
                {nombre}
              </button>
            ))}
          </div>
          {!adultos && <p className="suave chico">{t.nivelNoPermitido}</p>}
        </section>
      )}

      {error && <p className="error" role="alert">{error}</p>}

      <div className="grupo empuja">
        <button type="button" disabled={ocupado || elegidos.length === 0} onClick={() => alComenzar(rondas(elegidos))}>{t.comenzar}</button>
        <button type="button" className="secundario" disabled={ocupado} onClick={sorpresa}>{t.sorprendenos}</button>
      </div>
    </main>
  )
}
