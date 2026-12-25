import type { Session, SupabaseClient } from '@supabase/supabase-js';
import { useEffect, useState } from 'react';

/**
 * - signedOut: pa hyrje.
 * - needsPassword: hyri me linkun e një emaili dhe duhet të vendosë fjalëkalimin.
 * - signedIn: hyri me fjalëkalim. Vetëm kjo gjendje hap aplikacionin.
 */
export type SessionStage = 'signedOut' | 'needsPassword' | 'signedIn';

/** Lexon nga access token-i si ka hyrë përdoruesi: "otp" nga një link, ose "password". */
function signInMethods(accessToken: string): string[] {
  try {
    const payload = accessToken.split('.')[1]!.replaceAll('-', '+').replaceAll('_', '/');
    const claims = JSON.parse(atob(payload)) as { amr?: { method: string }[] };
    return claims.amr?.map(({ method }) => method) ?? [];
  } catch {
    return [];
  }
}

/**
 * Përcakton vetëm çfarë shfaqet. Të dhënat i mbron databaza, që e verifikon vetë token-in.
 * Një token i palexueshëm nuk e hap aplikacionin.
 */
export function sessionStage(session: Pick<Session, 'access_token'> | null): SessionStage {
  if (!session) {
    return 'signedOut';
  }
  return signInMethods(session.access_token).includes('password') ? 'signedIn' : 'needsPassword';
}

/** Gjendja aktuale e hyrjes. Është null derisa sesioni i ruajtur të lexohet. */
export function useSessionStage(client: Pick<SupabaseClient, 'auth'>) {
  const [stage, setStage] = useState<SessionStage | null>(null);

  useEffect(() => {
    // Thirret një herë në fillim, pastaj për çdo hyrje, dalje ose rifreskim, edhe nga një skedë tjetër
    const { data } = client.auth.onAuthStateChange((_event, session) => {
      setStage(sessionStage(session));
    });
    return () => data.subscription.unsubscribe();
  }, [client]);

  return stage;
}
