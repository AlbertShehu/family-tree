import sq from '@family-tree/shared/locales/sq.json';
import type { ReactNode } from 'react';
import { renderToStaticMarkup } from 'react-dom/server';
import { MemoryRouter } from 'react-router';
import { beforeEach, describe, expect, test, vi } from 'vitest';
import './i18n.ts';
import {
  fullName,
  listPersons,
  PAGE_SIZE,
  type Person,
  readTreePerson,
  readTreePersons,
} from './lib/persons.ts';
import type { Tree } from './lib/trees.ts';
import { PersonView } from './pages/person.tsx';
import { Persons } from './pages/persons.tsx';

const rpc = vi.hoisted(() => vi.fn());
vi.mock('./lib/supabase.ts', () => ({ supabase: null, connectedSupabase: () => ({ rpc }) }));
beforeEach(() => rpc.mockReset());

const tree: Tree = { id: '1', name: 'Familja', role: 'OWNER', deletionDueAt: null };
const treeRow = { id: '1', name: 'Familja', role: 'OWNER', deletion_due_at: null };
const gjonId = '00000000-0000-0000-0000-0000000000f1';

const render = (page: ReactNode) => renderToStaticMarkup(<MemoryRouter>{page}</MemoryRouter>);
const texts = (html: string, tag: string) =>
  [...html.matchAll(new RegExp(`<${tag}[^>]*>([^<]*)</${tag}>`, 'g'))].map(([, text]) => text);

/** Përgjigjet e api, sipas emrit të funksionit. */
const answer = (answers: Record<string, unknown>) =>
  rpc.mockImplementation((name: string) =>
    Promise.resolve({ data: answers[name], error: null, status: 200 }),
  );

const person = (changes: Partial<Person> = {}): Person => ({
  id: 'gjon',
  firstName: 'Gjon',
  lastName: 'Kola',
  birthLastName: null,
  fatherName: null,
  llagap: null,
  gender: null,
  birthYear: null,
  deathYear: null,
  ...changes,
});

const relativeRow = (id: string, changes = {}) => ({
  id,
  first_name: id,
  last_name: null,
  gender: null,
  birth_year: null,
  death_year: null,
  is_masked: false,
  ...changes,
});

const personRow = (changes = {}) => ({
  ...relativeRow(gjonId, { first_name: 'Gjon', last_name: 'Kola' }),
  birth_last_name: null,
  father_name: null,
  llagap: null,
  name_variants: [],
  life_status: null,
  birth_month: null,
  birth_day: null,
  birth_approximate: false,
  birth_place: null,
  death_month: null,
  death_day: null,
  death_approximate: false,
  biography: null,
  personal_history: null,
  notes: null,
  restricted_by_owner: null,
  restricted_by_operator: null,
  viewer_access: null,
  are_parents_hidden: false,
  ...changes,
});

/** Faqja e një personi, nga përgjigjet e api deri te HTML-ja. */
async function openPerson(row: object, relatives: object = {}, siblings: object[] = []) {
  answer({
    my_trees: [treeRow],
    get_person: { person: row, parents: [], children: [], partners: [], ...relatives },
    siblings,
  });
  const { data } = await readTreePerson('1', gjonId);
  return render(<PersonView {...data!} />);
}

describe('lista', () => {
  test('tregon emrin dhe fushat që dallojnë dy persona me të njëjtin emër', () => {
    const html = render(
      <Persons
        tree={tree}
        persons={[
          person({ id: '1', birthYear: 1898, deathYear: 1971, fatherName: 'Sinan' }),
          person({ id: '2', birthYear: 2008, llagap: 'Guri' }),
          person({ id: '3', firstName: null, birthLastName: 'Marku', deathYear: 1924 }),
          person({ id: '4', lastName: null }),
        ]}
      />,
    );

    expect(texts(html.slice(html.indexOf('<ul')), 'p')).toEqual([
      'Gjon Kola',
      '1898 – 1971 · babai Sinan',
      'Gjon Kola',
      'lindur 2008 · llagapi Guri',
      'Kola',
      'vdekur 1924 · mbiemri i lindjes Marku',
      'Gjon',
    ]);
    expect(html).toContain('href="/trees/1/persons/2"');
  });

  test('pa asnjë person shfaqet shpjegimi', () => {
    expect(render(<Persons tree={tree} persons={[]} />)).toContain(sq.persons.empty);
  });

  test('butoni për më shumë del vetëm kur faqja është e plotë', () => {
    const persons = Array.from({ length: PAGE_SIZE }, (_, index) => person({ id: String(index) }));

    expect(render(<Persons tree={tree} persons={persons} />)).toContain(sq.persons.showMore);
    expect(render(<Persons tree={tree} persons={persons.slice(1)} />)).not.toContain(
      sq.persons.showMore,
    );
  });

  test('faqja tjetër kërkohet me personin e fundit, edhe kur i mungon mbiemri', async () => {
    answer({ list_persons: [] });
    await listPersons('1');
    await listPersons('1', person());
    await listPersons('1', person({ lastName: null }));

    expect(rpc.mock.calls.map(([, args]) => args as unknown)).toEqual([
      { p_tree_id: '1' },
      {
        p_tree_id: '1',
        p_after_id: 'gjon',
        p_after_first_name: 'Gjon',
        p_after_last_name: 'Kola',
      },
      { p_tree_id: '1', p_after_id: 'gjon', p_after_first_name: 'Gjon' },
    ]);
  });

  test('një trung i huaj ndalet para se të lexohen personat', async () => {
    answer({ my_trees: [] });

    expect(await readTreePersons('1')).toEqual({ error: 'errors.tree_not_found' });
    expect(rpc.mock.calls).toEqual([['my_trees']]);
  });
});

describe('profili', () => {
  test('tregon vetëm fushat që kanë vlerë, me datat e pjesshme', async () => {
    const html = await openPerson(
      personRow({
        father_name: 'Pal',
        name_variants: ['Gjoni', 'Gjoka'],
        gender: 'MALE',
        life_status: 'DECEASED',
        birth_year: 1898,
        birth_approximate: true,
        death_year: 1971,
        death_month: 3,
        notes: 'Shënim',
        viewer_access: 'FULL',
      }),
    );

    expect(texts(html, 'h1')).toEqual(['Gjon Kola']);
    expect(texts(html, 'dt').map((label, index) => [label, texts(html, 'dd')[index]])).toEqual([
      ['Emri i babait', 'Pal'],
      ['Variante të emrit', 'Gjoni, Gjoka'],
      ['Gjinia', 'Mashkull'],
      ['Statusi i jetës', 'Ka vdekur'],
      ['Lindja', 'rreth vitit 1898'],
      ['Vdekja', 'mars 1971'],
      ['Shënime, vetëm për pronarët', 'Shënim'],
    ]);
  });

  test('data e plotë ka emrin e muajit në shqip', async () => {
    const html = await openPerson(personRow({ birth_year: 1926, birth_month: 5, birth_day: 14 }));
    expect(texts(html, 'dd')).toEqual(['14 maj 1926']);
  });

  test('të afërmit, me llojin e lidhjes. Fëmijët renditen sipas vitit të lindjes.', async () => {
    const link = { type: 'GENETIC', certainty: 'POSSIBLE' };
    const html = await openPerson(
      personRow(),
      {
        parents: [
          { person: relativeRow('Pal'), connection: { id: 'l1', ...link } },
          // Shikuesi nuk e sheh llojin
          {
            person: relativeRow('Vera'),
            connection: { id: 'l2', type: null, certainty: null },
          },
        ],
        partners: [{ person: relativeRow('Dilë'), connection: { id: 'u1', type: 'MARRIAGE' } }],
        children: [
          { person: relativeRow('Ana'), connection: { id: 'l3', ...link } },
          { person: relativeRow('Zef', { birth_year: 1950 }), connection: { id: 'l4', ...link } },
          { person: relativeRow('Kol', { birth_year: 1945 }), connection: { id: 'l5', ...link } },
        ],
      },
      [
        { ...relativeRow('Luan'), person_id: 'Luan', relation: 'CONFIRMED' },
        { ...relativeRow('Mira'), person_id: 'Mira', relation: 'SHARED_PARENT' },
      ],
    );

    const sections = html.split('<h2').slice(1);
    expect(sections.map((section) => texts(`<h2${section}`, 'h2')[0])).toEqual([
      'Prindërit',
      'Partnerët',
      'Fëmijët',
      'Vëllezërit dhe motrat',
      'Me një prind të përbashkët',
    ]);
    expect(sections.map((section) => texts(section, 'p'))).toEqual([
      ['Pal', 'Lidhje gjenetike, e mundshme', 'Vera'],
      ['Dilë', 'Martesë'],
      [
        ...['Kol', 'lindur 1945', 'Lidhje gjenetike, e mundshme'],
        ...['Zef', 'lindur 1950', 'Lidhje gjenetike, e mundshme'],
        ...['Ana', 'Lidhje gjenetike, e mundshme'],
      ],
      ['Luan'],
      ['Mira'],
    ]);
  });

  const { privacy, relatives } = sq.persons;

  test.each<[string, object, string[]]>([
    [
      'pronari, për një të rritur të gjallë',
      { viewer_access: 'PARTIAL' },
      [privacy.viewerAccess.PARTIAL],
    ],
    [
      'pronari, për një person të kufizuar',
      { viewer_access: 'MINIMAL', restricted_by_owner: true, restricted_by_operator: false },
      [privacy.restrictedByOwner, privacy.viewerAccess.RESTRICTED],
    ],
    [
      'pronari, për një kufizim nga operatori',
      { viewer_access: 'MINIMAL', restricted_by_owner: false, restricted_by_operator: true },
      [privacy.restrictedByOperator, privacy.viewerAccess.RESTRICTED],
    ],
    ['shikuesi, për një të vdekur', {}, []],
    ['shikuesi, për një të gjallë', { is_masked: true }, [privacy.masked]],
  ])('%s: tregon çfarë është e fshehur', async (_, changes, expected) => {
    const html = await openPerson(personRow(changes));
    const all = [
      privacy.masked,
      privacy.restrictedByOwner,
      privacy.restrictedByOperator,
      ...Object.values(privacy.viewerAccess),
    ];

    expect(all.filter((text) => html.includes(text)).sort()).toEqual([...expected].sort());
  });

  test('prindërit e fshehur dallohen nga ata që nuk janë regjistruar', async () => {
    expect(await openPerson(personRow({ are_parents_hidden: true }))).toContain(
      relatives.parentsHidden,
    );
    expect(await openPerson(personRow())).not.toContain(relatives.parentsHidden);
  });

  test('një tekst me shenja HTML shfaqet siç është', async () => {
    const html = await openPerson(personRow({ biography: '<b>Gjon</b> {{tree}}' }));
    expect(html).toContain('&lt;b&gt;Gjon&lt;/b&gt; {{tree}}');
  });

  test('një person që nuk gjendet dhe një adresë e gabuar japin të njëjtën faqe', async () => {
    answer({ my_trees: [treeRow], get_person: null, siblings: [] });

    for (const id of [gjonId, 'abc']) {
      const { data } = await readTreePerson('1', id);
      expect(render(<PersonView {...data!} />)).toContain(sq.persons.notFound.title);
    }
    // Adresa e gabuar nuk arrin te get_person
    expect(rpc.mock.calls.map(([name]) => name as string)).toEqual([
      'my_trees',
      'get_person',
      'siblings',
      'my_trees',
    ]);
  });
});

test('emri i plotë punon edhe kur mungon njëra pjesë', () => {
  expect(fullName({ firstName: 'Gjon', lastName: 'Kola' })).toBe('Gjon Kola');
  expect(fullName({ firstName: null, lastName: 'Kola' })).toBe('Kola');
  expect(fullName({ firstName: 'Gjon', lastName: null })).toBe('Gjon');
});
