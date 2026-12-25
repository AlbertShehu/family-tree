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

/** Për faqet që hapen vetëm kur Supabase është i lidhur. */
export function connectedSupabase() {
  if (!supabase) {
    throw new Error('Mungojnë variablat e mjedisit për Supabase');
  }
  return supabase;
}
