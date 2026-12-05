import { useState, type FormEvent } from 'react'
import type { Textos } from '../i18n'
import { supabase } from '../lib/supabase'

export function Entrar({ t }: { t: Textos }) {
  const [correo, setCorreo] = useState('')
  const [estado, setEstado] = useState<'listo' | 'enviando' | 'enviado' | 'error'>('listo')

  async function enviar(e: FormEvent) {
    e.preventDefault()
    setEstado('enviando')
    const { error } = await supabase.auth.signInWithOtp({
      email: correo.trim(),
      options: { emailRedirectTo: window.location.origin },
    })
    setEstado(error ? 'error' : 'enviado')
  }

  return (
    <main className="pantalla pantalla--centro">
      <div className="grupo">
        <span className="etiqueta">{t.marca} · {t.lema}</span>
        <h1>{t.entrarTitulo}</h1>
        <p className="suave">{t.entrarTexto}</p>
      </div>

      <form className="tarjeta" onSubmit={enviar}>
        <div className="grupo">
          <label htmlFor="correo">{t.correo}</label>
          <input
            id="correo"
            type="email"
            inputMode="email"
            autoComplete="email"
            required
            placeholder={t.correoEjemplo}
            value={correo}
            onChange={(e) => setCorreo(e.target.value)}
          />
        </div>
        <button type="submit" disabled={estado === 'enviando' || estado === 'enviado'}>
          {estado === 'enviando' ? t.enviando : t.enviarEnlace}
        </button>
        {estado === 'enviado' && <p className="aviso" role="status">{t.enlaceEnviado}</p>}
        {estado === 'error' && <p className="error" role="alert">{t.errorGenerico}</p>}
      </form>
    </main>
  )
}
