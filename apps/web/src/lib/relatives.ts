import type { LinkForm, TranslationKey, UnionForm } from '@family-tree/shared';
import { type ApiResult, callApi } from './api.ts';
import {
  type LinkedPerson,
  type Partner,
  type Person,
  type PersonDetails,
  type PersonProfile,
  readTreePerson,
} from './persons.ts';
import { connectedSupabase } from './supabase.ts';
import type { Tree } from './trees.ts';

export const relations = ['parent', 'partner', 'child'] as const;
export type Relation = (typeof relations)[number];

const toError = ({ error }: ApiResult<unknown>): TranslationKey | null => error ?? null;

/** Gjeneratori i tipeve nuk e di që p_union_id pranon edhe null. */
const linkArgs = ({ type, certainty, unionId }: LinkForm) => ({
  p_type: type,
  p_certainty: certainty,
  p_union_id: unionId as string,
});

export const linkParent = async (
  treeId: string,
  parentId: string,
  childId: string,
  form: LinkForm,
) =>
  toError(
    await callApi(
      connectedSupabase().rpc('link_parent', {
        p_tree_id: treeId,
        p_parent_id: parentId,
        p_child_id: childId,
        ...linkArgs(form),
      }),
    ),
  );

export const updateLink = async (treeId: string, linkId: string, version: number, form: LinkForm) =>
  toError(
    await callApi(
      connectedSupabase().rpc('update_link', {
        p_tree_id: treeId,
        p_link_id: linkId,
        p_version: version,
        ...linkArgs(form),
      }),
    ),
  );

export const deleteLink = async (treeId: string, linkId: string, version: number) =>
  toError(
    await callApi(
      connectedSupabase().rpc('delete_link', {
        p_tree_id: treeId,
        p_link_id: linkId,
        p_version: version,
      }),
    ),
  );

export const createUnion = async (
  treeId: string,
  firstId: string,
  secondId: string,
  { type }: UnionForm,
) =>
  toError(
    await callApi(
      connectedSupabase().rpc('create_union', {
        p_tree_id: treeId,
        p_partner_1_id: firstId,
        p_partner_2_id: secondId,
        p_type: type,
      }),
    ),
  );

export const updateUnion = async (
  treeId: string,
  unionId: string,
  version: number,
  { type }: UnionForm,
) =>
  toError(
    await callApi(
      connectedSupabase().rpc('update_union', {
        p_tree_id: treeId,
        p_union_id: unionId,
        p_version: version,
        p_type: type,
      }),
    ),
  );

/** linkCount është numri që pa pronari. Kur ka ndryshuar, databaza e refuzon fshirjen. */
export const deleteUnion = async (
  treeId: string,
  unionId: string,
  version: number,
  linkCount: number,
) =>
  toError(
    await callApi(
      connectedSupabase().rpc('delete_union', {
        p_tree_id: treeId,
        p_union_id: unionId,
        p_version: version,
        p_link_count: linkCount,
      }),
    ),
  );

/**
 * Çifti që propozohet për një lidhje të re: ai i prindit me një prind tjetër që fëmija
 * e ka tashmë. Pa të, nuk propozohet asgjë, sepse nuk dihet nga cili çift është fëmija.
 */
export const suggestedUnion = (parent: PersonProfile, child: PersonProfile): string | null =>
  parent.partners.find(({ person }) =>
    child.parents.some((other) => other.person.id === person.id && other.type !== 'STEP'),
  )?.unionId ?? null;

export interface TreeLink {
  tree: Tree;
  /** Personi nga profili i të cilit u hap lidhja. */
  person: PersonDetails | null;
  link: LinkedPerson | null;
  parent: Person | null;
  child: Person | null;
  /** Çiftet e prindit, që të zgjidhet nga cili është fëmija. */
  unions: Partner[];
}

/** Një lidhje prind-fëmijë, nga profili i prindit ose i fëmijës. */
export async function readLink(
  treeId: string,
  personId: string,
  linkId: string,
): Promise<ApiResult<TreeLink>> {
  const { data, error } = await readTreePerson(treeId, personId);
  if (error) {
    return { error };
  }
  const { tree, profile } = data;
  const asChild = profile?.parents.find((one) => one.linkId === linkId);
  const link = asChild ?? profile?.children.find((one) => one.linkId === linkId);
  if (!profile || !link) {
    return {
      data: {
        tree,
        person: profile?.person ?? null,
        link: null,
        parent: null,
        child: null,
        unions: [],
      },
    };
  }

  const { person } = profile;
  if (!asChild) {
    const unions = profile.partners;
    return { data: { tree, person, link, parent: person, child: link.person, unions } };
  }
  const parent = await readTreePerson(treeId, link.person.id);
  if (parent.error) {
    return { error: parent.error };
  }
  const unions = parent.data.profile?.partners ?? [];
  return { data: { tree, person, link, parent: link.person, child: person, unions } };
}

export interface TreeUnion {
  tree: Tree;
  person: PersonDetails | null;
  partner: Partner | null;
  /** Lidhjet me fëmijët që e humbasin grupimin kur fshihet çifti, nga të dy partnerët. */
  linkCount: number;
}

export async function readUnion(
  treeId: string,
  personId: string,
  unionId: string,
): Promise<ApiResult<TreeUnion>> {
  const { data, error } = await readTreePerson(treeId, personId);
  if (error) {
    return { error };
  }
  const { tree, profile } = data;
  const partner = profile?.partners.find((one) => one.unionId === unionId);
  if (!profile || !partner) {
    return { data: { tree, person: profile?.person ?? null, partner: null, linkCount: 0 } };
  }

  const other = await readTreePerson(treeId, partner.person.id);
  if (other.error) {
    return { error: other.error };
  }
  const links = [...profile.children, ...(other.data.profile?.children ?? [])];
  const linkCount = links.filter((link) => link.unionId === unionId).length;
  return { data: { tree, person: profile.person, partner, linkCount } };
}
