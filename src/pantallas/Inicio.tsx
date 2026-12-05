import { useState } from 'react'
import { con, type Textos } from '../i18n'
import { enlaceInvitacion } from '../lib/invitacion'
import { supabase } from '../lib/supabase'
import type { Espacio, Miembro } from '../lib/tipos'

type Props = { t: Textos; espacio: Espacio; miembros: Miembro[]; yo: string; alCambiar: () => void }

function hora(zona: string | undefined): string {
  try {
    return new Intl.DateTimeFormat(undefined, { hour: '2-digit', minute: '2-digit', timeZone: zona }).format(new Date())
  } catch {
    return ''
  }
}

export function Inicio({ t, espacio, miembros, yo, alCambiar }: Props) {
  const [copiado, setCopiado] = useState(false)
  // La hora de carga basta para saber si el código venció; la pantalla se recarga sola mientras espera.
  const [ahora] = useState(() => Date.now())
  const codigo = espacio.codigo_invitacion
  const vencido = !codigo || (espacio.codigo_vence_en != null && Date.parse(espacio.codigo_vence_en) < ahora)
  const enlace = codigo ? enlaceInvitacion(codigo) : ''
  const mensaje = con(t.mensajeInvitacion, {
    invitado: espacio.nombre_invitado ? `${espacio.nombre_invitado}, ` : '',
    enlace,
  })
  const completo = miembros.length === 2
  const pareja = miembros.find((m) => m.perfil_id !== yo)?.perfiles
  const mio = miembros.find((m) => m.perfil_id === yo)?.perfiles

  async function copiar() {
    try {
      await navigator.clipboard.writeText(enlace)
      setCopiado(true)
    } catch {
      setCopiado(false)
    }
  }

  async function compartir() {
    if (!navigator.share) return copiar()
    try {
      await navigator.share({ text: mensaje })
    } catch {
      /* la persona cerró el menú de compartir */
    }
  }

  async function renovar() {
    const { error } = await supabase.rpc('renovar_codigo')
    if (!error) alCambiar()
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
          {vencido ? (
            <>
              <p className="error" role="status">{t.codigoVencido}</p>
              <button type="button" onClick={() => void renovar()}>{t.renovar}</button>
            </>
          ) : (
            <>
              <p className="suave chico">{t.esperandoTexto}</p>
              <div className="codigo" aria-label={t.codigo}>{codigo}</div>
              <p className="enlace" aria-label={t.enlace}>{enlace}</p>
              <button type="button" onClick={() => void compartir()}>{t.compartir}</button>
              <button type="button" className="secundario" onClick={() => void copiar()}>
                {copiado ? t.copiado : t.copiarEnlace}
              </button>
            </>
          )}
        </section>
      )}

      <button type="button" className="texto" onClick={() => void supabase.auth.signOut()}>{t.salir}</button>
    </main>
  )
}
