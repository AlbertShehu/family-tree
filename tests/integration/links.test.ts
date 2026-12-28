import { beforeAll, expect, test } from 'vitest';
import { call, createAccountWithProfile, prepareWithSql } from './helpers';
import { personForm } from './person-form';

type Account = Awaited<ReturnType<typeof createAccountWithProfile>>;

// Një gabim njëkohësie nuk shfaqet në çdo provë, prandaj çdo rast përsëritet
const ROUNDS = 10;

let agim: Account;
let besa: Account;
let treeId: unknown;

// Agimi dhe Besa janë të dy Owner të të njëjtit trung
beforeAll(async () => {
  agim = await createAccountWithProfile('Agim');
  besa = await createAccountWithProfile('Besa');
  treeId = await call(agim.client, 'create_tree', { p_name: 'Familja' });

  prepareWithSql(`
    insert into app.memberships (tree_id, user_id, role)
    values ('${treeId}', '${besa.userId}', 'OWNER');
  `);
});

const createPersons = (count: number) =>
  Promise.all(
    Array.from({ length: count }, () =>
      call(agim.client, 'create_person', { p_tree_id: treeId, ...personForm() }),
    ),
  );

const link = (account: Account, parentId: unknown, childId: unknown, unionId: unknown = null) =>
  call(account.client, 'link_parent', {
    p_tree_id: treeId,
    p_parent_id: parentId,
    p_child_id: childId,
    p_type: 'GENETIC',
    p_certainty: 'CONFIRMED',
    p_union_id: unionId,
  });

/** Mesazhet e gabimeve. Thirrjet që ia dolën nuk hyjnë në listë. */
const errors = (results: PromiseSettledResult<unknown>[]) =>
  results.flatMap((result) =>
    result.status === 'rejected' ? [(result.reason as Error).message] : [],
  );

test('një lidhje krijohet, ndryshohet dhe fshihet', async () => {
  const [gjon, luan] = await createPersons(2);
  const linkId = await link(agim, gjon, luan);

  const version = await call(besa.client, 'update_link', {
    p_tree_id: treeId,
    p_link_id: linkId,
    p_version: 1,
    p_type: 'ADOPTIVE',
    p_certainty: 'POSSIBLE',
    p_union_id: null,
  });
  expect(version).toBe(2);

  await call(agim.client, 'delete_link', { p_tree_id: treeId, p_link_id: linkId, p_version: 2 });

  // Pas fshirjes lejohet edhe drejtimi i kundërt
  await link(agim, luan, gjon);
});

test('dy lidhje njëkohësisht që bashkë krijojnë një cikël: njëra refuzohet', async () => {
  for (let round = 1; round <= ROUNDS; round++) {
    const [gjon, luan] = await createPersons(2);
    const results = await Promise.allSettled([link(agim, gjon, luan), link(besa, luan, gjon)]);

    expect(errors(results), `raundi ${round}`).toEqual(['link_parent: link_cycle']);
  }
});

test('tri lidhje njëkohësisht nuk mbyllin një cikël mes tre personave', async () => {
  for (let round = 1; round <= ROUNDS; round++) {
    const [gjon, luan, vera] = await createPersons(3);
    const results = await Promise.allSettled([
      link(agim, gjon, luan),
      link(besa, luan, vera),
      link(agim, vera, gjon),
    ]);

    expect(errors(results), `raundi ${round}`).toEqual(['link_parent: link_cycle']);
  }
});

test('fshirja e bashkimit dhe një lidhje e re në të: vetëm njëra ia del', async () => {
  for (let round = 1; round <= ROUNDS; round++) {
    const [gjon, dile, luan] = await createPersons(3);
    const unionId = await call(agim.client, 'create_union', {
      p_tree_id: treeId,
      p_partner_1_id: gjon,
      p_partner_2_id: dile,
      p_type: 'MARRIAGE',
    });

    const results = await Promise.allSettled([
      link(agim, gjon, luan, unionId),
      call(besa.client, 'delete_union', {
        p_tree_id: treeId,
        p_union_id: unionId,
        p_version: 1,
        p_link_count: 0,
      }),
    ]);

    // Fiton lidhja: numri që pa Besa nuk vlen më. Fiton fshirja: bashkimi është në kosh.
    expect(errors(results), `raundi ${round}`).toHaveLength(1);
    expect(['delete_union: version_conflict', 'link_parent: union_in_trash']).toContain(
      errors(results)[0],
    );
  }
});
