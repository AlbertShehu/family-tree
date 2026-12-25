import type { TranslationKey } from '@family-tree/shared';
import { type ApiResult, callApi } from './api.ts';
import { connectedSupabase } from './supabase.ts';
import { readTree, type Role, type Tree } from './trees.ts';

export interface Member {
  userId: string;
  name: string;
  role: Role;
  joinedAt: Date;
}

export interface TreeMembers {
  tree: Tree;
  members: Member[];
}

/** Trungu dhe anëtarët e tij, pronarët të parët. Pa qasje kthen gabimin e readTree. */
export async function readTreeMembers(treeId: string): Promise<ApiResult<TreeMembers>> {
  // Një adresë e gabuar ndalet te readTree dhe nuk arrin te list_members
  const { data: tree, error: treeError } = await readTree(treeId);
  if (treeError) {
    return { error: treeError };
  }

  const { data, error } = await callApi(
    connectedSupabase().rpc('list_members', { p_tree_id: treeId }),
  );
  if (error) {
    return { error };
  }

  const members = data.map((row) => ({
    userId: row.user_id,
    name: row.display_name,
    role: row.role as Role,
    joinedAt: new Date(row.joined_at),
  }));
  return { data: { tree, members } };
}

export const revokeViewer = async (
  treeId: string,
  userId: string,
): Promise<TranslationKey | null> =>
  (
    await callApi(
      connectedSupabase().rpc('revoke_viewer', { p_tree_id: treeId, p_user_id: userId }),
    )
  ).error ?? null;

/**
 * Pse nuk hiqet dot një anëtar, ose null kur lejohet. Shërben vetëm për faqen:
 * mbrojtja e vërtetë është te revoke_viewer. Lejohet edhe në pritje të fshirjes (FR-84).
 */
export function removeRefusal(tree: Tree, member: Member | undefined): TranslationKey | null {
  if (tree.role !== 'OWNER') {
    return 'errors.not_owner';
  }
  if (!member) {
    return 'errors.member_not_found';
  }
  return member.role === 'OWNER' ? 'errors.target_is_owner' : null;
}
