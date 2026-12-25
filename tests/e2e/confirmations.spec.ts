import { expect } from '@playwright/test';
import sq from '@family-tree/shared/locales/sq.json';
import { createFamily, expectTitle, listMembers, recordApiCalls, test } from './helpers';

const { remove, becomeViewer, leave } = sq.members;

type Family = Awaited<ReturnType<typeof createFamily>>;

for (const { texts, path } of [
  { texts: remove, path: ({ cena }: Family) => `members/${cena.userId}/remove` },
  { texts: becomeViewer, path: () => 'become-viewer' },
  { texts: leave, path: () => 'leave' },
]) {
  test(`"${texts.title}": hapja, rifreskimi dhe "Anulo" nuk ndryshojnë asgjë`, async ({
    openAs,
  }) => {
    const family = await createFamily();
    const members = await listMembers(family.agim.client, family.treeId);
    const page = await openAs(family.agim);
    const calls = recordApiCalls(page);

    await page.goto(`/trees/${family.treeId}/${path(family)}`);
    const button = page.getByRole('button', { name: texts.submit });
    await expect(button).toBeVisible();
    // Pret edhe një thirrje që do të nisej vetë pasi faqja është vizatuar
    await page.waitForLoadState('networkidle');

    await page.reload();
    await expect(button).toBeVisible();
    await page.waitForLoadState('networkidle');

    await page.getByRole('link', { name: sq.app.cancel }).click();
    await expectTitle(page, sq.members.title);

    expect([...new Set(calls)].sort()).toEqual(['list_members', 'my_profile', 'my_trees']);
    expect(await listMembers(family.agim.client, family.treeId)).toEqual(members);
  });
}
