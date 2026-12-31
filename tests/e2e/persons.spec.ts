import { expect, type Page } from '@playwright/test';
import sq from '@family-tree/shared/locales/sq.json';
import { call, prepareWithSql } from '../integration/helpers';
import { personForm } from '../integration/person-form';
import { createFamily, expectTitle, field, follow, recordApiCalls, test } from './helpers';

const { persons } = sq;

/**
 * Gjoni, i vdekur, është babai i Lulit, që është gjallë dhe i rritur. Luli ka një djalë të
 * mitur, Dionin.
 */
async function createPersons() {
  const family = await createFamily();
  const { client } = family.agim;

  const create = async (name: string, changes: object) =>
    (await call(client, 'create_person', {
      p_tree_id: family.treeId,
      ...personForm({ p_first_name: name, ...changes }),
    })) as string;
  const link = (parentId: string, childId: string) =>
    call(client, 'link_parent', {
      p_tree_id: family.treeId,
      p_parent_id: parentId,
      p_child_id: childId,
      p_type: 'GENETIC',
      p_certainty: 'CONFIRMED',
      p_union_id: null,
    });

  const gjon = await create('Gjon', {
    p_life_status: 'DECEASED',
    p_birth_year: 1920,
    p_death_year: 1990,
    p_llagap: 'Guri',
  });
  const luli = await create('Luli', {
    p_life_status: 'ALIVE',
    p_birth_year: 1960,
    p_birth_month: 5,
    p_birth_day: 14,
    p_llagap: 'Përroi',
    p_notes: 'Vetëm mes nesh',
  });
  const dion = await create('Dion', {
    p_life_status: 'ALIVE',
    p_birth_year: new Date().getFullYear() - 9,
  });
  await link(gjon, luli);
  await link(luli, dion);

  return { ...family, gjon, luli, dion };
}

const row = (page: Page, name: string) => page.getByRole('link', { name: new RegExp(`^${name}`) });

test('pronari gjen një person nga lista dhe nga kërkimi, dhe kalon te të afërmit', async ({
  openAs,
}) => {
  const { agim, treeId, luli } = await createPersons();
  const page = await openAs(agim);
  await page.goto(`/trees/${treeId}`);
  await follow(page, persons.title);
  await expectTitle(page, persons.title);
  await expect(page.getByRole('listitem')).toHaveCount(3);

  // Me gabim dhe pa ë, vetëm te llagapi
  await field(page, persons.search.label).fill('perroi');
  await expect(page.getByRole('listitem')).toHaveCount(1);
  await row(page, 'Luli').click();
  await expectTitle(page, 'Luli Kola');
  await expect(page.getByText('14 maj 1960')).toBeVisible();
  await expect(page.getByText('Vetëm mes nesh')).toBeVisible();
  await expect(page.getByText(persons.privacy.viewerAccess.PARTIAL)).toBeVisible();

  await row(page, 'Dion').click();
  await expectTitle(page, 'Dion Kola');
  await expect(page.getByText('Luli Kola')).toBeVisible();
  await page.goBack();
  await expectTitle(page, 'Luli Kola');

  // As emri, as kërkimi nuk hyjnë në adresë
  expect(new URL(page.url()).pathname).toBe(`/trees/${treeId}/persons/${luli}`);
  expect(new URL(page.url()).search).toBe('');
});

test('kërkimi pret derisa të ndalet shkrimi, dhe një fushë bosh kthen listën', async ({
  openAs,
}) => {
  const { agim, treeId } = await createPersons();
  const page = await openAs(agim);
  await page.goto(`/trees/${treeId}/persons`);
  await expectTitle(page, persons.title);
  const calls = recordApiCalls(page);
  const search = field(page, persons.search.label);

  await search.pressSequentially('gjon', { delay: 30 });
  await expect(page.getByRole('listitem')).toHaveCount(1);
  expect(calls).toEqual(['search_persons']);

  await search.fill('askushi');
  await expect(page.getByText(persons.search.none)).toBeVisible();

  await search.fill('');
  await expect(page.getByRole('listitem')).toHaveCount(3);
});

test('shikuesi sheh vetëm fushat e lejuara, edhe në kërkim', async ({ openAs }) => {
  const { agim, cena, treeId, gjon, luli, dion } = await createPersons();
  const page = await openAs(cena);

  await page.goto(`/trees/${treeId}/persons`);
  await expect(page.getByRole('listitem')).toHaveCount(3);
  await field(page, persons.search.label).fill('perroi');
  await expect(page.getByText(persons.search.none)).toBeVisible();

  // I rritur i gjallë: vetëm viti
  await page.goto(`/trees/${treeId}/persons/${luli}`);
  await expectTitle(page, 'Luli Kola');
  await expect(page.locator('dd')).toHaveText([persons.genders.MALE, '1960']);
  await expect(page.getByText(persons.privacy.masked)).toBeVisible();

  // I mitur: vetëm emri dhe lidhjet
  await page.goto(`/trees/${treeId}/persons/${dion}`);
  await expectTitle(page, 'Dion Kola');
  await expect(page.locator('dd')).toHaveCount(0);
  await expect(row(page, 'Luli')).toBeVisible();

  // I vdekur: të gjitha
  await page.goto(`/trees/${treeId}/persons/${gjon}`);
  await expect(page.getByText('Guri')).toBeVisible();
  await expect(page.getByText(persons.privacy.masked)).toHaveCount(0);

  // Kufizimi i fsheh edhe prindërit
  await call(agim.client, 'set_restricted', {
    p_tree_id: treeId,
    p_person_id: luli,
    p_restricted: true,
  });
  await page.goto(`/trees/${treeId}/persons/${luli}`);
  await expect(page.getByText(persons.relatives.parentsHidden)).toBeVisible();
  await expect(page.locator('dd')).toHaveCount(0);
  await expect(row(page, 'Dion')).toBeVisible();
  await expect(row(page, 'Gjon')).toHaveCount(0);
});

test('lista e gjatë hapet pjesë pjesë, pa humbur askënd', async ({ openAs }) => {
  const { agim, treeId } = await createFamily();
  prepareWithSql(`
    insert into app.persons (tree_id, first_name, created_by, updated_by)
    select '${treeId}', 'Personi ' || nr, '${agim.userId}', '${agim.userId}'
    from generate_series(1, 60) as nr;
  `);
  const page = await openAs(agim);
  await page.goto(`/trees/${treeId}/persons`);
  await expect(page.getByRole('listitem')).toHaveCount(50);

  await page.getByRole('button', { name: persons.showMore }).click();
  await expect(page.getByRole('listitem')).toHaveCount(60);
  await expect(page.getByRole('button', { name: persons.showMore })).toHaveCount(0);

  const names = await page.getByRole('listitem').allInnerTexts();
  expect(new Set(names).size).toBe(60);
});

test('një person që nuk ekziston ka faqen e vet, dhe të kthen te lista', async ({ openAs }) => {
  const { agim, treeId } = await createFamily();
  const page = await openAs(agim);

  await page.goto(`/trees/${treeId}/persons/abc`);
  await expectTitle(page, persons.notFound.title);
  await follow(page, persons.title);
  await expect(page.getByText(persons.empty)).toBeVisible();
});
