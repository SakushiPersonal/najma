import { useState } from 'react'
import type { Textos } from '../i18n'
import { supabase } from '../lib/supabase'
import type { Espacio, Miembro } from '../lib/tipos'

type Props = { t: Textos; espacio: Espacio; miembros: Miembro[]; yo: string }

function hora(zona: string | undefined): string {
  try {
    return new Intl.DateTimeFormat(undefined, { hour: '2-digit', minute: '2-digit', timeZone: zona }).format(new Date())
  } catch {
    return ''
  }
}

export function Inicio({ t, espacio, miembros, yo }: Props) {
  const [copiado, setCopiado] = useState(false)
  const completo = miembros.length === 2
  const pareja = miembros.find((m) => m.perfil_id !== yo)?.perfiles
  const mio = miembros.find((m) => m.perfil_id === yo)?.perfiles

  async function copiar() {
    if (!espacio.codigo_invitacion) return
    try {
      await navigator.clipboard.writeText(espacio.codigo_invitacion)
      setCopiado(true)
    } catch {
      setCopiado(false)
    }
  }

  return (
    <main className="pantalla">
      <div className="fila">
        <div className="grupo">
          <span className="etiqueta">{t.lema}</span>
          <h1>{t.marca}</h1>
        </div>
        {completo && (
          <div className="grupo chico suave" style={{ textAlign: 'end', gap: 2 }}>
            <span>{mio?.nombre ?? '·'} {hora(mio?.zona_horaria)}</span>
            <span>{pareja?.nombre ?? '·'} {hora(pareja?.zona_horaria)}</span>
          </div>
        )}
      </div>

      <div className="cielo">
        <p className="suave">{t.cieloVacio}</p>
      </div>

      {completo ? (
        <section className="tarjeta">
          <p className="aviso">{t.juntos}</p>
          <button type="button" disabled>{t.empezarCita}</button>
          <p className="suave chico">{t.pronto}</p>
        </section>
      ) : (
        <section className="tarjeta">
          <h2>{t.esperandoTitulo}</h2>
          <p className="suave chico">{t.esperandoTexto}</p>
          <div className="codigo" aria-label={t.codigo}>{espacio.codigo_invitacion ?? '—'}</div>
          <button type="button" className="secundario" onClick={() => void copiar()}>
            {copiado ? t.copiado : t.copiar}
          </button>
        </section>
      )}

      <button type="button" className="texto" onClick={() => void supabase.auth.signOut()}>{t.salir}</button>
    </main>
  )
}
