import { expect, test } from 'vitest';
import { call, createAccount, visitor } from './helpers';

test('përdoruesi regjistrohet, plotëson profilin dhe krijon një trung', async () => {
  const agim = await createAccount();

  // Pa profil nuk krijohet trung
  expect(await call(agim.client, 'my_profile')).toEqual([]);
  await expect(call(agim.client, 'create_tree', { p_name: 'Familja' })).rejects.toThrow(
    'profile_not_found',
  );

  await call(agim.client, 'complete_profile', {
    p_display_name: 'Agim',
    p_language: 'sq',
    p_confirms_age: true,
  });
  expect(await call(agim.client, 'my_profile')).toEqual([{ display_name: 'Agim', language: 'sq' }]);

  const treeId = await call(agim.client, 'create_tree', { p_name: 'Familja' });
  await call(agim.client, 'rename_tree', { p_tree_id: treeId, p_name: 'Familja e Re' });

  expect(await call(agim.client, 'list_members', { p_tree_id: treeId })).toEqual([
    expect.objectContaining({ user_id: agim.userId, display_name: 'Agim', role: 'OWNER' }),
  ]);

  // Hyrja nga një pajisje tjetër, me email dhe fjalëkalim
  const otherDevice = visitor();
  const { error } = await otherDevice.auth.signInWithPassword({
    email: agim.email,
    password: agim.password,
  });
  expect(error).toBeNull();

  expect(await call(otherDevice, 'my_trees')).toEqual([
    expect.objectContaining({
      id: treeId,
      name: 'Familja e Re',
      role: 'OWNER',
      status: 'ACTIVE',
    }),
  ]);
});
