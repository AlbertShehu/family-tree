import { expect, type Page } from '@playwright/test';
import sq from '@family-tree/shared/locales/sq.json';
import { call, type Client } from '../integration/helpers';
import { personForm } from '../integration/person-form';
import { createFamily, expectTitle, field, follow, press, recordApiCalls, test } from './helpers';

const { persons } = sq;
const { fields } = persons;

const select = (page: Page, label: string, option: string) =>
  page.getByLabel(label, { exact: true }).selectOption({ label: option });

/** Fushat e një date kanë të njëjtat emra te lindja dhe te vdekja. */
const dateField = (page: Page, date: string, label: string) =>
  page.getByRole('group', { name: date, exact: true }).getByLabel(label, { exact: true });

const addGjon = async (client: Client, treeId: string, changes: Record<string, unknown> = {}) =>
  (await call(client, 'create_person', {
    p_tree_id: treeId,
    ...personForm(changes),
  })) as string;

test('pronari shton një person dhe e ndryshon', async ({ openAs }) => {
  const { agim, treeId } = await createFamily();
  const page = await openAs(agim);
  await page.goto(`/trees/${treeId}/persons`);
  await follow(page, persons.new.title);

  // Pa emër: gabimi del te fusha, dhe ajo merr fokusin
  await press(page, persons.new.submit);
  await expect(page.getByText(sq.validation.person.nameRequired)).toBeVisible();
  await expect(field(page, fields.firstName)).toBeFocused();

  await field(page, fields.firstName).fill('Gjon');
  await field(page, fields.nameVariants).fill('Gjoni, Gjoka');
  await dateField(page, fields.birth, persons.form.year).fill('1898');
  await dateField(page, fields.birth, persons.form.approximate).check();
  await dateField(page, fields.death, persons.form.year).fill('1971');
  await dateField(page, fields.death, persons.form.month).selectOption({ label: 'shkurt' });
  await dateField(page, fields.death, persons.form.day).fill('30');
  // Data e vdekjes e zgjedh vetë statusin
  await expect(field(page, fields.lifeStatus)).toHaveValue('DECEASED');

  await press(page, persons.new.submit);
  await expect(page.getByText(sq.validation.person.date.invalid)).toBeVisible();
  await dateField(page, fields.death, persons.form.day).fill('28');
  await press(page, persons.new.submit);

  await expectTitle(page, 'Gjon');
  await expect(page.locator('dd')).toHaveText([
    'Gjoka, Gjoni',
    persons.genders.UNKNOWN,
    persons.lifeStatuses.DECEASED,
    'rreth vitit 1898',
    '28 shkurt 1971',
  ]);

  await follow(page, persons.edit.open);
  await field(page, fields.lastName).fill('Kola');
  await field(page, fields.nameVariants).fill('');
  await select(page, fields.gender, persons.genders.MALE);
  await field(page, fields.notes).fill('Rreshti 1\nRreshti 2');
  await press(page, persons.edit.submit);
  await expectTitle(page, 'Gjon Kola');
  await expect(page.getByText(/Rreshti 1\s+Rreshti 2/)).toBeVisible();
  await expect(page.getByText('Gjoka')).toHaveCount(0);

  // Formulari i ruajtur nuk hapet përsëri me "Prapa"
  await page.goBack();
  await expectTitle(page, 'Gjon Kola');
  await page.goBack();
  await expectTitle(page, persons.title);
});

test('dy pronarë ndryshojnë të njëjtin person: i dyti sheh çfarë ndryshoi, dhe teksti i tij mbetet', async ({
  openAs,
}) => {
  const { agim, besa, treeId } = await createFamily();
  const gjon = await addGjon(agim.client, treeId);
  const page = await openAs(agim);
  await page.goto(`/trees/${treeId}/persons/${gjon}/edit`);
  await field(page, fields.birthPlace).fill('Fshati im');

  await call(besa.client, 'update_person', {
    p_tree_id: treeId,
    p_person_id: gjon,
    p_version: 1,
    ...personForm({ p_llagap: 'Guri', p_name_variants: ['Gjoka'] }),
  });

  await press(page, persons.edit.submit);
  await expect(page.getByText(sq.errors.version_conflict)).toBeVisible();
  await expect(page.getByText('Llagapi: bosh → Guri')).toBeVisible();
  await expect(page.getByText('Varianti i emrit: bosh → Gjoka')).toBeVisible();
  await expect(page.getByText(/^Besa · /).first()).toBeVisible();
  await expect(field(page, fields.birthPlace)).toHaveValue('Fshati im');

  // Edhe një provë nuk e kalon dot versionin e ri
  await press(page, persons.edit.submit);
  await expect(page.getByText(sq.errors.version_conflict)).toBeVisible();

  await press(page, persons.edit.reload);
  await expect(field(page, fields.llagap)).toHaveValue('Guri');
  await expect(field(page, fields.birthPlace)).toHaveValue('');
  await field(page, fields.birthPlace).fill('Fshati im');
  await press(page, persons.edit.submit);

  await expectTitle(page, 'Gjon Kola');
  await expect(page.getByText('Guri', { exact: true })).toBeVisible();
  await expect(page.getByText('Fshati im')).toBeVisible();
});

test('kufizimi vlen menjëherë për shikuesin, dhe hiqet përsëri', async ({ openAs }) => {
  const { agim, cena, treeId } = await createFamily();
  const gjon = await addGjon(agim.client, treeId, { p_life_status: 'ALIVE', p_birth_year: 1960 });
  const path = `/trees/${treeId}/persons/${gjon}`;
  const viewer = await openAs(cena);
  await viewer.goto(path);
  await expect(viewer.getByText('1960')).toBeVisible();

  const owner = await openAs(agim);
  await owner.goto(path);
  await follow(owner, persons.restrict.open);
  await press(owner, persons.restrict.submit);
  await expect(owner.getByText(persons.privacy.restrictedByOwner)).toBeVisible();

  await viewer.reload();
  await expectTitle(viewer, 'Gjon Kola');
  await expect(viewer.getByText(persons.privacy.masked)).toBeVisible();
  await expect(viewer.getByText('1960')).toHaveCount(0);

  await follow(owner, persons.unrestrict.open);
  await press(owner, persons.unrestrict.submit);
  await expect(owner.getByText(persons.privacy.viewerAccess.PARTIAL)).toBeVisible();
  await viewer.reload();
  await expect(viewer.getByText('1960')).toBeVisible();
});

test('hapja e faqeve të ndryshimit dhe "Anulo" nuk shkruajnë asgjë', async ({ openAs }) => {
  const { agim, treeId } = await createFamily();
  const gjon = await addGjon(agim.client, treeId);
  const page = await openAs(agim);
  const calls = recordApiCalls(page);
  const path = `/trees/${treeId}/persons/${gjon}`;

  await page.goto(`${path}/edit`);
  await expectTitle(page, persons.edit.title);
  await page.goto(`${path}/restrict`);
  await page.waitForLoadState('networkidle');
  await follow(page, sq.app.cancel);
  await expectTitle(page, 'Gjon Kola');

  expect([...new Set(calls)].sort()).toEqual(['get_person', 'my_profile', 'my_trees', 'siblings']);
});

test('kush humb rolin me formularin e hapur nuk ruan më asgjë', async ({ openAs }) => {
  const { agim, besa, treeId } = await createFamily();
  const gjon = await addGjon(agim.client, treeId);
  const page = await openAs(agim);
  await page.goto(`/trees/${treeId}/persons/${gjon}/edit`);
  await field(page, fields.firstName).fill('Ndryshuar');

  await call(agim.client, 'downgrade_self', { p_tree_id: treeId });
  await press(page, persons.edit.submit);

  await expect(page.getByText(sq.errors.not_owner)).toBeVisible();
  const profile = (await call(besa.client, 'get_person', {
    p_tree_id: treeId,
    p_person_id: gjon,
  })) as { person: { first_name: string } };
  expect(profile.person.first_name).toBe('Gjon');
});
