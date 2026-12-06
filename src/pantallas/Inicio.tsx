import { useCallback, useEffect, useState } from 'react'
import { Cielo } from '../componentes/Cielo'
import { con, type Textos } from '../i18n'
import {
  abrirCita,
  ErrorCita,
  listarRecuerdos,
  meToca,
  registrarVista,
  verCita,
  type Cita as DatosCita,
  type Recuerdo as DatosRecuerdo,
  type RondaNueva,
} from '../lib/citas'
import { enlaceInvitacion } from '../lib/invitacion'
import { supabase } from '../lib/supabase'
import { escucharEspacio } from '../lib/tiempoReal'
import type { Espacio, Miembro } from '../lib/tipos'
import { ArmarCita } from './ArmarCita'
import { Cita } from './Cita'
import { Recuerdo } from './Recuerdo'

type Props = { t: Textos; espacio: Espacio; miembros: Miembro[]; yo: string; idioma: string; alCambiar: () => void }
type Vista = { tipo: 'cielo' } | { tipo: 'armar' } | { tipo: 'cita' } | { tipo: 'recuerdo'; id: string }

function esAdulto(nacimiento: string | null | undefined): boolean {
  if (!nacimiento) return false
  const limite = new Date()
  limite.setFullYear(limite.getFullYear() - 18)
  return new Date(`${nacimiento}T00:00:00`) <= limite
}

function hora(zona: string | undefined): string {
  try {
    return new Intl.DateTimeFormat(undefined, { hour: '2-digit', minute: '2-digit', timeZone: zona }).format(new Date())
  } catch {
    return ''
  }
}

export function Inicio({ t, espacio, miembros, yo, idioma, alCambiar }: Props) {
  const [vista, setVista] = useState<Vista>({ tipo: 'cielo' })
  const [recuerdos, setRecuerdos] = useState<DatosRecuerdo[]>([])
  const [cita, setCita] = useState<DatosCita | null>(null)
  const [ocupado, setOcupado] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const [copiado, setCopiado] = useState(false)
  // Sube cada vez que el servidor avisa de un cambio en el espacio.
  const [pulso, setPulso] = useState(0)
  // La hora de carga basta para saber si el código venció; la pantalla se recarga sola mientras espera.
  const [ahora] = useState(() => Date.now())

  const completo = miembros.length === 2
  const pareja = miembros.find((m) => m.perfil_id !== yo)?.perfiles
  const mio = miembros.find((m) => m.perfil_id === yo)?.perfiles
  const nombrePareja = pareja?.nombre ?? t.tuPareja
  const adultos = esAdulto(mio?.fecha_nacimiento) && esAdulto(pareja?.fecha_nacimiento)
  const codigo = espacio.codigo_invitacion
  const vencido = !codigo || (espacio.codigo_vence_en != null && Date.parse(espacio.codigo_vence_en) < ahora)
  const enlace = codigo ? enlaceInvitacion(codigo) : ''

  const actualizar = useCallback(() => {
    if (!completo) return
    listarRecuerdos().then(setRecuerdos, () => undefined)
    verCita().then(setCita, () => undefined)
  }, [completo])

  // En el cielo se revisa cada tanto si la pareja abrió una cita o jugó su turno.
  const recuerdo = vista.tipo === 'recuerdo' ? recuerdos.find((r) => r.id === vista.id) : undefined
  const enCielo = vista.tipo === 'cielo' || (vista.tipo === 'cita' && !cita) || (vista.tipo === 'recuerdo' && !recuerdo)

  // Tiempo real: el servidor avisa de cada cambio en el espacio.
  useEffect(() => {
    if (!completo) return
    return escucharEspacio(espacio.id, () => setPulso((n) => n + 1))
  }, [completo, espacio.id])

  // En el cielo se vuelve a leer con cada aviso y, por si el aviso no llega, cada cierto tiempo.
  useEffect(() => {
    if (!enCielo) return
    actualizar()
    const id = window.setInterval(actualizar, 20000)
    return () => window.clearInterval(id)
  }, [enCielo, actualizar, pulso])

  async function empezar(rondas: RondaNueva[]) {
    setOcupado(true)
    setError(null)
    try {
      setCita(await abrirCita(rondas))
      setVista({ tipo: 'cita' })
    } catch (e) {
      const codigo = e instanceof ErrorCita ? e.codigo : 'error'
      if (codigo === 'cita_abierta') {
        setError(t.citaYaAbierta)
        setVista({ tipo: 'cielo' })
      } else {
        setError(codigo === 'nivel_no_permitido' ? t.nivelNoPermitido : t.errorGenerico)
      }
    } finally {
      setOcupado(false)
    }
  }

  async function alTerminarCita(recuerdoId: string | null) {
    setCita(null)
    if (!recuerdoId) {
      setVista({ tipo: 'cielo' })
      return
    }
    setRecuerdos(await listarRecuerdos().catch(() => recuerdos))
    setVista({ tipo: 'recuerdo', id: recuerdoId })
  }

  function abrirRecuerdo(r: DatosRecuerdo) {
    registrarVista(r, yo)
    setVista({ tipo: 'recuerdo', id: r.id })
  }

  async function copiar() {
    try {
      await navigator.clipboard.writeText(enlace)
      setCopiado(true)
    } catch {
      setCopiado(false)
    }
  }

  async function compartir() {
    if (!navigator.share) return copiar()
    try {
      await navigator.share({ text: con(t.mensajeInvitacion, { enlace }) })
    } catch {
      /* la persona cerró el menú de compartir */
    }
  }

  async function renovar() {
    const { error } = await supabase.rpc('renovar_codigo')
    if (!error) alCambiar()
  }

  if (vista.tipo === 'cita' && cita) {
    return (
      <Cita
        t={t}
        inicial={cita}
        yo={yo}
        nombrePareja={nombrePareja}
        idioma={idioma}
        pulso={pulso}
        alTerminar={(id) => void alTerminarCita(id)}
        alSalir={() => setVista({ tipo: 'cielo' })}
      />
    )
  }

  if (vista.tipo === 'armar') {
    return (
      <ArmarCita
        t={t}
        adultos={adultos}
        ocupado={ocupado}
        error={error}
        alComenzar={(rondas) => void empezar(rondas)}
        alVolver={() => {
          setError(null)
          setVista({ tipo: 'cielo' })
        }}
      />
    )
  }

  if (recuerdo) {
    return (
      <Recuerdo
        t={t}
        recuerdo={recuerdo}
        yo={yo}
        nombrePareja={nombrePareja}
        idioma={idioma}
        alVolver={() => setVista({ tipo: 'cielo' })}
      />
    )
  }

  return (
    <main className="pantalla">
      <div className="fila">
        <div className="grupo">
          <span className="etiqueta">{t.lema}</span>
          <h1>{t.marca}</h1>
        </div>
        {completo && (
          <div className="grupo chico suave" style={{ textAlign: 'end', gap: 2 }}>
            <span>{mio?.nombre ?? '·'} {hora(mio?.zona_horaria)}</span>
            <span>{pareja?.nombre ?? '·'} {hora(pareja?.zona_horaria)}</span>
          </div>
        )}
      </div>

      <Cielo t={t} recuerdos={recuerdos} idioma={idioma} alAbrir={abrirRecuerdo} />

      {completo && cita && (
        <section className="tarjeta invitacion">
          <span className="etiqueta">{t.citaEnCurso}</span>
          <h2>{meToca(cita) ? t.tuTurno : con(t.esperandoA, { nombre: nombrePareja })}</h2>
          <button type="button" onClick={() => setVista({ tipo: 'cita' })}>{t.continuar}</button>
        </section>
      )}

      {completo && !cita && (
        <button type="button" onClick={() => setVista({ tipo: 'armar' })}>{t.empezarCita}</button>
      )}

      {!completo && (
        <section className="tarjeta">
          <h2>{t.esperandoTitulo}</h2>
          {vencido ? (
            <>
              <p className="error" role="status">{t.codigoVencido}</p>
              <button type="button" onClick={() => void renovar()}>{t.renovar}</button>
            </>
          ) : (
            <>
              <p className="suave chico">{t.esperandoTexto}</p>
              <div className="codigo" aria-label={t.codigo}>{codigo}</div>
              <p className="enlace" aria-label={t.enlace}>{enlace}</p>
              <button type="button" onClick={() => void compartir()}>{t.compartir}</button>
              <button type="button" className="secundario" onClick={() => void copiar()}>
                {copiado ? t.copiado : t.copiarEnlace}
              </button>
            </>
          )}
        </section>
      )}

      {error && <p className="error" role="alert">{error}</p>}
      <button type="button" className="texto" onClick={() => void supabase.auth.signOut()}>{t.salir}</button>
    </main>
  )
}
