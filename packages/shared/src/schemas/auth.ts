import { message, z } from '../zod';

export const PASSWORD_MIN_CHARACTERS = 10;

// Supabase Auth përdor bcrypt dhe refuzon mbi 72 bajte, jo 72 karaktere: "ë" zë 2 bajte
export const PASSWORD_MAX_BYTES = 72;

export const emailSchema = z
  .string(message('validation.email.invalid'))
  .trim()
  .toLowerCase()
  .pipe(z.email(message('validation.email.invalid')));

/** Rregullat për një fjalëkalim të ri. Lejohet çdo karakter, edhe hapësirat. */
export const newPasswordSchema = z
  .string(message('validation.password.required'))
  .min(PASSWORD_MIN_CHARACTERS, message('validation.password.tooShort'))
  .refine(
    (password) => new TextEncoder().encode(password).length <= PASSWORD_MAX_BYTES,
    message('validation.password.tooLong'),
  );

const passwordsMatch = (form: { password: string; passwordConfirmation: string }) =>
  form.password === form.passwordConfirmation;

const mismatch = {
  ...message('validation.password.mismatch'),
  path: ['passwordConfirmation'],
};

const passwordFields = {
  password: newPasswordSchema,
  passwordConfirmation: z.string(message('validation.password.mismatch')),
};

export const signUpSchema = z
  .object({ email: emailSchema, ...passwordFields })
  .refine(passwordsMatch, mismatch);

export const resetPasswordSchema = z.object(passwordFields).refine(passwordsMatch, mismatch);

/** Te hyrja nuk kontrollohen rregullat e fjalëkalimit: vendos serveri nëse është i saktë. */
export const signInSchema = z.object({
  email: emailSchema,
  password: z
    .string(message('validation.password.required'))
    .min(1, message('validation.password.required')),
});

export const requestPasswordResetSchema = z.object({ email: emailSchema });
