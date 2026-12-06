import { useState } from 'react'
import { con, type Textos } from '../i18n'
import { supabase } from '../lib/supabase'

type Props = { t: Textos; correo: string; clave: string; alCancelar: () => void }

/**
 * Espera a que la persona confirme su correo. Si abre el enlace en este mismo
 * navegador, la sesión llega sola y la app avanza. Si lo abre en otro
 * dispositivo, "Ya confirmé" inicia sesión aquí con los datos que acaba de escribir.
 */
export function EsperaCorreo({ t, correo, clave, alCancelar }: Props) {
  const [ocupado, setOcupado] = useState(false)
  const [aviso, setAviso] = useState<string | null>(null)
  const [error, setError] = useState<string | null>(null)

  async function comprobar() {
    setOcupado(true)
    setAviso(null)
    const { error } = await supabase.auth.signInWithPassword({ email: correo, password: clave })
    setOcupado(false)
    if (error) setError(error.code === 'email_not_confirmed' ? t.aunNoConfirmado : t.errorGenerico)
  }

  async function reenviar() {
    setOcupado(true)
    setError(null)
    const { error } = await supabase.auth.resend({
      type: 'signup',
      email: correo,
      options: { emailRedirectTo: window.location.origin },
    })
    setOcupado(false)
    if (error) setError(t.errorGenerico)
    else setAviso(t.reenviado)
  }

  return (
    <main className="pantalla pantalla--centro">
      <div className="grupo">
        <span className="etiqueta">{t.marca}</span>
        <h1>{t.confirmarTitulo}</h1>
        <p className="suave">{con(t.confirmarTexto, { correo })}</p>
      </div>

      <div className="grupo">
        <button type="button" onClick={() => void comprobar()} disabled={ocupado}>{t.yaConfirme}</button>
        <button type="button" className="secundario" onClick={() => void reenviar()} disabled={ocupado}>{t.reenviar}</button>
      </div>

      {aviso && <p className="aviso" role="status">{aviso}</p>}
      {error && <p className="error" role="alert">{error}</p>}

      <button type="button" className="texto" onClick={alCancelar}>{t.correoEquivocado}</button>
    </main>
  )
}
