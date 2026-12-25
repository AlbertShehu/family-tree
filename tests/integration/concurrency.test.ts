import { expect, test } from 'vitest';
import { call, createAccount, createAccountWithProfile, prepareWithSql } from './helpers';

// Një gabim njëkohësie nuk shfaqet në çdo provë, prandaj çdo rast përsëritet
const ROUNDS = 15;

/** Nis dy veprime në të njëjtën kohë dhe i ndan në të kryera dhe të refuzuara. */
async function race(first: Promise<unknown>, second: Promise<unknown>) {
  const results = await Promise.allSettled([first, second]);

  return {
    succeeded: results.filter((result) => result.status === 'fulfilled').length,
    errors: results
      .filter((result) => result.status === 'rejected')
      .map((result) => (result.reason as Error).message),
  };
}

test('dy Owner-at e fundit nuk largohen dot të dy njëkohësisht', async () => {
  const agim = await createAccountWithProfile('Agim');
  const besa = await createAccountWithProfile('Besa');
  const treeId = await call(agim.client, 'create_tree', { p_name: 'Familja' });

  prepareWithSql(`
    insert into app.memberships (tree_id, user_id, role)
    values ('${treeId}', '${besa.userId}', 'OWNER');
  `);

  for (let round = 1; round <= ROUNDS; round++) {
    // Herë largohen të dy, herë njëri largohet dhe tjetri kalon në Viewer
    const besaAction = round % 2 === 0 ? 'leave_tree' : 'downgrade_self';

    const { succeeded, errors } = await race(
      call(agim.client, 'leave_tree', { p_tree_id: treeId }),
      call(besa.client, besaAction, { p_tree_id: treeId }),
    );

    expect(succeeded, `raundi ${round}`).toBe(1);
    expect(errors, `raundi ${round}`).toEqual([expect.stringContaining('last_owner')]);

    // Të dy bëhen përsëri Owner për raundin tjetër
    prepareWithSql(`
      update app.memberships
      set role = 'OWNER', status = 'ACTIVE', ended_at = null
      where tree_id = '${treeId}';
    `);
  }
});

test('dy krijime njëkohësisht nuk e kalojnë kufirin prej 3 trungjesh', async () => {
  const agim = await createAccountWithProfile('Agim');
  await call(agim.client, 'create_tree', { p_name: 'Një' });
  await call(agim.client, 'create_tree', { p_name: 'Dy' });

  for (let round = 1; round <= ROUNDS; round++) {
    const { succeeded, errors } = await race(
      call(agim.client, 'create_tree', { p_name: 'Garë' }),
      call(agim.client, 'create_tree', { p_name: 'Garë' }),
    );

    expect(succeeded, `raundi ${round}`).toBe(1);
    expect(errors, `raundi ${round}`).toEqual([expect.stringContaining('owner_limit')]);

    // Fshihet trungu i tretë, që raundi tjetër të nisë përsëri me dy
    prepareWithSql(`
      delete from app.memberships
      where user_id = '${agim.userId}'
        and tree_id in (select id from app.trees where name = 'Garë');
      delete from app.trees
      where created_by = '${agim.userId}' and name = 'Garë';
    `);
  }
});

test('dy skeda që plotësojnë profilin njëkohësisht krijojnë vetëm një profil', async () => {
  const { client, userId } = await createAccount();
  const complete = (name: string) =>
    call(client, 'complete_profile', {
      p_display_name: name,
      p_language: 'sq',
      p_confirms_age: true,
    });

  for (let round = 1; round <= ROUNDS; round++) {
    const { succeeded, errors } = await race(complete('Agim'), complete('Gimi'));

    expect(succeeded, `raundi ${round}`).toBe(1);
    expect(errors, `raundi ${round}`).toEqual([expect.stringContaining('profile_exists')]);
    expect(await call(client, 'my_profile')).toHaveLength(1);

    prepareWithSql(`delete from app.profiles where user_id = '${userId}';`);
  }
});
