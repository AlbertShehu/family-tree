import sq from '@family-tree/shared/locales/sq.json';
import i18next from 'i18next';
import type { ReactNode } from 'react';
import { renderToStaticMarkup } from 'react-dom/server';
import { MemoryRouter } from 'react-router';
import { beforeEach, describe, expect, test, vi } from 'vitest';
import { LinkForm } from './components/link-form.tsx';
import './i18n.ts';
import { describeChange } from './lib/history.ts';
import type { LinkedPerson, Partner, Person, PersonDetails, PersonProfile } from './lib/persons.ts';
import {
  createUnion,
  deleteLink,
  deleteUnion,
  linkParent,
  readLink,
  readUnion,
  suggestedUnion,
  type TreeLink,
  type TreeUnion,
  updateLink,
  updateUnion,
} from './lib/relatives.ts';
import type { Tree } from './lib/trees.ts';
import { AddRelative } from './pages/add-relative.tsx';
import { DeleteLink } from './pages/delete-link.tsx';
import { DeleteUnion } from './pages/delete-union.tsx';
import { EditLink } from './pages/link.tsx';
import { PersonView } from './pages/person.tsx';
import { EditUnion } from './pages/union.tsx';

const rpc = vi.hoisted(() => vi.fn());
vi.mock('./lib/supabase.ts', () => ({ supabase: null, connectedSupabase: () => ({ rpc }) }));
beforeEach(() => rpc.mockReset());

const owned: Tree = { id: '1', name: 'Familja', role: 'OWNER', deletionDueAt: null };
const viewed: Tree = { ...owned, role: 'VIEWER' };
const pendingDeletion: Tree = { ...owned, deletionDueAt: new Date('2027-01-24T12:00:00Z') };

const person = (id: string): Person => ({
  id,
  firstName: id,
  lastName: null,
  birthLastName: null,
  fatherName: null,
  llagap: null,
  gender: null,
  birthYear: null,
  deathYear: null,
});
const detailsOf = (id: string, changes: Partial<PersonDetails> = {}): PersonDetails => ({
  ...person(id),
  version: 1,
  nameVariants: [],
  lifeStatus: null,
  birth: null,
  birthPlace: null,
  death: null,
  biography: null,
  personalHistory: null,
  notes: null,
  restrictedByOwner: false,
  restrictedByOperator: false,
  viewerAccess: 'FULL',
  isMasked: false,
  areParentsHidden: false,
  ...changes,
});
const linked = (id: string, changes: Partial<LinkedPerson> = {}): LinkedPerson => ({
  person: person(id),
  linkId: `link-${id}`,
  version: 2,
  type: 'GENETIC',
  certainty: 'CONFIRMED',
  unionId: null,
  ...changes,
});
const partner = (id: string): Partner => ({
  person: person(id),
  unionId: `union-${id}`,
  version: 3,
  type: 'MARRIAGE',
});
const profileOf = (id: string, relatives: Partial<PersonProfile> = {}): PersonProfile => ({
  person: detailsOf(id),
  parents: [],
  partners: [],
  children: [],
  siblings: [],
  possibleSiblings: [],
  ...relatives,
});

const reload = () => Promise.resolve();
const render = (page: ReactNode) => renderToStaticMarkup(<MemoryRouter>{page}</MemoryRouter>);
const selected = (html: string) =>
  [...html.matchAll(/<option value="([^"]*)" selected=""/g)].map(([, value]) => value);

const gjon = profileOf('Gjon', {
  parents: [linked('Pal')],
  partners: [partner('Dilë')],
  children: [linked('Ana')],
});
const treeLink = (changes: Partial<TreeLink> = {}): TreeLink => ({
  tree: owned,
  person: gjon.person,
  link: gjon.children[0]!,
  parent: gjon.person,
  child: person('Ana'),
  unions: gjon.partners,
  ...changes,
});
const treeUnion = (changes: Partial<TreeUnion> = {}): TreeUnion => ({
  tree: owned,
  person: gjon.person,
  partner: gjon.partners[0]!,
  linkCount: 0,
  ...changes,
});

const operatorOnly = detailsOf('Gjon', { restrictedByOperator: true });

describe('kush i ndryshon lidhjet', () => {
  test.each<[string, Tree, PersonDetails, string | null]>([
    ['pronari', owned, gjon.person, null],
    ['shikuesi', viewed, gjon.person, sq.errors.not_owner],
    ['në pritje të fshirjes', pendingDeletion, gjon.person, sq.errors.tree_read_only],
    ['kufizim nga operatori', owned, operatorOnly, sq.errors.person_restricted],
  ])('%s: linket e profilit dhe faqet thonë të njëjtën gjë', (_, tree, details, reason) => {
    const profile = { ...gjon, person: details };
    const links = [
      ...render(<PersonView tree={tree} profile={profile} />).matchAll(
        /href="\/trees\/1\/persons\/Gjon\/((?:add|links|unions)\/[^"]+)"/g,
      ),
    ].map(([, path]) => path);
    expect(links).toEqual(
      reason
        ? []
        : [
            ...['links/link-Pal', 'add/parent', 'unions/union-Dilë', 'add/partner'],
            ...['links/link-Ana', 'add/child'],
          ],
    );

    const pages = [
      <AddRelative tree={tree} profile={profile} relation="child" />,
      <EditLink {...treeLink({ tree, person: details })} onReload={reload} />,
      <DeleteLink {...treeLink({ tree, person: details })} onReload={reload} />,
      <EditUnion {...treeUnion({ tree, person: details })} onReload={reload} />,
      <DeleteUnion {...treeUnion({ tree, person: details })} onReload={reload} />,
    ].map(render);
    for (const page of pages) {
      expect(page.includes('<button')).toBe(!reason);
      if (reason) {
        expect(page).toContain(reason);
      }
    }
    expect(rpc).not.toHaveBeenCalled();
  });

  test('një lidhje që nuk gjendet ka faqen e vet', () => {
    const missing = { link: null, parent: null, child: null };
    for (const page of [
      <EditLink {...treeLink(missing)} onReload={reload} />,
      <DeleteLink {...treeLink(missing)} onReload={reload} />,
      <EditUnion {...treeUnion({ partner: null })} onReload={reload} />,
      <DeleteUnion {...treeUnion({ partner: null })} onReload={reload} />,
    ]) {
      expect(render(page)).toContain(sq.persons.link.notFoundTitle);
    }
  });
});

describe('formulari i lidhjes', () => {
  const form = (
    value: Parameters<typeof LinkForm>[0]['value'],
    unions: Partner[] = [partner('Dilë')],
  ) =>
    render(
      <LinkForm value={value} unions={unions} submit="" onSave={() => Promise.resolve(null)} />,
    );

  test('te një lidhje e re lloji nuk është i zgjedhur', () => {
    expect(selected(form({ unionId: null }))).toEqual(['', 'CONFIRMED', '']);
  });

  test('te një lidhje ekzistuese dalin vlerat e saj, pa "Zgjidh"', () => {
    const html = form({ type: 'STEP', certainty: 'CONTESTED', unionId: 'union-Dilë' });
    expect(selected(html)).toEqual(['STEP', 'CONTESTED', 'union-Dilë']);
    expect(html).toContain('>Me Dilë</option>');
    expect(html).not.toContain(`>${sq.persons.link.chooseType}</option>`);
  });

  test('pa asnjë çift, fusha nuk del fare', () => {
    expect(form({ unionId: null }, [])).not.toContain('name="unionId"');
  });

  test('një çift në kosh mbetet i zgjedhur', () => {
    const html = form({ type: 'GENETIC', certainty: 'CONFIRMED', unionId: 'i-fshirë' });
    expect(selected(html)).toContain('i-fshirë');
    expect(html).toContain(sq.persons.link.deletedUnion);
  });
});

test('çifti propozohet vetëm kur fëmija e ka tashmë prindin tjetër', () => {
  const parent = profileOf('Gjon', { partners: [partner('Dilë'), partner('Vera')] });

  expect(suggestedUnion(parent, profileOf('Ana', { parents: [linked('Vera')] }))).toBe(
    'union-Vera',
  );
  expect(suggestedUnion(parent, profileOf('Ana', { parents: [linked('Mira')] }))).toBeNull();
  expect(suggestedUnion(parent, profileOf('Ana'))).toBeNull();
  // Një njerkë nuk tregon nga cili çift është fëmija
  expect(
    suggestedUnion(parent, profileOf('Ana', { parents: [linked('Vera', { type: 'STEP' })] })),
  ).toBeNull();
});

test('fshirja e çiftit paralajmëron vetëm kur ka lidhje të grupuara', () => {
  const page = (linkCount: number) =>
    render(<DeleteUnion {...treeUnion({ linkCount })} onReload={reload} />);

  expect(page(4)).toContain('grupimin sipas këtij çifti: 4.');
  expect(page(0)).not.toContain('grupimin');
});

describe('thirrjet e api', () => {
  const form = { type: 'ADOPTIVE', certainty: 'POSSIBLE', unionId: null } as const;
  const linkArgs = { p_type: 'ADOPTIVE', p_certainty: 'POSSIBLE', p_union_id: null };

  test.each<[string, () => Promise<unknown>, object]>([
    [
      'link_parent',
      () => linkParent('1', 'p', 'c', form),
      { p_parent_id: 'p', p_child_id: 'c', ...linkArgs },
    ],
    [
      'update_link',
      () => updateLink('1', 'l', 2, form),
      { p_link_id: 'l', p_version: 2, ...linkArgs },
    ],
    ['delete_link', () => deleteLink('1', 'l', 2), { p_link_id: 'l', p_version: 2 }],
    [
      'create_union',
      () => createUnion('1', 'a', 'b', { type: 'MARRIAGE' }),
      { p_partner_1_id: 'a', p_partner_2_id: 'b', p_type: 'MARRIAGE' },
    ],
    [
      'update_union',
      () => updateUnion('1', 'u', 3, { type: 'UNKNOWN' }),
      { p_union_id: 'u', p_version: 3, p_type: 'UNKNOWN' },
    ],
    [
      'delete_union',
      () => deleteUnion('1', 'u', 3, 4),
      { p_union_id: 'u', p_version: 3, p_link_count: 4 },
    ],
  ])('%s', async (name, action, args) => {
    rpc.mockResolvedValue({ data: 'ok', error: null, status: 200 });
    expect(await action()).toBeNull();
    expect(rpc.mock.calls).toEqual([[name, { p_tree_id: '1', ...args }]]);

    rpc.mockResolvedValue({ data: null, error: { message: 'version_conflict' }, status: 400 });
    expect(await action()).toBe('errors.version_conflict');
  });
});

describe('leximi i një lidhjeje', () => {
  const ids = {
    gjon: '00000000-0000-0000-0000-000000000001',
    dile: '00000000-0000-0000-0000-000000000002',
    ana: '00000000-0000-0000-0000-000000000003',
  };
  const row = (id: string) => ({ id, first_name: id, last_name: null, birth_year: null });
  const link = (id: string, personId: string, unionId: string | null) => ({
    person: row(personId),
    connection: { id, version: 2, type: 'GENETIC', certainty: 'CONFIRMED', union_id: unionId },
  });
  const union = (personId: string) => ({
    person: row(personId),
    connection: { id: 'u', version: 3, type: 'MARRIAGE' },
  });

  /** Gjoni dhe Dila janë çift. Ana është e lidhur me të dy, dhe Dila ka edhe një fëmijë tjetër. */
  const rows: Record<string, object> = {
    [ids.gjon]: {
      person: row(ids.gjon),
      parents: [],
      partners: [union(ids.dile)],
      children: [link('l1', ids.ana, 'u')],
    },
    [ids.dile]: {
      person: row(ids.dile),
      parents: [],
      partners: [union(ids.gjon)],
      children: [link('l2', ids.ana, 'u'), link('l3', 'tjetër', null)],
    },
    [ids.ana]: {
      person: row(ids.ana),
      parents: [link('l1', ids.gjon, 'u'), link('l2', ids.dile, 'u')],
      partners: [],
      children: [],
    },
  };
  beforeEach(() =>
    rpc.mockImplementation((name: string, args?: { p_person_id: string }) => {
      const data = {
        my_trees: [{ id: '1', name: 'Familja', role: 'OWNER', deletion_due_at: null }],
        get_person: rows[args?.p_person_id ?? ''] ?? null,
        siblings: [],
      }[name];
      return Promise.resolve({ data, error: null, status: 200 });
    }),
  );

  test('nga prindi dhe nga fëmija del e njëjta lidhje, me çiftet e prindit', async () => {
    for (const from of [ids.gjon, ids.ana]) {
      const { data } = await readLink('1', from, 'l1');
      expect(data?.person?.id).toBe(from);
      expect(data?.parent?.id).toBe(ids.gjon);
      expect(data?.child?.id).toBe(ids.ana);
      expect(data?.unions.map(({ person: { id } }) => id)).toEqual([ids.dile]);
    }
    expect((await readLink('1', ids.gjon, 'l2')).data?.link).toBeNull();
  });

  test('numri i lidhjeve të çiftit numëron fëmijët e të dy partnerëve', async () => {
    expect((await readUnion('1', ids.gjon, 'u')).data?.linkCount).toBe(2);
    expect((await readUnion('1', ids.ana, 'u')).data?.partner).toBeNull();
  });
});

test.each([
  ['LINK', 'type', 'GENETIC', 'ADOPTIVE', 'Lloji: Lidhje gjenetike → Birësim'],
  ['UNION', 'type', 'UNKNOWN', 'MARRIAGE', 'Lloji: Lloji nuk dihet → Martesë'],
  ['LINK', 'certainty', 'POSSIBLE', 'CONFIRMED', 'Siguria: e mundshme → e konfirmuar'],
  ['LINK', 'union_id', null, 'një-id', 'Çifti: pa çift → një çift'],
])('ndryshimi i %s.%s përshkruhet në shqip', (itemType, field, old, value, expected) => {
  expect(describeChange(i18next.t, itemType, { field, old, new: value })).toBe(expected);
});
