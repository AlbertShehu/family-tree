import { randomUUID } from 'node:crypto';
import { personForm } from './person-form';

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
  ['create_person', { p_tree_id: randomUUID(), ...personForm() }],
  [
    'update_person',
    { p_tree_id: randomUUID(), p_person_id: randomUUID(), p_version: 1, ...personForm() },
  ],
  [
    'delete_person',
    { p_tree_id: randomUUID(), p_person_id: randomUUID(), p_version: 1, p_connection_count: 0 },
  ],
  ['get_person', { p_tree_id: randomUUID(), p_person_id: randomUUID() }],
  ['get_tree', { p_tree_id: randomUUID(), p_person_id: randomUUID(), p_steps: 3 }],
  ['get_line', { p_tree_id: randomUUID(), p_person_id: randomUUID(), p_line: 'MALE' }],
  ['search_persons', { p_tree_id: randomUUID(), p_query: 'Gjon' }],
  ['list_persons', { p_tree_id: randomUUID() }],
  ['history', { p_tree_id: randomUUID() }],
  ['changes_since', { p_tree_id: randomUUID(), p_item_id: randomUUID(), p_version: 1 }],
  ['siblings', { p_tree_id: randomUUID(), p_person_id: randomUUID() }],
  ['restore_operation', { p_tree_id: randomUUID(), p_operation_id: randomUUID() }],
  ['restore_preview', { p_tree_id: randomUUID(), p_operation_id: randomUUID() }],
  ['trash', { p_tree_id: randomUUID() }],
  ['set_restricted', { p_tree_id: randomUUID(), p_person_id: randomUUID(), p_restricted: true }],
  [
    'create_union',
    {
      p_tree_id: randomUUID(),
      p_partner_1_id: randomUUID(),
      p_partner_2_id: randomUUID(),
      p_type: 'UNKNOWN',
    },
  ],
  [
    'update_union',
    { p_tree_id: randomUUID(), p_union_id: randomUUID(), p_version: 1, p_type: 'UNKNOWN' },
  ],
  [
    'delete_union',
    { p_tree_id: randomUUID(), p_union_id: randomUUID(), p_version: 1, p_link_count: 0 },
  ],
  [
    'link_parent',
    {
      p_tree_id: randomUUID(),
      p_parent_id: randomUUID(),
      p_child_id: randomUUID(),
      p_type: 'GENETIC',
      p_certainty: 'CONFIRMED',
      p_union_id: null,
    },
  ],
  [
    'update_link',
    {
      p_tree_id: randomUUID(),
      p_link_id: randomUUID(),
      p_version: 1,
      p_type: 'GENETIC',
      p_certainty: 'CONFIRMED',
      p_union_id: null,
    },
  ],
  ['delete_link', { p_tree_id: randomUUID(), p_link_id: randomUUID(), p_version: 1 }],
];
