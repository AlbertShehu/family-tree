import { randomUUID } from 'node:crypto';
import { describe, expect, test } from 'vitest';
import { apiFunctions } from './api-functions';
import { call, serviceRole, createAccountWithProfile } from './helpers';

const service = serviceRole();

describe('secret key nuk hap të dhënat tona', () => {
  test.each(apiFunctions)('nuk ekzekuton %s', async (name, args) => {
    const { error } = await service.rpc(name, args);
    expect(error?.code).toBe('42501');
  });

  test('nuk arrin tabelat', async () => {
    const { error } = await service
      .schema('app' as 'api')
      .from('trees')
      .select();
    expect(error?.code).toBe('PGRST106');
  });
});

describe('Auth dhe Storage punojnë ende', () => {
  test('krijon dhe fshin një llogari pa profil', async () => {
    const created = await service.auth.admin.createUser({
      email: `test-${randomUUID()}@example.test`,
      password: randomUUID(),
      email_confirm: true,
    });
    expect(created.error).toBeNull();

    const userId = created.data.user!.id;
    expect((await service.auth.admin.deleteUser(userId)).error).toBeNull();
    expect((await service.auth.admin.getUserById(userId)).data.user).toBeNull();
  });

  test('nuk fshin dot një llogari me profil', async () => {
    const agim = await createAccountWithProfile('Agim');

    expect((await service.auth.admin.deleteUser(agim.userId)).error).not.toBeNull();
    expect(await call(agim.client, 'my_profile')).toEqual([
      { display_name: 'Agim', language: 'sq' },
    ]);
  });

  test('ngarkon, shkarkon dhe fshin një skedar', async () => {
    const bucket = `test-${randomUUID()}`;
    expect((await service.storage.createBucket(bucket, { public: false })).error).toBeNull();

    const files = service.storage.from(bucket);
    const uploaded = await files.upload('prove.txt', 'Përshëndetje', {
      contentType: 'text/plain',
    });
    expect(uploaded.error).toBeNull();

    const downloaded = await files.download('prove.txt');
    expect(await downloaded.data?.text()).toBe('Përshëndetje');

    expect((await files.remove(['prove.txt'])).error).toBeNull();
    expect((await service.storage.deleteBucket(bucket)).error).toBeNull();
  });
});
