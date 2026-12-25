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

/** Krijon një trung ku jam pronar dhe kthen id-në e tij. */
export const createTree = (name: string): Promise<ApiResult<string>> =>
  callApi(connectedSupabase().rpc('create_tree', { p_name: name }));
