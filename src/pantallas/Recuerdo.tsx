import { con, type Textos } from '../i18n'
import { juegos } from '../juegos'
import { fechaLarga, type Recuerdo as DatosRecuerdo } from '../lib/citas'

type Props = {
  t: Textos
  recuerdo: DatosRecuerdo
  yo: string
  nombrePareja: string
  idioma: string
  alVolver: () => void
}

export function Recuerdo({ t, recuerdo, yo, nombrePareja, idioma, alVolver }: Props) {
  return (
    <main className="pantalla">
      <button type="button" className="texto" style={{ alignSelf: 'flex-start' }} onClick={alVolver}>
        {t.volverCielo}
      </button>

      <div className="grupo">
        <span className="etiqueta" style={{ color: 'var(--estrella)' }}>
          {con(t.estrellaN, { n: String(recuerdo.estrella_json.n + 1) })}
        </span>
        <h1>{recuerdo.titulo ?? fechaLarga(recuerdo.fecha, idioma)}</h1>
      </div>

      {recuerdo.resumen_json.map((resumen, i) => {
        const Juego = juegos[String(resumen.juego)]
        return Juego ? (
          <Juego.Resumen key={i} t={t} resumen={resumen} yo={yo} nombrePareja={nombrePareja} idioma={idioma} />
        ) : null
      })}
    </main>
  )
}
