import { useState, type FormEvent } from 'react'
import type { Textos } from '../i18n'
import { supabase } from '../lib/supabase'

export type Modo = 'entrar' | 'crear' | 'recuperar'
type Props = {
  t: Textos
  modo: Modo
  cambiarModo: (m: Modo) => void
  volver: () => void
  alRegistrar: (correo: string, clave: string) => void
}

// El acceso con Google se muestra salvo que se apague con VITE_GOOGLE=0.
const conGoogle = import.meta.env.VITE_GOOGLE !== '0'

function mensajeError(t: Textos, codigo: string | undefined): string {
  if (codigo === 'invalid_credentials') return t.credencialesInvalidas
  if (codigo === 'email_not_confirmed') return t.correoSinConfirmar
  if (codigo === 'weak_password') return t.claveDebil
  return t.errorGenerico
}

export function Acceso({ t, modo, cambiarModo, volver, alRegistrar }: Props) {
  const [nombre, setNombre] = useState('')
  const [correo, setCorreo] = useState('')
  const [clave, setClave] = useState('')
  const [ocupado, setOcupado] = useState(false)
  const [aviso, setAviso] = useState<string | null>(null)
  const [error, setError] = useState<string | null>(null)

  function ir(m: Modo) {
    setAviso(null)
    setError(null)
    cambiarModo(m)
  }

  async function enviar(e: FormEvent) {
    e.preventDefault()
    setOcupado(true)
    setAviso(null)
    setError(null)
    const email = correo.trim()
    const destino = window.location.origin

    if (modo === 'entrar') {
      const { error } = await supabase.auth.signInWithPassword({ email, password: clave })
      if (error) setError(mensajeError(t, error.code))
    } else if (modo === 'crear') {
      const { data, error } = await supabase.auth.signUp({
        email,
        password: clave,
        options: { data: { nombre: nombre.trim() }, emailRedirectTo: destino },
      })
      if (error) setError(mensajeError(t, error.code))
      // Sin sesión todavía: falta confirmar el correo.
      else if (!data.session) alRegistrar(email, clave)
    } else {
      const { error } = await supabase.auth.resetPasswordForEmail(email, { redirectTo: destino })
      if (error) setError(t.errorGenerico)
      else setAviso(t.recuperarEnviado)
    }
    setOcupado(false)
  }

  async function google() {
    setError(null)
    const { error } = await supabase.auth.signInWithOAuth({
      provider: 'google',
      options: { redirectTo: window.location.origin },
    })
    if (error) setError(t.errorGenerico)
  }

  const titulo = modo === 'entrar' ? t.entrar : modo === 'crear' ? t.crearCuenta : t.recuperarTitulo
  const boton = modo === 'entrar' ? t.entrar : modo === 'crear' ? t.crearCuenta : t.recuperarBoton

  return (
    <main className="pantalla pantalla--centro">
      <div className="grupo">
        <span className="etiqueta">{t.marca}</span>
        <h1>{titulo}</h1>
        {modo === 'recuperar' && <p className="suave">{t.recuperarTexto}</p>}
      </div>

      {conGoogle && modo !== 'recuperar' && (
        <>
          <button type="button" className="secundario" onClick={() => void google()}>{t.conGoogle}</button>
          <div className="separador">{t.o}</div>
        </>
      )}

      <form className="tarjeta" onSubmit={enviar}>
        {modo === 'crear' && (
          <div className="grupo">
            <label htmlFor="nombre">{t.nombre}</label>
            <input id="nombre" required maxLength={40} autoComplete="given-name" value={nombre} onChange={(e) => setNombre(e.target.value)} />
          </div>
        )}
        <div className="grupo">
          <label htmlFor="correo">{t.correo}</label>
          <input id="correo" type="email" inputMode="email" autoComplete="email" required placeholder={t.correoEjemplo} value={correo} onChange={(e) => setCorreo(e.target.value)} />
        </div>
        {modo !== 'recuperar' && (
          <div className="grupo">
            <label htmlFor="clave">{t.clave}</label>
            <input
              id="clave"
              type="password"
              required
              minLength={8}
              autoComplete={modo === 'crear' ? 'new-password' : 'current-password'}
              aria-describedby={modo === 'crear' ? 'clave-ayuda' : undefined}
              value={clave}
              onChange={(e) => setClave(e.target.value)}
            />
            {modo === 'crear' && <span id="clave-ayuda" className="suave chico">{t.claveAyuda}</span>}
          </div>
        )}
        <button type="submit" disabled={ocupado}>{boton}</button>
        {aviso && <p className="aviso" role="status">{aviso}</p>}
        {error && <p className="error" role="alert">{error}</p>}
      </form>

      <div className="grupo">
        {modo === 'entrar' && <button type="button" className="texto" onClick={() => ir('recuperar')}>{t.olvideClave}</button>}
        {modo === 'entrar' && <button type="button" className="texto" onClick={() => ir('crear')}>{t.sinCuenta}</button>}
        {modo !== 'entrar' && <button type="button" className="texto" onClick={() => ir('entrar')}>{t.conCuenta}</button>}
        <button type="button" className="texto" onClick={volver}>{t.volver}</button>
      </div>
    </main>
  )
}
