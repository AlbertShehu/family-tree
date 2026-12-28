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

const link = (account: Account, parentId: unknown, childId: unknown) =>
  call(account.client, 'link_parent', {
    p_tree_id: treeId,
    p_parent_id: parentId,
    p_child_id: childId,
    p_type: 'GENETIC',
    p_certainty: 'CONFIRMED',
    p_union_id: null,
  });

const deletePerson = (account: Account, personId: unknown, connectionCount: number) =>
  call(account.client, 'delete_person', {
    p_tree_id: treeId,
    p_person_id: personId,
    p_version: 1,
    p_connection_count: connectionCount,
  });

const restore = async (account: Account, operationId: unknown) => {
  const items = await call(account.client, 'restore_operation', {
    p_tree_id: treeId,
    p_operation_id: operationId,
  });
  return (items as { item_type: string; result: string }[]).map(
    (item) => `${item.item_type} ${item.result}`,
  );
};

/** Mesazhet e gabimeve. Thirrjet që ia dolën nuk hyjnë në listë. */
const errors = (results: PromiseSettledResult<unknown>[]) =>
  results.flatMap((result) =>
    result.status === 'rejected' ? [(result.reason as Error).message] : [],
  );

test('fshirja e një personi dhe një lidhje e re me të: vetëm njëra ia del', async () => {
  for (let round = 1; round <= ROUNDS; round++) {
    const [gjon, luan] = await createPersons(2);
    const results = await Promise.allSettled([link(agim, gjon, luan), deletePerson(besa, gjon, 0)]);

    // Fiton lidhja: numri që pa Besa nuk vlen më. Fiton fshirja: Gjoni është në kosh.
    expect(errors(results), `raundi ${round}`).toHaveLength(1);
    expect(['delete_person: version_conflict', 'link_parent: person_in_trash']).toContain(
      errors(results)[0],
    );
  }
});

test('dy Owner që fshijnë të njëjtin person: vetëm njëri ia del', async () => {
  for (let round = 1; round <= ROUNDS; round++) {
    const [gjon, luan] = await createPersons(2);
    await link(agim, gjon, luan);

    const results = await Promise.allSettled([
      deletePerson(agim, gjon, 1),
      deletePerson(besa, gjon, 1),
    ]);

    expect(errors(results), `raundi ${round}`).toEqual(['delete_person: person_in_trash']);
  }
});

test('dy Owner që rikthejnë të njëjtin person: vetëm njëri ia del', async () => {
  for (let round = 1; round <= ROUNDS; round++) {
    const [gjon, luan] = await createPersons(2);
    await link(agim, gjon, luan);
    const operationId = await deletePerson(agim, gjon, 1);

    const results = await Promise.allSettled([
      restore(agim, operationId),
      restore(besa, operationId),
    ]);

    expect(errors(results), `raundi ${round}`).toEqual(['restore_operation: operation_restored']);
    expect(results).toContainEqual({
      status: 'fulfilled',
      value: ['PERSON RESTORED', 'LINK RESTORED'],
    });
  }
});

test('dy partnerët rikthehen njëkohësisht: bashkimi kthehet pikërisht një herë', async () => {
  for (let round = 1; round <= ROUNDS; round++) {
    const [gjon, dile] = await createPersons(2);
    await call(agim.client, 'create_union', {
      p_tree_id: treeId,
      p_partner_1_id: gjon,
      p_partner_2_id: dile,
      p_type: 'MARRIAGE',
    });
    // Bashkimi shkon në kosh bashkë me Gjonin, prandaj Dilja fshihet pa asnjë lidhje
    const gjonOperation = await deletePerson(agim, gjon, 1);
    const dileOperation = await deletePerson(besa, dile, 0);

    const items = await Promise.all([restore(agim, gjonOperation), restore(besa, dileOperation)]);

    expect(
      items.flat().filter((item) => item === 'UNION RESTORED'),
      `raundi ${round}`,
    ).toHaveLength(1);
  }
});

test('rikthimi dhe një lidhje e kundërt njëkohësisht nuk krijojnë cikël', async () => {
  for (let round = 1; round <= ROUNDS; round++) {
    const [gjon, luan] = await createPersons(2);
    await link(agim, gjon, luan);
    const operationId = await deletePerson(agim, gjon, 1);

    const results = await Promise.allSettled([restore(agim, operationId), link(besa, luan, gjon)]);

    // Lidhja vjen para rikthimit: Gjoni është në kosh. Vjen pas tij: cikël.
    expect(errors(results), `raundi ${round}`).toHaveLength(1);
    expect(['link_parent: person_in_trash', 'link_parent: link_cycle']).toContain(
      errors(results)[0],
    );
  }
});

test('koshi, përmbledhja dhe rikthimi: përmbledhja nuk ndryshon asgjë', async () => {
  // Një trung i vetin, që koshi të ketë vetëm këtë fshirje
  const own = { p_tree_id: await call(agim.client, 'create_tree', { p_name: 'Koshi' }) };
  const personId = await call(agim.client, 'create_person', { ...own, ...personForm() });
  const operationId = await call(agim.client, 'delete_person', {
    ...own,
    p_person_id: personId,
    p_version: 1,
    p_connection_count: 0,
  });

  const restored = [{ item_type: 'PERSON', item_id: personId, result: 'RESTORED' }];
  const operation = { ...own, p_operation_id: operationId };

  expect(await call(agim.client, 'restore_preview', operation)).toEqual(restored);
  expect(await call(agim.client, 'trash', own)).toMatchObject([
    { operation_id: operationId, item_id: personId, deleted_by_name: 'Agim', is_waiting: false },
  ]);
  expect(await call(besa.client, 'trash', own)).toEqual([]);

  expect(await call(agim.client, 'restore_operation', operation)).toEqual(restored);
  expect(await call(agim.client, 'trash', own)).toEqual([]);
});
