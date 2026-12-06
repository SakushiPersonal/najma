import { useEffect, useRef, useState } from 'react'
import type { Textos } from '../i18n'
import { Avatar } from './Avatar'

type Persona = { nombre: string | null; avatar: string | null } | null | undefined
type Props = { t: Textos; yo: Persona; pareja?: Persona; alConfigurar: () => void; alSalir: () => void }

/** Foto de perfil en la cabecera; al tocarla abre el menú de la cuenta. */
export function MenuPerfil({ t, yo, pareja, alConfigurar, alSalir }: Props) {
  const [abierto, setAbierto] = useState(false)
  const raiz = useRef<HTMLDivElement>(null)
  const boton = useRef<HTMLButtonElement>(null)

  // Se cierra al tocar fuera o con Escape.
  useEffect(() => {
    if (!abierto) return
    const fuera = (e: PointerEvent) => {
      if (!raiz.current?.contains(e.target as Node)) setAbierto(false)
    }
    const tecla = (e: KeyboardEvent) => {
      if (e.key !== 'Escape') return
      setAbierto(false)
      boton.current?.focus()
    }
    document.addEventListener('pointerdown', fuera)
    document.addEventListener('keydown', tecla)
    return () => {
      document.removeEventListener('pointerdown', fuera)
      document.removeEventListener('keydown', tecla)
    }
  }, [abierto])

  return (
    <div className="perfil" ref={raiz}>
      {pareja && <Avatar nombre={pareja.nombre} ruta={pareja.avatar} tamano="chico" />}
      <button ref={boton} type="button" className="perfil__boton" aria-haspopup="menu" aria-expanded={abierto} aria-label={t.menuPerfil} onClick={() => setAbierto(!abierto)}>
        <Avatar nombre={yo?.nombre} ruta={yo?.avatar} />
      </button>
      {abierto && (
        <div className="perfil__menu" role="menu">
          <span className="perfil__nombre">{yo?.nombre ?? '·'}</span>
          <button type="button" role="menuitem" autoFocus onClick={() => { setAbierto(false); alConfigurar() }}>{t.configuracion}</button>
          <button type="button" role="menuitem" onClick={alSalir}>{t.salir}</button>
        </div>
      )}
    </div>
  )
}
