import type { Certainty, Gender, LifeStatus, LinkType, UnionType } from '@family-tree/shared';
import { type ApiResult, callApi } from './api.ts';
import type { PartialDate } from './partial-date.ts';
import { connectedSupabase } from './supabase.ts';
import { readTree, type Tree } from './trees.ts';

/** Sa persona kthen list_persons për faqe. */
export const PAGE_SIZE = 50;

/** Një person te një listë. Një vlerë null mungon, ose përdoruesi nuk e sheh dot. */
export interface Person {
  id: string;
  firstName: string | null;
  lastName: string | null;
  birthLastName: string | null;
  fatherName: string | null;
  llagap: string | null;
  gender: Gender | null;
  birthYear: number | null;
  deathYear: number | null;
}

export interface PersonDetails extends Person {
  /** Vetëm për pronarin. Me të, një ruajtje nuk e mbishkruan ndryshimin e dikujt tjetër. */
  version: number | null;
  nameVariants: string[];
  lifeStatus: LifeStatus | null;
  birth: PartialDate | null;
  birthPlace: string | null;
  death: PartialDate | null;
  biography: string | null;
  personalHistory: string | null;
  notes: string | null;
  restrictedByOwner: boolean;
  restrictedByOperator: boolean;
  /** Vetëm për pronarin: sa shohin shikuesit nga ky person. */
  viewerAccess: 'FULL' | 'PARTIAL' | 'MINIMAL' | null;
  /** Vetëm për shikuesin: disa të dhëna, ose lidhjet me prindërit, janë të fshehura. */
  isMasked: boolean;
  areParentsHidden: boolean;
}

/** Një prind ose fëmijë. Lloji dhe siguria janë null kur përdoruesi nuk i sheh dot. */
export interface LinkedPerson {
  person: Person;
  linkId: string;
  /** Vetëm për pronarin. */
  version: number | null;
  type: LinkType | null;
  certainty: Certainty | null;
  /** Çifti nga i cili është fëmija. Mund të jetë edhe një çift në kosh. */
  unionId: string | null;
}

export interface Partner {
  person: Person;
  unionId: string;
  /** Vetëm për pronarin. */
  version: number | null;
  type: UnionType | null;
}

export interface PersonProfile {
  person: PersonDetails;
  parents: LinkedPerson[];
  partners: Partner[];
  children: LinkedPerson[];
  siblings: Person[];
  /** Kanë një prind të përbashkët, por një lidhje e fshehur nuk lejon ta konfirmojmë. */
  possibleSiblings: Person[];
}

/** Rreshti i një personi. get_person dhe siblings nuk i kthejnë të gjitha fushat e emrit. */
interface PersonRow {
  first_name: string | null;
  last_name: string | null;
  birth_last_name?: string | null;
  father_name?: string | null;
  llagap?: string | null;
  gender: string | null;
  birth_year: number | null;
  death_year: number | null;
}

interface PersonDetailsRow extends PersonRow {
  id: string;
  version: number | null;
  name_variants: string[] | null;
  life_status: string | null;
  birth_month: number | null;
  birth_day: number | null;
  birth_approximate: boolean | null;
  birth_place: string | null;
  death_month: number | null;
  death_day: number | null;
  death_approximate: boolean | null;
  biography: string | null;
  personal_history: string | null;
  notes: string | null;
  restricted_by_owner: boolean | null;
  restricted_by_operator: boolean | null;
  viewer_access: string | null;
  is_masked: boolean;
  are_parents_hidden: boolean;
}

interface RelativeRow<Connection> {
  person: PersonRow & { id: string };
  connection: Connection;
}

type LinkRow = RelativeRow<{
  id: string;
  version: number | null;
  type: string | null;
  certainty: string | null;
  union_id: string | null;
}>;

/** Çfarë kthen get_person. Gjeneratori i tipeve e njeh vetëm si Json. */
interface ProfileRow {
  person: PersonDetailsRow;
  parents: LinkRow[];
  children: LinkRow[];
  partners: RelativeRow<{ id: string; version: number | null; type: string | null }>[];
}

const toPerson = (id: string, row: PersonRow): Person => ({
  id,
  firstName: row.first_name,
  lastName: row.last_name,
  birthLastName: row.birth_last_name ?? null,
  fatherName: row.father_name ?? null,
  llagap: row.llagap ?? null,
  gender: row.gender as Gender | null,
  birthYear: row.birth_year,
  deathYear: row.death_year,
});

const toDate = (
  year: number | null,
  month: number | null,
  day: number | null,
  approximate: boolean | null,
): PartialDate | null => (year ? { year, month, day, approximate: approximate ?? false } : null);

const toDetails = (row: PersonDetailsRow): PersonDetails => ({
  ...toPerson(row.id, row),
  version: row.version,
  nameVariants: row.name_variants ?? [],
  lifeStatus: row.life_status as LifeStatus | null,
  birth: toDate(row.birth_year, row.birth_month, row.birth_day, row.birth_approximate),
  birthPlace: row.birth_place,
  death: toDate(row.death_year, row.death_month, row.death_day, row.death_approximate),
  biography: row.biography,
  personalHistory: row.personal_history,
  notes: row.notes,
  restrictedByOwner: row.restricted_by_owner ?? false,
  restrictedByOperator: row.restricted_by_operator ?? false,
  viewerAccess: row.viewer_access as PersonDetails['viewerAccess'],
  isMasked: row.is_masked,
  areParentsHidden: row.are_parents_hidden,
});

const toLinked = ({ person, connection }: LinkRow): LinkedPerson => ({
  person: toPerson(person.id, person),
  linkId: connection.id,
  version: connection.version,
  type: connection.type as LinkType | null,
  certainty: connection.certainty as Certainty | null,
  unionId: connection.union_id,
});

/** Më i vjetri i pari. Kush nuk ka vit del në fund, në renditjen që dha databaza. */
const byBirthYear = (a: LinkedPerson, b: LinkedPerson) =>
  (a.person.birthYear ?? 9999) - (b.person.birthYear ?? 9999);

const toPersons = (rows: (PersonRow & { person_id: string })[]) =>
  rows.map((row) => toPerson(row.person_id, row));

/** Një faqe e listës, sipas alfabetit. Faqja tjetër fillon pas personit të fundit. */
export async function listPersons(treeId: string, after?: Person): Promise<ApiResult<Person[]>> {
  const { data, error } = await callApi(
    connectedSupabase().rpc('list_persons', {
      p_tree_id: treeId,
      ...(after && {
        p_after_id: after.id,
        // Një emër që mungon nuk dërgohet. Databaza e lexon si bosh.
        ...(after.lastName && { p_after_last_name: after.lastName }),
        ...(after.firstName && { p_after_first_name: after.firstName }),
      }),
    }),
  );
  return error ? { error } : { data: toPersons(data) };
}

export async function searchPersons(treeId: string, query: string): Promise<ApiResult<Person[]>> {
  const { data, error } = await callApi(
    connectedSupabase().rpc('search_persons', { p_tree_id: treeId, p_query: query }),
  );
  return error ? { error } : { data: toPersons(data) };
}

export interface TreePersons {
  tree: Tree;
  persons: Person[];
}

/** Trungu dhe faqja e parë e listës. */
export async function readTreePersons(treeId: string): Promise<ApiResult<TreePersons>> {
  const { data: tree, error: treeError } = await readTree(treeId);
  if (treeError) {
    return { error: treeError };
  }

  const { data: persons, error } = await listPersons(treeId);
  return error ? { error } : { data: { tree, persons } };
}

export interface TreePerson {
  tree: Tree;
  /** null kur personi nuk ekziston, është në kosh ose adresa është e gabuar. */
  profile: PersonProfile | null;
}

const UUID = /^[\da-f]{8}(-[\da-f]{4}){3}-[\da-f]{12}$/i;

export async function readTreePerson(
  treeId: string,
  personId: string,
): Promise<ApiResult<TreePerson>> {
  const { data: tree, error: treeError } = await readTree(treeId);
  if (treeError) {
    return { error: treeError };
  }
  if (!UUID.test(personId)) {
    return { data: { tree, profile: null } };
  }

  const args = { p_tree_id: treeId, p_person_id: personId };
  const [profile, siblings] = await Promise.all([
    callApi(connectedSupabase().rpc('get_person', args)),
    callApi(connectedSupabase().rpc('siblings', args)),
  ]);
  if (profile.error) {
    return { error: profile.error };
  }
  if (siblings.error) {
    return { error: siblings.error };
  }

  const row = profile.data as unknown as ProfileRow | null;
  if (!row) {
    return { data: { tree, profile: null } };
  }
  return {
    data: {
      tree,
      profile: {
        person: toDetails(row.person),
        parents: row.parents.map(toLinked),
        partners: row.partners.map(({ person, connection }) => ({
          person: toPerson(person.id, person),
          unionId: connection.id,
          version: connection.version,
          type: connection.type as UnionType | null,
        })),
        children: row.children.map(toLinked).sort(byBirthYear),
        siblings: toPersons(siblings.data.filter(({ relation }) => relation === 'CONFIRMED')),
        possibleSiblings: toPersons(
          siblings.data.filter(({ relation }) => relation !== 'CONFIRMED'),
        ),
      },
    },
  };
}

export const fullName = ({ firstName, lastName }: Pick<Person, 'firstName' | 'lastName'>) =>
  [firstName, lastName].filter(Boolean).join(' ');
