import { expect } from '@playwright/test';
import sq from '@family-tree/shared/locales/sq.json';
import { createAccountWithProfile } from '../integration/helpers';
import { expectTitle, field, follow, press, test } from './helpers';

test('trungu: krijimi, ndryshimi i emrit dhe data në shqip', async ({ openAs }) => {
  const page = await openAs(await createAccountWithProfile('Agim'));

  await follow(page, sq.trees.create);
  await field(page, sq.trees.name).fill('Familja');
  await press(page, sq.trees.new.submit);
  await expectTitle(page, 'Familja');

  await follow(page, sq.trees.rename.open);
  await expect(field(page, sq.trees.name)).toHaveValue('Familja');
  await field(page, sq.trees.name).fill('Familja e Re');
  await press(page, sq.trees.rename.submit);
  await expectTitle(page, 'Familja e Re');

  await page.reload();
  await expectTitle(page, 'Familja e Re');

  // Shfletuesi nuk i njeh muajt në shqip, por Node po, prandaj Node jep datën e pritur
  const today = new Intl.DateTimeFormat('sq', { dateStyle: 'long' }).format(new Date());
  await follow(page, sq.members.title);
  await expect(page.getByText(`Pronar · që nga ${today}`)).toBeVisible();
});

test('kur bie interneti, del gabimi dhe teksti mbetet te fusha', async ({ openAs }) => {
  const page = await openAs(await createAccountWithProfile('Agim'));
  await follow(page, sq.trees.create);
  await field(page, sq.trees.name).fill('Familja');

  await page.context().setOffline(true);
  await press(page, sq.trees.new.submit);
  await expect(page.getByRole('alert')).toContainText(sq.errors.offline);
  await expect(field(page, sq.trees.name)).toHaveValue('Familja');

  await page.context().setOffline(false);
  await press(page, sq.trees.new.submit);
  await expectTitle(page, 'Familja');
});
