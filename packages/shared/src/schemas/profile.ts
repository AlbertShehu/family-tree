import { message, z } from '../zod';

export const languages = ['sq', 'de', 'en'] as const;
export type Language = (typeof languages)[number];

/** I njëjti kufi si profiles_display_name_check në databazë. */
export const DISPLAY_NAME_MAX = 80;

export const displayNameSchema = z
  .string(message('validation.displayName.required'))
  .trim()
  .min(1, message('validation.displayName.required'))
  .max(DISPLAY_NAME_MAX, message('validation.displayName.tooLong'));

export const displayNameFormSchema = z.object({ displayName: displayNameSchema });

export const languageSchema = z.enum(languages, message('validation.language.invalid'));

export const profileSchema = z.object({
  displayName: displayNameSchema,
  language: languageSchema,
  confirmsAge: z.literal(true, message('validation.age.required')),
});
