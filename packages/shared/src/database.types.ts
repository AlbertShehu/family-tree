export type Json = string | number | boolean | null | { [key: string]: Json | undefined } | Json[];

export type Database = {
  api: {
    Tables: {
      [_ in never]: never;
    };
    Views: {
      [_ in never]: never;
    };
    Functions: {
      changes_since: {
        Args: { p_item_id: string; p_tree_id: string; p_version: number };
        Returns: {
          account_name: string;
          action: string;
          actor_name: string;
          actor_type: string;
          at: string;
          changes: Json;
          id: string;
          item_id: string;
          item_type: string;
          operation_id: string;
          persons: Json;
        }[];
      };
      complete_profile: {
        Args: { p_confirms_age: boolean; p_display_name: string; p_language: string };
        Returns: undefined;
      };
      create_person: {
        Args: {
          p_biography: string;
          p_birth_approximate: boolean;
          p_birth_day: number;
          p_birth_last_name: string;
          p_birth_month: number;
          p_birth_place: string;
          p_birth_year: number;
          p_death_approximate: boolean;
          p_death_day: number;
          p_death_month: number;
          p_death_year: number;
          p_father_name: string;
          p_first_name: string;
          p_gender: string;
          p_last_name: string;
          p_life_status: string;
          p_llagap: string;
          p_name_variants: string[];
          p_notes: string;
          p_personal_history: string;
          p_tree_id: string;
        };
        Returns: string;
      };
      create_tree: { Args: { p_name: string }; Returns: string };
      create_union: {
        Args: { p_partner_1_id: string; p_partner_2_id: string; p_tree_id: string; p_type: string };
        Returns: string;
      };
      delete_link: {
        Args: { p_link_id: string; p_tree_id: string; p_version: number };
        Returns: string;
      };
      delete_person: {
        Args: {
          p_connection_count: number;
          p_person_id: string;
          p_tree_id: string;
          p_version: number;
        };
        Returns: string;
      };
      delete_union: {
        Args: { p_link_count: number; p_tree_id: string; p_union_id: string; p_version: number };
        Returns: string;
      };
      downgrade_self: { Args: { p_tree_id: string }; Returns: undefined };
      get_line: {
        Args: {
          p_certainties?: string[];
          p_generations?: number;
          p_include_other_genders?: boolean;
          p_line: string;
          p_person_id: string;
          p_tree_id: string;
          p_types?: string[];
        };
        Returns: Json;
      };
      get_person: { Args: { p_person_id: string; p_tree_id: string }; Returns: Json };
      get_tree: {
        Args: { p_person_id: string; p_steps?: number; p_tree_id: string };
        Returns: Json;
      };
      history: {
        Args: { p_before_at?: string; p_before_id?: string; p_item_id?: string; p_tree_id: string };
        Returns: {
          account_name: string;
          action: string;
          actor_name: string;
          actor_type: string;
          at: string;
          changes: Json;
          id: string;
          item_id: string;
          item_type: string;
          operation_id: string;
          persons: Json;
        }[];
      };
      leave_tree: { Args: { p_tree_id: string }; Returns: undefined };
      link_parent: {
        Args: {
          p_certainty: string;
          p_child_id: string;
          p_parent_id: string;
          p_tree_id: string;
          p_type: string;
          p_union_id: string;
        };
        Returns: string;
      };
      list_members: {
        Args: { p_tree_id: string };
        Returns: {
          display_name: string;
          joined_at: string;
          role: string;
          user_id: string;
        }[];
      };
      list_persons: {
        Args: {
          p_after_first_name?: string;
          p_after_id?: string;
          p_after_last_name?: string;
          p_tree_id: string;
        };
        Returns: {
          birth_last_name: string;
          birth_year: number;
          death_year: number;
          father_name: string;
          first_name: string;
          gender: string;
          is_masked: boolean;
          last_name: string;
          llagap: string;
          person_id: string;
        }[];
      };
      my_profile: {
        Args: Record<PropertyKey, never>;
        Returns: {
          display_name: string;
          language: string;
        }[];
      };
      my_trees: {
        Args: Record<PropertyKey, never>;
        Returns: {
          created_at: string;
          deletion_due_at: string;
          id: string;
          name: string;
          role: string;
          status: string;
        }[];
      };
      rename_tree: { Args: { p_name: string; p_tree_id: string }; Returns: undefined };
      restore_operation: {
        Args: { p_operation_id: string; p_tree_id: string };
        Returns: {
          item_id: string;
          item_type: string;
          result: string;
        }[];
      };
      restore_preview: {
        Args: { p_operation_id: string; p_tree_id: string };
        Returns: {
          item_id: string;
          item_type: string;
          result: string;
        }[];
      };
      revoke_viewer: { Args: { p_tree_id: string; p_user_id: string }; Returns: undefined };
      search_persons: {
        Args: { p_query: string; p_tree_id: string };
        Returns: {
          birth_last_name: string;
          birth_year: number;
          death_year: number;
          father_name: string;
          first_name: string;
          gender: string;
          is_masked: boolean;
          last_name: string;
          llagap: string;
          person_id: string;
        }[];
      };
      set_restricted: {
        Args: { p_person_id: string; p_restricted: boolean; p_tree_id: string };
        Returns: number;
      };
      siblings: {
        Args: { p_person_id: string; p_tree_id: string };
        Returns: {
          birth_year: number;
          death_year: number;
          first_name: string;
          gender: string;
          is_masked: boolean;
          last_name: string;
          person_id: string;
          relation: string;
        }[];
      };
      trash: {
        Args: { p_tree_id: string };
        Returns: {
          deleted_at: string;
          deleted_by_name: string;
          expires_at: string;
          first_name: string;
          is_waiting: boolean;
          item_id: string;
          item_type: string;
          last_name: string;
          operation_id: string;
          other_first_name: string;
          other_last_name: string;
          other_person_id: string;
          person_id: string;
        }[];
      };
      update_display_name: { Args: { p_display_name: string }; Returns: undefined };
      update_language: { Args: { p_language: string }; Returns: undefined };
      update_link: {
        Args: {
          p_certainty: string;
          p_link_id: string;
          p_tree_id: string;
          p_type: string;
          p_union_id: string;
          p_version: number;
        };
        Returns: number;
      };
      update_person: {
        Args: {
          p_biography: string;
          p_birth_approximate: boolean;
          p_birth_day: number;
          p_birth_last_name: string;
          p_birth_month: number;
          p_birth_place: string;
          p_birth_year: number;
          p_death_approximate: boolean;
          p_death_day: number;
          p_death_month: number;
          p_death_year: number;
          p_father_name: string;
          p_first_name: string;
          p_gender: string;
          p_last_name: string;
          p_life_status: string;
          p_llagap: string;
          p_name_variants: string[];
          p_notes: string;
          p_person_id: string;
          p_personal_history: string;
          p_tree_id: string;
          p_version: number;
        };
        Returns: number;
      };
      update_union: {
        Args: { p_tree_id: string; p_type: string; p_union_id: string; p_version: number };
        Returns: number;
      };
    };
    Enums: {
      [_ in never]: never;
    };
    CompositeTypes: {
      [_ in never]: never;
    };
  };
};

type DatabaseWithoutInternals = Omit<Database, '__InternalSupabase'>;

type DefaultSchema = DatabaseWithoutInternals[Extract<keyof Database, 'api'>];

export type Tables<
  DefaultSchemaTableNameOrOptions extends
    | keyof (DefaultSchema['Tables'] & DefaultSchema['Views'])
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends (DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals;
  }
    ? keyof (DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions['schema']]['Tables'] &
        DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions['schema']]['Views'])
    : never) = never,
> = DefaultSchemaTableNameOrOptions extends { schema: keyof DatabaseWithoutInternals }
  ? (DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions['schema']]['Tables'] &
      DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions['schema']]['Views'])[TableName] extends {
      Row: infer R;
    }
    ? R
    : never
  : DefaultSchemaTableNameOrOptions extends keyof (DefaultSchema['Tables'] & DefaultSchema['Views'])
    ? (DefaultSchema['Tables'] & DefaultSchema['Views'])[DefaultSchemaTableNameOrOptions] extends {
        Row: infer R;
      }
      ? R
      : never
    : never;

export type TablesInsert<
  DefaultSchemaTableNameOrOptions extends
    keyof DefaultSchema['Tables'] | { schema: keyof DatabaseWithoutInternals },
  TableName extends (DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals;
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions['schema']]['Tables']
    : never) = never,
> = DefaultSchemaTableNameOrOptions extends { schema: keyof DatabaseWithoutInternals }
  ? DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions['schema']]['Tables'][TableName] extends {
      Insert: infer I;
    }
    ? I
    : never
  : DefaultSchemaTableNameOrOptions extends keyof DefaultSchema['Tables']
    ? DefaultSchema['Tables'][DefaultSchemaTableNameOrOptions] extends {
        Insert: infer I;
      }
      ? I
      : never
    : never;

export type TablesUpdate<
  DefaultSchemaTableNameOrOptions extends
    keyof DefaultSchema['Tables'] | { schema: keyof DatabaseWithoutInternals },
  TableName extends (DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals;
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions['schema']]['Tables']
    : never) = never,
> = DefaultSchemaTableNameOrOptions extends { schema: keyof DatabaseWithoutInternals }
  ? DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions['schema']]['Tables'][TableName] extends {
      Update: infer U;
    }
    ? U
    : never
  : DefaultSchemaTableNameOrOptions extends keyof DefaultSchema['Tables']
    ? DefaultSchema['Tables'][DefaultSchemaTableNameOrOptions] extends {
        Update: infer U;
      }
      ? U
      : never
    : never;

export type Enums<
  DefaultSchemaEnumNameOrOptions extends
    keyof DefaultSchema['Enums'] | { schema: keyof DatabaseWithoutInternals },
  EnumName extends (DefaultSchemaEnumNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals;
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaEnumNameOrOptions['schema']]['Enums']
    : never) = never,
> = DefaultSchemaEnumNameOrOptions extends { schema: keyof DatabaseWithoutInternals }
  ? DatabaseWithoutInternals[DefaultSchemaEnumNameOrOptions['schema']]['Enums'][EnumName]
  : DefaultSchemaEnumNameOrOptions extends keyof DefaultSchema['Enums']
    ? DefaultSchema['Enums'][DefaultSchemaEnumNameOrOptions]
    : never;

export type CompositeTypes<
  PublicCompositeTypeNameOrOptions extends
    keyof DefaultSchema['CompositeTypes'] | { schema: keyof DatabaseWithoutInternals },
  CompositeTypeName extends (PublicCompositeTypeNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals;
  }
    ? keyof DatabaseWithoutInternals[PublicCompositeTypeNameOrOptions['schema']]['CompositeTypes']
    : never) = never,
> = PublicCompositeTypeNameOrOptions extends { schema: keyof DatabaseWithoutInternals }
  ? DatabaseWithoutInternals[PublicCompositeTypeNameOrOptions['schema']]['CompositeTypes'][CompositeTypeName]
  : PublicCompositeTypeNameOrOptions extends keyof DefaultSchema['CompositeTypes']
    ? DefaultSchema['CompositeTypes'][PublicCompositeTypeNameOrOptions]
    : never;

export const Constants = {
  api: {
    Enums: {},
  },
} as const;
