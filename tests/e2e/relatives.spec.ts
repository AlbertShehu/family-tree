import { expect, type Page } from '@playwright/test';
import sq from '@family-tree/shared/locales/sq.json';
import { call, type Client } from '../integration/helpers';
import { personForm } from '../integration/person-form';
import { createFamily, expectTitle, field, follow, press, recordApiCalls, test } from './helpers';

const { persons } = sq;
const { addRelative, link, union } = persons;

const addPerson = async (client: Client, treeId: string, name: string, birthYear: number) =>
  (await call(client, 'create_person', {
    p_tree_id: treeId,
    ...personForm({ p_first_name: name, p_last_name: null, p_birth_year: birthYear }),
  })) as string;

const linkPersons = (
  client: Client,
  treeId: string,
  parent: string,
  child: string,
  unionId?: string,
) =>
  call(client, 'link_parent', {
    p_tree_id: treeId,
    p_parent_id: parent,
    p_child_id: child,
    p_type: 'GENETIC',
    p_certainty: 'CONFIRMED',
    p_union_id: unionId ?? null,
  }) as Promise<string>;

const select = (page: Page, label: string, option: string) =>
  page.getByLabel(label, { exact: true }).selectOption({ label: option });

/** Seksioni i një lloji të afërmish te profili. */
const section = (page: Page, title: string) =>
  page.locator('section').filter({ has: page.getByRole('heading', { name: title, exact: true }) });

async function choose(page: Page, name: string) {
  await field(page, persons.search.label).fill(name);
  await page.getByRole('button', { name: new RegExp(`^${name}`) }).click();
  await expect(page.getByText(addRelative.chosen)).toBeVisible();
}

test('partneri dhe fëmijët shtohen nga profili, dhe çifti propozohet vetë', async ({ openAs }) => {
  const { agim, treeId } = await createFamily();
  const gjon = await addPerson(agim.client, treeId, 'Gjon', 1950);
  await addPerson(agim.client, treeId, 'Dilë', 1952);
  const page = await openAs(agim);
  await page.goto(`/trees/${treeId}/persons/${gjon}`);

  // Një partner që është tashmë te trungu. Vetë Gjoni nuk del te kërkimi.
  await follow(page, addRelative.partner);
  await field(page, persons.search.label).fill('Gjon');
  await expect(page.getByText(persons.search.none)).toBeVisible();
  await choose(page, 'Dilë');
  await select(page, union.type, persons.unionTypes.MARRIAGE);
  await press(page, addRelative.submit);
  await expectTitle(page, 'Gjon');
  await expect(section(page, persons.relatives.partners)).toContainText('Martesë');

  // Një fëmijë i ri. Lloji nuk është i zgjedhur vetë.
  await follow(page, addRelative.child);
  await press(page, addRelative.new);
  await field(page, persons.fields.firstName).fill('Ana');
  await press(page, persons.new.submit);
  await expect(page.getByText('Ana u shtua te trungu.')).toBeVisible();
  await press(page, addRelative.submit);
  await expect(page.getByText(sq.validation.relation.linkType)).toBeVisible();
  await select(page, link.type, persons.linkTypes.GENETIC);
  await select(page, link.union, 'Me Dilë');
  await press(page, addRelative.submit);
  await expectTitle(page, 'Gjon');
  await section(page, persons.relatives.children).getByRole('link', { name: /^Ana/ }).click();

  // Prindi i dytë: çifti me Gjonin është i zgjedhur, sepse Ana e ka tashmë Gjonin
  await expectTitle(page, 'Ana');
  await follow(page, addRelative.parent);
  await choose(page, 'Dilë');
  await expect(field(page, link.union).locator('option:checked')).toHaveText('Me Gjon');
  await select(page, link.type, persons.linkTypes.GENETIC);
  await press(page, addRelative.submit);
  await expectTitle(page, 'Ana');
  await expect(section(page, persons.relatives.parents).getByRole('listitem')).toHaveCount(2);
});

test('kur lidhja refuzohet, personi i ri mbetet dhe nuk krijohet dy herë', async ({ openAs }) => {
  const { agim, besa, treeId } = await createFamily();
  const gjon = await addPerson(agim.client, treeId, 'Gjon', 1950);
  const page = await openAs(agim);
  const calls = recordApiCalls(page);
  await page.goto(`/trees/${treeId}/persons/${gjon}/add/child`);

  await press(page, addRelative.new);
  await field(page, persons.fields.firstName).fill('Ana');
  await press(page, persons.new.submit);
  await select(page, link.type, persons.linkTypes.ADOPTIVE);

  await page.context().setOffline(true);
  await press(page, addRelative.submit);
  await expect(page.getByRole('alert')).toContainText(sq.errors.offline);
  await page.context().setOffline(false);
  await press(page, addRelative.submit);
  await expectTitle(page, 'Gjon');

  expect(calls.filter((name) => name === 'create_person')).toHaveLength(1);
  expect(await call(besa.client, 'list_persons', { p_tree_id: treeId })).toHaveLength(2);
});

test('një cikël dhe një lidhje e dytë refuzohen me shpjegim', async ({ openAs }) => {
  const { agim, treeId } = await createFamily();
  const gjon = await addPerson(agim.client, treeId, 'Gjon', 1950);
  const ana = await addPerson(agim.client, treeId, 'Ana', 1980);
  await linkPersons(agim.client, treeId, gjon, ana);
  const page = await openAs(agim);

  for (const { relation, message } of [
    { relation: 'parent', message: sq.errors.link_cycle },
    { relation: 'child', message: sq.errors.link_exists },
  ]) {
    await page.goto(`/trees/${treeId}/persons/${gjon}/add/${relation}`);
    await choose(page, 'Ana');
    await select(page, link.type, persons.linkTypes.GENETIC);
    await press(page, addRelative.submit);
    await expect(page.getByRole('alert')).toContainText(message);
  }
});

test('lidhja ndryshohet, konflikti shpjegohet, dhe fshirja i lë personat', async ({ openAs }) => {
  const { agim, besa, treeId } = await createFamily();
  const gjon = await addPerson(agim.client, treeId, 'Gjon', 1950);
  const ana = await addPerson(agim.client, treeId, 'Ana', 1980);
  const linkId = await linkPersons(agim.client, treeId, gjon, ana);
  const page = await openAs(agim);
  await page.goto(`/trees/${treeId}/persons/${ana}`);
  await follow(page, 'Ndrysho lidhjen me Gjon');
  await expectTitle(page, link.title);

  await call(besa.client, 'update_link', {
    p_tree_id: treeId,
    p_link_id: linkId,
    p_version: 1,
    p_type: 'GENETIC',
    p_certainty: 'CONTESTED',
    p_union_id: null,
  });
  await select(page, link.type, persons.linkTypes.ADOPTIVE);
  await press(page, link.submit);
  await expect(page.getByText('Siguria: e konfirmuar → e kontestuar')).toBeVisible();

  await press(page, sq.conflict.reload);
  await expect(field(page, link.certainty)).toHaveValue('CONTESTED');
  await expect(field(page, link.type)).toHaveValue('GENETIC');
  await select(page, link.type, persons.linkTypes.ADOPTIVE);
  await press(page, link.submit);
  await expect(page.getByText('Birësim, e kontestuar')).toBeVisible();

  await follow(page, 'Ndrysho lidhjen me Gjon');
  await follow(page, link.delete.open);
  await press(page, link.delete.submit);
  await expectTitle(page, 'Ana');
  await expect(section(page, persons.relatives.parents)).toContainText(persons.relatives.none);
  expect(await call(besa.client, 'list_persons', { p_tree_id: treeId })).toHaveLength(2);
});

test('fshirja e çiftit tregon numrin e saktë, edhe kur ai ndryshon ndërkohë', async ({
  openAs,
}) => {
  const { agim, besa, treeId } = await createFamily();
  const gjon = await addPerson(agim.client, treeId, 'Gjon', 1950);
  const dile = await addPerson(agim.client, treeId, 'Dilë', 1952);
  const ana = await addPerson(agim.client, treeId, 'Ana', 1980);
  const unionId = (await call(agim.client, 'create_union', {
    p_tree_id: treeId,
    p_partner_1_id: gjon,
    p_partner_2_id: dile,
    p_type: 'MARRIAGE',
  })) as string;
  await linkPersons(agim.client, treeId, gjon, ana, unionId);

  const page = await openAs(agim);
  await page.goto(`/trees/${treeId}/persons/${gjon}`);
  await follow(page, 'Ndrysho lidhjen me Dilë');
  await follow(page, union.delete.open);
  await expect(page.getByText('sipas këtij çifti: 1.')).toBeVisible();

  await linkPersons(besa.client, treeId, dile, ana, unionId);
  await press(page, union.delete.submit);
  await expect(page.getByText(sq.errors.version_conflict)).toBeVisible();
  await expect(page.getByText('sipas këtij çifti: 2.')).toBeVisible();

  await press(page, union.delete.submit);
  await expectTitle(page, 'Gjon');
  await expect(section(page, persons.relatives.partners)).toContainText(persons.relatives.none);
  await expect(section(page, persons.relatives.children)).toContainText('Ana');
});

test('shikuesi nuk sheh asnjë link për të shtuar ose ndryshuar', async ({ openAs }) => {
  const { agim, cena, treeId } = await createFamily();
  const gjon = await addPerson(agim.client, treeId, 'Gjon', 1950);
  const ana = await addPerson(agim.client, treeId, 'Ana', 1980);
  await linkPersons(agim.client, treeId, gjon, ana);
  const page = await openAs(cena);

  await page.goto(`/trees/${treeId}/persons/${gjon}`);
  await expect(page.getByRole('link', { name: /^Ana/ })).toBeVisible();
  await expect(page.getByRole('link', { name: /^(Shto|Ndrysho)/ })).toHaveCount(0);

  await page.goto(`/trees/${treeId}/persons/${gjon}/add/child`);
  await expect(page.getByText(sq.errors.not_owner)).toBeVisible();
  await expect(page.getByRole('main').getByRole('button')).toHaveCount(0);
});
