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

/** Regjistrimi dhe kërkesa për një fjalëkalim të ri: vetëm emaili. */
export const emailFormSchema = z.object({ email: emailSchema });

/** Vendosja e fjalëkalimit pasi hapet linku i emailit. */
export const setPasswordSchema = z
  .object({
    password: newPasswordSchema,
    passwordConfirmation: z.string(message('validation.password.mismatch')),
  })
  .refine((form) => form.password === form.passwordConfirmation, {
    ...message('validation.password.mismatch'),
    path: ['passwordConfirmation'],
  });

/** Te hyrja nuk kontrollohen rregullat e fjalëkalimit: vendos serveri nëse është i saktë. */
export const signInSchema = z.object({
  email: emailSchema,
  password: z
    .string(message('validation.password.required'))
    .min(1, message('validation.password.required')),
});
