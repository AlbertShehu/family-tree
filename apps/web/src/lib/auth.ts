import type { TranslationKey } from '@family-tree/shared';
import { authErrorKey } from './auth-errors.ts';
import { connectedSupabase } from './supabase.ts';

/** Sa sekonda duhen mes dy emaileve, si max_frequency te supabase/config.jsonc. */
export const RESEND_SECONDS = 60;

/** Dërgon linkun e regjistrimit. Kthen null kur mund të shfaqet "Kontrollo emailin". */
export async function requestSignUp(email: string): Promise<TranslationKey | null> {
  // Jo signUp: ai do të ruante fjalëkalimin e atij që e regjistron i pari emailin
  const { error } = await connectedSupabase().auth.signInWithOtp({
    email,
    options: { shouldCreateUser: true },
  });

  // Një email u dërgua para pak sekondash. Edhe këtu shfaqet e njëjta faqe.
  if (!error || error.code === 'over_email_send_rate_limit') {
    return null;
  }
  return error.status === 500 ? 'errors.email_not_sent' : authErrorKey(error);
}

/** Përdor token-in e emailit. Nga ky çast emaili është i konfirmuar dhe sesioni është "otp". */
export async function openSignUpLink(
  tokenHash: string,
): Promise<TranslationKey | 'invalidLink' | null> {
  const { error } = await connectedSupabase().auth.verifyOtp({
    token_hash: tokenHash,
    type: 'signup',
  });

  if (!error) {
    return null;
  }
  return error.code === 'otp_expired' ? 'invalidLink' : authErrorKey(error);
}

export async function logIn(email: string, password: string): Promise<TranslationKey | null> {
  const { error } = await connectedSupabase().auth.signInWithPassword({ email, password });
  return error && authErrorKey(error);
}

/**
 * Del vetëm nga kjo pajisje. Sesioni hiqet nga shfletuesi para se të njoftohet serveri,
 * prandaj dalja punon edhe pa internet.
 */
export async function logOut() {
  await connectedSupabase().auth.signOut({ scope: 'local' });
}

/** Ruan fjalëkalimin dhe hyn me të, sepse vetëm një sesion "password" e hap aplikacionin. */
export async function savePassword(password: string): Promise<TranslationKey | null> {
  const { auth } = connectedSupabase();

  const { data } = await auth.getSession();
  const email = data.session?.user.email;
  if (!email) {
    return 'errors.not_authenticated';
  }

  const update = await auth.updateUser({ password });
  // same_password: u ruajt në provën e mëparshme, por përgjigjja nuk arriti
  if (update.error && update.error.code !== 'same_password') {
    return authErrorKey(update.error);
  }

  const signInError = await logIn(email, password);
  if (signInError) {
    return signInError;
  }

  // Mbyll sesionin "otp" që sapo u zëvendësua. Nëse dështon, hyrja mbetet e vlefshme.
  await auth.signOut({ scope: 'others' });
  return null;
}
