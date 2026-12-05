import { useState, type FormEvent } from 'react'
import type { Textos } from '../i18n'
import { supabase } from '../lib/supabase'

export function NuevaClave({ t, alTerminar }: { t: Textos; alTerminar: () => void }) {
  const [clave, setClave] = useState('')
  const [ocupado, setOcupado] = useState(false)
  const [error, setError] = useState<string | null>(null)

  async function guardar(e: FormEvent) {
    e.preventDefault()
    setOcupado(true)
    const { error } = await supabase.auth.updateUser({ password: clave })
    setOcupado(false)
    if (error) setError(error.code === 'weak_password' ? t.claveDebil : t.errorGenerico)
    else alTerminar()
  }

  return (
    <main className="pantalla pantalla--centro">
      <h1>{t.nuevaClaveTitulo}</h1>
      <form className="tarjeta" onSubmit={guardar}>
        <div className="grupo">
          <label htmlFor="clave-nueva">{t.clave}</label>
          <input id="clave-nueva" type="password" required minLength={8} autoComplete="new-password" aria-describedby="clave-nueva-ayuda" value={clave} onChange={(e) => setClave(e.target.value)} />
          <span id="clave-nueva-ayuda" className="suave chico">{t.claveAyuda}</span>
        </div>
        <button type="submit" disabled={ocupado}>{t.guardar}</button>
        {error && <p className="error" role="alert">{error}</p>}
      </form>
    </main>
  )
}
