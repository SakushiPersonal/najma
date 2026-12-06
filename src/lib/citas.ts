import { supabase } from './supabase'

export type Ronda = {
  id: string
  juego_id: string
  orden: number
  terminada: boolean
  actual: boolean
  /** Lo que esta persona puede ver de la ronda. Nulo en rondas que aún no empiezan. */
  vista: Record<string, unknown> | null
}

export type Cita = {
  id: string
  estado: 'abierta' | 'en_curso' | 'cerrada'
  abierta_por: string | null
  abierta_en: string
  cerrada_en: string | null
  rondas: Ronda[]
  recuerdo_id: string | null
}

/** La posición de la estrella se calcula en el cliente a partir de la fecha y la semilla. */
export type Estrella = { v: number; tam: number }

export type Recuerdo = {
  id: string
  espacio_id: string
  /** Día al que pertenece el recuerdo, como AAAA-MM-DD. */
  fecha: string
  titulo: string | null
  resumen_json: Record<string, unknown>[]
  estrella_json: Estrella
  /** Índices de las actividades marcadas como momento destacado. */
  destacados: number[]
}

/** Código de error del servidor (por ejemplo "cita_abierta"), o "error" si no lo hay. */
export class ErrorCita extends Error {
  codigo: string
  constructor(codigo: string) {
    super(codigo)
    this.codigo = codigo
  }
}

async function llamar(funcion: string, args?: Record<string, unknown>): Promise<Cita | null> {
  const { data, error } = await supabase.rpc(funcion, args)
  if (error) throw new ErrorCita(/^[a-z_]+$/.test(error.message) ? error.message : 'error')
  return (data as Cita | null) ?? null
}

/** Sin id devuelve la cita abierta del espacio, si hay. */
export const verCita = (id?: string) => llamar('ver_cita', id ? { p_cita: id } : undefined)
export type RondaNueva = { juego: string; config?: Record<string, unknown> }
export const abrirCita = (rondas: RondaNueva[]) => llamar('abrir_cita', { p_rondas: rondas })
export const jugarTurno = (ronda: string, turno: Record<string, unknown>) =>
  llamar('jugar_turno', { p_ronda: ronda, p_turno: turno })
export const cerrarCita = (id: string) => llamar('cerrar_cita', { p_cita: id })

/** Todas las partidas abiertas del espacio, de la más antigua a la más nueva. */
export async function partidasAbiertas(): Promise<Cita[]> {
  const { data, error } = await supabase.rpc('partidas_abiertas')
  if (error) throw new ErrorCita('error')
  return (data as Cita[] | null) ?? []
}

export async function listarRecuerdos(): Promise<Recuerdo[]> {
  const { data, error } = await supabase
    .from('recuerdos')
    .select('id, espacio_id, fecha, titulo, resumen_json, estrella_json, destacados')
    // Los recuerdos del día son los que no cuelgan de una cita antigua.
    .is('cita_id', null)
    .order('fecha', { ascending: true })
    .returns<Recuerdo[]>()
  if (error) throw new ErrorCita('error')
  return data ?? []
}

/** Marca o desmarca una actividad del día como momento destacado. Devuelve la lista actualizada. */
export async function destacarActividad(recuerdoId: string, indice: number, activo: boolean): Promise<number[]> {
  const { data, error } = await supabase.rpc('destacar_actividad', { p_recuerdo: recuerdoId, p_indice: indice, p_activo: activo })
  if (error) throw new ErrorCita('error')
  return (data as number[] | null) ?? []
}

/** Deja registro de que alguien volvió a mirar un recuerdo. No interrumpe si falla. */
export function registrarVista(recuerdo: Recuerdo, perfilId: string): void {
  void supabase
    .from('vistas_recuerdo')
    .insert({ recuerdo_id: recuerdo.id, espacio_id: recuerdo.espacio_id, perfil_id: perfilId })
    .then(() => undefined)
}

export function rondaActual(cita: Cita): Ronda | null {
  return cita.rondas.find((r) => r.actual) ?? null
}

export function meToca(cita: Cita): boolean {
  return rondaActual(cita)?.vista?.me_toca === true
}

export function fechaLarga(fecha: string, idioma: string): string {
  return new Intl.DateTimeFormat(idioma, { day: 'numeric', month: 'long', year: 'numeric', timeZone: 'UTC' }).format(
    new Date(`${fecha.slice(0, 10)}T00:00:00Z`),
  )
}
