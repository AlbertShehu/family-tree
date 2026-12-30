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

/** ID-ja e një personi, e llogaritur si te family.sql */
function personId(nr: number) {
  const hash = createHash('md5').update(`${treeId}-${nr}`).digest('hex');
  return hash.replace(/^(.{8})(.{4})(.{4})(.{4})/, '$1-$2-$3-$4-');
}

// Një emër i shpeshtë, me gabim, dy fjalë, babai, një fillim i shkurtër dhe një që nuk ekziston
const queries = ['Gjon', 'Muler', 'Shkelzen Bajraktarri', 'Pjeter', 'Ma', 'Askushi Fare'];

const percentile = (sorted: number[], share: number) =>
  Math.round(sorted[Math.ceil(sorted.length * share) - 1]!);

// Kufijtë janë objektivat e P-11 për gjithë faqen, prandaj serveri duhet të jetë nën ta
test.each([
  ['get_tree, 3 hapa', 'get_tree', { p_steps: 3 }, 2000],
  ['get_tree, 10 hapa', 'get_tree', { p_steps: 10 }, 2000],
  ['get_line, 10 breza', 'get_line', { p_line: 'MALE', p_generations: 10 }, 1000],
  ['get_person', 'get_person', {}, 1000],
  ['siblings', 'siblings', {}, 1000],
  ['search_persons', 'search_persons', {}, 500],
])('%s', async (label, name, args, limit) => {
  for (const [role, account] of [
    ['Owner', owner],
    ['Viewer', viewer],
  ] as const) {
    // Çdo i 100-ti person, nga të gjithë brezat
    const request = (index: number) =>
      call(account.client, name, {
        p_tree_id: treeId,
        ...(name === 'search_persons'
          ? { p_query: queries[index % queries.length] }
          : { p_person_id: personId(index * 100 + 50) }),
        ...args,
      });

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
