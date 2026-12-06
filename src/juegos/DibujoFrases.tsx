// Un juego agrupa sus dos componentes y su descripción en un solo archivo.
/* oxlint-disable react/only-export-components */
import { useState, type FormEvent } from 'react'
import { Lamina, Pizarra, type TrazoColor } from '../componentes/Pizarra'
import { con, type Textos } from '../i18n'
import type { Juego, PropsResumen, PropsRonda } from './tipos'

type Pagina = { mi_frase: string; su_frase: string; mi_dibujo: TrazoColor[]; su_dibujo: TrazoColor[] }
type Vista = {
  rondas: number
  ronda: number
  fase: 'frases' | 'dibujos' | null
  mi_frase: string | null
  pareja_escribio: boolean
  frase_a_dibujar: string | null
  dibuje: boolean
  ideas: string[]
  album: Pagina[]
}

/** Las dos láminas de una ronda: cada frase junto al dibujo que hizo la otra persona. */
function Album({ t, paginas, nombrePareja }: { t: Textos; paginas: Pagina[]; nombrePareja: string }) {
  if (paginas.length === 0) return null
  return (
    <div className="galeria">
      {paginas.flatMap((pagina, i) => [
        <figure className="galeria__lamina" key={`${i}-a`}>
          <Lamina trazos={pagina.su_dibujo ?? []} etiqueta={pagina.mi_frase} />
          <figcaption>
            <strong>{pagina.mi_frase}</strong>
            <span className="suave chico">{con(t.dibujoDe, { nombre: nombrePareja })}</span>
          </figcaption>
        </figure>,
        <figure className="galeria__lamina" key={`${i}-b`}>
          <Lamina trazos={pagina.mi_dibujo ?? []} etiqueta={pagina.su_frase} />
          <figcaption>
            <strong>{pagina.su_frase}</strong>
            <span className="suave chico">{t.dibujoTuyo}</span>
          </figcaption>
        </figure>,
      ])}
    </div>
  )
}

function Ronda({ t, vista, terminada, nombrePareja, ocupado, jugar }: PropsRonda) {
  const v = vista as Vista
  const [frase, setFrase] = useState('')
  const [trazos, setTrazos] = useState<TrazoColor[]>([])

  function enviarFrase(e: FormEvent) {
    e.preventDefault()
    if (frase.trim()) jugar({ accion: 'frase', texto: frase })
  }

  if (terminada || v.fase === null) {
    return (
      <>
        <span className="etiqueta">{t.juegoFrases}</span>
        <Album t={t} paginas={v.album} nombrePareja={nombrePareja} />
      </>
    )
  }

  return (
    <>
      <div className="fila">
        <span className="etiqueta">{t.juegoFrases}</span>
        {v.rondas > 1 && <span className="suave chico">{con(t.rondaDe, { n: String(v.ronda), total: String(v.rondas) })}</span>}
      </div>

      {v.fase === 'frases' && v.mi_frase == null && (
        <form className="tarjeta" onSubmit={enviarFrase}>
          <div className="grupo">
            <label htmlFor="frase">{con(t.frasePara, { nombre: nombrePareja })}</label>
            <input id="frase" required maxLength={80} autoComplete="off" value={frase} onChange={(e) => setFrase(e.target.value)} />
          </div>
          {v.ideas.length > 0 && (
            <div className="grupo">
              <span className="suave chico">{t.ideas}</span>
              <div className="chips">
                {v.ideas.map((idea) => (
                  <button type="button" key={idea} className="chip" onClick={() => setFrase(idea)}>{idea}</button>
                ))}
              </div>
            </div>
          )}
          <button type="submit" disabled={ocupado || !frase.trim()}>{t.enviar}</button>
        </form>
      )}

      {v.fase === 'frases' && v.mi_frase != null && (
        <>
          <section className="tarjeta">
            <span className="etiqueta">{t.tuFrase}</span>
            <p>{v.mi_frase}</p>
          </section>
          <p className="aviso" role="status">{con(t.esperandoFrase, { nombre: nombrePareja })}</p>
        </>
      )}

      {v.fase === 'dibujos' && !v.dibuje && (
        <>
          <div className="grupo">
            <span className="suave chico">{con(t.dibujaFrase, { nombre: nombrePareja })}</span>
            <h1 className="pregunta">{v.frase_a_dibujar}</h1>
          </div>
          <Pizarra t={t} trazos={trazos} alCambiar={setTrazos} />
          <button type="button" disabled={ocupado || trazos.length === 0} onClick={() => jugar({ accion: 'dibujo', trazos })}>{t.dibujoEnviar}</button>
        </>
      )}

      {v.fase === 'dibujos' && v.dibuje && <p className="aviso" role="status">{con(t.esperandoDibujo, { nombre: nombrePareja })}</p>}

      {v.album.length > 0 && (
        <>
          <span className="etiqueta">{t.rondasAnteriores}</span>
          <Album t={t} paginas={v.album} nombrePareja={nombrePareja} />
        </>
      )}
    </>
  )
}

type DatosResumen = { albumes: { frases: Record<string, string>; dibujos: Record<string, TrazoColor[]> }[] }

function Resumen({ t, resumen, yo, nombrePareja }: PropsResumen) {
  const r = resumen as DatosResumen
  const paginas: Pagina[] = r.albumes.map((album) => {
    const otro = Object.keys(album.frases).find((id) => id !== yo) ?? ''
    return { mi_frase: album.frases[yo] ?? '', su_frase: album.frases[otro] ?? '', mi_dibujo: album.dibujos[yo] ?? [], su_dibujo: album.dibujos[otro] ?? [] }
  })
  return (
    <section className="tarjeta">
      <span className="etiqueta">{t.juegoFrases}</span>
      <Album t={t} paginas={paginas} nombrePareja={nombrePareja} />
    </section>
  )
}

export const dibujoFrases: Juego = {
  id: 'dibujo_frases',
  nombre: (t) => t.juegoFrases,
  descripcion: (t) => t.descFrases,
  Ronda,
  Resumen,
}
