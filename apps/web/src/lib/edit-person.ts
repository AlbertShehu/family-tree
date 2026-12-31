import type { Database, DateFields, PersonForm, TranslationKey } from '@family-tree/shared';
import { type ApiResult, callApi } from './api.ts';
import type { PersonDetails } from './persons.ts';
import { connectedSupabase } from './supabase.ts';
import { type Tree, writeRefusal } from './trees.ts';

type PersonArgs = Omit<Database['api']['Functions']['create_person']['Args'], 'p_tree_id'>;

const dateArgs = <Name extends 'birth' | 'death'>(name: Name, date: DateFields) => ({
  [`p_${name}_year`]: date.year,
  [`p_${name}_month`]: date.month,
  [`p_${name}_day`]: date.day,
  [`p_${name}_approximate`]: date.approximate,
});

/** Të gjitha fushat dërgohen gjithmonë, sepse databaza e refuzon një formular të paplotë. */
const toArgs = (form: PersonForm) =>
  ({
    p_first_name: form.firstName,
    p_last_name: form.lastName,
    p_birth_last_name: form.birthLastName,
    p_father_name: form.fatherName,
    p_llagap: form.llagap,
    p_name_variants: form.nameVariants,
    p_gender: form.gender,
    p_life_status: form.lifeStatus,
    ...dateArgs('birth', form.birth),
    p_birth_place: form.birthPlace,
    ...dateArgs('death', form.death),
    p_biography: form.biography,
    p_personal_history: form.personalHistory,
    p_notes: form.notes,
    // Gjeneratori i tipeve nuk e di që këto parametra pranojnë edhe null
  }) as unknown as PersonArgs;

/** Krijon personin dhe kthen ID-në e tij. */
export const createPerson = (treeId: string, form: PersonForm): Promise<ApiResult<string>> =>
  callApi(connectedSupabase().rpc('create_person', { p_tree_id: treeId, ...toArgs(form) }));

/**
 * Ruan vetëm kur personi e ka ende këtë version. Përndryshe kthen version_conflict
 * dhe nuk ndryshon asgjë (FR-18).
 */
export const updatePerson = async (
  treeId: string,
  personId: string,
  version: number,
  form: PersonForm,
): Promise<TranslationKey | null> =>
  (
    await callApi(
      connectedSupabase().rpc('update_person', {
        p_tree_id: treeId,
        p_person_id: personId,
        p_version: version,
        ...toArgs(form),
      }),
    )
  ).error ?? null;

export const setRestricted = async (
  treeId: string,
  personId: string,
  restricted: boolean,
): Promise<TranslationKey | null> =>
  (
    await callApi(
      connectedSupabase().rpc('set_restricted', {
        p_tree_id: treeId,
        p_person_id: personId,
        p_restricted: restricted,
      }),
    )
  ).error ?? null;

/** Pse nuk ndryshohet dot ky person, ose null kur lejohet. Kufizimi i operatorit e mbyll. */
export const personRefusal = (tree: Tree, person: PersonDetails): TranslationKey | null =>
  writeRefusal(tree) ?? (person.restrictedByOperator ? 'errors.person_restricted' : null);

/**
 * Pse nuk ndizet ose nuk fiket dot kufizimi. Ndezja lejohet edhe kur trungu është në pritje
 * të fshirjes, sepse vetëm sa mbron më shumë (K-05).
 */
export const restrictRefusal = (tree: Tree, person: PersonDetails): TranslationKey | null =>
  personRefusal(person.restrictedByOwner ? tree : { ...tree, deletionDueAt: null }, person);
