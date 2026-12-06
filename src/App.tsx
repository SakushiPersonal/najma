import type { Session } from '@supabase/supabase-js'
import { useCallback, useEffect, useMemo, useState, useSyncExternalStore } from 'react'
import { idiomaInicial, textos } from './i18n'
import { capturarCodigo, olvidarCodigo, type Invitacion } from './lib/invitacion'
import { supabase } from './lib/supabase'
import type { Espacio, Miembro, Perfil } from './lib/tipos'
import { Acceso, type Modo } from './pantallas/Acceso'
import { Bienvenida } from './pantallas/Bienvenida'
import { ConfigurarPerfil } from './pantallas/ConfigurarPerfil'
import { Emparejar } from './pantallas/Emparejar'
import { EsperaCorreo } from './pantallas/EsperaCorreo'
import { Inicio } from './pantallas/Inicio'
import { NuevaClave } from './pantallas/NuevaClave'

// Estado de la conexión del dispositivo.
function suscribirConexion(avisar: () => void): () => void {
  window.addEventListener('online', avisar)
  window.addEventListener('offline', avisar)
  return () => {
    window.removeEventListener('online', avisar)
    window.removeEventListener('offline', avisar)
  }
}

type Datos = { perfil: Perfil; espacio: Espacio | null; miembros: Miembro[] }
type FilaInvitacion = { valida: boolean; invita: string | null; invitado: string | null }

async function cargarDatos(usuarioId: string): Promise<Datos> {
  const { data: perfil, error } = await supabase
    .from('perfiles')
    .select('id, nombre, idioma, zona_horaria, fecha_nacimiento, sexo, configurado_en, avatar')
    .eq('id', usuarioId)
    .single<Perfil>()
  if (error || !perfil) throw error ?? new Error('perfil')

  // La zona horaria y el idioma se toman del dispositivo la primera vez.
  const zona = Intl.DateTimeFormat().resolvedOptions().timeZone
  if (perfil.zona_horaria === 'UTC' && zona && zona !== 'UTC') {
    const idioma = idiomaInicial()
    await supabase.from('perfiles').update({ zona_horaria: zona, idioma }).eq('id', usuarioId)
    perfil.zona_horaria = zona
    perfil.idioma = idioma
  }

  const { data: espacio } = await supabase
    .from('espacios')
    .select('id, nombre, codigo_invitacion, codigo_vence_en, nombre_invitado, semilla, zona_horaria, cambio_dia_hora')
    .limit(1)
    .maybeSingle<Espacio>()

  if (!espacio) return { perfil, espacio: null, miembros: [] }

  const { data: miembros } = await supabase
    .from('miembros')
    .select('perfil_id, perfiles (id, nombre, zona_horaria, fecha_nacimiento, avatar)')
    .eq('espacio_id', espacio.id)
    .returns<Miembro[]>()

  return { perfil, espacio, miembros: miembros ?? [] }
}

async function consultarInvitacion(codigo: string): Promise<Invitacion> {
  const { data } = await supabase.rpc('ver_invitacion', { p_codigo: codigo }).maybeSingle<FilaInvitacion>()
  return { codigo, valida: data?.valida ?? false, invita: data?.invita ?? null, invitado: data?.invitado ?? null }
}

export default function App() {
  const enLinea = useSyncExternalStore(suscribirConexion, () => navigator.onLine)
  return (
    <>
      {!enLinea && <div className="sin-conexion" role="status">{textos(idiomaInicial()).sinConexion}</div>}
      <Contenido />
    </>
  )
}

function Contenido() {
  const [sesion, setSesion] = useState<Session | null | undefined>(undefined)
  const [recuperando, setRecuperando] = useState(false)
  const [vista, setVista] = useState<'bienvenida' | Modo>('bienvenida')
  // Cuenta recién creada que aún no confirma su correo. Solo vive en memoria.
  const [pendiente, setPendiente] = useState<{ correo: string; clave: string } | null>(null)
  const [codigo] = useState(capturarCodigo)
  const [invitacion, setInvitacion] = useState<Invitacion | null>(null)
  const [cargados, setDatos] = useState<Datos | null>(null)
  const [fallo, setFallo] = useState(false)
  const usuarioId = sesion?.user.id
  // Los datos solo valen para la cuenta que los cargó.
  const datos = cargados && cargados.perfil.id === usuarioId ? cargados : null
  const t = useMemo(() => textos(datos?.perfil.idioma ?? idiomaInicial()), [datos?.perfil.idioma])

  useEffect(() => {
    void supabase.auth.getSession().then(({ data }) => setSesion(data.session))
    const { data } = supabase.auth.onAuthStateChange((evento, nueva) => {
      if (evento === 'PASSWORD_RECOVERY') setRecuperando(true)
      // Con sesión iniciada ya no hace falta guardar los datos del registro.
      if (nueva) setPendiente(null)
      setSesion(nueva)
    })
    return () => data.subscription.unsubscribe()
  }, [])

  useEffect(() => {
    if (codigo) void consultarInvitacion(codigo).then(setInvitacion)
  }, [codigo])

  const recargar = useCallback(() => {
    if (!usuarioId) return
    cargarDatos(usuarioId).then(
      (nuevos) => {
        setDatos(nuevos)
        setFallo(false)
        // Quien ya tiene un cielo no necesita la invitación guardada.
        if (nuevos.espacio) olvidarCodigo()
      },
      () => setFallo(true),
    )
  }, [usuarioId])

  useEffect(() => {
    recargar()
  }, [recargar])

  // Mientras falta la pareja, se revisa cada pocos segundos si ya se unió.
  const esperando = datos?.espacio != null && datos.miembros.length < 2
  useEffect(() => {
    if (!esperando) return
    const id = window.setInterval(recargar, 8000)
    return () => window.clearInterval(id)
  }, [esperando, recargar])

  const cargando = <main className="pantalla pantalla--centro"><p className="suave">{t.cargando}</p></main>

  if (sesion === undefined) return cargando
  if (recuperando && sesion) return <NuevaClave t={t} alTerminar={() => setRecuperando(false)} />
  if (!sesion) {
    if (pendiente) {
      return <EsperaCorreo t={t} correo={pendiente.correo} clave={pendiente.clave} alCancelar={() => setPendiente(null)} />
    }
    if (vista === 'bienvenida') {
      return <Bienvenida t={t} invitacion={invitacion} alCrear={() => setVista('crear')} alEntrar={() => setVista('entrar')} />
    }
    return (
      <Acceso
        t={t}
        modo={vista}
        cambiarModo={setVista}
        volver={() => setVista('bienvenida')}
        alRegistrar={(correo, clave) => setPendiente({ correo, clave })}
      />
    )
  }
  if (fallo) {
    return (
      <main className="pantalla pantalla--centro">
        <p className="error" role="alert">{t.errorGenerico}</p>
        <button type="button" className="secundario" onClick={recargar}>{t.volver}</button>
      </main>
    )
  }
  if (!datos) return cargando
  // Antes de emparejar, cada persona confirma sus propios datos.
  if (!datos.perfil.configurado_en) return <ConfigurarPerfil t={t} perfil={datos.perfil} alTerminar={recargar} />
  if (!datos.espacio) return <Emparejar t={t} perfil={datos.perfil} invitacion={invitacion} alTerminar={recargar} />
  return (
    <Inicio
      t={t}
      espacio={datos.espacio}
      miembros={datos.miembros}
      yo={sesion.user.id}
      idioma={datos.perfil.idioma}
      alCambiar={recargar}
    />
  )
}
