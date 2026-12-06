import { useCallback, useEffect, useState } from 'react'
import { Cielo } from '../componentes/Cielo'
import { MenuPerfil } from '../componentes/MenuPerfil'
import { con, type Textos } from '../i18n'
import {
  abrirCita,
  ErrorCita,
  listarRecuerdos,
  meToca,
  partidasAbiertas,
  registrarVista,
  type Cita as DatosCita,
  type Recuerdo as DatosRecuerdo,
  type RondaNueva,
} from '../lib/citas'
import { fechaLocal, preguntaDeHoy, responderPregunta, responderQuiz, type PreguntaHoy } from '../lib/dia'
import { juegos } from '../juegos'
import { enlaceInvitacion } from '../lib/invitacion'
import { supabase } from '../lib/supabase'
import { escucharEspacio } from '../lib/tiempoReal'
import type { Espacio, Miembro } from '../lib/tipos'
import { Ajustes } from './Ajustes'
import { Cita } from './Cita'
import { Juegos } from './Juegos'
import { PreguntaDelDia } from './PreguntaDelDia'
import { Recuerdo } from './Recuerdo'

type Props = { t: Textos; espacio: Espacio; miembros: Miembro[]; yo: string; idioma: string; alCambiar: () => void }
type Vista =
  | { tipo: 'cielo' }
  | { tipo: 'juegos' }
  | { tipo: 'ajustes' }
  | { tipo: 'partida'; id: string }
  | { tipo: 'pregunta'; ayer: boolean }
  | { tipo: 'quiz'; ayer: boolean }
  | { tipo: 'recuerdo'; fecha: string }

function esAdulto(nacimiento: string | null | undefined): boolean {
  if (!nacimiento) return false
  const limite = new Date()
  limite.setFullYear(limite.getFullYear() - 18)
  return new Date(`${nacimiento}T00:00:00`) <= limite
}

function hora(momento: Date, zona?: string): string {
  try {
    return new Intl.DateTimeFormat(undefined, { hour: '2-digit', minute: '2-digit', timeZone: zona }).format(momento)
  } catch {
    return ''
  }
}

export function Inicio({ t, espacio, miembros, yo, idioma, alCambiar }: Props) {
  const [vista, setVista] = useState<Vista>({ tipo: 'cielo' })
  const [recuerdos, setRecuerdos] = useState<DatosRecuerdo[]>([])
  const [partidas, setPartidas] = useState<DatosCita[]>([])
  const [pregunta, setPregunta] = useState<PreguntaHoy | null>(null)
  const [ocupado, setOcupado] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const [copiado, setCopiado] = useState(false)
  // Sube cada vez que el servidor avisa de un cambio en el espacio.
  const [pulso, setPulso] = useState(0)
  // La hora de carga basta para la cabecera y para saber si el código venció.
  const [ahora] = useState(() => new Date())

  const completo = miembros.length === 2
  const pareja = miembros.find((m) => m.perfil_id !== yo)?.perfiles
  const mio = miembros.find((m) => m.perfil_id === yo)?.perfiles
  const nombrePareja = pareja?.nombre ?? t.tuPareja
  const adultos = esAdulto(mio?.fecha_nacimiento) && esAdulto(pareja?.fecha_nacimiento)
  const codigo = espacio.codigo_invitacion
  const vencido = !codigo || (espacio.codigo_vence_en != null && Date.parse(espacio.codigo_vence_en) < ahora.getTime())
  const enlace = codigo ? enlaceInvitacion(codigo) : ''
  const hoy = pregunta?.fecha ?? fechaLocal()

  const actualizar = useCallback(() => {
    if (!completo) return
    listarRecuerdos().then(setRecuerdos, () => undefined)
    partidasAbiertas().then(setPartidas, () => undefined)
    preguntaDeHoy().then(setPregunta, () => undefined)
  }, [completo])

  const partida = vista.tipo === 'partida' ? partidas.find((p) => p.id === vista.id) : undefined
  const recuerdo = vista.tipo === 'recuerdo' ? recuerdos.find((r) => r.fecha === vista.fecha) : undefined
  const enCielo =
    vista.tipo === 'cielo' ||
    (vista.tipo === 'partida' && !partida) ||
    (vista.tipo === 'recuerdo' && !recuerdo) ||
    ((vista.tipo === 'pregunta' || vista.tipo === 'quiz') && !pregunta)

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

  async function jugar(ronda: RondaNueva) {
    setOcupado(true)
    setError(null)
    try {
      const nueva = await abrirCita([ronda])
      if (!nueva) throw new ErrorCita('error')
      setPartidas((actuales) => [...actuales, nueva])
      setVista({ tipo: 'partida', id: nueva.id })
    } catch (e) {
      const codigoError = e instanceof ErrorCita ? e.codigo : 'error'
      setError(
        codigoError === 'nivel_no_permitido' ? t.nivelNoPermitido : codigoError === 'demasiadas_partidas' ? t.demasiadasPartidas : t.errorGenerico,
      )
    } finally {
      setOcupado(false)
    }
  }

  // Después de completar algo, se abre el recuerdo del día al que pertenece.
  async function abrirDia(fecha: string) {
    setRecuerdos(await listarRecuerdos().catch(() => recuerdos))
    setVista({ tipo: 'recuerdo', fecha })
  }

  async function alTerminarPartida(partidaId: string, recuerdoId: string | null) {
    setPartidas((actuales) => actuales.filter((p) => p.id !== partidaId))
    if (!recuerdoId) {
      setVista({ tipo: 'cielo' })
      return
    }
    const lista = await listarRecuerdos().catch(() => recuerdos)
    setRecuerdos(lista)
    const delDia = lista.find((r) => r.id === recuerdoId)
    setVista(delDia ? { tipo: 'recuerdo', fecha: delDia.fecha } : { tipo: 'cielo' })
  }

  async function responder(texto: string, fecha: string, ayer: boolean) {
    const nueva = await responderPregunta(texto, ayer ? fecha : undefined)
    setPregunta(nueva)
    // Si con esta respuesta quedaron las dos, se muestra el recuerdo de ese día.
    const completaAhora = ayer ? nueva?.pendiente == null : nueva?.completa === true
    if (completaAhora) await abrirDia(fecha)
  }

  async function responderElQuiz(respuestas: number[], fecha: string, ayer: boolean) {
    const nueva = await responderQuiz(respuestas, ayer ? fecha : undefined)
    setPregunta(nueva)
    const completaAhora = ayer ? nueva?.quiz.pendiente == null : nueva?.quiz.completa === true
    if (completaAhora) await abrirDia(fecha)
  }

  function abrirRecuerdo(r: DatosRecuerdo) {
    registrarVista(r, yo)
    setVista({ tipo: 'recuerdo', fecha: r.fecha })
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
    const { error: fallo } = await supabase.rpc('renovar_codigo')
    if (!fallo) alCambiar()
  }

  const volverAlCielo = () => {
    setError(null)
    setVista({ tipo: 'cielo' })
  }

  if (partida) {
    return (
      <Cita
        key={partida.id}
        t={t}
        inicial={partida}
        yo={yo}
        nombrePareja={nombrePareja}
        pulso={pulso}
        alTerminar={(id) => void alTerminarPartida(partida.id, id)}
        alSalir={volverAlCielo}
      />
    )
  }

  if (vista.tipo === 'juegos') {
    return <Juegos t={t} adultos={adultos} ocupado={ocupado} error={error} alJugar={(r) => void jugar(r)} alVolver={volverAlCielo} />
  }

  if (vista.tipo === 'pregunta' && pregunta) {
    const deAyer = vista.ayer && pregunta.pendiente != null
    const fecha = deAyer ? pregunta.pendiente!.fecha : pregunta.fecha
    return (
      <PreguntaDelDia
        key={fecha}
        t={t}
        juego="pregunta_dia"
        fecha={fecha}
        vista={deAyer ? pregunta.pendiente!.vista : pregunta.vista}
        completa={deAyer ? false : pregunta.completa}
        yo={yo}
        nombrePareja={nombrePareja}
        idioma={idioma}
        alResponder={(turno) => responder(String(turno.texto ?? ''), fecha, deAyer)}
        alVolver={volverAlCielo}
      />
    )
  }

  if (vista.tipo === 'quiz' && pregunta) {
    const deAyer = vista.ayer && pregunta.quiz.pendiente != null
    const fecha = deAyer ? pregunta.quiz.pendiente!.fecha : pregunta.fecha
    return (
      <PreguntaDelDia
        key={`quiz-${fecha}`}
        t={t}
        juego="quiz_dia"
        fecha={fecha}
        vista={deAyer ? pregunta.quiz.pendiente!.vista : pregunta.quiz.vista}
        completa={deAyer ? false : pregunta.quiz.completa}
        yo={yo}
        nombrePareja={nombrePareja}
        idioma={idioma}
        alResponder={(turno) => responderElQuiz(turno.respuestas as number[], fecha, deAyer)}
        alVolver={volverAlCielo}
      />
    )
  }

  if (vista.tipo === 'ajustes') {
    return (
      <Ajustes
        t={t}
        yo={yo}
        nombre={mio?.nombre ?? ''}
        avatar={mio?.avatar ?? null}
        idioma={idioma}
        espacio={espacio}
        alGuardar={() => {
          alCambiar()
          actualizar()
        }}
        alVolver={volverAlCielo}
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
        alCambiar={(destacados) => setRecuerdos((lista) => lista.map((r) => (r.id === recuerdo.id ? { ...r, destacados } : r)))}
        alVolver={volverAlCielo}
      />
    )
  }

  const vistaPregunta = pregunta?.vista as { pregunta?: string; me_toca?: boolean } | undefined
  const vistaQuiz = pregunta?.quiz?.vista as { tema?: string | null; preguntas?: unknown[]; me_toca?: boolean } | undefined

  return (
    <main className="pantalla">
      <div className="fila">
        <div className="grupo">
          <span className="etiqueta">{t.lema}</span>
          <h1>{t.marca}</h1>
        </div>
        <MenuPerfil t={t} yo={mio} pareja={completo ? pareja : undefined} alConfigurar={() => setVista({ tipo: 'ajustes' })} alSalir={() => void supabase.auth.signOut()} />
      </div>
      {completo && (
        <p className="chico suave" style={{ margin: 0 }}>
          {mio?.nombre ?? '·'} {hora(ahora, mio?.zona_horaria)} · {pareja?.nombre ?? '·'} {hora(ahora, pareja?.zona_horaria)}
        </p>
      )}

      <Cielo t={t} recuerdos={recuerdos} semilla={espacio.semilla} hoy={hoy} idioma={idioma} alAbrir={abrirRecuerdo} />

      {completo && pregunta && vistaPregunta && (
        <section className="tarjeta invitacion">
          <span className="etiqueta">{t.preguntaHoy}</span>
          <h2 className="pregunta">{vistaPregunta.pregunta}</h2>
          {pregunta.completa ? (
            <button type="button" className="secundario" onClick={() => void abrirDia(pregunta.fecha)}>{t.verRespuestas}</button>
          ) : vistaPregunta.me_toca ? (
            <button type="button" onClick={() => setVista({ tipo: 'pregunta', ayer: false })}>{t.responder}</button>
          ) : (
            <p className="aviso" role="status">{con(t.esperandoA, { nombre: nombrePareja })}</p>
          )}
        </section>
      )}

      {completo && pregunta?.quiz && vistaQuiz && (
        <section className="tarjeta">
          <span className="etiqueta">{t.quizHoy}</span>
          {vistaQuiz.tema && <h2 className="pregunta">{vistaQuiz.tema}</h2>}
          <p className="chico suave" style={{ margin: 0 }}>{con(t.quizHoyTexto, { n: String(vistaQuiz.preguntas?.length ?? 5) })}</p>
          {pregunta.quiz.completa ? (
            <button type="button" className="secundario" onClick={() => void abrirDia(pregunta.fecha)}>{t.verResultado}</button>
          ) : vistaQuiz.me_toca ? (
            <button type="button" onClick={() => setVista({ tipo: 'quiz', ayer: false })}>{t.responder}</button>
          ) : (
            <p className="aviso" role="status">{con(t.esperandoA, { nombre: nombrePareja })}</p>
          )}
        </section>
      )}

      {completo && pregunta?.quiz?.pendiente && (
        <section className="tarjeta">
          <span className="etiqueta">{t.quizAyer}</span>
          <p className="chico">{con(t.parejaYaRespondio, { nombre: nombrePareja })}</p>
          <button type="button" className="secundario" onClick={() => setVista({ tipo: 'quiz', ayer: true })}>{t.responderAyer}</button>
        </section>
      )}

      {completo && pregunta?.pendiente && (
        <section className="tarjeta">
          <span className="etiqueta">{t.preguntaAyer}</span>
          <p className="chico">{con(t.parejaYaRespondio, { nombre: nombrePareja })}</p>
          <button type="button" className="secundario" onClick={() => setVista({ tipo: 'pregunta', ayer: true })}>{t.responderAyer}</button>
        </section>
      )}

      {completo &&
        partidas.map((p) => {
          const turno = meToca(p)
          return (
            <section className="tarjeta" key={p.id}>
              <div className="fila">
                <div className="grupo" style={{ gap: 2 }}>
                  <span className="etiqueta">{juegos[p.rondas[0]?.juego_id]?.nombre(t) ?? t.citaEnCurso}</span>
                  <strong>{turno ? t.tuTurno : con(t.esperandoA, { nombre: nombrePareja })}</strong>
                </div>
                <button type="button" className={turno ? '' : 'secundario'} onClick={() => setVista({ tipo: 'partida', id: p.id })}>
                  {turno ? t.continuar : t.ver}
                </button>
              </div>
            </section>
          )
        })}

      {completo && (
        <button type="button" className="secundario" onClick={() => setVista({ tipo: 'juegos' })}>{t.jugarJuntos}</button>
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
      {completo && pregunta && (
        <p className="suave chico" style={{ textAlign: 'center' }}>
          {con(t.cambiaDia, { hora: hora(new Date(pregunta.cambia_en)) })}
        </p>
      )}
    </main>
  )
}
