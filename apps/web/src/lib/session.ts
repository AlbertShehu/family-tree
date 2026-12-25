import type { Session, SupabaseClient } from '@supabase/supabase-js';
import { createContext, useCallback, useContext, useEffect, useRef, useState } from 'react';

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

type HoldPages = <T>(action: () => Promise<T>) => Promise<T>;

/**
 * Gjendja aktuale e hyrjes. Është null derisa sesioni i ruajtur të lexohet.
 *
 * holdPages i mban faqet siç janë gjatë një veprimi me disa hapa. Pa të, mes konfirmimit
 * të emailit dhe ruajtjes së fjalëkalimit do të shfaqej për një çast "Vendos fjalëkalimin".
 */
export function useSessionStage(client: Pick<SupabaseClient, 'auth'>) {
  const [stage, setStage] = useState<SessionStage | null>(null);
  const latest = useRef<SessionStage | null>(null);
  const held = useRef(false);

  useEffect(() => {
    // Thirret një herë në fillim, pastaj për çdo hyrje, dalje ose rifreskim, edhe nga një skedë tjetër
    const { data } = client.auth.onAuthStateChange((_event, session) => {
      latest.current = sessionStage(session);
      if (!held.current) {
        setStage(latest.current);
      }
    });
    return () => data.subscription.unsubscribe();
  }, [client]);

  const holdPages = useCallback<HoldPages>(async (action) => {
    held.current = true;
    try {
      return await action();
    } finally {
      held.current = false;
      setStage(latest.current);
    }
  }, []);

  return { stage, holdPages };
}

export const HoldPagesContext = createContext<HoldPages>((action) => action());

export const useHoldPages = () => useContext(HoldPagesContext);
