import { useState, type FormEvent } from 'react'
import type { Textos } from '../i18n'
import { supabase } from '../lib/supabase'
import type { Perfil, Sexo } from '../lib/tipos'

type Props = { t: Textos; perfil: Perfil; alTerminar: () => void }

/** Fecha de hoy como AAAA-MM-DD, para limitar el selector de fecha. */
function hoy(): string {
  const d = new Date()
  return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`
}

export function ConfigurarPerfil({ t, perfil, alTerminar }: Props) {
  const [nombre, setNombre] = useState(perfil.nombre ?? '')
  const [nacimiento, setNacimiento] = useState(perfil.fecha_nacimiento ?? '')
  const [sexo, setSexo] = useState<Sexo | ''>(perfil.sexo ?? '')
  const [ocupado, setOcupado] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const limite = hoy()

  async function guardar(e: FormEvent) {
    e.preventDefault()
    if (nacimiento < '1900-01-01' || nacimiento > limite) {
      setError(t.nacimientoInvalida)
      return
    }
    setOcupado(true)
    setError(null)
    const { error } = await supabase
      .from('perfiles')
      .update({
        nombre: nombre.trim(),
        fecha_nacimiento: nacimiento,
        sexo: sexo || null,
        configurado_en: new Date().toISOString(),
      })
      .eq('id', perfil.id)
    setOcupado(false)
    if (error) setError(t.errorGenerico)
    else alTerminar()
  }

  return (
    <main className="pantalla pantalla--centro">
      <div className="grupo">
        <span className="etiqueta">{t.marca}</span>
        <h1>{t.perfilTitulo}</h1>
        <p className="suave">{t.perfilTexto}</p>
      </div>

      <form className="tarjeta" onSubmit={guardar}>
        <div className="grupo">
          <label htmlFor="perfil-nombre">{t.perfilNombre}</label>
          <input
            id="perfil-nombre"
            required
            maxLength={40}
            pattern=".*\S.*"
            autoComplete="given-name"
            aria-describedby="perfil-nombre-ayuda"
            value={nombre}
            onChange={(e) => setNombre(e.target.value)}
          />
          <span id="perfil-nombre-ayuda" className="suave chico">{t.perfilNombreAyuda}</span>
        </div>

        <div className="grupo">
          <label htmlFor="perfil-nacimiento">{t.nacimiento}</label>
          <input
            id="perfil-nacimiento"
            type="date"
            required
            min="1900-01-01"
            max={limite}
            autoComplete="bday"
            value={nacimiento}
            onChange={(e) => setNacimiento(e.target.value)}
          />
        </div>

        <div className="grupo">
          <label htmlFor="perfil-sexo">{t.sexo} · {t.sexoOpcional}</label>
          <select id="perfil-sexo" value={sexo} onChange={(e) => setSexo(e.target.value as Sexo | '')}>
            <option value="">{t.sexoSinElegir}</option>
            <option value="mujer">{t.sexoMujer}</option>
            <option value="hombre">{t.sexoHombre}</option>
            <option value="otro">{t.sexoOtro}</option>
            <option value="prefiero_no_decir">{t.sexoNoDecir}</option>
          </select>
        </div>

        <button type="submit" disabled={ocupado}>{t.continuar}</button>
        {error && <p className="error" role="alert">{error}</p>}
      </form>

      <button type="button" className="texto" onClick={() => void supabase.auth.signOut()}>{t.salir}</button>
    </main>
  )
}
