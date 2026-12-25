type Env = Pick<ImportMetaEnv, 'VITE_SUPABASE_URL' | 'VITE_SUPABASE_PUBLISHABLE_KEY'>;

/** Kthen null kur mungon qoftë edhe njëra variabël. Atëherë faqja thotë që po ndërtohet. */
export function readSupabaseConfig(env: Env) {
  const url = env.VITE_SUPABASE_URL?.trim();
  const publishableKey = env.VITE_SUPABASE_PUBLISHABLE_KEY?.trim();

  return url && publishableKey ? { url, publishableKey } : null;
}
