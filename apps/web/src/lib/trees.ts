import type { TranslationKey } from '@family-tree/shared';
import { type ApiResult, callApi } from './api.ts';
import { connectedSupabase } from './supabase.ts';

export type Role = 'OWNER' | 'VIEWER';

export interface Tree {
  id: string;
  name: string;
  role: Role;
  /** Data e fshirjes kur trungu është në pritje të saj. Atëherë është vetëm për lexim. */
  deletionDueAt: Date | null;
}

interface TreeRow {
  id: string;
  name: string;
  role: string;
  /** Gjeneratori i tipeve e quan gjithmonë string, por te trungjet aktive është null. */
  deletion_due_at: string | null;
}

export const toTree = (row: TreeRow): Tree => ({
  id: row.id,
  name: row.name,
  role: row.role as Role,
  deletionDueAt: row.deletion_due_at ? new Date(row.deletion_due_at) : null,
});

export async function readMyTrees(): Promise<ApiResult<Tree[]>> {
  const { data, error } = await callApi(connectedSupabase().rpc('my_trees'));
  return error ? { error } : { data: data.map(toTree) };
}

/**
 * Lexon një trung nga lista ime. Një trung i huaj, një që nuk ekziston dhe një adresë
 * e gabuar japin të njëjtin gabim, prandaj faqja nuk tregon nëse trungu ekziston.
 */
export async function readTree(id: string): Promise<ApiResult<Tree>> {
  const { data, error } = await readMyTrees();
  if (error) {
    return { error };
  }
  const tree = data.find((mine) => mine.id === id);
  return tree ? { data: tree } : { error: 'errors.tree_not_found' };
}

/** Krijon një trung ku jam pronar dhe kthen id-në e tij. */
export const createTree = (name: string): Promise<ApiResult<string>> =>
  callApi(connectedSupabase().rpc('create_tree', { p_name: name }));

export const renameTree = async (id: string, name: string): Promise<TranslationKey | null> =>
  (await callApi(connectedSupabase().rpc('rename_tree', { p_tree_id: id, p_name: name }))).error ??
  null;

/**
 * Pse nuk ndryshohet dot trungu ose një person i tij, ose null kur lejohet.
 * Shërben vetëm për faqen: mbrojtja e vërtetë është te funksionet e databazës.
 */
export function writeRefusal({ role, deletionDueAt }: Tree): TranslationKey | null {
  if (role !== 'OWNER') {
    return 'errors.not_owner';
  }
  return deletionDueAt ? 'errors.tree_read_only' : null;
}
