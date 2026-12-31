export type Json =
  | string
  | number
  | boolean
  | null
  | { [key: string]: Json | undefined }
  | Json[]

export type Database = {
  // Allows to automatically instantiate createClient with right options
  // instead of createClient<Database, { PostgrestVersion: 'XX' }>(URL, KEY)
  __InternalSupabase: {
    PostgrestVersion: "17.2"
  }
  public: {
    Tables: {
      anuncios: {
        Row: {
          creado_en: string
          creado_por: string | null
          gym_id: string
          hasta: string | null
          id: string
          mensaje: string
          titulo: string
        }
        ComputedFields: never
        Insert: {
          creado_en?: string
          creado_por?: string | null
          gym_id: string
          hasta?: string | null
          id?: string
          mensaje?: string
          titulo: string
        }
        Update: {
          creado_en?: string
          creado_por?: string | null
          gym_id?: string
          hasta?: string | null
          id?: string
          mensaje?: string
          titulo?: string
        }
        Relationships: [
          {
            foreignKeyName: "anuncios_gym_id_creado_por_fkey"
            columns: ["gym_id", "creado_por"]
            isOneToOne: false
            referencedRelation: "miembros"
            referencedColumns: ["gym_id", "id"]
          },
          {
            foreignKeyName: "anuncios_gym_id_fkey"
            columns: ["gym_id"]
            isOneToOne: false
            referencedRelation: "gyms"
            referencedColumns: ["id"]
          },
        ]
      }
      auditoria: {
        Row: {
          accion: string
          actor_id: string | null
          antes: Json | null
          creado_en: string
          despues: Json | null
          gym_id: string
          id: number
          registro_id: string | null
          tabla: string | null
        }
        ComputedFields: never
        Insert: {
          accion: string
          actor_id?: string | null
          antes?: Json | null
          creado_en?: string
          despues?: Json | null
          gym_id: string
          id?: never
          registro_id?: string | null
          tabla?: string | null
        }
        Update: {
          accion?: string
          actor_id?: string | null
          antes?: Json | null
          creado_en?: string
          despues?: Json | null
          gym_id?: string
          id?: never
          registro_id?: string | null
          tabla?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "auditoria_gym_id_actor_id_fkey"
            columns: ["gym_id", "actor_id"]
            isOneToOne: false
            referencedRelation: "miembros"
            referencedColumns: ["gym_id", "id"]
          },
          {
            foreignKeyName: "auditoria_gym_id_fkey"
            columns: ["gym_id"]
            isOneToOne: false
            referencedRelation: "gyms"
            referencedColumns: ["id"]
          },
        ]
      }
      ciclos_programacion: {
        Row: {
          creado_en: string
          gym_id: string
          id: string
          inicio: string
          nombre: string
          objetivo: string
          semanas: number
        }
        ComputedFields: never
        Insert: {
          creado_en?: string
          gym_id: string
          id?: string
          inicio: string
          nombre: string
          objetivo?: string
          semanas: number
        }
        Update: {
          creado_en?: string
          gym_id?: string
          id?: string
          inicio?: string
          nombre?: string
          objetivo?: string
          semanas?: number
        }
        Relationships: [
          {
            foreignKeyName: "ciclos_programacion_gym_id_fkey"
            columns: ["gym_id"]
            isOneToOne: false
            referencedRelation: "gyms"
            referencedColumns: ["id"]
          },
        ]
      }
      congelamientos: {
        Row: {
          anulado_en: string | null
          creado_en: string
          creado_por: string | null
          dias: number
          fin: string | null
          gym_id: string
          id: string
          inicio: string
          membresia_id: string
          miembro_id: string
          motivo: string
          nota: string
        }
        ComputedFields: never
        Insert: {
          anulado_en?: string | null
          creado_en?: string
          creado_por?: string | null
          dias: number
          fin?: never
          gym_id: string
          id?: string
          inicio: string
          membresia_id: string
          miembro_id: string
          motivo: string
          nota?: string
        }
        Update: {
          anulado_en?: string | null
          creado_en?: string
          creado_por?: string | null
          dias?: number
          fin?: never
          gym_id?: string
          id?: string
          inicio?: string
          membresia_id?: string
          miembro_id?: string
          motivo?: string
          nota?: string
        }
        Relationships: [
          {
            foreignKeyName: "congelamientos_gym_id_creado_por_fkey"
            columns: ["gym_id", "creado_por"]
            isOneToOne: false
            referencedRelation: "miembros"
            referencedColumns: ["gym_id", "id"]
          },
          {
            foreignKeyName: "congelamientos_gym_id_membresia_id_fkey"
            columns: ["gym_id", "membresia_id"]
            isOneToOne: false
            referencedRelation: "membresias"
            referencedColumns: ["gym_id", "id"]
          },
          {
            foreignKeyName: "congelamientos_gym_id_miembro_id_fkey"
            columns: ["gym_id", "miembro_id"]
            isOneToOne: false
            referencedRelation: "miembros"
            referencedColumns: ["gym_id", "id"]
          },
        ]
      }
      consentimientos: {
        Row: {
          aceptado_en: string
          gym_id: string
          id: string
          miembro_id: string
          revocado_en: string | null
          tipo: string
          version_documento: string
        }
        ComputedFields: never
        Insert: {
          aceptado_en?: string
          gym_id: string
          id?: string
          miembro_id: string
          revocado_en?: string | null
          tipo: string
          version_documento: string
        }
        Update: {
          aceptado_en?: string
          gym_id?: string
          id?: string
          miembro_id?: string
          revocado_en?: string | null
          tipo?: string
          version_documento?: string
        }
        Relationships: [
          {
            foreignKeyName: "consentimientos_gym_id_miembro_id_fkey"
            columns: ["gym_id", "miembro_id"]
            isOneToOne: false
            referencedRelation: "miembros"
            referencedColumns: ["gym_id", "id"]
          },
        ]
      }
      contactos_emergencia: {
        Row: {
          actualizado_en: string
          creado_en: string
          gym_id: string
          id: string
          miembro_id: string
          nombre: string
          parentesco: string
          telefono: string
        }
        ComputedFields: never
        Insert: {
          actualizado_en?: string
          creado_en?: string
          gym_id: string
          id?: string
          miembro_id: string
          nombre: string
          parentesco?: string
          telefono: string
        }
        Update: {
          actualizado_en?: string
          creado_en?: string
          gym_id?: string
          id?: string
          miembro_id?: string
          nombre?: string
          parentesco?: string
          telefono?: string
        }
        Relationships: [
          {
            foreignKeyName: "contactos_emergencia_gym_id_miembro_id_fkey"
            columns: ["gym_id", "miembro_id"]
            isOneToOne: false
            referencedRelation: "miembros"
            referencedColumns: ["gym_id", "id"]
          },
        ]
      }
      equipos: {
        Row: {
          activo: boolean
          actualizado_en: string
          cantidad: number
          categoria: string
          creado_en: string
          gym_id: string
          id: string
          nombre: string
          notas: string
          peso: number | null
          unidad: string
        }
        ComputedFields: never
        Insert: {
          activo?: boolean
          actualizado_en?: string
          cantidad?: number
          categoria: string
          creado_en?: string
          gym_id: string
          id?: string
          nombre: string
          notas?: string
          peso?: number | null
          unidad?: string
        }
        Update: {
          activo?: boolean
          actualizado_en?: string
          cantidad?: number
          categoria?: string
          creado_en?: string
          gym_id?: string
          id?: string
          nombre?: string
          notas?: string
          peso?: number | null
          unidad?: string
        }
        Relationships: [
          {
            foreignKeyName: "equipos_gym_id_fkey"
            columns: ["gym_id"]
            isOneToOne: false
            referencedRelation: "gyms"
            referencedColumns: ["id"]
          },
        ]
      }
      feriados: {
        Row: {
          creado_en: string
          creado_por: string | null
          fecha: string
          gym_id: string
          id: string
          nombre: string
        }
        ComputedFields: never
        Insert: {
          creado_en?: string
          creado_por?: string | null
          fecha: string
          gym_id: string
          id?: string
          nombre: string
        }
        Update: {
          creado_en?: string
          creado_por?: string | null
          fecha?: string
          gym_id?: string
          id?: string
          nombre?: string
        }
        Relationships: [
          {
            foreignKeyName: "feriados_gym_id_creado_por_fkey"
            columns: ["gym_id", "creado_por"]
            isOneToOne: false
            referencedRelation: "miembros"
            referencedColumns: ["gym_id", "id"]
          },
          {
            foreignKeyName: "feriados_gym_id_fkey"
            columns: ["gym_id"]
            isOneToOne: false
            referencedRelation: "gyms"
            referencedColumns: ["id"]
          },
        ]
      }
      fichas_salud: {
        Row: {
          actualizado_en: string
          alergias: string
          alerta_coach: string
          condiciones: string
          creado_en: string
          gym_id: string
          lesiones: string
          medicamentos: string
          miembro_id: string
        }
        ComputedFields: never
        Insert: {
          actualizado_en?: string
          alergias?: string
          alerta_coach?: string
          condiciones?: string
          creado_en?: string
          gym_id: string
          lesiones?: string
          medicamentos?: string
          miembro_id: string
        }
        Update: {
          actualizado_en?: string
          alergias?: string
          alerta_coach?: string
          condiciones?: string
          creado_en?: string
          gym_id?: string
          lesiones?: string
          medicamentos?: string
          miembro_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "fichas_salud_gym_id_miembro_id_fkey"
            columns: ["gym_id", "miembro_id"]
            isOneToOne: false
            referencedRelation: "miembros"
            referencedColumns: ["gym_id", "id"]
          },
        ]
      }
      gyms: {
        Row: {
          acento: string
          actualizado_en: string
          codigo_registro: string | null
          codigo_rotado_en: string | null
          configuracion: NonNullable<Json>
          creado_en: string
          id: string
          logo_path: string | null
          moneda: string
          nombre: string
          slug: string
          zona_horaria: string
        }
        ComputedFields: never
        Insert: {
          acento?: string
          actualizado_en?: string
          codigo_registro?: string | null
          codigo_rotado_en?: string | null
          configuracion?: NonNullable<Json>
          creado_en?: string
          id?: string
          logo_path?: string | null
          moneda?: string
          nombre: string
          slug: string
          zona_horaria?: string
        }
        Update: {
          acento?: string
          actualizado_en?: string
          codigo_registro?: string | null
          codigo_rotado_en?: string | null
          configuracion?: NonNullable<Json>
          creado_en?: string
          id?: string
          logo_path?: string | null
          moneda?: string
          nombre?: string
          slug?: string
          zona_horaria?: string
        }
        Relationships: []
      }
      invitaciones: {
        Row: {
          aceptada_en: string | null
          aceptada_por: string | null
          anulada_en: string | null
          correo: string
          creada_en: string
          creada_por: string | null
          expira_en: string
          gym_id: string
          id: string
          roles: string[]
          token_hash: string
        }
        ComputedFields: never
        Insert: {
          aceptada_en?: string | null
          aceptada_por?: string | null
          anulada_en?: string | null
          correo: string
          creada_en?: string
          creada_por?: string | null
          expira_en?: string
          gym_id: string
          id?: string
          roles: string[]
          token_hash: string
        }
        Update: {
          aceptada_en?: string | null
          aceptada_por?: string | null
          anulada_en?: string | null
          correo?: string
          creada_en?: string
          creada_por?: string | null
          expira_en?: string
          gym_id?: string
          id?: string
          roles?: string[]
          token_hash?: string
        }
        Relationships: [
          {
            foreignKeyName: "invitaciones_gym_id_aceptada_por_fkey"
            columns: ["gym_id", "aceptada_por"]
            isOneToOne: false
            referencedRelation: "miembros"
            referencedColumns: ["gym_id", "id"]
          },
          {
            foreignKeyName: "invitaciones_gym_id_creada_por_fkey"
            columns: ["gym_id", "creada_por"]
            isOneToOne: false
            referencedRelation: "miembros"
            referencedColumns: ["gym_id", "id"]
          },
          {
            foreignKeyName: "invitaciones_gym_id_fkey"
            columns: ["gym_id"]
            isOneToOne: false
            referencedRelation: "gyms"
            referencedColumns: ["id"]
          },
        ]
      }
      invitados: {
        Row: {
          agregado_por: string | null
          creado_en: string
          estado: string
          gym_id: string
          id: string
          marcado_por: string | null
          nombre: string
          nota: string
          quitado_en: string | null
          sesion_id: string
          telefono: string
        }
        ComputedFields: never
        Insert: {
          agregado_por?: string | null
          creado_en?: string
          estado?: string
          gym_id: string
          id?: string
          marcado_por?: string | null
          nombre: string
          nota?: string
          quitado_en?: string | null
          sesion_id: string
          telefono?: string
        }
        Update: {
          agregado_por?: string | null
          creado_en?: string
          estado?: string
          gym_id?: string
          id?: string
          marcado_por?: string | null
          nombre?: string
          nota?: string
          quitado_en?: string | null
          sesion_id?: string
          telefono?: string
        }
        Relationships: []
      }
      membresias: {
        Row: {
          actualizado_en: string
          asignada_por: string | null
          cancelada_en: string | null
          clases_paquete: number | null
          clases_por_semana: number | null
          clases_restantes: number | null
          creado_en: string
          dia_corte: number | null
          estado: string
          fin: string
          gym_id: string
          id: string
          inicio: string
          miembro_id: string
          moneda: string
          plan_id: string
          plan_nombre: string
          precio: number
          tipo_limite: string
          tipos_clase_ids: string[]
        }
        ComputedFields: never
        Insert: {
          actualizado_en?: string
          asignada_por?: string | null
          cancelada_en?: string | null
          clases_paquete?: number | null
          clases_por_semana?: number | null
          clases_restantes?: number | null
          creado_en?: string
          dia_corte?: number | null
          estado?: string
          fin: string
          gym_id: string
          id?: string
          inicio: string
          miembro_id: string
          moneda: string
          plan_id: string
          plan_nombre: string
          precio: number
          tipo_limite: string
          tipos_clase_ids?: string[]
        }
        Update: {
          actualizado_en?: string
          asignada_por?: string | null
          cancelada_en?: string | null
          clases_paquete?: number | null
          clases_por_semana?: number | null
          clases_restantes?: number | null
          creado_en?: string
          dia_corte?: number | null
          estado?: string
          fin?: string
          gym_id?: string
          id?: string
          inicio?: string
          miembro_id?: string
          moneda?: string
          plan_id?: string
          plan_nombre?: string
          precio?: number
          tipo_limite?: string
          tipos_clase_ids?: string[]
        }
        Relationships: [
          {
            foreignKeyName: "membresias_gym_id_asignada_por_fkey"
            columns: ["gym_id", "asignada_por"]
            isOneToOne: false
            referencedRelation: "miembros"
            referencedColumns: ["gym_id", "id"]
          },
          {
            foreignKeyName: "membresias_gym_id_miembro_id_fkey"
            columns: ["gym_id", "miembro_id"]
            isOneToOne: false
            referencedRelation: "miembros"
            referencedColumns: ["gym_id", "id"]
          },
          {
            foreignKeyName: "membresias_gym_id_plan_id_fkey"
            columns: ["gym_id", "plan_id"]
            isOneToOne: false
            referencedRelation: "planes"
            referencedColumns: ["gym_id", "id"]
          },
        ]
      }
      metas: {
        Row: {
          actualizado_en: string
          clases_mes: number
          gym_id: string
          miembro_id: string
        }
        ComputedFields: never
        Insert: {
          actualizado_en?: string
          clases_mes: number
          gym_id: string
          miembro_id: string
        }
        Update: {
          actualizado_en?: string
          clases_mes?: number
          gym_id?: string
          miembro_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "metas_gym_id_fkey"
            columns: ["gym_id"]
            isOneToOne: false
            referencedRelation: "gyms"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "metas_gym_id_miembro_id_fkey"
            columns: ["gym_id", "miembro_id"]
            isOneToOne: false
            referencedRelation: "miembros"
            referencedColumns: ["gym_id", "id"]
          },
        ]
      }
      miembros: {
        Row: {
          actualizado_en: string
          apellidos: string
          creado_en: string
          estado: string
          fecha_nacimiento: string | null
          foto_path: string | null
          gym_id: string
          id: string
          nombre: string
          perfil_completo_en: string | null
          roles: string[]
          telefono: string | null
          usuario_id: string
        }
        ComputedFields: never
        Insert: {
          actualizado_en?: string
          apellidos?: string
          creado_en?: string
          estado?: string
          fecha_nacimiento?: string | null
          foto_path?: string | null
          gym_id: string
          id?: string
          nombre?: string
          perfil_completo_en?: string | null
          roles?: string[]
          telefono?: string | null
          usuario_id: string
        }
        Update: {
          actualizado_en?: string
          apellidos?: string
          creado_en?: string
          estado?: string
          fecha_nacimiento?: string | null
          foto_path?: string | null
          gym_id?: string
          id?: string
          nombre?: string
          perfil_completo_en?: string | null
          roles?: string[]
          telefono?: string | null
          usuario_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "miembros_gym_id_fkey"
            columns: ["gym_id"]
            isOneToOne: false
            referencedRelation: "gyms"
            referencedColumns: ["id"]
          },
        ]
      }
      movimientos: {
        Row: {
          activo: boolean
          categoria: string
          creado_en: string
          gym_id: string
          id: string
          medida: string
          nombre: string
        }
        ComputedFields: never
        Insert: {
          activo?: boolean
          categoria?: string
          creado_en?: string
          gym_id: string
          id?: string
          medida?: string
          nombre: string
        }
        Update: {
          activo?: boolean
          categoria?: string
          creado_en?: string
          gym_id?: string
          id?: string
          medida?: string
          nombre?: string
        }
        Relationships: [
          {
            foreignKeyName: "movimientos_gym_id_fkey"
            columns: ["gym_id"]
            isOneToOne: false
            referencedRelation: "gyms"
            referencedColumns: ["id"]
          },
        ]
      }
      notas_coach: {
        Row: {
          actualizado_en: string
          autor_id: string | null
          creado_en: string
          cuerpo: string
          gym_id: string
          id: string
          miembro_id: string
        }
        ComputedFields: never
        Insert: {
          actualizado_en?: string
          autor_id?: string | null
          creado_en?: string
          cuerpo: string
          gym_id: string
          id?: string
          miembro_id: string
        }
        Update: {
          actualizado_en?: string
          autor_id?: string | null
          creado_en?: string
          cuerpo?: string
          gym_id?: string
          id?: string
          miembro_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "notas_coach_gym_id_autor_id_fkey"
            columns: ["gym_id", "autor_id"]
            isOneToOne: false
            referencedRelation: "miembros"
            referencedColumns: ["gym_id", "id"]
          },
          {
            foreignKeyName: "notas_coach_gym_id_fkey"
            columns: ["gym_id"]
            isOneToOne: false
            referencedRelation: "gyms"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "notas_coach_gym_id_miembro_id_fkey"
            columns: ["gym_id", "miembro_id"]
            isOneToOne: false
            referencedRelation: "miembros"
            referencedColumns: ["gym_id", "id"]
          },
        ]
      }
      pagos: {
        Row: {
          actualizado_en: string
          comprobante_path: string | null
          creado_en: string
          estado: string
          fecha_pago: string
          gym_id: string
          id: string
          membresia_id: string | null
          metodo: string
          miembro_id: string
          moneda: string
          monto: number
          motivo_rechazo: string | null
          plan_id: string
          registrado_por: string | null
          revisado_en: string | null
          revisado_por: string | null
        }
        ComputedFields: never
        Insert: {
          actualizado_en?: string
          comprobante_path?: string | null
          creado_en?: string
          estado?: string
          fecha_pago: string
          gym_id: string
          id?: string
          membresia_id?: string | null
          metodo: string
          miembro_id: string
          moneda: string
          monto: number
          motivo_rechazo?: string | null
          plan_id: string
          registrado_por?: string | null
          revisado_en?: string | null
          revisado_por?: string | null
        }
        Update: {
          actualizado_en?: string
          comprobante_path?: string | null
          creado_en?: string
          estado?: string
          fecha_pago?: string
          gym_id?: string
          id?: string
          membresia_id?: string | null
          metodo?: string
          miembro_id?: string
          moneda?: string
          monto?: number
          motivo_rechazo?: string | null
          plan_id?: string
          registrado_por?: string | null
          revisado_en?: string | null
          revisado_por?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "pagos_gym_id_membresia_id_fkey"
            columns: ["gym_id", "membresia_id"]
            isOneToOne: false
            referencedRelation: "membresias"
            referencedColumns: ["gym_id", "id"]
          },
          {
            foreignKeyName: "pagos_gym_id_miembro_id_fkey"
            columns: ["gym_id", "miembro_id"]
            isOneToOne: false
            referencedRelation: "miembros"
            referencedColumns: ["gym_id", "id"]
          },
          {
            foreignKeyName: "pagos_gym_id_plan_id_fkey"
            columns: ["gym_id", "plan_id"]
            isOneToOne: false
            referencedRelation: "planes"
            referencedColumns: ["gym_id", "id"]
          },
          {
            foreignKeyName: "pagos_gym_id_registrado_por_fkey"
            columns: ["gym_id", "registrado_por"]
            isOneToOne: false
            referencedRelation: "miembros"
            referencedColumns: ["gym_id", "id"]
          },
          {
            foreignKeyName: "pagos_gym_id_revisado_por_fkey"
            columns: ["gym_id", "revisado_por"]
            isOneToOne: false
            referencedRelation: "miembros"
            referencedColumns: ["gym_id", "id"]
          },
        ]
      }
      penalizaciones: {
        Row: {
          creado_en: string
          fecha: string
          gym_id: string
          id: string
          levantada_en: string | null
          levantada_por: string | null
          miembro_id: string
          motivo_levantamiento: string | null
          reserva_id: string | null
        }
        ComputedFields: never
        Insert: {
          creado_en?: string
          fecha: string
          gym_id: string
          id?: string
          levantada_en?: string | null
          levantada_por?: string | null
          miembro_id: string
          motivo_levantamiento?: string | null
          reserva_id?: string | null
        }
        Update: {
          creado_en?: string
          fecha?: string
          gym_id?: string
          id?: string
          levantada_en?: string | null
          levantada_por?: string | null
          miembro_id?: string
          motivo_levantamiento?: string | null
          reserva_id?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "penalizaciones_gym_id_fkey"
            columns: ["gym_id"]
            isOneToOne: false
            referencedRelation: "gyms"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "penalizaciones_gym_id_levantada_por_fkey"
            columns: ["gym_id", "levantada_por"]
            isOneToOne: false
            referencedRelation: "miembros"
            referencedColumns: ["gym_id", "id"]
          },
          {
            foreignKeyName: "penalizaciones_gym_id_miembro_id_fkey"
            columns: ["gym_id", "miembro_id"]
            isOneToOne: false
            referencedRelation: "miembros"
            referencedColumns: ["gym_id", "id"]
          },
          {
            foreignKeyName: "penalizaciones_gym_id_reserva_id_fkey"
            columns: ["gym_id", "reserva_id"]
            isOneToOne: false
            referencedRelation: "reservas"
            referencedColumns: ["gym_id", "id"]
          },
        ]
      }
      planes: {
        Row: {
          activo: boolean
          actualizado_en: string
          clases_paquete: number | null
          clases_por_semana: number | null
          creado_en: string
          descripcion: string
          es_pase: boolean
          programa_personal: boolean
          gym_id: string
          id: string
          moneda: string
          nombre: string
          precio: number
          tipo_limite: string
          vigencia: number
          vigencia_unidad: string
        }
        ComputedFields: never
        Insert: {
          activo?: boolean
          actualizado_en?: string
          clases_paquete?: number | null
          clases_por_semana?: number | null
          creado_en?: string
          descripcion?: string
          es_pase?: boolean
          programa_personal?: boolean
          gym_id: string
          id?: string
          moneda?: string
          nombre: string
          precio: number
          tipo_limite: string
          vigencia: number
          vigencia_unidad?: string
        }
        Update: {
          activo?: boolean
          actualizado_en?: string
          clases_paquete?: number | null
          clases_por_semana?: number | null
          creado_en?: string
          descripcion?: string
          es_pase?: boolean
          programa_personal?: boolean
          gym_id?: string
          id?: string
          moneda?: string
          nombre?: string
          precio?: number
          tipo_limite?: string
          vigencia?: number
          vigencia_unidad?: string
        }
        Relationships: [
          {
            foreignKeyName: "planes_gym_id_fkey"
            columns: ["gym_id"]
            isOneToOne: false
            referencedRelation: "gyms"
            referencedColumns: ["id"]
          },
        ]
      }
      planes_tipos_clase: {
        Row: {
          gym_id: string
          plan_id: string
          tipo_clase_id: string
        }
        ComputedFields: never
        Insert: {
          gym_id: string
          plan_id: string
          tipo_clase_id: string
        }
        Update: {
          gym_id?: string
          plan_id?: string
          tipo_clase_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "planes_tipos_clase_gym_id_plan_id_fkey"
            columns: ["gym_id", "plan_id"]
            isOneToOne: false
            referencedRelation: "planes"
            referencedColumns: ["gym_id", "id"]
          },
          {
            foreignKeyName: "planes_tipos_clase_gym_id_tipo_clase_id_fkey"
            columns: ["gym_id", "tipo_clase_id"]
            isOneToOne: false
            referencedRelation: "tipos_clase"
            referencedColumns: ["gym_id", "id"]
          },
        ]
      }
      plantillas_clase: {
        Row: {
          activa: boolean
          actualizado_en: string
          coach_id: string | null
          creado_en: string
          cupo: number
          dia_semana: number
          duracion_min: number
          gym_id: string
          hora_inicio: string
          id: string
          tipo_clase_id: string
          vigente_desde: string
          vigente_hasta: string | null
        }
        ComputedFields: never
        Insert: {
          activa?: boolean
          actualizado_en?: string
          coach_id?: string | null
          creado_en?: string
          cupo: number
          dia_semana: number
          duracion_min?: number
          gym_id: string
          hora_inicio: string
          id?: string
          tipo_clase_id: string
          vigente_desde?: string
          vigente_hasta?: string | null
        }
        Update: {
          activa?: boolean
          actualizado_en?: string
          coach_id?: string | null
          creado_en?: string
          cupo?: number
          dia_semana?: number
          duracion_min?: number
          gym_id?: string
          hora_inicio?: string
          id?: string
          tipo_clase_id?: string
          vigente_desde?: string
          vigente_hasta?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "plantillas_clase_gym_id_coach_id_fkey"
            columns: ["gym_id", "coach_id"]
            isOneToOne: false
            referencedRelation: "miembros"
            referencedColumns: ["gym_id", "id"]
          },
          {
            foreignKeyName: "plantillas_clase_gym_id_fkey"
            columns: ["gym_id"]
            isOneToOne: false
            referencedRelation: "gyms"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "plantillas_clase_gym_id_tipo_clase_id_fkey"
            columns: ["gym_id", "tipo_clase_id"]
            isOneToOne: false
            referencedRelation: "tipos_clase"
            referencedColumns: ["gym_id", "id"]
          },
        ]
      }
      records_personales: {
        Row: {
          creado_en: string
          fecha: string
          gym_id: string
          id: string
          miembro_id: string
          movimiento_id: string
          notas: string
          repeticiones: number | null
          unidad: string
          valor: number
        }
        ComputedFields: never
        Insert: {
          creado_en?: string
          fecha: string
          gym_id: string
          id?: string
          miembro_id: string
          movimiento_id: string
          notas?: string
          repeticiones?: number | null
          unidad: string
          valor: number
        }
        Update: {
          creado_en?: string
          fecha?: string
          gym_id?: string
          id?: string
          miembro_id?: string
          movimiento_id?: string
          notas?: string
          repeticiones?: number | null
          unidad?: string
          valor?: number
        }
        Relationships: [
          {
            foreignKeyName: "records_personales_gym_id_fkey"
            columns: ["gym_id"]
            isOneToOne: false
            referencedRelation: "gyms"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "records_personales_gym_id_miembro_id_fkey"
            columns: ["gym_id", "miembro_id"]
            isOneToOne: false
            referencedRelation: "miembros"
            referencedColumns: ["gym_id", "id"]
          },
          {
            foreignKeyName: "records_personales_gym_id_movimiento_id_fkey"
            columns: ["gym_id", "movimiento_id"]
            isOneToOne: false
            referencedRelation: "movimientos"
            referencedColumns: ["gym_id", "id"]
          },
        ]
      }
      reservas: {
        Row: {
          asistencia_marcada_por: string | null
          cancelada_en: string | null
          cancelada_por: string | null
          checkin_en: string | null
          creado_en: string
          desconto_clase: boolean
          en_espera_desde: string | null
          estado: string
          fecha_local: string
          gym_id: string
          id: string
          membresia_id: string | null
          miembro_id: string
          origen: string
          reservada_por: string | null
          sesion_id: string
        }
        ComputedFields: never
        Insert: {
          asistencia_marcada_por?: string | null
          cancelada_en?: string | null
          cancelada_por?: string | null
          checkin_en?: string | null
          creado_en?: string
          desconto_clase?: boolean
          en_espera_desde?: string | null
          estado?: string
          fecha_local: string
          gym_id: string
          id?: string
          membresia_id?: string | null
          miembro_id: string
          origen?: string
          reservada_por?: string | null
          sesion_id: string
        }
        Update: {
          asistencia_marcada_por?: string | null
          cancelada_en?: string | null
          cancelada_por?: string | null
          checkin_en?: string | null
          creado_en?: string
          desconto_clase?: boolean
          en_espera_desde?: string | null
          estado?: string
          fecha_local?: string
          gym_id?: string
          id?: string
          membresia_id?: string | null
          miembro_id?: string
          origen?: string
          reservada_por?: string | null
          sesion_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "reservas_gym_id_asistencia_marcada_por_fkey"
            columns: ["gym_id", "asistencia_marcada_por"]
            isOneToOne: false
            referencedRelation: "miembros"
            referencedColumns: ["gym_id", "id"]
          },
          {
            foreignKeyName: "reservas_gym_id_cancelada_por_fkey"
            columns: ["gym_id", "cancelada_por"]
            isOneToOne: false
            referencedRelation: "miembros"
            referencedColumns: ["gym_id", "id"]
          },
          {
            foreignKeyName: "reservas_gym_id_fkey"
            columns: ["gym_id"]
            isOneToOne: false
            referencedRelation: "gyms"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "reservas_gym_id_membresia_id_fkey"
            columns: ["gym_id", "membresia_id"]
            isOneToOne: false
            referencedRelation: "membresias"
            referencedColumns: ["gym_id", "id"]
          },
          {
            foreignKeyName: "reservas_gym_id_miembro_id_fkey"
            columns: ["gym_id", "miembro_id"]
            isOneToOne: false
            referencedRelation: "miembros"
            referencedColumns: ["gym_id", "id"]
          },
          {
            foreignKeyName: "reservas_gym_id_reservada_por_fkey"
            columns: ["gym_id", "reservada_por"]
            isOneToOne: false
            referencedRelation: "miembros"
            referencedColumns: ["gym_id", "id"]
          },
          {
            foreignKeyName: "reservas_gym_id_sesion_id_fkey"
            columns: ["gym_id", "sesion_id"]
            isOneToOne: false
            referencedRelation: "sesiones"
            referencedColumns: ["gym_id", "id"]
          },
        ]
      }
      resultados: {
        Row: {
          actualizado_en: string
          creado_en: string
          escala: string
          gym_id: string
          id: string
          marcador: string | null
          miembro_id: string
          notas: string
          peso: number | null
          reps: number | null
          rondas: number | null
          tiempo_seg: number | null
          wod_id: string
        }
        ComputedFields: never
        Insert: {
          actualizado_en?: string
          creado_en?: string
          escala?: string
          gym_id: string
          id?: string
          marcador?: string | null
          miembro_id: string
          notas?: string
          peso?: number | null
          reps?: number | null
          rondas?: number | null
          tiempo_seg?: number | null
          wod_id: string
        }
        Update: {
          actualizado_en?: string
          creado_en?: string
          escala?: string
          gym_id?: string
          id?: string
          marcador?: string | null
          miembro_id?: string
          notas?: string
          peso?: number | null
          reps?: number | null
          rondas?: number | null
          tiempo_seg?: number | null
          wod_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "resultados_gym_id_fkey"
            columns: ["gym_id"]
            isOneToOne: false
            referencedRelation: "gyms"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "resultados_gym_id_miembro_id_fkey"
            columns: ["gym_id", "miembro_id"]
            isOneToOne: false
            referencedRelation: "miembros"
            referencedColumns: ["gym_id", "id"]
          },
          {
            foreignKeyName: "resultados_gym_id_wod_id_fkey"
            columns: ["gym_id", "wod_id"]
            isOneToOne: false
            referencedRelation: "wods"
            referencedColumns: ["gym_id", "id"]
          },
        ]
      }
      sesiones: {
        Row: {
          cancelada_en: string | null
          cancelada_por: string | null
          coach_id: string | null
          creado_en: string
          cupo: number
          estado: string
          fecha_local: string
          feriado_id: string | null
          gym_id: string
          id: string
          inicia_en: string
          modificada: boolean
          motivo_cancelacion: string | null
          plantilla_id: string | null
          termina_en: string
          tipo_clase_id: string
        }
        ComputedFields: never
        Insert: {
          cancelada_en?: string | null
          cancelada_por?: string | null
          coach_id?: string | null
          creado_en?: string
          cupo: number
          estado?: string
          fecha_local: string
          feriado_id?: string | null
          gym_id: string
          id?: string
          inicia_en: string
          modificada?: boolean
          motivo_cancelacion?: string | null
          plantilla_id?: string | null
          termina_en: string
          tipo_clase_id: string
        }
        Update: {
          cancelada_en?: string | null
          cancelada_por?: string | null
          coach_id?: string | null
          creado_en?: string
          cupo?: number
          estado?: string
          fecha_local?: string
          feriado_id?: string | null
          gym_id?: string
          id?: string
          inicia_en?: string
          modificada?: boolean
          motivo_cancelacion?: string | null
          plantilla_id?: string | null
          termina_en?: string
          tipo_clase_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "sesiones_gym_id_cancelada_por_fkey"
            columns: ["gym_id", "cancelada_por"]
            isOneToOne: false
            referencedRelation: "miembros"
            referencedColumns: ["gym_id", "id"]
          },
          {
            foreignKeyName: "sesiones_gym_id_coach_id_fkey"
            columns: ["gym_id", "coach_id"]
            isOneToOne: false
            referencedRelation: "miembros"
            referencedColumns: ["gym_id", "id"]
          },
          {
            foreignKeyName: "sesiones_gym_id_feriado_id_fkey"
            columns: ["gym_id", "feriado_id"]
            isOneToOne: false
            referencedRelation: "feriados"
            referencedColumns: ["gym_id", "id"]
          },
          {
            foreignKeyName: "sesiones_gym_id_fkey"
            columns: ["gym_id"]
            isOneToOne: false
            referencedRelation: "gyms"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "sesiones_gym_id_plantilla_id_fkey"
            columns: ["gym_id", "plantilla_id"]
            isOneToOne: false
            referencedRelation: "plantillas_clase"
            referencedColumns: ["gym_id", "id"]
          },
          {
            foreignKeyName: "sesiones_gym_id_tipo_clase_id_fkey"
            columns: ["gym_id", "tipo_clase_id"]
            isOneToOne: false
            referencedRelation: "tipos_clase"
            referencedColumns: ["gym_id", "id"]
          },
        ]
      }
      solicitudes_datos: {
        Row: {
          creada_en: string
          estado: string
          gym_id: string
          id: string
          miembro_id: string
          motivo_rechazo: string | null
          resuelta_en: string | null
          resuelta_por: string | null
          tipo: string
        }
        ComputedFields: never
        Insert: {
          creada_en?: string
          estado?: string
          gym_id: string
          id?: string
          miembro_id: string
          motivo_rechazo?: string | null
          resuelta_en?: string | null
          resuelta_por?: string | null
          tipo: string
        }
        Update: {
          creada_en?: string
          estado?: string
          gym_id?: string
          id?: string
          miembro_id?: string
          motivo_rechazo?: string | null
          resuelta_en?: string | null
          resuelta_por?: string | null
          tipo?: string
        }
        Relationships: [
          {
            foreignKeyName: "solicitudes_datos_gym_id_miembro_id_fkey"
            columns: ["gym_id", "miembro_id"]
            isOneToOne: false
            referencedRelation: "miembros"
            referencedColumns: ["gym_id", "id"]
          },
          {
            foreignKeyName: "solicitudes_datos_gym_id_resuelta_por_fkey"
            columns: ["gym_id", "resuelta_por"]
            isOneToOne: false
            referencedRelation: "miembros"
            referencedColumns: ["gym_id", "id"]
          },
        ]
      }
      tipos_clase: {
        Row: {
          activo: boolean
          actualizado_en: string
          color: string
          creado_en: string
          gym_id: string
          id: string
          nombre: string
        }
        ComputedFields: never
        Insert: {
          activo?: boolean
          actualizado_en?: string
          color?: string
          creado_en?: string
          gym_id: string
          id?: string
          nombre: string
        }
        Update: {
          activo?: boolean
          actualizado_en?: string
          color?: string
          creado_en?: string
          gym_id?: string
          id?: string
          nombre?: string
        }
        Relationships: [
          {
            foreignKeyName: "tipos_clase_gym_id_fkey"
            columns: ["gym_id"]
            isOneToOne: false
            referencedRelation: "gyms"
            referencedColumns: ["id"]
          },
        ]
      }
      wod_movimientos: {
        Row: {
          gym_id: string
          id: string
          movimiento_id: string
          orden: number
          parte: string
          prescripcion: string
          wod_id: string
        }
        ComputedFields: never
        Insert: {
          gym_id: string
          id?: string
          movimiento_id: string
          orden: number
          parte: string
          prescripcion?: string
          wod_id: string
        }
        Update: {
          gym_id?: string
          id?: string
          movimiento_id?: string
          orden?: number
          parte?: string
          prescripcion?: string
          wod_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "wod_movimientos_gym_id_fkey"
            columns: ["gym_id"]
            isOneToOne: false
            referencedRelation: "gyms"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "wod_movimientos_gym_id_movimiento_id_fkey"
            columns: ["gym_id", "movimiento_id"]
            isOneToOne: false
            referencedRelation: "movimientos"
            referencedColumns: ["gym_id", "id"]
          },
          {
            foreignKeyName: "wod_movimientos_gym_id_wod_id_fkey"
            columns: ["gym_id", "wod_id"]
            isOneToOne: false
            referencedRelation: "wods"
            referencedColumns: ["gym_id", "id"]
          },
        ]
      }
      wods: {
        Row: {
          actualizado_en: string
          actualizado_por: string | null
          calentamiento: string
          ciclo_id: string | null
          creado_en: string
          creado_por: string | null
          descripcion: string
          fecha: string | null
          formato: string
          fuerza_skill: string
          gym_id: string
          id: string
          miembro_id: string | null
          notas: string
          rx: string
          scaled: string
          time_cap_min: number | null
          tipo_clase_id: string | null
          titulo: string
          unidad_peso: string
        }
        ComputedFields: never
        Insert: {
          actualizado_en?: string
          actualizado_por?: string | null
          calentamiento?: string
          ciclo_id?: string | null
          creado_en?: string
          creado_por?: string | null
          descripcion: string
          fecha?: string | null
          formato?: string
          fuerza_skill?: string
          gym_id: string
          id?: string
          miembro_id?: string | null
          notas?: string
          rx?: string
          scaled?: string
          time_cap_min?: number | null
          tipo_clase_id?: string | null
          titulo: string
          unidad_peso?: string
        }
        Update: {
          actualizado_en?: string
          actualizado_por?: string | null
          calentamiento?: string
          ciclo_id?: string | null
          creado_en?: string
          creado_por?: string | null
          descripcion?: string
          fecha?: string | null
          formato?: string
          fuerza_skill?: string
          gym_id?: string
          id?: string
          miembro_id?: string | null
          notas?: string
          rx?: string
          scaled?: string
          time_cap_min?: number | null
          tipo_clase_id?: string | null
          titulo?: string
          unidad_peso?: string
        }
        Relationships: [
          {
            foreignKeyName: "wods_gym_id_actualizado_por_fkey"
            columns: ["gym_id", "actualizado_por"]
            isOneToOne: false
            referencedRelation: "miembros"
            referencedColumns: ["gym_id", "id"]
          },
          {
            foreignKeyName: "wods_gym_id_ciclo_id_fkey"
            columns: ["gym_id", "ciclo_id"]
            isOneToOne: false
            referencedRelation: "ciclos_programacion"
            referencedColumns: ["gym_id", "id"]
          },
          {
            foreignKeyName: "wods_gym_id_creado_por_fkey"
            columns: ["gym_id", "creado_por"]
            isOneToOne: false
            referencedRelation: "miembros"
            referencedColumns: ["gym_id", "id"]
          },
          {
            foreignKeyName: "wods_gym_id_fkey"
            columns: ["gym_id"]
            isOneToOne: false
            referencedRelation: "gyms"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "wods_gym_id_miembro_id_fkey"
            columns: ["gym_id", "miembro_id"]
            isOneToOne: false
            referencedRelation: "miembros"
            referencedColumns: ["gym_id", "id"]
          },
          {
            foreignKeyName: "wods_gym_id_tipo_clase_id_fkey"
            columns: ["gym_id", "tipo_clase_id"]
            isOneToOne: false
            referencedRelation: "tipos_clase"
            referencedColumns: ["gym_id", "id"]
          },
        ]
      }
    }
    Views: {
      [_ in never]: never
    }
    Functions: {
      aceptar_consentimiento: {
        Args: { p_gym_id: string; p_tipo: string; p_version: string }
        Returns: string
      }
      aceptar_invitacion: {
        Args: { p_slug: string; p_token: string }
        Returns: string
      }
      alertas_sesion: {
        Args: { p_sesion_id: string }
        Returns: {
          alerta: string
          miembro_id: string
          tiene_condiciones: boolean
          tiene_lesiones: boolean
        }[]
      }
      anular_congelamiento: {
        Args: { p_congelamiento_id: string }
        Returns: undefined
      }
      anular_invitacion: {
        Args: { p_invitacion_id: string }
        Returns: undefined
      }
      aprobar_pago: {
        Args: { p_inicio?: string; p_pago_id: string }
        Returns: string
      }
      atletas_con_programa: {
        Args: { p_fecha: string; p_gym_id: string }
        Returns: {
          apellidos: string
          miembro_id: string
          nombre: string
          plan_nombre: string
        }[]
      }
      asignar_plan: {
        Args: { p_inicio?: string; p_miembro_id: string; p_plan_id: string }
        Returns: string
      }
      asignar_roles: {
        Args: { p_estado?: string; p_miembro_id: string; p_roles: string[] }
        Returns: undefined
      }
      cambiar_coach_sesion: {
        Args: { p_coach_id: string; p_sesion_id: string }
        Returns: undefined
      }
      cancelar_membresia: {
        Args: { p_membresia_id: string }
        Returns: undefined
      }
      cancelar_reserva: { Args: { p_reserva_id: string }; Returns: undefined }
      cancelar_sesion: {
        Args: { p_motivo: string; p_sesion_id: string }
        Returns: undefined
      }
      codigo_registro_valido: {
        Args: { p_codigo: string; p_slug: string }
        Returns: boolean
      }
      completar_perfil: { Args: { p_gym_id: string }; Returns: string[] }
      congelar_membresia: {
        Args: {
          p_dias: number
          p_inicio: string
          p_membresia_id: string
          p_motivo: string
          p_nota?: string
        }
        Returns: string
      }
      copiar_wod: {
        Args: { p_ciclo_id?: string; p_fecha: string; p_wod_id: string }
        Returns: string
      }
      crear_invitacion: {
        Args: { p_correo: string; p_gym_id: string; p_roles: string[] }
        Returns: string
      }
      crear_sesion: {
        Args: {
          p_coach_id?: string
          p_cupo: number
          p_duracion_min: number
          p_fecha: string
          p_gym_id: string
          p_hora: string
          p_tipo_clase_id: string
        }
        Returns: string
      }
      cupos_sesiones: {
        Args: { p_desde: string; p_gym_id: string; p_hasta: string }
        Returns: {
          mia: boolean
          ocupados: number
          sesion_id: string
        }[]
      }
      dias_congelables: {
        Args: { p_fecha: string; p_miembro_id: string }
        Returns: number
      }
      estado_membresias: {
        Args: { p_gym_id: string }
        Returns: {
          clases_restantes: number
          congelada_hasta: string
          dias_restantes: number
          estado: string
          fin: string
          inicio: string
          membresia_id: string
          miembro_id: string
          plan_nombre: string
          renovacion_inicio: string
          vencio_el: string
        }[]
      }
      exportar_mis_datos: { Args: { p_gym_id: string }; Returns: Json }
      fin_sugerido: {
        Args: { p_inicio: string; p_miembro_id: string; p_plan_id: string }
        Returns: string
      }
      generar_clave_temporal: {
        Args: { p_miembro_id: string }
        Returns: string
      }
      guardar_movimientos_wod: {
        Args: { p_movimientos: Json; p_wod_id: string }
        Returns: undefined
      }
      gym_publico: {
        Args: { p_slug: string }
        Returns: {
          acento: string
          logo_path: string
          nombre: string
          slug: string
        }[]
      }
      inicio_sugerido: {
        Args: { p_miembro_id: string; p_plan_id?: string }
        Returns: string
      }
      inscritos_sesiones: {
        Args: { p_desde: string; p_gym_id: string; p_hasta: string }
        Returns: {
          foto_path: string
          inicial: string
          nombre: string
          sesion_id: string
          soy_yo: boolean
        }[]
      }
      invitacion_publica: {
        Args: { p_slug: string; p_token: string }
        Returns: {
          correo: string
          expira_en: string
          roles: string[]
        }[]
      }
      leer_ficha_salud: {
        Args: { p_miembro_id: string }
        Returns: {
          actualizado_en: string
          alergias: string
          alerta_coach: string
          condiciones: string
          lesiones: string
          medicamentos: string
        }[]
      }
      levantar_penalizacion: {
        Args: { p_motivo: string; p_penalizacion_id: string }
        Returns: undefined
      }
      lista_espera_sesiones: {
        Args: { p_desde: string; p_gym_id: string; p_hasta: string }
        Returns: {
          en_espera: number
          mi_lugar: number
          sesion_id: string
        }[]
      }
      marcar_asistencia: {
        Args: { p_asistio: boolean; p_reserva_id: string }
        Returns: string
      }
      mi_codigo_registro: { Args: { p_gym_id: string }; Returns: string }
      miembros_con_correo: {
        Args: { p_gym_id: string }
        Returns: {
          apellidos: string
          clave_temporal_en: string
          correo: string
          creado_en: string
          estado: string
          id: string
          nombre: string
          roles: string[]
        }[]
      }
      modificar_sesion: {
        Args: {
          p_coach_id?: string
          p_cupo: number
          p_duracion_min: number
          p_hora: string
          p_sesion_id: string
          p_tipo_clase_id: string
        }
        Returns: undefined
      }
      pedir_eliminacion: { Args: { p_gym_id: string }; Returns: string }
      periodo_de_pago: {
        Args: { p_fecha: string; p_miembro_id: string; p_plan_id: string }
        Returns: {
          fin: string
          inicio: string
        }[]
      }
      quitar_feriado: { Args: { p_feriado_id: string }; Returns: number }
      reactivar_sesion: { Args: { p_sesion_id: string }; Returns: undefined }
      rechazar_pago: {
        Args: { p_motivo: string; p_pago_id: string }
        Returns: undefined
      }
      registrar_feriado: {
        Args: { p_fecha: string; p_gym_id: string; p_nombre: string }
        Returns: number
      }
      registrar_pago_efectivo: {
        Args: {
          p_fecha_pago: string
          p_inicio?: string
          p_miembro_id: string
          p_monto: number
          p_plan_id: string
        }
        Returns: string
      }
      reportar_pago: {
        Args: {
          p_comprobante_path: string
          p_fecha_pago: string
          p_gym_id: string
          p_metodo: string
          p_monto: number
          p_plan_id: string
        }
        Returns: string
      }
      reservar_clase: {
        Args: { p_miembro_id?: string; p_sesion_id: string }
        Returns: string
      }
      resolver_eliminacion: {
        Args: { p_aprobar: boolean; p_motivo?: string; p_solicitud_id: string }
        Returns: undefined
      }
      revocar_consentimiento: {
        Args: { p_gym_id: string; p_tipo: string }
        Returns: undefined
      }
      publicar_anuncio: {
        Args: { p_gym_id: string; p_hasta?: string; p_mensaje: string; p_titulo: string }
        Returns: string
      }
      quitar_anuncio: { Args: { p_anuncio_id: string }; Returns: undefined }
      agregar_invitado: {
        Args: { p_nombre: string; p_nota?: string; p_sesion_id: string; p_telefono?: string }
        Returns: string
      }
      marcar_invitado: { Args: { p_invitado_id: string; p_vino: boolean }; Returns: string }
      quitar_invitado: { Args: { p_invitado_id: string }; Returns: undefined }
      guardar_resultado: {
        Args: {
          p_escala: string
          p_marcador: string | null
          p_notas: string
          p_peso: number | null
          p_reps: number | null
          p_rondas: number | null
          p_tiempo_seg: number | null
          p_wod_id: string
        }
        Returns: string
      }
      borrar_resultado: { Args: { p_resultado_id: string }; Returns: undefined }
      guardar_marca: {
        Args: {
          p_fecha: string
          p_id?: string
          p_movimiento_id: string
          p_notas: string
          p_repeticiones: number | null
          p_unidad: string
          p_valor: number
        }
        Returns: string
      }
      borrar_marca: { Args: { p_id: string }; Returns: undefined }
      fijar_meta: { Args: { p_clases_mes: number | null; p_gym_id: string }; Returns: undefined }
      mi_constancia: { Args: { p_gym_id: string }; Returns: Json }
      guardar_nota_coach: {
        Args: { p_cuerpo: string; p_miembro_id: string; p_nota_id?: string }
        Returns: string
      }
      borrar_nota_coach: { Args: { p_nota_id: string }; Returns: undefined }
      publicar_en_muro: {
        Args: { p_cuerpo: string; p_fecha_evento?: string; p_gym_id: string; p_resultado_id?: string; p_tipo: string }
        Returns: string
      }
      borrar_publicacion: { Args: { p_publicacion_id: string }; Returns: undefined }
      ocultar_publicacion: { Args: { p_oculta: boolean; p_publicacion_id: string }; Returns: undefined }
      reaccionar: { Args: { p_publicacion_id: string; p_tipo: string | null }; Returns: undefined }
      muro: { Args: { p_antes?: string; p_gym_id: string; p_limite?: number }; Returns: Json }
      resultados_publicables: {
        Args: { p_fecha: string; p_gym_id: string }
        Returns: { publicacion_id: string | null; puede: boolean; resultado_id: string }[]
      }
      atletas_sin_venir: {
        Args: { p_dias?: number; p_gym_id: string }
        Returns: {
          apellidos: string
          dias_sin_venir: number
          miembro_id: string
          nombre: string
          proxima_reserva: string | null
          ultima_asistencia: string | null
        }[]
      }
      retencion_cohortes: {
        Args: { p_gym_id: string; p_meses?: number }
        Returns: { activos: number; atletas: number; cohorte: string; mes: number }[]
      }
      resumen_mes: { Args: { p_gym_id: string; p_mes: string }; Returns: Json }
      rotar_codigo_registro: { Args: { p_gym_id: string }; Returns: string }
      unirme_al_gym: {
        Args: {
          p_apellidos: string
          p_codigo: string
          p_nombre: string
          p_slug: string
        }
        Returns: string
      }
      unirse_lista_espera: { Args: { p_sesion_id: string }; Returns: string }
    }
    Enums: {
      [_ in never]: never
    }
    CompositeTypes: {
      [_ in never]: never
    }
  }
}

type DatabaseWithoutInternals = Omit<Database, "__InternalSupabase">

type DefaultSchema = DatabaseWithoutInternals[Extract<keyof Database, "public">]

export type Tables<
  DefaultSchemaTableNameOrOptions extends
    | keyof (DefaultSchema["Tables"] & DefaultSchema["Views"])
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends (DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof (DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"] &
        DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Views"])
    : never) = never,
> = DefaultSchemaTableNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? (DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"] &
      DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Views"])[TableName] extends {
      Row: infer R
    }
    ? R
    : never
  : DefaultSchemaTableNameOrOptions extends keyof (DefaultSchema["Tables"] &
        DefaultSchema["Views"])
    ? (DefaultSchema["Tables"] &
        DefaultSchema["Views"])[DefaultSchemaTableNameOrOptions] extends {
        Row: infer R
      }
      ? R
      : never
    : never

export type TablesInsert<
  DefaultSchemaTableNameOrOptions extends
    | keyof DefaultSchema["Tables"]
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends (DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"]
    : never) = never,
> = DefaultSchemaTableNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"][TableName] extends {
      Insert: infer I
    }
    ? I
    : never
  : DefaultSchemaTableNameOrOptions extends keyof DefaultSchema["Tables"]
    ? DefaultSchema["Tables"][DefaultSchemaTableNameOrOptions] extends {
        Insert: infer I
      }
      ? I
      : never
    : never

export type TablesUpdate<
  DefaultSchemaTableNameOrOptions extends
    | keyof DefaultSchema["Tables"]
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends (DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"]
    : never) = never,
> = DefaultSchemaTableNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"][TableName] extends {
      Update: infer U
    }
    ? U
    : never
  : DefaultSchemaTableNameOrOptions extends keyof DefaultSchema["Tables"]
    ? DefaultSchema["Tables"][DefaultSchemaTableNameOrOptions] extends {
        Update: infer U
      }
      ? U
      : never
    : never

export type Enums<
  DefaultSchemaEnumNameOrOptions extends
    | keyof DefaultSchema["Enums"]
    | { schema: keyof DatabaseWithoutInternals },
  EnumName extends (DefaultSchemaEnumNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaEnumNameOrOptions["schema"]]["Enums"]
    : never) = never,
> = DefaultSchemaEnumNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? DatabaseWithoutInternals[DefaultSchemaEnumNameOrOptions["schema"]]["Enums"][EnumName]
  : DefaultSchemaEnumNameOrOptions extends keyof DefaultSchema["Enums"]
    ? DefaultSchema["Enums"][DefaultSchemaEnumNameOrOptions]
    : never

export type CompositeTypes<
  PublicCompositeTypeNameOrOptions extends
    | keyof DefaultSchema["CompositeTypes"]
    | { schema: keyof DatabaseWithoutInternals },
  CompositeTypeName extends (PublicCompositeTypeNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[PublicCompositeTypeNameOrOptions["schema"]]["CompositeTypes"]
    : never) = never,
> = PublicCompositeTypeNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? DatabaseWithoutInternals[PublicCompositeTypeNameOrOptions["schema"]]["CompositeTypes"][CompositeTypeName]
  : PublicCompositeTypeNameOrOptions extends keyof DefaultSchema["CompositeTypes"]
    ? DefaultSchema["CompositeTypes"][PublicCompositeTypeNameOrOptions]
    : never

export const Constants = {
  public: {
    Enums: {},
  },
} as const
