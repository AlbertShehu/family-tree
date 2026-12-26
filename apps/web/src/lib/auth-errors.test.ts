import { expect, test } from 'vitest';
import { authErrorKey } from './auth-errors.ts';

test.each([
  [{ code: 'over_request_rate_limit', status: 429 }, 'errors.too_many_requests'],
  [{ code: 'invalid_credentials', status: 400 }, 'errors.wrong_credentials'],
  [{ code: 'email_not_confirmed', status: 400 }, 'errors.wrong_credentials'],
  [{ code: 'captcha_failed', status: 400 }, 'errors.captcha_failed'],
  [{ code: 'signup_disabled', status: 422 }, 'errors.signup_disabled'],
  [{ code: 'weak_password', status: 422 }, 'errors.weak_password'],
  [{ name: 'AuthRetryableFetchError', status: 0 }, 'errors.offline'],
  [{ name: 'AuthRetryableFetchError', status: 503 }, 'errors.unknown'],
  [{ code: 'dicka_e_re', status: 400 }, 'errors.unknown'],
])('%o', (error, key) => {
  expect(authErrorKey(error)).toBe(key);
});
