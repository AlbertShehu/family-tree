import { beforeAll, expect, test } from 'vitest';
import { call, createAccountWithProfile, prepareWithSql } from './helpers';
import { personForm } from './person-form';

type Account = Awaited<ReturnType<typeof createAccountWithProfile>>;
type Item = Record<string, unknown>;
type Relative = { person: Item; connection: Item };
type Profile = Record<'parents' | 'children' | 'partners', Relative[]> & { person: Item };
type Graph = { persons: Item[]; links: Item[] };

let agim: Account;
let besa: Account;
let drita: Account;
let treeId: unknown;
let zef: unknown;
let gjon: unknown;
let dile: unknown;
let luan: unknown;

const createPerson = (name: string, gender: string, changes = {}) =>
  call(agim.client, 'create_person', {
    p_tree_id: treeId,
    ...personForm({
      p_first_name: name,
      p_gender: gender,
      p_life_status: 'DECEASED',
      ...changes,
    }),
  });

const link = (parentId: unknown, childId: unknown, unionId: unknown = null) =>
  call(agim.client, 'link_parent', {
    p_tree_id: treeId,
    p_parent_id: parentId,
    p_child_id: childId,
    p_type: 'GENETIC',
    p_certainty: 'CONFIRMED',
    p_union_id: unionId,
  });

// Agimi dhe Besa janë Owner, Drita është Viewer. Zefi është babai i Gjonit.
// Gjoni dhe Dilja janë çift, dhe Luani është djali i tyre.
// Të gjitha testet përdorin të njëjtin trung, prandaj ato që e ndryshojnë vijnë në fund.
beforeAll(async () => {
  agim = await createAccountWithProfile('Agim');
  besa = await createAccountWithProfile('Besa');
  drita = await createAccountWithProfile('Drita');
  treeId = await call(agim.client, 'create_tree', { p_name: 'Familja' });

  prepareWithSql(`
    insert into app.memberships (tree_id, user_id, role) values
      ('${treeId}', '${besa.userId}', 'OWNER'),
      ('${treeId}', '${drita.userId}', 'VIEWER');
  `);

  zef = await createPerson('Zef', 'MALE');
  gjon = await createPerson('Gjon', 'MALE', { p_llagap: 'Kodra' });
  dile = await createPerson('Dilë', 'FEMALE');
  luan = await createPerson('Luan', 'MALE');

  const unionId = await call(agim.client, 'create_union', {
    p_tree_id: treeId,
    p_partner_1_id: gjon,
    p_partner_2_id: dile,
    p_type: 'MARRIAGE',
  });
  await link(zef, gjon);
  await link(gjon, luan, unionId);
  await link(dile, luan, unionId);
});

const names = (items: Item[]) => items.map((item) => item.first_name).sort();

/** Të gjitha leximet e një personi, siç i sheh një llogari. */
async function readAll(account: Account, personId: unknown, query: string) {
  const read = (name: string, args: Item) =>
    call(account.client, name, { p_tree_id: treeId, ...args });

  return {
    profile: (await read('get_person', { p_person_id: personId })) as Profile | null,
    siblings: (await read('siblings', { p_person_id: personId })) as Item[],
    tree: (await read('get_tree', { p_person_id: personId, p_steps: 3 })) as Graph | null,
    line: (await read('get_line', { p_person_id: personId, p_line: 'MALE' })) as Graph | null,
    found: (await read('search_persons', { p_query: query })) as Item[],
    listed: (await read('list_persons', {})) as Item[],
  };
}

test('një familje e re gjendet nga trungu, linja, profili, kërkimi dhe lista', async () => {
  for (const account of [agim, drita]) {
    const { profile, tree, line, found, listed } = await readAll(account, luan, 'kodra');

    expect(names(tree!.persons)).toEqual(['Dilë', 'Gjon', 'Luan', 'Zef']);
    expect(tree!.links).toHaveLength(3);
    expect(names(line!.persons)).toEqual(['Gjon', 'Luan', 'Zef']);
    expect(names(profile!.parents.map((parent) => parent.person))).toEqual(['Dilë', 'Gjon']);
    // Gjoni gjendet me llagapin
    expect(names(found)).toEqual(['Gjon']);
    expect(names(listed)).toEqual(['Dilë', 'Gjon', 'Luan', 'Zef']);
  }
});

test('pas një konflikti, Owner-i sheh çfarë ndryshoi tjetri', async () => {
  const update = (account: Account, changes: Item) =>
    call(account.client, 'update_person', {
      p_tree_id: treeId,
      p_person_id: luan,
      p_version: 1,
      ...personForm({ p_first_name: 'Luan', p_life_status: 'DECEASED', ...changes }),
    });

  // Të dy e hapën formularin me versionin 1
  await update(besa, { p_llagap: 'Guri', p_name_variants: ['Luani'] });
  await expect(update(agim, { p_llagap: 'Përroi' })).rejects.toThrow('version_conflict');

  const changes = (await call(agim.client, 'changes_since', {
    p_tree_id: treeId,
    p_item_id: luan,
    p_version: 1,
  })) as { actor_name: string; item_type: string; at: string; changes: Item[] }[];

  expect(changes.map((change) => [change.actor_name, change.item_type, change.changes])).toEqual([
    ['Besa', 'NAME_VARIANT', [{ field: 'name', old: null, new: 'Luani' }]],
    ['Besa', 'PERSON', [{ field: 'llagap', old: null, new: 'Guri' }]],
  ]);
  // Koha është e vlefshme për shfletuesin
  expect(Date.parse(changes[0]!.at)).not.toBeNaN();
});

test('Viewer-i nuk merr historikun dhe detajet e konfliktit', async () => {
  const read = (account: Account) =>
    Promise.all([
      call(account.client, 'history', { p_tree_id: treeId }),
      call(account.client, 'history', { p_tree_id: treeId, p_item_id: luan }),
      call(account.client, 'changes_since', { p_tree_id: treeId, p_item_id: luan, p_version: 0 }),
    ]);

  for (const rows of await read(besa)) {
    expect(rows).not.toEqual([]);
  }
  expect(await read(drita)).toEqual([[], [], []]);
});

test('kufizimi i fsheh prindërit nga Viewer-i menjëherë, në çdo lexim', async () => {
  const before = await readAll(drita, gjon, 'kodra');
  expect(before.profile!.parents).toHaveLength(1);
  expect(names(before.found)).toEqual(['Gjon']);

  await call(agim.client, 'set_restricted', {
    p_tree_id: treeId,
    p_person_id: gjon,
    p_restricted: true,
  });

  const { profile, tree, line, found } = await readAll(drita, gjon, 'kodra');
  expect(profile!.person).toMatchObject({ first_name: 'Gjon', are_parents_hidden: true });
  expect(profile!.parents).toEqual([]);
  expect(names(profile!.children.map((child) => child.person))).toEqual(['Luan']);
  expect(names(tree!.persons)).toEqual(['Dilë', 'Gjon', 'Luan']);
  expect(names(line!.persons)).toEqual(['Gjon']);
  // As llagapi nuk e gjen më
  expect(found).toEqual([]);

  // As nga ana e babait
  const father = await readAll(drita, zef, 'zef');
  expect(father.profile!.children).toEqual([]);
  expect(names(father.tree!.persons)).toEqual(['Zef']);

  // Për Owner-in nuk ndryshon asgjë
  expect((await readAll(besa, gjon, 'kodra')).profile!.parents).toHaveLength(1);
});

test('një Viewer i hequr nuk lexon më asgjë, edhe me sesionin e hapur', async () => {
  expect((await readAll(drita, luan, 'luan')).profile).not.toBeNull();

  await call(agim.client, 'revoke_viewer', { p_tree_id: treeId, p_user_id: drita.userId });

  // I njëjti klient, me të njëjtën JWT
  expect(await readAll(drita, luan, 'luan')).toEqual({
    profile: null,
    siblings: [],
    tree: null,
    line: null,
    found: [],
    listed: [],
  });
  expect(await call(drita.client, 'my_trees')).toEqual([]);
});
