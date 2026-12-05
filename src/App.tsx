import type { Session } from '@supabase/supabase-js'
import { useCallback, useEffect, useMemo, useState } from 'react'
import { idiomaInicial, textos } from './i18n'
import { supabase } from './lib/supabase'
import type { Espacio, Miembro, Perfil } from './lib/tipos'
import { Emparejar } from './pantallas/Emparejar'
import { Entrar } from './pantallas/Entrar'
import { Inicio } from './pantallas/Inicio'

type Datos = { perfil: Perfil; espacio: Espacio | null; miembros: Miembro[] }

async function cargarDatos(usuarioId: string): Promise<Datos> {
  const { data: perfil, error } = await supabase
    .from('perfiles')
    .select('id, nombre, idioma, zona_horaria')
    .eq('id', usuarioId)
    .single<Perfil>()
  if (error || !perfil) throw error ?? new Error('perfil')

  // La zona horaria se toma del dispositivo la primera vez.
  const zona = Intl.DateTimeFormat().resolvedOptions().timeZone
  if (perfil.zona_horaria === 'UTC' && zona && zona !== 'UTC') {
    await supabase.from('perfiles').update({ zona_horaria: zona, idioma: idiomaInicial() }).eq('id', usuarioId)
    perfil.zona_horaria = zona
  }

  const { data: espacio } = await supabase
    .from('espacios')
    .select('id, nombre, codigo_invitacion, codigo_vence_en, semilla')
    .limit(1)
    .maybeSingle<Espacio>()

  if (!espacio) return { perfil, espacio: null, miembros: [] }

  const { data: miembros } = await supabase
    .from('miembros')
    .select('perfil_id, perfiles (id, nombre, zona_horaria)')
    .eq('espacio_id', espacio.id)
    .returns<Miembro[]>()

  return { perfil, espacio, miembros: miembros ?? [] }
}

export default function App() {
  const [sesion, setSesion] = useState<Session | null | undefined>(undefined)
  const [cargados, setDatos] = useState<Datos | null>(null)
  const [fallo, setFallo] = useState(false)
  const usuarioId = sesion?.user.id
  // Los datos solo valen para la cuenta que los cargó.
  const datos = cargados && cargados.perfil.id === usuarioId ? cargados : null
  const t = useMemo(() => textos(datos?.perfil.idioma ?? idiomaInicial()), [datos?.perfil.idioma])

  useEffect(() => {
    void supabase.auth.getSession().then(({ data }) => setSesion(data.session))
    const { data } = supabase.auth.onAuthStateChange((_evento, nueva) => setSesion(nueva))
    return () => data.subscription.unsubscribe()
  }, [])

  const recargar = useCallback(() => {
    if (!usuarioId) return
    cargarDatos(usuarioId).then(
      (nuevos) => {
        setDatos(nuevos)
        setFallo(false)
      },
      () => setFallo(true),
    )
  }, [usuarioId])

  useEffect(() => {
    recargar()
  }, [usuarioId, recargar])

  // Mientras falta la pareja, se revisa cada pocos segundos si ya se unió.
  const esperando = datos?.espacio != null && datos.miembros.length < 2
  useEffect(() => {
    if (!esperando) return
    const id = window.setInterval(recargar, 8000)
    return () => window.clearInterval(id)
  }, [esperando, recargar])

  if (sesion === undefined) return <main className="pantalla pantalla--centro"><p className="suave">{t.cargando}</p></main>
  if (!sesion) return <Entrar t={t} />
  if (fallo) {
    return (
      <main className="pantalla pantalla--centro">
        <p className="error" role="alert">{t.errorGenerico}</p>
        <button type="button" className="secundario" onClick={recargar}>↻</button>
      </main>
    )
  }
  if (!datos) return <main className="pantalla pantalla--centro"><p className="suave">{t.cargando}</p></main>
  if (!datos.espacio) return <Emparejar t={t} perfil={datos.perfil} alTerminar={recargar} />
  return <Inicio t={t} espacio={datos.espacio} miembros={datos.miembros} yo={sesion.user.id} />
}
