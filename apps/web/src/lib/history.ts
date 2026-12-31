import type { Certainty, Gender, LifeStatus, LinkType, UnionType } from '@family-tree/shared';
import type sq from '@family-tree/shared/locales/sq.json';
import type { TFunction } from 'i18next';
import { type ApiResult, callApi } from './api.ts';
import { monthName } from './format-date.ts';
import { connectedSupabase } from './supabase.ts';

export interface FieldChange {
  field: string;
  old: unknown;
  new: unknown;
}

export interface Change {
  id: string;
  /** PERSON, NAME_VARIANT, LINK, UNION, TREE ose MEMBER. */
  itemType: string;
  at: Date;
  /** null kur e bëri sistemi, ose kur llogaria është fshirë. */
  actorName: string | null;
  fields: FieldChange[];
}

/** Çfarë ndryshoi te një rekord pas këtij versioni, më e reja e para (FR-18). */
export async function readChangesSince(
  treeId: string,
  itemId: string,
  version: number,
): Promise<ApiResult<Change[]>> {
  const { data, error } = await callApi(
    connectedSupabase().rpc('changes_since', {
      p_tree_id: treeId,
      p_item_id: itemId,
      p_version: version,
    }),
  );
  return error
    ? { error }
    : {
        data: data.map((row) => ({
          id: row.id,
          itemType: row.item_type,
          at: new Date(row.at),
          actorName: row.actor_name as string | null,
          fields: row.changes as unknown as FieldChange[],
        })),
      };
}

/** Emrat e fushave që i ka edhe profili. Të tjerat janë te history.fields. */
const profileFields = {
  first_name: 'firstName',
  last_name: 'lastName',
  birth_last_name: 'birthLastName',
  father_name: 'fatherName',
  llagap: 'llagap',
  gender: 'gender',
  life_status: 'lifeStatus',
  birth_place: 'birthPlace',
  biography: 'biography',
  personal_history: 'personalHistory',
} as const satisfies Record<string, keyof typeof sq.persons.fields>;

function fieldLabel(t: TFunction, field: string) {
  if (field in profileFields) {
    return t(`persons.fields.${profileFields[field as keyof typeof profileFields]}`);
  }
  return t(`history.fields.${field as keyof typeof sq.history.fields}`);
}

function fieldValue(t: TFunction, itemType: string, field: string, value: unknown): string {
  // Një ID nuk i thotë gjë askujt
  if (field === 'union_id') {
    return value ? t('history.aUnion') : t('history.noUnion');
  }
  if (value === null || value === undefined) {
    return t('history.empty');
  }
  if (typeof value === 'boolean') {
    return value ? t('history.yes') : t('history.no');
  }
  if (field === 'gender') {
    return t(`persons.genders.${value as Gender}`);
  }
  if (field === 'life_status') {
    return t(`persons.lifeStatuses.${value as LifeStatus}`);
  }
  if (field === 'certainty') {
    return t(`persons.certainties.${value as Certainty}`);
  }
  if (field === 'type') {
    return itemType === 'UNION'
      ? t(`persons.unionTypes.${value as UnionType}`)
      : t(`persons.linkTypes.${value as LinkType}`);
  }
  if (field.endsWith('_month')) {
    return monthName(t, Number(value));
  }
  return typeof value === 'string' ? value : JSON.stringify(value);
}

/** P.sh. "Llagapi: bosh → Guri". */
export const describeChange = (t: TFunction, itemType: string, change: FieldChange) =>
  t('history.change', {
    field: fieldLabel(t, change.field),
    old: fieldValue(t, itemType, change.field, change.old),
    new: fieldValue(t, itemType, change.field, change.new),
  });
