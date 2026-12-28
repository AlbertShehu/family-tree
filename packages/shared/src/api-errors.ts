import type { TranslationKey } from './translation-key';

/** Kodet që kthejnë funksionet e api. Çdo kod ka një tekst te "errors" në sq.json. */
export const apiErrorCodes = [
  'not_authenticated',
  'profile_exists',
  'profile_not_found',
  'invalid_display_name',
  'invalid_language',
  'age_not_confirmed',
  'tree_not_found',
  'invalid_tree_name',
  'tree_read_only',
  'owner_limit',
  'not_owner',
  'last_owner',
  'member_not_found',
  'target_is_owner',
  'person_not_found',
  'person_in_trash',
  'person_restricted',
  'relative_restricted',
  'version_conflict',
  'invalid_person_name',
  'invalid_person_date',
  'invalid_person_data',
  'too_many_variants',
  'union_not_found',
  'union_in_trash',
  'union_exists',
  'invalid_union_data',
  'union_child_restricted',
  'link_not_found',
  'link_in_trash',
  'link_exists',
  'link_cycle',
  'link_union_mismatch',
  'invalid_link_data',
  'operation_not_found',
  'operation_restored',
  'busy_retry',
] as const;

export type ApiErrorCode = (typeof apiErrorCodes)[number];

const isApiErrorCode = (code: string): code is ApiErrorCode =>
  (apiErrorCodes as readonly string[]).includes(code);

/** Kthen çelësin e përkthimit për një gabim të api. Çdo gabim i papritur bëhet "unknown". */
export function apiErrorKey(code: string): TranslationKey {
  return isApiErrorCode(code) ? `errors.${code}` : 'errors.unknown';
}
