import { describe, expect, test } from 'vitest';
import {
  displayNameSchema,
  emailSchema,
  newPasswordSchema,
  profileSchema,
  setPasswordSchema,
  signInSchema,
  treeNameSchema,
  validate,
} from './index';

/** Mesazhi i parë i gabimit, ose null kur vlera pranohet. */
function firstError(schema: typeof newPasswordSchema | typeof emailSchema, value: unknown) {
  return schema.safeParse(value).error?.issues[0]?.message ?? null;
}

describe('emaili', () => {
  test('pastrohet nga hapësirat dhe shkronjat e mëdha', () => {
    expect(emailSchema.parse('  Agim@Example.TEST ')).toBe('agim@example.test');
  });

  test.each(['', '   ', 'agim', 'agim@', '@example.test'])('refuzohet: "%s"', (email) => {
    expect(firstError(emailSchema, email)).toBe('validation.email.invalid');
  });
});

describe('fjalëkalimi i ri', () => {
  test.each([
    ['10 karaktere', 'a'.repeat(10)],
    ['10 shkronja ë', 'ë'.repeat(10)],
    ['fjali me hapësira, pa numër dhe pa simbol', ' gjyshi kishte një mulli '],
    ['72 bajte', 'a'.repeat(72)],
    ['36 shkronja ë, pra 72 bajte', 'ë'.repeat(36)],
  ])('pranohet: %s', (_, password) => {
    // Hapësirat nuk hiqen, sepse janë pjesë e fjalëkalimit
    expect(newPasswordSchema.parse(password)).toBe(password);
  });

  test.each([
    ['9 karaktere', 'a'.repeat(9), 'validation.password.tooShort'],
    ['5 emoji', '😀'.repeat(5), 'validation.password.tooShort'],
    ['73 bajte', 'a'.repeat(73), 'validation.password.tooLong'],
    ['37 shkronja ë, pra 74 bajte', 'ë'.repeat(37), 'validation.password.tooLong'],
  ])('refuzohet: %s', (_, password, error) => {
    expect(firstError(newPasswordSchema, password)).toBe(error);
  });

  test('konfirmimi duhet të përputhet', () => {
    const passwords = { password: 'gjysma e mollës', passwordConfirmation: 'gjysma e dardhës' };

    expect(validate(setPasswordSchema, passwords)).toEqual({
      errors: { passwordConfirmation: 'validation.password.mismatch' },
    });
  });

  test('te hyrja pranohet edhe një fjalëkalim i shkurtër', () => {
    const form = { email: 'agim@example.test', password: 'shkurt' };
    expect(signInSchema.parse(form)).toEqual(form);
  });
});

describe('profili dhe trungu', () => {
  test('emrat pastrohen nga hapësirat anash', () => {
    expect(displayNameSchema.parse('  Agim ')).toBe('Agim');
    expect(treeNameSchema.parse('  Familja ')).toBe('Familja');
  });

  test('emri bosh refuzohet', () => {
    expect(firstError(displayNameSchema, '   ')).toBe('validation.displayName.required');
    expect(firstError(treeNameSchema, '   ')).toBe('validation.treeName.required');
  });

  test('deklarata 18+ duhet të jetë e zgjedhur', () => {
    const profile = { displayName: 'Agim', language: 'sq', confirmsAge: false };
    expect(profileSchema.safeParse(profile).error?.issues).toMatchObject([
      { path: ['confirmsAge'], message: 'validation.age.required' },
    ]);
  });
});

describe('kontrolli i një formulari', () => {
  test('kthen të dhënat e pastruara', () => {
    const form = { email: ' Agim@Example.test ', password: 'shkurt' };
    expect(validate(signInSchema, form)).toEqual({
      data: { email: 'agim@example.test', password: 'shkurt' },
    });
  });

  test('kthen vetëm gabimin e parë për çdo fushë', () => {
    expect(validate(signInSchema, { email: '', password: '' })).toEqual({
      errors: { email: 'validation.email.invalid', password: 'validation.password.required' },
    });
  });
});
