import { expect } from '@playwright/test';
import sq from '@family-tree/shared/locales/sq.json';
import { call } from '../integration/helpers';
import { createFamily, expectTitle, follow, listMembers, press, test } from './helpers';

const { members } = sq;

test('i hequri e humb qasjen menjëherë, pa dalë nga llogaria', async ({ openAs }) => {
  const { agim, cena, treeId } = await createFamily();
  const viewer = await openAs(cena);
  await viewer.goto(`/trees/${treeId}`);
  await expectTitle(viewer, 'Familja');

  const owner = await openAs(agim);
  await owner.goto(`/trees/${treeId}/members`);
  await follow(owner, 'Hiqe Cena');
  await press(owner, members.remove.submit);
  await expectTitle(owner, members.title);
  await expect(owner.getByText('Besa')).toBeVisible();
  await expect(owner.getByText('Cena')).toHaveCount(0);

  await follow(viewer, members.title);
  await expectTitle(viewer, sq.trees.unavailable);
  await expect(viewer.getByRole('button', { name: sq.auth.logOut })).toBeVisible();
});

test('kush kalon në shikues e humb të drejtën e ndryshimit, dhe pastaj largohet', async ({
  openAs,
}) => {
  const { agim, besa, treeId } = await createFamily();
  const page = await openAs(agim);

  await page.goto(`/trees/${treeId}/become-viewer`);
  await press(page, members.becomeViewer.submit);
  await expectTitle(page, 'Familja');
  await expect(page.getByText(sq.trees.yourRole.VIEWER)).toBeVisible();
  await expect(page.getByRole('link', { name: sq.trees.rename.open })).toHaveCount(0);

  await follow(page, members.title);
  await follow(page, members.leave.title);
  await press(page, members.leave.submit);
  await expectTitle(page, sq.trees.title);
  await expect(page.getByText(sq.trees.empty)).toBeVisible();

  expect(await listMembers(besa.client, treeId)).toEqual([
    expect.objectContaining({ display_name: 'Besa', role: 'OWNER' }),
    expect.objectContaining({ display_name: 'Cena', role: 'VIEWER' }),
  ]);
});

for (const { texts, path } of [
  { texts: members.becomeViewer, path: 'become-viewer' },
  { texts: members.leave, path: 'leave' },
]) {
  test(`"${texts.title}" refuzohet kur mbetesh pronari i fundit me faqen e hapur`, async ({
    openAs,
  }) => {
    const { agim, besa, treeId } = await createFamily();
    const page = await openAs(besa);
    await page.goto(`/trees/${treeId}/${path}`);
    await expect(page.getByRole('button', { name: texts.submit })).toBeVisible();

    await call(agim.client, 'leave_tree', { p_tree_id: treeId });
    await press(page, texts.submit);

    await expect(page.getByRole('alert')).toContainText(sq.errors.last_owner);
    expect(await listMembers(besa.client, treeId)).toContainEqual(
      expect.objectContaining({ display_name: 'Besa', role: 'OWNER' }),
    );
  });
}
