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
