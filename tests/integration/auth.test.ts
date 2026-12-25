import { randomUUID } from 'node:crypto';
import { describe, expect, test } from 'vitest';
import { type Client, createAccount, prepareWithSql, serviceRole, visitor } from './helpers';
import { type Email, emailsTo, readLink } from './mailpit';

const newEmail = () => `test-${randomUUID()}@example.test`;
const newPassword = () => `fjalëkalim ${randomUUID()}`;

/** Regjistrimi ashtu si e bën faqja /register: vetëm me email. */
const requestSignUp = (email: string) =>
  visitor().auth.signInWithOtp({ email, options: { shouldCreateUser: true } });

const signIn = (email: string, password: string) =>
  visitor().auth.signInWithPassword({ email, password });

/** Hap linkun e një emaili, ashtu si e bën faqja /auth/confirm. */
function openLink(client: Client, email: Email) {
  const { token_hash, type } = readLink(email);
  if (type !== 'signup' && type !== 'recovery') {
    throw new Error(`Lloj linku i papritur: ${type}`);
  }
  return client.auth.verifyOtp({ token_hash, type });
}

async function lastEmail(address: string) {
  const [email] = await emailsTo(address);
  if (!email) {
    throw new Error(`Asnjë email për ${address}`);
  }
  return email;
}

/** Zhvendos në të kaluarën kohën e emaileve të dërguara, në vend që testi të presë. */
function letTimePass(email: string, seconds: number) {
  prepareWithSql(`
    update auth.users
    set confirmation_sent_at = confirmation_sent_at - interval '${seconds} seconds',
        recovery_sent_at = recovery_sent_at - interval '${seconds} seconds'
    where email = '${email}';
  `);
}

/** Si ka hyrë përdoruesi në këtë sesion: "otp" nga një link, ose "password". */
async function sessionMethods(client: Client) {
  const { data, error } = await client.auth.mfa.getAuthenticatorAssuranceLevel();
  if (error) {
    throw error;
  }
  return data.currentAuthenticationMethods.map((entry) =>
    typeof entry === 'string' ? entry : entry.method,
  );
}

const expiredLink = expect.objectContaining({ code: 'otp_expired' });
const wrongCredentials = expect.objectContaining({ code: 'invalid_credentials' });
const tooSoon = expect.objectContaining({ code: 'over_email_send_rate_limit' });

describe('regjistrimi', () => {
  test('vetëm linku i emailit krijon një sesion, dhe hyrja kërkon fjalëkalimin', async () => {
    const email = newEmail();
    const password = newPassword();

    const { data, error } = await requestSignUp(email);
    expect(error).toBeNull();
    expect(data.session).toBeNull();

    const emails = await emailsTo(email);
    expect(emails).toHaveLength(1);
    const { link, subject } = emails[0]!;
    expect(subject).toBe('Përfundo regjistrimin te Family Tree');

    // Token-i është pas "#", prandaj nuk i dërgohet asnjë serveri
    expect(link.origin + link.pathname + link.search).toBe('http://localhost:5173/auth/confirm');
    expect(readLink(emails[0]!)).toEqual({ token_hash: expect.any(String), type: 'signup' });

    const client = visitor();
    expect((await openLink(client, emails[0]!)).error).toBeNull();
    expect((await client.auth.updateUser({ password })).error).toBeNull();

    expect((await signIn(email, password)).error).toBeNull();
  });

  test('linku hapet edhe në një pajisje tjetër, dhe e para mbetet pa sesion', async () => {
    const email = newEmail();
    const computer = visitor();
    const phone = visitor();

    await computer.auth.signInWithOtp({ email });
    expect((await openLink(phone, await lastEmail(email))).error).toBeNull();

    expect((await phone.auth.getSession()).data.session).not.toBeNull();
    expect((await computer.auth.getSession()).data.session).toBeNull();
  });

  test('para konfirmimit, hyrja jep të njëjtin gabim si për një email të panjohur', async () => {
    const email = newEmail();
    await requestSignUp(email);

    expect((await signIn(email, newPassword())).error).toEqual(wrongCredentials);
    expect((await signIn(newEmail(), newPassword())).error).toEqual(wrongCredentials);
  });

  test('një fjalëkalim me 9 karaktere refuzohet', async () => {
    const email = newEmail();
    const client = visitor();
    await requestSignUp(email);
    await openLink(client, await lastEmail(email));

    const { error } = await client.auth.updateUser({ password: '123456789' });
    expect(error).toEqual(expect.objectContaining({ code: 'weak_password' }));
  });
});

describe('linku', () => {
  test('skadon pas një ore', async () => {
    const email = newEmail();
    await requestSignUp(email);
    letTimePass(email, 3601);

    expect((await openLink(visitor(), await lastEmail(email))).error).toEqual(expiredLink);
  });

  test('vlen vetëm një herë', async () => {
    const email = newEmail();
    await requestSignUp(email);
    const link = await lastEmail(email);

    expect((await openLink(visitor(), link)).error).toBeNull();
    expect((await openLink(visitor(), link)).error).toEqual(expiredLink);
  });

  test('një link i ri kërkohet pas 60 sekondash dhe e anulon të vjetrin', async () => {
    const email = newEmail();
    await requestSignUp(email);
    const oldLink = await lastEmail(email);

    expect((await requestSignUp(email)).error).toEqual(tooSoon);
    expect(await emailsTo(email)).toHaveLength(1);

    letTimePass(email, 61);
    expect((await requestSignUp(email)).error).toBeNull();
    const newLink = (await emailsTo(email)).find(({ html }) => html !== oldLink.html)!;

    expect((await openLink(visitor(), oldLink)).error).toEqual(expiredLink);
    expect((await openLink(visitor(), newLink)).error).toBeNull();
  });

  test('konfirmimi dhe rivendosja nuk përdoren në vend të njëra-tjetrës', async () => {
    const email = newEmail();
    await requestSignUp(email);
    const signUpLink = readLink(await lastEmail(email));

    const account = await createAccount();
    await visitor().auth.resetPasswordForEmail(account.email);
    const recoveryLink = readLink(await lastEmail(account.email));

    const asRecovery = { token_hash: signUpLink.token_hash, type: 'recovery' } as const;
    const asSignUp = { token_hash: recoveryLink.token_hash, type: 'signup' } as const;
    expect((await visitor().auth.verifyOtp(asRecovery)).error).toEqual(expiredLink);
    expect((await visitor().auth.verifyOtp(asSignUp)).error).toEqual(expiredLink);
  });

  test('kodi numerik që shoqëron çdo link ka 10 shifra', async () => {
    const { email } = await createAccount();

    // Kodi nuk shfaqet në asnjë email, prandaj lexohet me Admin API
    const { data, error } = await serviceRole().auth.admin.generateLink({
      type: 'recovery',
      email,
    });
    expect(error).toBeNull();
    expect(data.properties?.email_otp).toMatch(/^\d{10}$/);
  });
});

describe('emaili ka tashmë një llogari', () => {
  test('përgjigjja është e njëjtë, dhe emaili nuk përmban token', async () => {
    const account = await createAccount();
    const unknown = newEmail();

    expect(await requestSignUp(account.email)).toEqual(await requestSignUp(unknown));
    expect((await requestSignUp(account.email)).error).toEqual(tooSoon);
    expect((await requestSignUp(unknown)).error).toEqual(tooSoon);

    const emails = await emailsTo(account.email);
    expect(emails).toHaveLength(1);
    expect(emails[0]!.subject).toBe('Ke tashmë një llogari te Family Tree');
    expect(emails[0]!.link.href).toBe('http://localhost:5173/login');

    // As token-i, as kodi 10-shifror, as adresa e verifikimit të Supabase-it
    expect(emails[0]!.html).not.toMatch(/token|verify|\d{10}|[0-9a-f]{40}/i);
  });

  test('fjalëkalimi i llogarisë nuk ndryshon', async () => {
    const { email, password } = await createAccount();
    await requestSignUp(email);

    expect((await signIn(email, password)).error).toBeNull();
  });
});

describe('sulmi: dikush regjistron emailin e një personi tjetër me fjalëkalimin e vet', () => {
  test.each([
    ['para pronarit të emailit', true],
    ['pas pronarit, para se ai të hapë linkun', false],
  ])('%s', async (_, attackerIsFirst) => {
    const email = newEmail();
    const ownerPassword = newPassword();
    const attackerPassword = newPassword();

    const attack = () => visitor().auth.signUp({ email, password: attackerPassword });
    const request = () => requestSignUp(email);

    const [first, second] = attackerIsFirst ? [attack, request] : [request, attack];
    expect((await first()).error).toBeNull();
    letTimePass(email, 61);
    expect((await second()).error).toBeNull();

    // Pronari hap çdo link që ka marrë. Vetëm i fundit vlen.
    const owner = visitor();
    const opened = [];
    for (const link of await emailsTo(email)) {
      opened.push((await openLink(owner, link)).error);
    }
    expect(opened.filter((error) => error === null)).toHaveLength(1);

    // Llogaria është e konfirmuar, por pronari nuk ka vendosur ende fjalëkalim
    expect((await signIn(email, attackerPassword)).error).toEqual(wrongCredentials);

    expect((await owner.auth.updateUser({ password: ownerPassword })).error).toBeNull();
    expect((await signIn(email, attackerPassword)).error).toEqual(wrongCredentials);
    expect((await signIn(email, ownerPassword)).error).toBeNull();
  });
});

describe('lloji i sesionit', () => {
  test('linku jep "otp" dhe hyrja jep "password", edhe pas rifreskimit', async () => {
    const email = newEmail();
    const password = newPassword();
    const client = visitor();
    await requestSignUp(email);
    await openLink(client, await lastEmail(email));

    expect(await sessionMethods(client)).toEqual(['otp']);
    await client.auth.updateUser({ password });
    await client.auth.refreshSession();
    expect(await sessionMethods(client)).toEqual(['otp']);

    await client.auth.signInWithPassword({ email, password });
    expect(await sessionMethods(client)).toEqual(['password']);
    await client.auth.refreshSession();
    expect(await sessionMethods(client)).toEqual(['password']);
  });
});

describe('rivendosja e fjalëkalimit', () => {
  test('fjalëkalimi i ri mbyll sesionet në pajisjet e tjera', async () => {
    const account = await createAccount();
    const password = newPassword();
    const client = visitor();

    await visitor().auth.resetPasswordForEmail(account.email);
    const email = await lastEmail(account.email);
    expect(email.subject).toBe('Vendos një fjalëkalim të ri te Family Tree');
    expect(email.link.search).toBe('');
    expect(readLink(email).type).toBe('recovery');

    expect((await openLink(client, email)).error).toBeNull();
    expect(await sessionMethods(client)).toEqual(['otp']);
    expect((await client.auth.updateUser({ password })).error).toBeNull();

    // account.client është kyçur para rivendosjes, si një pajisje tjetër
    expect((await account.client.auth.refreshSession()).error).not.toBeNull();
    expect((await signIn(account.email, account.password)).error).toEqual(wrongCredentials);
    expect((await signIn(account.email, password)).error).toBeNull();
  });

  test('për një email të panjohur përgjigjja është e njëjtë dhe nuk dërgohet asgjë', async () => {
    const account = await createAccount();
    const unknown = newEmail();

    expect(await visitor().auth.resetPasswordForEmail(unknown)).toEqual(
      await visitor().auth.resetPasswordForEmail(account.email),
    );
    expect(await emailsTo(unknown)).toEqual([]);
  });
});
