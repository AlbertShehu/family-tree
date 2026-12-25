import { randomUUID } from 'node:crypto';
import { beforeAll, describe, expect, test } from 'vitest';
import { call, local, signUpWithProfile, visitor } from './helpers';

type Account = Awaited<ReturnType<typeof signUpWithProfile>>;

let agim: Account;
let besa: Account;
let treeId: unknown;

// Agimi ka një trung. Besa ka llogari dhe profil, por nuk është anëtare.
beforeAll(async () => {
  agim = await signUpWithProfile('Agim');
  besa = await signUpWithProfile('Besa');
  treeId = await call(agim.client, 'create_tree', { p_name: 'Familja e Agimit' });
});

describe('një përdorues tjetër', () => {
  test('nuk sheh trungun dhe anëtarët e tij', async () => {
    expect(await call(besa.client, 'my_trees')).toEqual([]);
    expect(await call(besa.client, 'list_members', { p_tree_id: treeId })).toEqual([]);
  });

  test.each([
    ['rename_tree', { p_name: 'E Besës' }],
    ['leave_tree', {}],
    ['downgrade_self', {}],
    ['revoke_viewer', { p_user_id: randomUUID() }],
  ])('nuk ekzekuton dot %s, sikur trungu të mos ekzistonte', async (name, args) => {
    await expect(call(besa.client, name, { p_tree_id: treeId, ...args })).rejects.toThrow(
      'tree_not_found',
    );
  });

  test('nuk ka ndryshuar asgjë te trungu', async () => {
    expect(await call(agim.client, 'my_trees')).toEqual([
      expect.objectContaining({ id: treeId, name: 'Familja e Agimit', role: 'OWNER' }),
    ]);
  });
});

describe('dyert e mbyllura', () => {
  test('tabelat nuk lexohen drejtpërdrejt, as nga Owner-i', async () => {
    // Skema app nuk ekspozohet
    const internal = await agim.client
      .schema('app' as 'api')
      .from('trees')
      .select();
    expect(internal.error?.code).toBe('PGRST106');

    // Skema api nuk ka tabela
    const exposed = await agim.client.from('trees').select();
    expect(exposed.error?.code).toBe('PGRST205');
  });

  test('funksionet e brendshme nuk thirren nga jashtë', async () => {
    const { error } = await agim.client.rpc('my_tree_ids');
    expect(error?.code).toBe('PGRST202');
  });

  test.each([
    ['my_profile', {}],
    ['complete_profile', { p_display_name: 'X', p_language: 'sq', p_confirms_age: true }],
    ['update_display_name', { p_display_name: 'X' }],
    ['update_language', { p_language: 'sq' }],
    ['my_trees', {}],
    ['create_tree', { p_name: 'X' }],
    ['rename_tree', { p_tree_id: randomUUID(), p_name: 'X' }],
    ['list_members', { p_tree_id: randomUUID() }],
    ['leave_tree', { p_tree_id: randomUUID() }],
    ['downgrade_self', { p_tree_id: randomUUID() }],
    ['revoke_viewer', { p_tree_id: randomUUID(), p_user_id: randomUUID() }],
  ])('vizitori pa hyrje nuk ekzekuton %s', async (name, args) => {
    const { error } = await visitor().rpc(name, args);
    expect(error?.code).toBe('42501');
  });

  test('një JWT e falsifikuar refuzohet', async () => {
    const { data } = await besa.client.auth.getSession();
    const [header, payload, signature] = data.session!.access_token.split('.');

    // Besa vendos ID-në e Agimit te JWT-ja e vet, por nuk e nënshkruan dot
    const claims = JSON.parse(Buffer.from(payload!, 'base64url').toString());
    const forged = Buffer.from(JSON.stringify({ ...claims, sub: agim.userId })).toString(
      'base64url',
    );

    const request = (token: string) =>
      fetch(`${local.url}/rest/v1/rpc/my_trees`, {
        method: 'POST',
        headers: {
          apikey: local.publishableKey,
          authorization: `Bearer ${token}`,
          'content-type': 'application/json',
        },
        body: '{}',
      });

    // E njëjta kërkesë me JWT-në e vërtetë punon, prandaj gabimi vjen nga nënshkrimi
    expect((await request(`${header}.${payload}.${signature}`)).status).toBe(200);
    expect((await request(`${header}.${forged}.${signature}`)).status).toBe(401);
  });
});
