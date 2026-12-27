import { beforeAll, expect, test } from 'vitest';
import { call, createAccountWithProfile, prepareWithSql } from './helpers';
import { personForm } from './person-form';

type Account = Awaited<ReturnType<typeof createAccountWithProfile>>;

// Një gabim njëkohësie nuk shfaqet në çdo provë, prandaj çdo rast përsëritet
const ROUNDS = 15;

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

const create = (account: Account, changes = {}) =>
  call(account.client, 'create_person', { p_tree_id: treeId, ...personForm(changes) });

const update = (account: Account, personId: unknown, version: unknown, changes = {}) =>
  call(account.client, 'update_person', {
    p_tree_id: treeId,
    p_person_id: personId,
    p_version: version,
    ...personForm(changes),
  });

const restrict = (account: Account, personId: unknown, restricted: boolean) =>
  call(account.client, 'set_restricted', {
    p_tree_id: treeId,
    p_person_id: personId,
    p_restricted: restricted,
  });

const message = (result: PromiseSettledResult<unknown>) =>
  result.status === 'rejected' ? (result.reason as Error).message : undefined;

test('një formular pa një fushë refuzohet, në vend që ta fshijë vlerën', async () => {
  const personId = await create(agim, { p_notes: 'Shënim' });

  const { error } = await agim.client.rpc('update_person', {
    p_tree_id: treeId,
    p_person_id: personId,
    p_version: 1,
    // Një vlerë undefined nuk dërgohet fare
    ...personForm({ p_notes: undefined }),
  });

  expect(error?.code).toBe('PGRST202');
});

test('formulari i hapur para kufizimit merr konflikt, dhe kufizimi mbetet', async () => {
  // Agimi e hap formularin me versionin 1. Ndërkohë Besa e kufizon personin.
  const personId = await create(agim);
  expect(await restrict(besa, personId, true)).toBe(2);

  await expect(update(agim, personId, 1, { p_father_name: 'Pal' })).rejects.toThrow(
    'version_conflict',
  );

  // Ndezja nuk ndryshon asgjë, prandaj kufizimi ishte ende i ndezur
  expect(await restrict(agim, personId, true)).toBe(2);
});

test('dy Owner që ruajnë të njëjtin version: vetëm njëri ia del', async () => {
  const personId = await create(agim);

  for (let round = 1; round <= ROUNDS; round++) {
    // Fusha të ndryshme, që asnjë ruajtje të mos jetë pa ndryshim
    const results = await Promise.allSettled([
      update(agim, personId, round, { p_father_name: `Agim ${round}` }),
      update(besa, personId, round, { p_llagap: `Besa ${round}` }),
    ]);

    const saved = results.filter((result) => result.status === 'fulfilled');
    expect(saved, `raundi ${round}`).toEqual([{ status: 'fulfilled', value: round + 1 }]);
    expect(results.map(message).filter(Boolean), `raundi ${round}`).toEqual([
      'update_person: version_conflict',
    ]);
  }
});

test('kufizimi gjatë një ruajtjeje nuk humbet kurrë', async () => {
  const personId = await create(agim);
  let version = 1;

  for (let round = 1; round <= ROUNDS; round++) {
    const [saved, restricted] = await Promise.allSettled([
      update(agim, personId, version, { p_father_name: `Raundi ${round}` }),
      restrict(besa, personId, true),
    ]);

    // Kufizimi nuk kërkon version, prandaj kalon gjithmonë. Ruajtja kalon
    // vetëm kur vjen e para.
    expect(restricted.status, `raundi ${round}`).toBe('fulfilled');
    if (saved.status === 'rejected') {
      expect(message(saved), `raundi ${round}`).toBe('update_person: version_conflict');
    }
    version += saved.status === 'fulfilled' ? 2 : 1;

    // Ndezja përsëri nuk e rrit versionin: kufizimi është ende aty
    expect(await restrict(agim, personId, true), `raundi ${round}`).toBe(version);
    version = (await restrict(agim, personId, false)) as number;
  }
});

test('dy Owner punojnë njëkohësisht te persona të ndryshëm', async () => {
  const [gjon, dile] = await Promise.all([create(agim), create(besa, { p_first_name: 'Dile' })]);

  for (let round = 1; round <= ROUNDS; round++) {
    expect(
      await Promise.all([
        update(agim, gjon, round, { p_father_name: `Raundi ${round}` }),
        update(besa, dile, round, { p_father_name: `Raundi ${round}` }),
      ]),
    ).toEqual([round + 1, round + 1]);
  }
});
