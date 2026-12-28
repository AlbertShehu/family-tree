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

const createPerson = () =>
  call(agim.client, 'create_person', { p_tree_id: treeId, ...personForm() });

const createUnion = (account: Account, partner1: unknown, partner2: unknown) =>
  call(account.client, 'create_union', {
    p_tree_id: treeId,
    p_partner_1_id: partner1,
    p_partner_2_id: partner2,
    p_type: 'MARRIAGE',
  });

const updateUnion = (account: Account, unionId: unknown, version: number, type: string) =>
  call(account.client, 'update_union', {
    p_tree_id: treeId,
    p_union_id: unionId,
    p_version: version,
    p_type: type,
  });

/** Mesazhet e gabimeve. Thirrjet që ia dolën nuk hyjnë në listë. */
const errors = (results: PromiseSettledResult<unknown>[]) =>
  results.flatMap((result) =>
    result.status === 'rejected' ? [(result.reason as Error).message] : [],
  );

test('dy Owner që bashkojnë të njëjtin çift: krijohet vetëm një bashkim', async () => {
  for (let round = 1; round <= ROUNDS; round++) {
    const [gjon, dile] = await Promise.all([createPerson(), createPerson()]);

    // Rendi i partnerëve është i kundërt
    const results = await Promise.allSettled([
      createUnion(agim, gjon, dile),
      createUnion(besa, dile, gjon),
    ]);

    expect(errors(results), `raundi ${round}`).toEqual(['create_union: union_exists']);
  }
});

test('dy Owner që ndryshojnë të njëjtin version: vetëm njëri ia del', async () => {
  for (let round = 1; round <= ROUNDS; round++) {
    const [gjon, dile] = await Promise.all([createPerson(), createPerson()]);
    const unionId = await createUnion(agim, gjon, dile);

    // Bashkimi nis si MARRIAGE, prandaj të dy ruajtjet sjellin një ndryshim të vërtetë
    const results = await Promise.allSettled([
      updateUnion(agim, unionId, 1, 'PARTNERSHIP'),
      updateUnion(besa, unionId, 1, 'UNKNOWN'),
    ]);

    expect(errors(results), `raundi ${round}`).toEqual(['update_union: version_conflict']);
  }
});
