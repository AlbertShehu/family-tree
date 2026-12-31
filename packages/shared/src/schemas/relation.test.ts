import { expect, test } from 'vitest';
import { validate } from '../validate';
import { linkSchema, unionSchema } from './relation';

test('lidhja: çifti është opsional, dhe një zgjedhje bosh do të thotë pa çift', () => {
  const form = { type: 'ADOPTIVE', certainty: 'POSSIBLE' };

  expect(validate(linkSchema, form).data).toEqual({ ...form, unionId: null });
  expect(validate(linkSchema, { ...form, unionId: '' }).data).toEqual({ ...form, unionId: null });
  expect(validate(linkSchema, { ...form, unionId: 'u' }).data).toEqual({ ...form, unionId: 'u' });
});

test('lloji i lidhjes zgjidhet gjithmonë me vetëdije', () => {
  expect(validate(linkSchema, { type: '', certainty: 'CONFIRMED' }).errors).toEqual({
    type: 'validation.relation.linkType',
  });
});

test('një vlerë jashtë listës refuzohet', () => {
  expect(validate(linkSchema, { type: 'STEP', certainty: 'SURE' }).errors).toEqual({
    certainty: 'validation.relation.choose',
  });
  expect(validate(unionSchema, { type: 'FRIENDS' }).errors).toEqual({
    type: 'validation.relation.choose',
  });
  expect(validate(unionSchema, { type: 'UNKNOWN' }).data).toEqual({ type: 'UNKNOWN' });
});
