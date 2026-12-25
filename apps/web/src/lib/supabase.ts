import type { Database } from '@family-tree/shared';
import { createClient } from '@supabase/supabase-js';
import { readSupabaseConfig } from './supabase-config.ts';

const config = readSupabaseConfig(import.meta.env);

/** I vetmi klient i Supabase në aplikacion. Është null kur mungojnë variablat e mjedisit. */
export const supabase =
  config &&
  createClient<Database, 'api'>(config.url, config.publishableKey, {
    db: { schema: 'api' },
    // Linqet e emailit kalojnë vetëm nga /auth/confirm. Një sesion nga adresa nuk pranohet.
    auth: { detectSessionInUrl: false },
  });
