import sq from '@family-tree/shared/locales/sq.json';
import { personSchema, validate } from '@family-tree/shared';
import i18next from 'i18next';
import type { ReactNode } from 'react';
import { renderToStaticMarkup } from 'react-dom/server';
import { MemoryRouter } from 'react-router';
import { beforeEach, describe, expect, test, vi } from 'vitest';
import './i18n.ts';
import {
  createPerson,
  personRefusal,
  restrictRefusal,
  setRestricted,
  updatePerson,
} from './lib/edit-person.ts';
import { describeChange, readChangesSince } from './lib/history.ts';
import type { PartialDate } from './lib/partial-date.ts';
import { personWarnings } from './lib/person-warnings.ts';
import type { LinkedPerson, Person, PersonDetails, PersonProfile } from './lib/persons.ts';
import type { Tree } from './lib/trees.ts';
import { EditPerson } from './pages/edit-person.tsx';
import { NewPerson } from './pages/new-person.tsx';
import { PersonView } from './pages/person.tsx';
import { Persons } from './pages/persons.tsx';
import { RestrictPerson } from './pages/restrict-person.tsx';

const rpc = vi.hoisted(() => vi.fn());
vi.mock('./lib/supabase.ts', () => ({ supabase: null, connectedSupabase: () => ({ rpc }) }));
beforeEach(() => rpc.mockReset());

const owned: Tree = { id: '1', name: 'Familja', role: 'OWNER', deletionDueAt: null };
const viewed: Tree = { ...owned, role: 'VIEWER' };
const pendingDeletion: Tree = { ...owned, deletionDueAt: new Date('2027-01-24T12:00:00Z') };

const person = (changes: Partial<PersonDetails> = {}): PersonDetails => ({
  id: 'gjon',
  version: 3,
  firstName: 'Gjon',
  lastName: 'Kola',
  birthLastName: null,
  fatherName: null,
  llagap: null,
  gender: 'MALE',
  birthYear: changes.birth?.year ?? null,
  deathYear: changes.death?.year ?? null,
  nameVariants: [],
  lifeStatus: 'UNKNOWN',
  birth: null,
  birthPlace: null,
  death: null,
  biography: null,
  personalHistory: null,
  notes: null,
  restrictedByOwner: false,
  restrictedByOperator: false,
  viewerAccess: 'MINIMAL',
  isMasked: false,
  areParentsHidden: false,
  ...changes,
});

const profileOf = (changes: Partial<PersonDetails>, relatives: Partial<PersonProfile> = {}) => ({
  person: person(changes),
  parents: [],
  partners: [],
  children: [],
  siblings: [],
  possibleSiblings: [],
  ...relatives,
});

const reload = () => Promise.resolve();
const render = (page: ReactNode) => renderToStaticMarkup(<MemoryRouter>{page}</MemoryRouter>);
const date = (year: number, changes: Partial<PartialDate> = {}): PartialDate => ({
  ...{ year, month: null, day: null, approximate: false },
  ...changes,
});

describe('kush ndryshon çfarë', () => {
  const restricted = person({ restrictedByOwner: true });
  const byOperator = person({ restrictedByOperator: true });

  test.each<[string, Tree, PersonDetails, string | null, string | null]>([
    ['pronari', owned, person(), null, null],
    ['pronari, person i kufizuar prej tij', owned, restricted, null, null],
    ['shikuesi', viewed, person(), 'errors.not_owner', 'errors.not_owner'],
    [
      'kufizim nga operatori',
      owned,
      byOperator,
      'errors.person_restricted',
      'errors.person_restricted',
    ],
    // Në pritje të fshirjes kufizimi ndizet, por nuk fiket
    ['në pritje', pendingDeletion, person(), 'errors.tree_read_only', null],
    [
      'në pritje, tashmë i kufizuar',
      pendingDeletion,
      restricted,
      'errors.tree_read_only',
      'errors.tree_read_only',
    ],
  ])('%s: butonat dhe faqet thonë të njëjtën gjë', (_, tree, details, edit, restrict) => {
    expect(personRefusal(tree, details)).toBe(edit);
    expect(restrictRefusal(tree, details)).toBe(restrict);

    const profile = { ...profileOf({}), person: details };
    const view = render(<PersonView tree={tree} profile={profile} />);
    expect(view.includes('/persons/gjon/edit"')).toBe(!edit);
    expect(view.includes('/persons/gjon/restrict"')).toBe(!restrict);

    // Adresa e drejtpërdrejtë shpjegon pse, pa formular dhe pa buton
    expect(
      render(<EditPerson tree={tree} profile={profile} onReload={reload} />).includes('<form'),
    ).toBe(!edit);
    expect(render(<RestrictPerson tree={tree} profile={profile} />).includes('<button')).toBe(
      !restrict,
    );
  });

  test('vetëm pronari shton persona', () => {
    expect(render(<Persons tree={owned} persons={[]} />)).toContain('/persons/new"');
    expect(render(<NewPerson tree={owned} />)).toContain('<form');

    for (const [tree, reason] of [
      [viewed, sq.errors.not_owner],
      [pendingDeletion, sq.errors.tree_read_only],
    ] as const) {
      expect(render(<Persons tree={tree} persons={[]} />)).not.toContain('/persons/new"');
      const page = render(<NewPerson tree={tree} />);
      expect(page).toContain(reason);
      expect(page).not.toContain('<form');
    }
  });

  test('faqja e kufizimit vetëm pyet, për veprimin e kundërt me gjendjen e tanishme', () => {
    const page = (details: PersonDetails) =>
      render(<RestrictPerson tree={owned} profile={{ ...profileOf({}), person: details }} />);

    expect(page(person())).toContain(`>${sq.persons.restrict.submit}</button>`);
    expect(page(restricted)).toContain(`>${sq.persons.unrestrict.submit}</button>`);
    expect(rpc).not.toHaveBeenCalled();
  });
});

describe('formulari', () => {
  /** Fushat e formularit, siç do t'i dërgonte shfletuesi. */
  const fieldsOf = (html: string) => {
    const fields: Record<string, string> = {};
    for (const [, attributes] of html.matchAll(/<input([^>]*)>/g)) {
      const name = /name="(\w+)"/.exec(attributes!)![1]!;
      if (!attributes!.includes('type="checkbox"')) {
        fields[name] = /value="([^"]*)"/.exec(attributes!)?.[1] ?? '';
      } else if (attributes!.includes('checked')) {
        fields[name] = 'on';
      }
    }
    for (const [, name, value] of html.matchAll(
      /<textarea[^>]*name="(\w+)"[^>]*>([^<]*)<\/textarea>/g,
    )) {
      fields[name!] = value!;
    }
    for (const [, name, options] of html.matchAll(
      /<select[^>]*name="(\w+)"[^>]*>(.*?)<\/select>/g,
    )) {
      fields[name!] = /<option value="([^"]*)" selected=""/.exec(options!)?.[1] ?? '';
    }
    return fields;
  };

  test('një person i ruajtur pa asnjë ndryshim dërgon saktësisht të njëjtat të dhëna', async () => {
    const full = person({
      birthLastName: 'Marku',
      fatherName: 'Pal',
      llagap: 'Guri',
      nameVariants: ['Gjoka', 'Gjoni'],
      lifeStatus: 'DECEASED',
      birth: date(1898, { approximate: true }),
      birthPlace: 'Fshati',
      death: date(1971, { month: 3, day: 2 }),
      biography: 'Rreshti 1\nRreshti 2',
      personalHistory: 'Historia',
      notes: 'Shënim',
    });
    const html = render(
      <EditPerson tree={owned} profile={{ ...profileOf({}), person: full }} onReload={reload} />,
    );
    const { data, errors } = validate(personSchema, fieldsOf(html));
    expect(errors).toBeUndefined();

    rpc.mockResolvedValue({ data: 3, error: null, status: 200 });
    expect(await updatePerson('1', 'gjon', 3, data!)).toBeNull();
    expect(rpc.mock.calls).toEqual([
      [
        'update_person',
        {
          p_tree_id: '1',
          p_person_id: 'gjon',
          p_version: 3,
          p_first_name: 'Gjon',
          p_last_name: 'Kola',
          p_birth_last_name: 'Marku',
          p_father_name: 'Pal',
          p_llagap: 'Guri',
          p_name_variants: ['Gjoka', 'Gjoni'],
          p_gender: 'MALE',
          p_life_status: 'DECEASED',
          p_birth_year: 1898,
          p_birth_month: null,
          p_birth_day: null,
          p_birth_approximate: true,
          p_birth_place: 'Fshati',
          p_death_year: 1971,
          p_death_month: 3,
          p_death_day: 2,
          p_death_approximate: false,
          p_biography: 'Rreshti 1\nRreshti 2',
          p_personal_history: 'Historia',
          p_notes: 'Shënim',
        },
      ],
    ]);
  });

  test('një person i ri dërgon mungesat si null, dhe kthen ID-në', async () => {
    const fields = { ...fieldsOf(render(<NewPerson tree={owned} />)), firstName: 'Zef' };
    rpc.mockResolvedValue({ data: 'zef', error: null, status: 200 });

    expect(await createPerson('1', validate(personSchema, fields).data!)).toEqual({ data: 'zef' });
    expect(rpc.mock.calls[0]![0]).toBe('create_person');
    expect(rpc.mock.calls[0]![1]).toMatchObject({
      p_tree_id: '1',
      p_first_name: 'Zef',
      p_last_name: null,
      p_name_variants: [],
      p_gender: 'UNKNOWN',
      p_life_status: 'UNKNOWN',
      p_birth_year: null,
      p_birth_approximate: false,
      p_notes: null,
    });
  });

  test('kufizimi thërret set_restricted', async () => {
    rpc.mockResolvedValue({ data: 4, error: null, status: 200 });

    expect(await setRestricted('1', 'gjon', true)).toBeNull();
    expect(rpc.mock.calls).toEqual([
      ['set_restricted', { p_tree_id: '1', p_person_id: 'gjon', p_restricted: true }],
    ]);
  });
});

describe('ndryshimet e dikujt tjetër', () => {
  test('lexohen me autorin, kohën dhe fushat', async () => {
    const changes = [{ field: 'llagap', old: null, new: 'Guri' }];
    rpc.mockResolvedValue({
      data: [
        {
          id: 'c',
          item_type: 'PERSON',
          at: '2026-12-31T10:00:00+00:00',
          actor_name: 'Besa',
          changes,
        },
      ],
      error: null,
      status: 200,
    });

    expect(await readChangesSince('1', 'gjon', 3)).toEqual({
      data: [
        {
          id: 'c',
          itemType: 'PERSON',
          at: new Date('2026-12-31T10:00:00Z'),
          actorName: 'Besa',
          fields: changes,
        },
      ],
    });
    expect(rpc.mock.calls).toEqual([
      ['changes_since', { p_tree_id: '1', p_item_id: 'gjon', p_version: 3 }],
    ]);
  });

  test.each([
    ['llagap', null, 'Guri', 'Llagapi: bosh → Guri'],
    ['name', 'Gjoka', null, 'Varianti i emrit: Gjoka → bosh'],
    ['gender', 'UNKNOWN', 'MALE', 'Gjinia: Nuk dihet → Mashkull'],
    ['life_status', 'ALIVE', 'DECEASED', 'Statusi i jetës: Gjallë → Ka vdekur'],
    ['birth_year', 1950, 1951, 'Viti i lindjes: 1950 → 1951'],
    ['death_month', null, 3, 'Muaji i vdekjes: bosh → mars'],
    ['birth_approximate', false, true, 'Lindja e përafërt: jo → po'],
    ['restricted_by_owner', false, true, 'I kufizuar nga një pronar: jo → po'],
    ['notes', null, 'A & B {{field}}', 'Shënimet: bosh → A & B {{field}}'],
  ])('%s përshkruhet në shqip', (field, old, value, expected) => {
    expect(describeChange(i18next.t, 'PERSON', { field, old, new: value })).toBe(expected);
  });
});

describe('paralajmërimet', () => {
  const { warnings } = sq.persons;
  const today = new Date('2026-12-31T12:00:00Z');
  const relative = (firstName: string, birthYear: number | null): Person => ({
    ...person({ firstName, lastName: null }),
    birthYear,
  });
  const linked = (
    firstName: string,
    birthYear: number | null,
    type: LinkedPerson['type'] = 'GENETIC',
  ): LinkedPerson => ({
    person: relative(firstName, birthYear),
    linkId: firstName,
    version: 1,
    unionId: null,
    type,
    certainty: 'CONFIRMED',
  });
  const warn = (changes: Partial<PersonDetails>, relatives?: Partial<PersonProfile>) =>
    personWarnings(i18next.t, profileOf(changes, relatives), today);

  test.each<[string, PartialDate, PartialDate, boolean]>([
    ['vdekja një vit para', date(1950), date(1949), true],
    ['i njëjti vit', date(1950), date(1950), false],
    ['një muaj para', date(1950, { month: 5 }), date(1950, { month: 4 }), true],
    ['muaji i njërës nuk dihet', date(1950, { month: 5 }), date(1950), false],
    ['lindja e përafërt brenda 10 vjetëve', date(1950, { approximate: true }), date(1941), false],
    ['lindja e përafërt mbi 10 vjet', date(1950, { approximate: true }), date(1939), true],
  ])('vdekja para lindjes: %s', (_, birth, death, expected) => {
    const found = warn({ birth, death, lifeStatus: 'DECEASED' });
    expect(found.includes(warnings.deathBeforeBirth)).toBe(expected);
  });

  test('një prind më i ri se fëmija, nga të dyja anët. Njerku dhe birësuesi lejohen.', () => {
    const relatives = {
      parents: [linked('Pal', 1951), linked('Vera', 1920), linked('Ndue', 1960, 'STEP')],
      children: [linked('Ana', 1950), linked('Zef', 1975), linked('Kol', null)],
    };
    expect(warn({ birth: date(1950), viewerAccess: 'FULL' }, relatives)).toEqual([
      'Datat nuk përputhen: Gjon Kola nuk ka lindur pas prindit Pal.',
      'Datat nuk përputhen: Ana nuk ka lindur pas prindit Gjon Kola.',
    ]);
  });

  test('mbi 110 vjet sugjerohet "Ka vdekur"', () => {
    expect(warn({ birth: date(1915) })).toEqual([warnings.veryOld]);
    expect(warn({ birth: date(1915), lifeStatus: 'ALIVE' })).toEqual([warnings.veryOld]);
    expect(warn({ birth: date(1916) })).toEqual([]);
    expect(warn({ birth: date(1915), lifeStatus: 'DECEASED' })).toEqual([]);
  });

  test('më shumë se dy prindër te një person i maskuar', () => {
    const two = { parents: [linked('Pal', null), linked('Vera', null)] };
    const three = { parents: [...two.parents, linked('Mira', null, 'ADOPTIVE')] };

    expect(warn({}, three)).toEqual([warnings.manyParents]);
    expect(warn({ viewerAccess: 'PARTIAL' }, three)).toEqual([warnings.manyParents]);
    expect(warn({}, two)).toEqual([]);
    expect(warn({ viewerAccess: 'FULL' }, three)).toEqual([]);
    expect(warn({ restrictedByOwner: true }, three)).toEqual([]);
  });

  test('shikuesi nuk i sheh', () => {
    const profile = profileOf({ birth: date(1880), viewerAccess: null });

    expect(render(<PersonView tree={owned} profile={profile} />)).toContain(warnings.veryOld);
    expect(render(<PersonView tree={viewed} profile={profile} />)).not.toContain(warnings.veryOld);
  });
});
