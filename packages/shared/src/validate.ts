import type { TranslationKey } from './translation-key';
import type { z } from './zod';

export type FieldErrors = Partial<Record<string, TranslationKey>>;

/** Kontrollon një formular. Çdo fushë merr vetëm gabimin e parë. */
export function validate<T>(
  schema: z.ZodType<T>,
  form: unknown,
): { data: T; errors?: undefined } | { data?: undefined; errors: FieldErrors } {
  const result = schema.safeParse(form);
  if (result.success) {
    return { data: result.data };
  }

  const errors: FieldErrors = {};
  for (const issue of result.error.issues) {
    // Mesazhet e skemave janë gjithmonë çelësa përkthimi, shih message() te zod.ts
    errors[String(issue.path[0])] ??= issue.message as TranslationKey;
  }
  return { errors };
}
