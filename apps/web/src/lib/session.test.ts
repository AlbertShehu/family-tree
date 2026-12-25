import { expect, test } from 'vitest';
import { sessionStage } from './session.ts';

/** Një token me formën e Supabase-it. Nënshkrimi nuk lexohet në shfletues. */
function sessionWith(claims: object) {
  const bytes = new TextEncoder().encode(JSON.stringify(claims));
  const payload = btoa(String.fromCharCode(...bytes))
    .replaceAll('+', '-')
    .replaceAll('/', '_')
    .replaceAll('=', '');
  return { access_token: `header.${payload}.signature` };
}

const signedInWith = (...methods: string[]) =>
  sessionWith({ amr: methods.map((method) => ({ method, timestamp: 1 })) });

test('pa sesion', () => {
  expect(sessionStage(null)).toBe('signedOut');
});

test('vetëm hyrja me fjalëkalim hap aplikacionin', () => {
  expect(sessionStage(signedInWith('password'))).toBe('signedIn');
  expect(sessionStage(signedInWith('otp'))).toBe('needsPassword');
});

test('shkronjat jashtë ASCII te token-i nuk e prishin leximin', () => {
  const session = sessionWith({ name: 'Përparim ÿþ?>', amr: [{ method: 'password' }] });
  expect(sessionStage(session)).toBe('signedIn');
});

test('shenjat që i vendos vetë përdoruesi nuk kanë vlerë', () => {
  const session = sessionWith({
    amr: [{ method: 'otp' }],
    user_metadata: { password_set: true, amr: [{ method: 'password' }] },
  });
  expect(sessionStage(session)).toBe('needsPassword');
});

test.each(['', 'jo-token', 'a.b.c', `a.${btoa('null')}.c`, `a.${btoa('{}')}.c`])(
  'token-i i palexueshëm "%s" nuk e hap aplikacionin',
  (access_token) => {
    expect(sessionStage({ access_token })).toBe('needsPassword');
  },
);
