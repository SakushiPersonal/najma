// Un juego agrupa sus dos componentes y su descripción en un solo archivo.
/* oxlint-disable react/only-export-components */
import { useState } from 'react'
import { Dibujo, Lienzo, type Trazo } from '../componentes/Lienzo'
import { con, type Textos } from '../i18n'
import type { Juego, PropsResumen, PropsRonda } from './tipos'

type Vista = { consigna: string; primero: string; trazos: Trazo[][]; me_toca: boolean }

function leyenda(t: Textos, primero: string, yo: string, nombrePareja: string): string {
  const soyPrimero = primero === yo
  return con(t.dibujoLeyenda, { primero: soyPrimero ? t.tu : nombrePareja, segundo: soyPrimero ? nombrePareja : t.tu })
}

function Ronda({ t, vista, terminada, yo, nombrePareja, ocupado, jugar }: PropsRonda) {
  const v = vista as Vista
  const [trazos, setTrazos] = useState<Trazo[]>([])
  const soyPrimero = v.primero === yo
  const empezado = v.trazos.length > 0

  return (
    <>
      <div className="grupo">
        <span className="etiqueta">{t.juegoDibujo} · {t.dibujoConsigna}</span>
        <h1 className="pregunta">{v.consigna}</h1>
      </div>

      {!terminada && v.me_toca ? (
        <>
          <p className="suave chico">{con(soyPrimero ? t.dibujoEmpiezas : t.dibujoTerminas, { nombre: nombrePareja })}</p>
          <Lienzo base={empezado ? v.trazos[0] : null} trazos={trazos} alCambiar={setTrazos} etiqueta={t.lienzo} />
          <div className="par">
            <button type="button" className="secundario" disabled={trazos.length === 0} onClick={() => setTrazos(trazos.slice(0, -1))}>
              {t.deshacer}
            </button>
            <button type="button" className="secundario" disabled={trazos.length === 0} onClick={() => setTrazos([])}>
              {t.borrarTodo}
            </button>
          </div>
          <button type="button" disabled={ocupado || trazos.length === 0} onClick={() => jugar({ trazos })}>{t.dibujoEnviar}</button>
        </>
      ) : (
        <>
          {empezado && <Dibujo capas={v.trazos} etiqueta={v.consigna} />}
          {terminada ? (
            <p className="suave chico">{leyenda(t, v.primero, yo, nombrePareja)}</p>
          ) : (
            <p className="aviso" role="status">
              {con(empezado ? t.dibujoEsperando : t.dibujoEsperaInicio, { nombre: nombrePareja })}
            </p>
          )}
        </>
      )}
    </>
  )
}

type DatosResumen = { consigna: Record<string, string>; primero: string; trazos: Trazo[][] }

function Resumen({ t, resumen, yo, nombrePareja, idioma }: PropsResumen) {
  const r = resumen as DatosResumen
  const consigna = r.consigna[idioma] ?? r.consigna.es ?? Object.values(r.consigna)[0]
  return (
    <section className="tarjeta">
      <span className="etiqueta">{t.juegoDibujo}</span>
      <h2 className="pregunta">{consigna}</h2>
      <Dibujo capas={r.trazos} etiqueta={consigna} />
      <p className="suave chico">{leyenda(t, r.primero, yo, nombrePareja)}</p>
    </section>
  )
}

export const dibujoMedias: Juego = {
  id: 'dibujo_medias',
  nombre: (t) => t.juegoDibujo,
  descripcion: (t) => t.descDibujo,
  Ronda,
  Resumen,
}
