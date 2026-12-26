import type { TranslationKey } from '@family-tree/shared';

interface AuthFailure {
  name?: string;
  code?: string | undefined;
  status?: number | undefined;
}

/** Çelësi i tekstit për një gabim të Supabase Auth. */
export function authErrorKey({ name, code, status }: AuthFailure): TranslationKey {
  switch (code) {
    case 'over_request_rate_limit':
      return 'errors.too_many_requests';
    // I njëjti tekst për të dyja, që hyrja të mos tregojë nëse emaili ka llogari
    case 'invalid_credentials':
    case 'email_not_confirmed':
      return 'errors.wrong_credentials';
    case 'captcha_failed':
      return 'errors.captcha_failed';
    case 'signup_disabled':
      return 'errors.signup_disabled';
    case 'weak_password':
      return 'errors.weak_password';
    case 'email_address_invalid':
    case 'email_address_not_authorized':
      return 'errors.email_not_sent';
  }

  // supabase-js e jep këtë emër kur serveri nuk përgjigjet, me status 0 kur nuk ka fare lidhje
  if (name === 'AuthRetryableFetchError' && !status) {
    return 'errors.offline';
  }
  return 'errors.unknown';
}
