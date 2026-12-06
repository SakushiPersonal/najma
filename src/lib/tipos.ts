export type Perfil = {
  id: string
  nombre: string | null
  idioma: string
  zona_horaria: string
  fecha_nacimiento: string | null
  sexo: Sexo | null
  configurado_en: string | null
  /** Ruta de la foto dentro del bucket de avatares. */
  avatar: string | null
}

export type Sexo = 'mujer' | 'hombre' | 'otro' | 'prefiero_no_decir'

export type Espacio = {
  id: string
  nombre: string | null
  codigo_invitacion: string | null
  codigo_vence_en: string | null
  nombre_invitado: string | null
  zona_horaria: string
  cambio_dia_hora: number
  semilla: number
}

export type Miembro = {
  perfil_id: string
  perfiles: Pick<Perfil, 'id' | 'nombre' | 'zona_horaria' | 'fecha_nacimiento' | 'avatar'> | null
}
