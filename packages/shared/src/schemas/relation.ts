import { message, z } from '../zod';

export const linkTypes = ['GENETIC', 'GESTATIONAL', 'ADOPTIVE', 'STEP'] as const;
export type LinkType = (typeof linkTypes)[number];

export const certainties = ['CONFIRMED', 'POSSIBLE', 'CONTESTED'] as const;
export type Certainty = (typeof certainties)[number];

export const unionTypes = ['MARRIAGE', 'PARTNERSHIP', 'UNKNOWN'] as const;
export type UnionType = (typeof unionTypes)[number];

/** Lidhja prind-fëmijë. unionId mungon kur prindi nuk ka partner, ose kur nuk grupohet. */
export const linkSchema = z.object({
  type: z.enum(linkTypes, message('validation.relation.linkType')),
  certainty: z.enum(certainties, message('validation.relation.choose')),
  unionId: z
    .string(message('validation.relation.choose'))
    .optional()
    .transform((id) => id || null),
});
export type LinkForm = z.infer<typeof linkSchema>;

export const unionSchema = z.object({
  type: z.enum(unionTypes, message('validation.relation.choose')),
});
export type UnionForm = z.infer<typeof unionSchema>;
