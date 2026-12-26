import type { TranslationKey } from '@family-tree/shared';
import type { AuthError } from '@supabase/supabase-js';
import { authErrorKey } from './auth-errors.ts';
import type { EmailLink } from './email-link.ts';
import { connectedSupabase } from './supabase.ts';

/** Sa sekonda duhen mes dy emaileve, si max_frequency te supabase/config.jsonc. */
export const RESEND_SECONDS = 60;

/** Përgjigjja e një kërkese për email: null kur mund të shfaqet "Kontrollo emailin". */
function emailRequestError(error: AuthError | null): TranslationKey | null {
  // Një email u dërgua para pak sekondash. Edhe atëherë shfaqet e njëjta faqe.
  if (!error || error.code === 'over_email_send_rate_limit') {
    return null;
  }
  return error.status === 500 ? 'errors.email_not_sent' : authErrorKey(error);
}

export async function requestSignUp(email: string, captchaToken?: string) {
  // Jo signUp: ai do të ruante fjalëkalimin e atij që e regjistron i pari emailin
  const { error } = await connectedSupabase().auth.signInWithOtp({
    email,
    options: { shouldCreateUser: true, captchaToken },
  });
  return emailRequestError(error);
}

export async function requestPasswordReset(email: string, captchaToken?: string) {
  const { error } = await connectedSupabase().auth.resetPasswordForEmail(email, {
    captchaToken,
  });
  return emailRequestError(error);
}

/** Përdor token-in e emailit. Nga ky çast emaili është i konfirmuar dhe sesioni është "otp". */
export async function openEmailLink({
  tokenHash,
  type,
}: EmailLink): Promise<TranslationKey | 'invalidLink' | null> {
  const { error } = await connectedSupabase().auth.verifyOtp({ token_hash: tokenHash, type });

  if (!error) {
    return null;
  }
  return error.code === 'otp_expired' ? 'invalidLink' : authErrorKey(error);
}

export async function logIn(
  email: string,
  password: string,
  captchaToken?: string,
): Promise<TranslationKey | null> {
  const { error } = await connectedSupabase().auth.signInWithPassword({
    email,
    password,
    options: { captchaToken },
  });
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
export async function savePassword(
  password: string,
  captchaToken?: string,
): Promise<TranslationKey | null> {
  const { auth } = connectedSupabase();

  const { data } = await auth.getSession();
  const email = data.session?.user.email;
  if (!email) {
    return 'errors.not_authenticated';
  }

  const update = await auth.updateUser({ password });
  // same_password: u ruajt në provën e mëparshme, por përgjigjja nuk arriti, ose përdoruesi
  // shkroi fjalëkalimin që kishte. Në të dyja rastet, hyrja më poshtë e konfirmon.
  if (update.error && update.error.code !== 'same_password') {
    return authErrorKey(update.error);
  }

  const signInError = await logIn(email, password, captchaToken);
  if (signInError) {
    return signInError;
  }

  // Mbyll sesionin "otp" që sapo u zëvendësua dhe pajisjet e tjera.
  // Nëse dështon, hyrja mbetet e vlefshme.
  await auth.signOut({ scope: 'others' });
  return null;
}
