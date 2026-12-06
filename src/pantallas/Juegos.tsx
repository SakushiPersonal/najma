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
  alJugar: (ronda: RondaNueva) => void
  alVolver: () => void
}

// La pregunta del día vive en el inicio; aquí van los juegos que se eligen.
const disponibles = listaJuegos.filter((j) => j.id !== 'pregunta_dia')

export function Juegos({ t, adultos, ocupado, error, alJugar, alVolver }: Props) {
  const [elegido, setElegido] = useState<string | null>(null)
  const [nivel, setNivel] = useState(1)
  const [rondas, setRondas] = useState(3)
  const niveles = [t.nivel1, t.nivel2, t.nivel3]

  function jugar() {
    if (!elegido) return
    alJugar(elegido === 'verdad_reto' ? { juego: elegido, config: { nivel, rondas } } : { juego: elegido })
  }

  return (
    <main className="pantalla">
      <button type="button" className="texto" style={{ alignSelf: 'flex-start' }} onClick={alVolver}>{t.volver}</button>
      <div className="grupo">
        <h1>{t.juegosTitulo}</h1>
        <p className="suave">{t.juegosTexto}</p>
      </div>

      <div className="grupo">
        {disponibles.map((juego) => (
          <button type="button" key={juego.id} className="juego" aria-pressed={elegido === juego.id} onClick={() => setElegido(juego.id)}>
            <span className="grupo" style={{ gap: 2 }}>
              <strong>{juego.nombre(t)}</strong>
              <span className="suave chico">{juego.descripcion(t)}</span>
            </span>
          </button>
        ))}
      </div>

      {elegido === 'verdad_reto' && (
        <section className="tarjeta">
          <span className="etiqueta">{t.nivel}</span>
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
          <span className="etiqueta">{t.turnosPorPersona}</span>
          <div className="trio">
            {[1, 3, 5].map((n) => (
              <button type="button" key={n} className="opcion" aria-pressed={rondas === n} onClick={() => setRondas(n)}>
                {n}
              </button>
            ))}
          </div>
        </section>
      )}

      {error && <p className="error" role="alert">{error}</p>}

      <button type="button" className="empuja" disabled={ocupado || !elegido} onClick={jugar}>{t.jugar}</button>
    </main>
  )
}
