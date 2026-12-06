import { useState, type FormEvent } from 'react'
import { con, type Textos } from '../i18n'
import { supabase } from '../lib/supabase'
import type { Espacio } from '../lib/tipos'

type Props = {
  t: Textos
  yo: string
  nombre: string
  idioma: string
  espacio: Espacio
  /** Los datos cambiaron: hay que volver a leerlos. */
  alGuardar: () => void
  alVolver: () => void
}

const dos = (n: number) => String(n).padStart(2, '0')

export function Ajustes({ t, yo, nombre, idioma, espacio, alGuardar, alVolver }: Props) {
  const [miNombre, setMiNombre] = useState(nombre)
  const [miIdioma, setMiIdioma] = useState(idioma)
  const [hora, setHora] = useState(espacio.cambio_dia_hora)
  const [estado, setEstado] = useState<'listo' | 'guardando' | 'guardado' | 'error'>('listo')

  async function guardar(e: FormEvent) {
    e.preventDefault()
    setEstado('guardando')
    const perfil = await supabase.from('perfiles').update({ nombre: miNombre.trim(), idioma: miIdioma }).eq('id', yo)
    const dia = hora === espacio.cambio_dia_hora ? { error: null } : await supabase.rpc('configurar_espacio', { p_cambio_dia_hora: hora })
    if (perfil.error || dia.error) {
      setEstado('error')
      return
    }
    setEstado('guardado')
    alGuardar()
  }

  return (
    <main className="pantalla">
      <button type="button" className="texto" style={{ alignSelf: 'flex-start' }} onClick={alVolver}>{t.volver}</button>
      <h1>{t.ajustes}</h1>

      <form className="tarjeta" onSubmit={guardar}>
        <div className="grupo">
          <label htmlFor="aj-nombre">{t.perfilNombre}</label>
          <input id="aj-nombre" required maxLength={40} pattern=".*\S.*" value={miNombre} onChange={(e) => setMiNombre(e.target.value)} />
        </div>

        <div className="grupo">
          <label htmlFor="aj-idioma">{t.idiomaEtiqueta}</label>
          <select id="aj-idioma" value={miIdioma} onChange={(e) => setMiIdioma(e.target.value)}>
            <option value="es">Español</option>
            <option value="en">English</option>
          </select>
        </div>

        <div className="grupo">
          <label htmlFor="aj-hora">{t.cambioDiaEtiqueta}</label>
          <select id="aj-hora" aria-describedby="aj-hora-ayuda" value={hora} onChange={(e) => setHora(Number(e.target.value))}>
            {Array.from({ length: 24 }, (_, h) => (
              <option key={h} value={h}>{dos(h)}:00</option>
            ))}
          </select>
          <span id="aj-hora-ayuda" className="suave chico">{con(t.cambioDiaAyuda, { zona: espacio.zona_horaria.replace(/_/g, ' ') })}</span>
        </div>

        <button type="submit" disabled={estado === 'guardando'}>{t.guardar}</button>
        {estado === 'guardado' && <p className="aviso" role="status">{t.guardado}</p>}
        {estado === 'error' && <p className="error" role="alert">{t.errorGenerico}</p>}
      </form>

      <button type="button" className="texto empuja" onClick={() => void supabase.auth.signOut()}>{t.salir}</button>
    </main>
  )
}
