import {
  type BrowserContext,
  type ConsoleMessage,
  expect,
  type Page,
  test as base,
} from '@playwright/test';
import sq from '@family-tree/shared/locales/sq.json';
import { checkCaptchaTokens, TURNSTILE_ORIGIN, useFakeTurnstile } from './captcha';
import {
  call,
  type Client,
  createAccountWithProfile,
  local,
  prepareWithSql,
} from '../integration/helpers';

interface Credentials {
  email: string;
  password: string;
}

interface Fixtures {
  /** Hap një shfletues bosh, si një pajisje më vete. */
  openDevice: () => Promise<Page>;
  /** Hap një pajisje dhe hyn me këtë llogari. */
  openAs: (account: Credentials) => Promise<Page>;
}

/**
 * Një kërkesë e refuzuar nga Supabase ose nga Turnstile del vetë te konsola, edhe kur faqja
 * e tregon gabimin siç duhet. Një skedar i aplikacionit që mungon mbetet gabim.
 */
const isServiceFailure = (message: ConsoleMessage) =>
  message.text().startsWith('Failed to load resource') &&
  [local.url, TURNSTILE_ORIGIN].some((origin) => message.location().url.startsWith(origin));

export const test = base.extend<Fixtures>({
  openDevice: async ({ browser }, use) => {
    const contexts: BrowserContext[] = [];
    const problems: string[] = [];

    await use(async () => {
      const context = await browser.newContext();
      contexts.push(context);

      await useFakeTurnstile(context);

      const page = await context.newPage();
      checkCaptchaTokens(page, (problem) => problems.push(problem));
      page.on('pageerror', (error) => problems.push(error.message));
      page.on('console', (message) => {
        if (['error', 'warning'].includes(message.type()) && !isServiceFailure(message)) {
          problems.push(message.text());
        }
      });
      return page;
    });

    await Promise.all(contexts.map((context) => context.close()));
    expect(problems, 'gabime te konsola ose kërkesa pa CAPTCHA').toEqual([]);
  },

  openAs: async ({ openDevice }, use) => {
    await use(async (account) => {
      const page = await openDevice();
      await page.goto('/login');
      await logIn(page, account);
      await expectTitle(page, sq.trees.title);
      return page;
    });
  },
});

export async function logIn(page: Page, { email, password }: Credentials) {
  await field(page, sq.auth.email).fill(email);
  await field(page, sq.auth.password).fill(password);
  await press(page, sq.auth.login.submit);
}

// exact, sepse "Fjalëkalimi" gjendet edhe te "Përsërite fjalëkalimin"
export const field = (page: Page, label: string) => page.getByLabel(label, { exact: true });

export const press = (page: Page, name: string) =>
  page.getByRole('button', { name, exact: true }).click();

export const follow = (page: Page, name: string) =>
  page.getByRole('link', { name, exact: true }).click();

export const expectTitle = (page: Page, title: string) =>
  expect(page.getByRole('heading', { level: 1, name: title, exact: true })).toBeVisible();

/** Mbledh emrat e funksioneve api që thërret faqja, nga ky çast e tutje. */
export function recordApiCalls(page: Page) {
  const calls: string[] = [];
  page.on('request', (request) => {
    const name = /\/rest\/v1\/rpc\/(\w+)/.exec(request.url())?.[1];
    if (name && request.method() !== 'OPTIONS') {
      calls.push(name);
    }
  });
  return calls;
}

/** Një trung me dy pronarë, Agimin dhe Besën, dhe me Cenën si shikuese. */
export async function createFamily() {
  const agim = await createAccountWithProfile('Agim');
  const besa = await createAccountWithProfile('Besa');
  const cena = await createAccountWithProfile('Cena');
  const treeId = await call(agim.client, 'create_tree', { p_name: 'Familja' });

  // Ftesat nuk ekzistojnë ende, prandaj anëtarët e tjerë shtohen me SQL
  prepareWithSql(`
    insert into app.memberships (tree_id, user_id, role) values
      ('${treeId}', '${besa.userId}', 'OWNER'),
      ('${treeId}', '${cena.userId}', 'VIEWER');
  `);

  return { agim, besa, cena, treeId: treeId as string };
}

export const listMembers = (client: Client, treeId: string) =>
  call(client, 'list_members', { p_tree_id: treeId });
