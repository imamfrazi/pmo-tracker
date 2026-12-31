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
      action_items: {
        Row: {
          action_description: string
          created_at: string
          created_by: string
          due_date: string
          id: string
          owner_id: string
          project_id: string
          status: string
          updated_at: string
          weekly_update_id: string | null
        }
        ComputedFields: never
        Insert: {
          action_description: string
          created_at?: string
          created_by: string
          due_date: string
          id?: string
          owner_id: string
          project_id: string
          status?: string
          updated_at?: string
          weekly_update_id?: string | null
        }
        Update: {
          action_description?: string
          created_at?: string
          created_by?: string
          due_date?: string
          id?: string
          owner_id?: string
          project_id?: string
          status?: string
          updated_at?: string
          weekly_update_id?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "action_items_created_by_fkey"
            columns: ["created_by"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "action_items_owner_id_fkey"
            columns: ["owner_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "action_items_project_id_fkey"
            columns: ["project_id"]
            isOneToOne: false
            referencedRelation: "projects"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "action_items_update_project_fk"
            columns: ["weekly_update_id", "project_id"]
            isOneToOne: false
            referencedRelation: "weekly_updates"
            referencedColumns: ["id", "project_id"]
          },
        ]
      }
      activity_logs: {
        Row: {
          action: string
          actor_id: string
          created_at: string
          description: string | null
          entity_id: string
          entity_type: string
          id: string
        }
        ComputedFields: never
        Insert: {
          action: string
          actor_id: string
          created_at?: string
          description?: string | null
          entity_id: string
          entity_type: string
          id?: string
        }
        Update: {
          action?: string
          actor_id?: string
          created_at?: string
          description?: string | null
          entity_id?: string
          entity_type?: string
          id?: string
        }
        Relationships: [
          {
            foreignKeyName: "activity_logs_actor_id_fkey"
            columns: ["actor_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      pmo_reviews: {
        Row: {
          created_at: string
          id: string
          review_notes: string | null
          review_status: string
          reviewed_at: string
          reviewer_id: string
          weekly_update_id: string
        }
        ComputedFields: never
        Insert: {
          created_at?: string
          id?: string
          review_notes?: string | null
          review_status: string
          reviewed_at?: string
          reviewer_id: string
          weekly_update_id: string
        }
        Update: {
          created_at?: string
          id?: string
          review_notes?: string | null
          review_status?: string
          reviewed_at?: string
          reviewer_id?: string
          weekly_update_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "pmo_reviews_reviewer_id_fkey"
            columns: ["reviewer_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "pmo_reviews_weekly_update_id_fkey"
            columns: ["weekly_update_id"]
            isOneToOne: false
            referencedRelation: "weekly_updates"
            referencedColumns: ["id"]
          },
        ]
      }
      profiles: {
        Row: {
          created_at: string
          email: string
          full_name: string
          id: string
          is_active: boolean
          role: string
          updated_at: string
        }
        ComputedFields: never
        Insert: {
          created_at?: string
          email: string
          full_name: string
          id: string
          is_active?: boolean
          role: string
          updated_at?: string
        }
        Update: {
          created_at?: string
          email?: string
          full_name?: string
          id?: string
          is_active?: boolean
          role?: string
          updated_at?: string
        }
        Relationships: []
      }
      project_documents: {
        Row: {
          created_at: string
          created_by: string
          document_name: string
          document_type: string | null
          document_url: string
          id: string
          project_id: string
        }
        ComputedFields: never
        Insert: {
          created_at?: string
          created_by: string
          document_name: string
          document_type?: string | null
          document_url: string
          id?: string
          project_id: string
        }
        Update: {
          created_at?: string
          created_by?: string
          document_name?: string
          document_type?: string | null
          document_url?: string
          id?: string
          project_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "project_documents_created_by_fkey"
            columns: ["created_by"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "project_documents_project_id_fkey"
            columns: ["project_id"]
            isOneToOne: false
            referencedRelation: "projects"
            referencedColumns: ["id"]
          },
        ]
      }
      projects: {
        Row: {
          ae_name: string | null
          client: string
          created_at: string
          executive_summary_url: string | null
          health: string
          id: string
          jira_url: string | null
          phase: string
          pm_id: string
          project_code: string
          project_name: string
          segment: string
          updated_at: string
        }
        ComputedFields: never
        Insert: {
          ae_name?: string | null
          client: string
          created_at?: string
          executive_summary_url?: string | null
          health: string
          id?: string
          jira_url?: string | null
          phase: string
          pm_id: string
          project_code: string
          project_name: string
          segment: string
          updated_at?: string
        }
        Update: {
          ae_name?: string | null
          client?: string
          created_at?: string
          executive_summary_url?: string | null
          health?: string
          id?: string
          jira_url?: string | null
          phase?: string
          pm_id?: string
          project_code?: string
          project_name?: string
          segment?: string
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "projects_pm_id_fkey"
            columns: ["pm_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      weekly_period_projects: {
        Row: {
          added_reason: string | null
          assigned_pm_id: string
          created_at: string
          id: string
          is_required: boolean
          period_id: string
          project_id: string
        }
        ComputedFields: never
        Insert: {
          added_reason?: string | null
          assigned_pm_id: string
          created_at?: string
          id?: string
          is_required?: boolean
          period_id: string
          project_id: string
        }
        Update: {
          added_reason?: string | null
          assigned_pm_id?: string
          created_at?: string
          id?: string
          is_required?: boolean
          period_id?: string
          project_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "weekly_period_projects_assigned_pm_id_fkey"
            columns: ["assigned_pm_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "weekly_period_projects_period_id_fkey"
            columns: ["period_id"]
            isOneToOne: false
            referencedRelation: "weekly_periods"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "weekly_period_projects_project_id_fkey"
            columns: ["project_id"]
            isOneToOne: false
            referencedRelation: "projects"
            referencedColumns: ["id"]
          },
        ]
      }
      weekly_periods: {
        Row: {
          created_at: string
          created_by: string
          end_date: string
          id: string
          period_name: string
          start_date: string
          status: string
          submission_deadline: string
          updated_at: string
          week_number: number
        }
        ComputedFields: never
        Insert: {
          created_at?: string
          created_by: string
          end_date: string
          id?: string
          period_name: string
          start_date: string
          status?: string
          submission_deadline: string
          updated_at?: string
          week_number: number
        }
        Update: {
          created_at?: string
          created_by?: string
          end_date?: string
          id?: string
          period_name?: string
          start_date?: string
          status?: string
          submission_deadline?: string
          updated_at?: string
          week_number?: number
        }
        Relationships: [
          {
            foreignKeyName: "weekly_periods_created_by_fkey"
            columns: ["created_by"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      weekly_priorities: {
        Row: {
          created_at: string
          created_by: string
          description: string | null
          id: string
          period_id: string
          priority_number: number
          title: string
          updated_at: string
        }
        ComputedFields: never
        Insert: {
          created_at?: string
          created_by: string
          description?: string | null
          id?: string
          period_id: string
          priority_number: number
          title: string
          updated_at?: string
        }
        Update: {
          created_at?: string
          created_by?: string
          description?: string | null
          id?: string
          period_id?: string
          priority_number?: number
          title?: string
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "weekly_priorities_created_by_fkey"
            columns: ["created_by"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "weekly_priorities_period_id_fkey"
            columns: ["period_id"]
            isOneToOne: false
            referencedRelation: "weekly_periods"
            referencedColumns: ["id"]
          },
        ]
      }
      weekly_updates: {
        Row: {
          created_at: string
          id: string
          impact: string | null
          issue_risk: string | null
          key_updates: string | null
          period_id: string
          pm_id: string
          project_id: string
          reporting_date: string
          status: string
          submitted_at: string | null
          updated_at: string
        }
        ComputedFields: never
        Insert: {
          created_at?: string
          id?: string
          impact?: string | null
          issue_risk?: string | null
          key_updates?: string | null
          period_id: string
          pm_id: string
          project_id: string
          reporting_date?: string
          status?: string
          submitted_at?: string | null
          updated_at?: string
        }
        Update: {
          created_at?: string
          id?: string
          impact?: string | null
          issue_risk?: string | null
          key_updates?: string | null
          period_id?: string
          pm_id?: string
          project_id?: string
          reporting_date?: string
          status?: string
          submitted_at?: string | null
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "weekly_updates_snapshot_assignment_fk"
            columns: ["period_id", "project_id", "pm_id"]
            isOneToOne: false
            referencedRelation: "weekly_period_projects"
            referencedColumns: ["period_id", "project_id", "assigned_pm_id"]
          },
        ]
      }
    }
    Views: {
      [_ in never]: never
    }
    Functions: {
      add_project_to_open_period: {
        Args: {
          p_added_reason: string
          p_period_id: string
          p_project_id: string
        }
        Returns: undefined
      }
      close_weekly_period: { Args: { p_period_id: string }; Returns: undefined }
      correct_reviewed_weekly_update: {
        Args: {
          p_correction_notes?: string
          p_impact: string
          p_issue_risk: string
          p_key_updates: string
          p_reporting_date: string
          p_weekly_update_id: string
        }
        Returns: string
      }
      delete_project_document: {
        Args: { p_document_id: string }
        Returns: undefined
      }
      get_reporting_project_metadata: {
        Args: { p_period_id: string }
        Returns: {
          assigned_pm_id: string
          health: string
          period_id: string
          project_code: string
          project_id: string
          project_name: string
        }[]
      }
      manage_profile_access: {
        Args: { p_is_active: boolean; p_profile_id: string; p_role: string }
        Returns: undefined
      }
      open_weekly_period: { Args: { p_period_id: string }; Returns: undefined }
      review_weekly_update: {
        Args: {
          p_review_notes?: string
          p_review_status: string
          p_weekly_update_id: string
        }
        Returns: string
      }
      submit_weekly_update: {
        Args: { p_weekly_update_id: string }
        Returns: undefined
      }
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
