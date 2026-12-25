import { randomUUID } from 'node:crypto';

/** Të gjitha funksionet e api, me argumente të vlefshme. Çdo funksion i ri shtohet këtu. */
export const apiFunctions: [name: string, args: Record<string, unknown>][] = [
  ['my_profile', {}],
  ['complete_profile', { p_display_name: 'X', p_language: 'sq', p_confirms_age: true }],
  ['update_display_name', { p_display_name: 'X' }],
  ['update_language', { p_language: 'sq' }],
  ['my_trees', {}],
  ['create_tree', { p_name: 'X' }],
  ['rename_tree', { p_tree_id: randomUUID(), p_name: 'X' }],
  ['list_members', { p_tree_id: randomUUID() }],
  ['leave_tree', { p_tree_id: randomUUID() }],
  ['downgrade_self', { p_tree_id: randomUUID() }],
  ['revoke_viewer', { p_tree_id: randomUUID(), p_user_id: randomUUID() }],
];
