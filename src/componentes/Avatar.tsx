import { urlAvatar } from '../lib/avatar'

type Props = { nombre: string | null | undefined; ruta: string | null | undefined; tamano?: 'chico' | 'grande' }

/** Foto de perfil redonda; sin foto muestra la inicial del nombre. */
export function Avatar({ nombre, ruta, tamano }: Props) {
  const url = urlAvatar(ruta)
  return (
    <span className={`avatar${tamano ? ` avatar--${tamano}` : ''}`} aria-hidden="true">
      {url ? <img src={url} alt="" /> : (nombre?.trim().charAt(0) || '·')}
    </span>
  )
}
