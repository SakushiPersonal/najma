const CLAVE = 'najma.invitacion'

export type Invitacion = { codigo: string; valida: boolean; invita: string | null; invitado: string | null }

/** Lee el código del enlace (?invitacion=...) y lo guarda para después de iniciar sesión. */
export function capturarCodigo(): string | null {
  const url = new URL(window.location.href)
  const delEnlace = url.searchParams.get('invitacion')
  if (delEnlace) {
    const limpio = delEnlace.trim().toUpperCase().slice(0, 10)
    try { localStorage.setItem(CLAVE, limpio) } catch { /* sin almacenamiento: sigue en memoria */ }
    url.searchParams.delete('invitacion')
    window.history.replaceState(null, '', url.pathname + url.search + url.hash)
    return limpio
  }
  try { return localStorage.getItem(CLAVE) } catch { return null }
}

export function olvidarCodigo(): void {
  try { localStorage.removeItem(CLAVE) } catch { /* nada que limpiar */ }
}

export function enlaceInvitacion(codigo: string): string {
  return `${window.location.origin}/?invitacion=${encodeURIComponent(codigo)}`
}
