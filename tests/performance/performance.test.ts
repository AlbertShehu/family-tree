import { createHash } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { afterAll, beforeAll, expect, test } from 'vitest';
import { call, createAccountWithProfile, prepareWithSql } from '../integration/helpers';

// Matjet e P-11, vetëm lokalisht dhe jo në CI. Koha përfshin API-në dhe databazën,
// por jo internetin. Cloud-i Free (Nano) ka shumë mundësi të jetë më i ngadaltë.
const REPEATS = 100;

type Account = Awaited<ReturnType<typeof createAccountWithProfile>>;

let owner: Account;
let viewer: Account;
let treeId: unknown;

const results: Record<string, string | number>[] = [];

beforeAll(async () => {
  owner = await createAccountWithProfile('Owner');
  viewer = await createAccountWithProfile('Viewer');
  treeId = await call(owner.client, 'create_tree', { p_name: '10.000 persona' });

  prepareWithSql(`
    insert into app.memberships (tree_id, user_id, role)
    values ('${treeId}', '${viewer.userId}', 'VIEWER');
    \\set tree '${treeId}'
    \\set owner '${owner.userId}'
    ${readFileSync(new URL('family.sql', import.meta.url), 'utf8')}
  `);
});

afterAll(() => {
  console.table(results);
});

/** Çdo i 100-ti person, nga të gjithë brezat. ID-ja llogaritet si te family.sql. */
function person(index: number) {
  const hash = createHash('md5')
    .update(`${treeId}-${index * 100 + 50}`)
    .digest('hex');
  return hash.replace(/^(.{8})(.{4})(.{4})(.{4})/, '$1-$2-$3-$4-');
}

// Një emër i shpeshtë, me gabim, dy fjalë, babai, një fillim i shkurtër dhe një që nuk ekziston
const queries = ['Gjon', 'Muler', 'Shkelzen Bajraktarri', 'Pjeter', 'Ma', 'Askushi Fare'];

const percentile = (sorted: number[], share: number) =>
  Math.round(sorted[Math.ceil(sorted.length * share) - 1]!);

// Kufijtë janë objektivat e P-11 për gjithë faqen, prandaj serveri duhet të jetë nën ta
test.each<[label: string, name: string, args: (index: number) => object, limit: number]>([
  ['get_tree, 3 hapa', 'get_tree', (i) => ({ p_person_id: person(i), p_steps: 3 }), 2000],
  ['get_tree, 10 hapa', 'get_tree', (i) => ({ p_person_id: person(i), p_steps: 10 }), 2000],
  [
    'get_line, 10 breza',
    'get_line',
    (i) => ({ p_person_id: person(i), p_line: 'MALE', p_generations: 10 }),
    1000,
  ],
  ['get_person', 'get_person', (i) => ({ p_person_id: person(i) }), 1000],
  ['siblings', 'siblings', (i) => ({ p_person_id: person(i) }), 1000],
  ['search_persons', 'search_persons', (i) => ({ p_query: queries[i % queries.length] }), 500],
  ['list_persons', 'list_persons', () => ({}), 1000],
  ['history, trungu', 'history', () => ({}), 1000],
  ['history, një person', 'history', (i) => ({ p_item_id: person(i) }), 1000],
  ['changes_since', 'changes_since', (i) => ({ p_item_id: person(i), p_version: 0 }), 1000],
])('%s', async (label, name, args, limit) => {
  for (const [role, account] of [
    ['Owner', owner],
    ['Viewer', viewer],
  ] as const) {
    const request = (index: number) =>
      call(account.client, name, { p_tree_id: treeId, ...args(index) });

    // Thirrja e parë hap lidhjen dhe nuk matet
    await request(0);

    const times: number[] = [];
    let persons = 0;
    for (let index = 0; index < REPEATS; index++) {
      const start = performance.now();
      const data = await request(index);
      times.push(performance.now() - start);

      expect(data, `personi ${index}`).not.toBeNull();
      if (name === 'get_tree' || name === 'get_line') {
        persons += (data as { persons: unknown[] }).persons.length;
      }
    }

    times.sort((a, b) => a - b);
    const p95 = percentile(times, 0.95);
    results.push({
      rasti: label,
      roli: role,
      matje: REPEATS,
      'p50 ms': percentile(times, 0.5),
      'p95 ms': p95,
      'max ms': percentile(times, 1),
      'persona mesatarisht': persons / REPEATS || '',
    });
    expect(p95, `${label}, ${role}`).toBeLessThan(limit);
  }
});
