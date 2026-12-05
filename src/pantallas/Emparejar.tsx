import { useState, type FormEvent } from 'react'
import { con, type Textos } from '../i18n'
import { olvidarCodigo, type Invitacion } from '../lib/invitacion'
import { supabase } from '../lib/supabase'
import type { Perfil } from '../lib/tipos'
import { TarjetaInvitacion } from './Bienvenida'

type Props = { t: Textos; perfil: Perfil; invitacion: Invitacion | null; alTerminar: () => void }

function mensajeError(t: Textos, mensaje: string | undefined): string {
  if (mensaje?.includes('codigo_invalido')) return t.codigoInvalido
  if (mensaje?.includes('ya_tiene_espacio')) return t.yaTieneEspacio
  return t.errorGenerico
}

export function Emparejar({ t, perfil, invitacion, alTerminar }: Props) {
  const [nombre, setNombre] = useState(perfil.nombre ?? '')
  const [nombrePareja, setNombrePareja] = useState('')
  const [codigo, setCodigo] = useState('')
  const [ignorarInvitacion, setIgnorarInvitacion] = useState(false)
  const [ocupado, setOcupado] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const invitado = invitacion?.valida && !ignorarInvitacion ? invitacion : null

  async function ejecutar(accion: () => PromiseLike<{ error: { message: string } | null }>) {
    setOcupado(true)
    setError(null)
    const limpio = nombre.trim()
    if (limpio && limpio !== perfil.nombre) {
      await supabase.from('perfiles').update({ nombre: limpio }).eq('id', perfil.id)
    }
    const { error } = await accion()
    setOcupado(false)
    if (error) {
      setError(mensajeError(t, error.message))
    } else {
      olvidarCodigo()
      alTerminar()
    }
  }

  function crear(e: FormEvent) {
    e.preventDefault()
    void ejecutar(() => supabase.rpc('crear_espacio', { p_nombre_pareja: nombrePareja }))
  }

  function unirse(e: FormEvent, conCodigo: string) {
    e.preventDefault()
    void ejecutar(() => supabase.rpc('unirse_espacio', { p_codigo: conCodigo }))
  }

  return (
    <main className="pantalla">
      <div className="grupo">
        <span className="etiqueta">{t.marca}</span>
        <h1>{perfil.nombre ? con(t.hola, { nombre: perfil.nombre }) : t.marca}</h1>
      </div>

      {!perfil.nombre && (
        <div className="grupo">
          <label htmlFor="nombre">{t.nombre}</label>
          <input id="nombre" maxLength={40} autoComplete="given-name" value={nombre} onChange={(e) => setNombre(e.target.value)} />
        </div>
      )}

      {invitacion && !invitacion.valida && !ignorarInvitacion && <TarjetaInvitacion t={t} invitacion={invitacion} />}

      {invitado ? (
        <>
          <form className="tarjeta invitacion" onSubmit={(e) => unirse(e, invitado.codigo)}>
            <h2>{invitado.invita ? con(t.invitacionDe, { invita: invitado.invita }) : t.invitacionSinNombre}</h2>
            <button type="submit" disabled={ocupado}>
              {invitado.invita ? con(t.unirseA, { invita: invitado.invita }) : t.unirseSinNombre}
            </button>
          </form>
          <button type="button" className="texto" onClick={() => setIgnorarInvitacion(true)}>{t.otraOpcion}</button>
        </>
      ) : (
        <>
          <form className="tarjeta" onSubmit={crear}>
            <h2>{t.crearTitulo}</h2>
            <div className="grupo">
              <label htmlFor="pareja">{t.nombrePareja}</label>
              <input id="pareja" required maxLength={40} aria-describedby="pareja-ayuda" value={nombrePareja} onChange={(e) => setNombrePareja(e.target.value)} />
              <span id="pareja-ayuda" className="suave chico">{t.nombreParejaAyuda}</span>
            </div>
            <button type="submit" disabled={ocupado}>{t.crearBoton}</button>
          </form>

          <form className="tarjeta" onSubmit={(e) => unirse(e, codigo)}>
            <h2>{t.unirseTitulo}</h2>
            <div className="grupo">
              <label htmlFor="codigo">{t.codigo}</label>
              <input id="codigo" required autoCapitalize="characters" autoComplete="off" spellCheck={false} maxLength={10} value={codigo} onChange={(e) => setCodigo(e.target.value.toUpperCase())} />
            </div>
            <button type="submit" className="secundario" disabled={ocupado}>{t.unirseBoton}</button>
          </form>
        </>
      )}

      {error && <p className="error" role="alert">{error}</p>}
      <button type="button" className="texto" onClick={() => void supabase.auth.signOut()}>{t.salir}</button>
    </main>
  )
}
