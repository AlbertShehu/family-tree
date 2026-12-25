import { message, z } from '../zod';

/** I njëjti kufi si trees_name_check në databazë. */
export const TREE_NAME_MAX = 100;

export const treeNameSchema = z
  .string(message('validation.treeName.required'))
  .trim()
  .min(1, message('validation.treeName.required'))
  .max(TREE_NAME_MAX, message('validation.treeName.tooLong'));

export const treeSchema = z.object({ name: treeNameSchema });
