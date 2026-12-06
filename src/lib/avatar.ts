import { supabase } from './supabase'

const BUCKET = 'avatares'
const LADO = 320

/** Dirección pública de una foto de perfil, o null si la persona no tiene. */
export function urlAvatar(ruta: string | null | undefined): string | null {
  return ruta ? supabase.storage.from(BUCKET).getPublicUrl(ruta).data.publicUrl : null
}

/** Recorta al centro y reduce la imagen: una foto de perfil no necesita más. */
async function reducir(archivo: File): Promise<Blob> {
  const imagen = await createImageBitmap(archivo, { imageOrientation: 'from-image' })
  const lado = Math.min(imagen.width, imagen.height)
  const lienzo = document.createElement('canvas')
  lienzo.width = LADO
  lienzo.height = LADO
  const ctx = lienzo.getContext('2d')
  if (!ctx) throw new Error('sin_lienzo')
  ctx.drawImage(imagen, (imagen.width - lado) / 2, (imagen.height - lado) / 2, lado, lado, 0, 0, LADO, LADO)
  imagen.close()
  return new Promise((resolver, rechazar) =>
    lienzo.toBlob((b) => (b ? resolver(b) : rechazar(new Error('sin_imagen'))), 'image/jpeg', 0.85),
  )
}

/** Sube la foto, la deja en el perfil y borra la anterior. Devuelve la ruta nueva. */
export async function subirAvatar(yo: string, archivo: File, anterior: string | null): Promise<string> {
  const ruta = `${yo}/${Date.now()}.jpg`
  const subida = await supabase.storage.from(BUCKET).upload(ruta, await reducir(archivo), { contentType: 'image/jpeg', cacheControl: '31536000' })
  if (subida.error) throw subida.error
  const { error } = await supabase.from('perfiles').update({ avatar: ruta }).eq('id', yo)
  if (error) throw error
  if (anterior) void supabase.storage.from(BUCKET).remove([anterior])
  return ruta
}

export async function quitarAvatar(yo: string, anterior: string | null): Promise<void> {
  const { error } = await supabase.from('perfiles').update({ avatar: null }).eq('id', yo)
  if (error) throw error
  if (anterior) void supabase.storage.from(BUCKET).remove([anterior])
}
