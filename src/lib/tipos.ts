export type Perfil = {
  id: string
  nombre: string | null
  idioma: string
  zona_horaria: string
}

export type Espacio = {
  id: string
  nombre: string | null
  codigo_invitacion: string | null
  codigo_vence_en: string | null
  nombre_invitado: string | null
  semilla: number
}

export type Miembro = {
  perfil_id: string
  perfiles: Pick<Perfil, 'id' | 'nombre' | 'zona_horaria'> | null
}
