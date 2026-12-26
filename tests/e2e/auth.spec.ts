import { randomUUID } from 'node:crypto';
import { expect, type Page } from '@playwright/test';
import sq from '@family-tree/shared/locales/sq.json';
import { call, createAccountWithProfile } from '../integration/helpers';
import { emailsTo } from '../integration/mailpit';
import { blockTurnstile, failTurnstile } from './captcha';
import { expectTitle, field, follow, logIn, press, test } from './helpers';

const newEmail = () => `test-${randomUUID()}@example.test`;
const newPassword = () => `fjalëkalim ${randomUUID()}`;

/** Kërkon një link nga faqja e hapur dhe e lexon nga kutia e emaileve të provës. */
async function requestLink(page: Page, email: string, submit: string) {
  await field(page, sq.auth.email).fill(email);
  await press(page, submit);
  await expectTitle(page, sq.auth.checkEmail.title);

  const [message] = await emailsTo(email);
  expect(message, `emaili për ${email}`).toBeDefined();
  return message!.link.href;
}

async function saveNewPassword(page: Page, password: string, submit: string) {
  await field(page, sq.auth.password).fill(password);
  await field(page, sq.auth.passwordConfirmation).fill(password);
  await press(page, submit);
}

test('regjistrimi: nga emaili te aplikacioni, dhe hapja e linkut nuk e harxhon atë', async ({
  openDevice,
}) => {
  const email = newEmail();
  const password = newPassword();
  const { confirm, invalidLink } = sq.auth;

  const computer = await openDevice();
  await computer.goto('/register');
  const link = await requestLink(computer, email, sq.auth.register.submit);

  // Disa shërbime emaili i hapin vetë linqet për t'i kontrolluar
  const scanner = await openDevice();
  await scanner.goto(link);
  await expectTitle(scanner, confirm.title);
  await scanner.reload();
  await scanner.waitForLoadState('networkidle');

  const phone = await openDevice();
  await phone.goto(link);
  await saveNewPassword(phone, password, confirm.submit);

  await expectTitle(phone, sq.profile.complete.title);
  expect(phone.url()).not.toContain('token_hash');
  await field(phone, sq.profile.displayName).fill('Drita');
  await field(phone, sq.profile.complete.confirmsAge).check();
  await press(phone, sq.profile.complete.submit);

  await expectTitle(phone, sq.trees.title);
  await expect(phone.getByText(sq.trees.empty)).toBeVisible();
  await expect(phone.getByRole('link', { name: 'Drita', exact: true })).toBeVisible();

  // Butoni e harxhoi linkun, dhe pajisja që e hapi e para nuk hyn dot më me të
  await saveNewPassword(scanner, newPassword(), confirm.submit);
  await expectTitle(scanner, invalidLink.title);
});

test('rivendosja e fjalëkalimit nxjerr pajisjen tjetër nga llogaria', async ({
  openAs,
  openDevice,
}) => {
  const agim = await createAccountWithProfile('Agim');
  const password = newPassword();

  // Token-i i hyrjes vlen një orë. Pastaj faqja e rinovon, dhe vetëm atëherë duket nëse
  // sesioni ekziston ende. Ora e shfletuesit kalon përpara, që testi të mos presë.
  const computer = await openAs(agim);
  await computer.clock.install();
  await computer.clock.fastForward('01:01:00');
  await computer.reload();
  await expectTitle(computer, sq.trees.title);

  const phone = await openDevice();
  await phone.goto('/forgot-password');
  await phone.goto(await requestLink(phone, agim.email, sq.auth.forgotPassword.submit));
  await saveNewPassword(phone, password, sq.auth.resetPassword.submit);
  await expectTitle(phone, sq.trees.title);

  await computer.clock.fastForward('01:01:00');
  await computer.reload();
  await expectTitle(computer, sq.auth.login.title);

  await logIn(computer, agim);
  await expect(computer.getByRole('alert')).toContainText(sq.errors.wrong_credentials);
  await logIn(computer, { email: agim.email, password });
  await expectTitle(computer, sq.trees.title);
});

test('llogaria e dytë në të njëjtin shfletues nuk sheh asgjë nga e para', async ({ openAs }) => {
  const agim = await createAccountWithProfile('Agim');
  const besa = await createAccountWithProfile('Besa');
  await call(agim.client, 'create_tree', { p_name: 'Trungu i Agimit' });

  const page = await openAs(agim);
  await follow(page, 'Trungu i Agimit Pronar');
  await expectTitle(page, 'Trungu i Agimit');
  const treePath = new URL(page.url()).pathname;

  await press(page, sq.auth.logOut);
  await expectTitle(page, sq.auth.login.title);
  await logIn(page, besa);

  await expectTitle(page, sq.trees.title);
  await expect(page.getByText(sq.trees.empty)).toBeVisible();
  await page.goto(treePath);
  await expectTitle(page, sq.trees.unavailable);
  await expect(page.getByText('Agim')).toHaveCount(0);
});

test('"Dërgo përsëri" kërkon një email të ri', async ({ openDevice }) => {
  const page = await openDevice();
  await page.clock.install();
  await page.goto('/register');
  await requestLink(page, newEmail(), sq.auth.register.submit);

  await page.clock.fastForward('01:01');
  const resent = page.waitForRequest(/\/auth\/v1\/otp/);
  await press(page, sq.auth.checkEmail.resend);
  await resent;
  await expect(page.getByRole('button', { name: /Dërgoje përsëri pas \d+/ })).toBeVisible();
});

test('kur Turnstile bllokohet, hyrja nuk dërgohet, dhe prova tjetër punon', async ({
  openDevice,
}) => {
  const agim = await createAccountWithProfile('Agim');
  const page = await openDevice();
  const unblock = await blockTurnstile(page);
  let logins = 0;
  page.on('request', (request) => {
    logins += Number(request.url().includes('grant_type=password'));
  });

  await page.goto('/login');
  await logIn(page, agim);
  await expect(page.getByRole('alert')).toContainText(sq.errors.captcha_unavailable);
  expect(logins).toBe(0);

  await unblock();
  await press(page, sq.auth.login.submit);
  await expectTitle(page, sq.trees.title);
});

test('kur kontrolli nuk kalon, linku i emailit nuk harxhohet', async ({ openDevice }) => {
  const page = await openDevice();
  const password = newPassword();
  await page.goto('/register');
  await page.goto(await requestLink(page, newEmail(), sq.auth.register.submit));

  await failTurnstile(page, true);
  await saveNewPassword(page, password, sq.auth.confirm.submit);
  await expect(page.getByRole('alert')).toContainText(sq.errors.captcha_failed);

  await failTurnstile(page, false);
  await press(page, sq.auth.confirm.submit);
  await expectTitle(page, sq.profile.complete.title);
});
