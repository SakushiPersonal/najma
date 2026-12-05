import { useState, type FormEvent } from 'react'
import type { Textos } from '../i18n'
import { supabase } from '../lib/supabase'
import type { Perfil } from '../lib/tipos'

type Props = { t: Textos; perfil: Perfil; alTerminar: () => void }

function mensajeError(t: Textos, mensaje: string | undefined): string {
  if (mensaje?.includes('codigo_invalido')) return t.codigoInvalido
  if (mensaje?.includes('ya_tiene_espacio')) return t.yaTieneEspacio
  return t.errorGenerico
}

export function Emparejar({ t, perfil, alTerminar }: Props) {
  const [nombre, setNombre] = useState(perfil.nombre ?? '')
  const [codigo, setCodigo] = useState('')
  const [ocupado, setOcupado] = useState(false)
  const [error, setError] = useState<string | null>(null)

  async function guardarNombre() {
    const limpio = nombre.trim()
    if (limpio && limpio !== perfil.nombre) {
      await supabase.from('perfiles').update({ nombre: limpio }).eq('id', perfil.id)
    }
  }

  async function ejecutar(accion: () => PromiseLike<{ error: { message: string } | null }>) {
    setOcupado(true)
    setError(null)
    await guardarNombre()
    const { error } = await accion()
    setOcupado(false)
    if (error) setError(mensajeError(t, error.message))
    else alTerminar()
  }

  function crear() {
    void ejecutar(() => supabase.rpc('crear_espacio'))
  }

  function unirse(e: FormEvent) {
    e.preventDefault()
    void ejecutar(() => supabase.rpc('unirse_espacio', { p_codigo: codigo }))
  }

  return (
    <main className="pantalla">
      <div className="grupo">
        <span className="etiqueta">{t.marca}</span>
        <h1>{t.emparejarTitulo}</h1>
      </div>

      <div className="grupo">
        <label htmlFor="nombre">{t.tuNombre}</label>
        <input id="nombre" autoComplete="given-name" maxLength={40} value={nombre} onChange={(e) => setNombre(e.target.value)} />
      </div>

      <section className="tarjeta">
        <h2>{t.crearTitulo}</h2>
        <p className="suave chico">{t.crearTexto}</p>
        <button type="button" onClick={crear} disabled={ocupado}>{t.crearBoton}</button>
      </section>

      <form className="tarjeta" onSubmit={unirse}>
        <h2>{t.unirseTitulo}</h2>
        <div className="grupo">
          <label htmlFor="codigo">{t.codigo}</label>
          <input
            id="codigo"
            required
            autoCapitalize="characters"
            autoComplete="off"
            spellCheck={false}
            maxLength={10}
            value={codigo}
            onChange={(e) => setCodigo(e.target.value.toUpperCase())}
          />
        </div>
        <button type="submit" className="secundario" disabled={ocupado}>{t.unirseBoton}</button>
      </form>

      {error && <p className="error" role="alert">{error}</p>}
      <button type="button" className="texto" onClick={() => void supabase.auth.signOut()}>{t.salir}</button>
    </main>
  )
}
