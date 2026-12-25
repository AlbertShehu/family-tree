import { type BrowserContext, expect, type Page, test as base } from '@playwright/test';
import sq from '@family-tree/shared/locales/sq.json';
import {
  call,
  type Client,
  createAccountWithProfile,
  prepareWithSql,
} from '../integration/helpers';

type Account = Awaited<ReturnType<typeof createAccountWithProfile>>;

interface Fixtures {
  /** Hyn me një llogari në një shfletues të veçantë, si një pajisje më vete. */
  openAs: (account: Pick<Account, 'email' | 'password'>) => Promise<Page>;
}

export const test = base.extend<Fixtures>({
  openAs: async ({ browser }, use) => {
    const contexts: BrowserContext[] = [];
    const problems: string[] = [];

    await use(async ({ email, password }) => {
      const context = await browser.newContext();
      contexts.push(context);

      const page = await context.newPage();
      page.on('pageerror', (error) => problems.push(error.message));
      page.on('console', (message) => {
        if (['error', 'warning'].includes(message.type())) {
          problems.push(message.text());
        }
      });

      await page.goto('/login');
      await page.getByLabel(sq.auth.email).fill(email);
      await page.getByLabel(sq.auth.password).fill(password);
      await page.getByRole('button', { name: sq.auth.login.submit }).click();
      await expectTitle(page, sq.trees.title);
      return page;
    });

    await Promise.all(contexts.map((context) => context.close()));
    expect(problems, 'gabime te konsola e shfletuesit').toEqual([]);
  },
});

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
