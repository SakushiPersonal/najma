import { supabase } from './supabase'

/**
 * Avisa cuando cambia algo del espacio (citas, rondas o recuerdos). No trae
 * los datos: quien escucha vuelve a leer lo que necesita. Devuelve la función
 * para dejar de escuchar.
 */
export function escucharEspacio(espacioId: string, alCambiar: () => void): () => void {
  const canal = supabase.channel(`espacio-${espacioId}`)
  for (const tabla of ['citas', 'rondas', 'recuerdos']) {
    canal.on(
      'postgres_changes' as never,
      { event: '*', schema: 'public', table: tabla, filter: `espacio_id=eq.${espacioId}` } as never,
      alCambiar,
    )
  }
  canal.subscribe()
  return () => {
    void supabase.removeChannel(canal)
  }
}
