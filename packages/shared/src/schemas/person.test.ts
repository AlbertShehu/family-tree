import { describe, expect, test } from 'vitest';
import { validate } from '../validate';
import { personSchema } from './person';

/** Fushat e formularit, siç i jep FormData: të gjitha tekst, kutitë vetëm kur janë shënuar. */
const form = (changes: Record<string, string> = {}) => ({
  firstName: 'Gjon',
  lastName: 'Kola',
  birthLastName: '',
  fatherName: '',
  llagap: '',
  nameVariants: '',
  gender: 'UNKNOWN',
  lifeStatus: 'UNKNOWN',
  birthYear: '',
  birthMonth: '',
  birthDay: '',
  birthPlace: '',
  deathYear: '',
  deathMonth: '',
  deathDay: '',
  biography: '',
  personalHistory: '',
  notes: '',
  ...changes,
});
const errors = (changes: Record<string, string>) => validate(personSchema, form(changes)).errors;

const noDate = { year: null, month: null, day: null, approximate: false };

test('një fushë bosh bëhet null, dhe hapësirat hiqen', () => {
  expect(validate(personSchema, form({ firstName: '  Gjon ', llagap: '   ' })).data).toEqual({
    firstName: 'Gjon',
    lastName: 'Kola',
    birthLastName: null,
    fatherName: null,
    llagap: null,
    nameVariants: [],
    gender: 'UNKNOWN',
    lifeStatus: 'UNKNOWN',
    birth: noDate,
    birthPlace: null,
    death: noDate,
    biography: null,
    personalHistory: null,
    notes: null,
  });
});

test('mjafton njëri nga emrat', () => {
  expect(errors({ firstName: '' })).toBeUndefined();
  expect(errors({ lastName: '' })).toBeUndefined();
  expect(errors({ firstName: ' ', lastName: '' })).toEqual({
    firstName: 'validation.person.nameRequired',
  });
});

test('variantet ndahen me presje ose me rresht të ri, pa dyfishime', () => {
  const read = (nameVariants: string) =>
    validate(personSchema, form({ nameVariants })).data?.nameVariants;

  expect(read(' Gjoni, Gjoka\nGjoni,,')).toEqual(['Gjoni', 'Gjoka']);
  expect(errors({ nameVariants: Array.from({ length: 21 }, (_, nr) => nr).join() })).toEqual({
    nameVariants: 'validation.person.tooManyVariants',
  });
  expect(errors({ nameVariants: 'a'.repeat(101) })).toEqual({
    nameVariants: 'validation.person.tooLong',
  });
});

describe('datat', () => {
  test.each([
    ['vetëm viti', { birthYear: '1926' }, { ...noDate, year: 1926 }],
    ['viti dhe muaji', { birthYear: '1926', birthMonth: '5' }, { ...noDate, year: 1926, month: 5 }],
    [
      '29 shkurt në një vit të brishtë',
      { birthYear: '2024', birthMonth: '2', birthDay: '29' },
      { year: 2024, month: 2, day: 29, approximate: false },
    ],
    [
      'rreth një viti',
      { birthYear: '1880', birthApproximate: 'on' },
      { ...noDate, year: 1880, approximate: true },
    ],
    ['një vit i hershëm', { birthYear: '87' }, { ...noDate, year: 87 }],
  ])('pranohet %s', (_, changes, expected) => {
    const result = validate(personSchema, form(changes));
    expect(result.errors).toBeUndefined();
    expect(result.data?.birth).toEqual(expected);
  });

  const nextYear = String(new Date().getFullYear() + 1);

  test.each([
    ['muaj pa vit', { birthMonth: '5' }, 'needsYear'],
    ['"rreth" pa vit', { birthApproximate: 'on' }, 'needsYear'],
    ['viti 0', { birthYear: '0' }, 'needsYear'],
    ['ditë pa muaj', { birthYear: '1926', birthDay: '5' }, 'needsMonth'],
    ['30 shkurt', { birthYear: '1926', birthMonth: '2', birthDay: '30' }, 'invalid'],
    ['29 shkurt jo i brishtë', { birthYear: '1900', birthMonth: '2', birthDay: '29' }, 'invalid'],
    ['dita 0', { birthYear: '1926', birthMonth: '2', birthDay: '0' }, 'invalid'],
    ['shkronja', { birthYear: 'rreth 1900' }, 'invalid'],
    ['presje', { birthYear: '1926,5' }, 'invalid'],
    ['minus', { birthYear: '-5' }, 'invalid'],
    [
      '"rreth" me muaj',
      { birthYear: '1926', birthMonth: '5', birthApproximate: 'on' },
      'approximate',
    ],
    ['e ardhmja', { birthYear: nextYear }, 'future'],
  ])('refuzohet %s', (_, changes, key) => {
    expect(errors(changes)).toEqual({ birthYear: `validation.person.date.${key}` });
  });

  test('sot pranohet, nesër jo', () => {
    const fields = (offset: number) => {
      const date = new Date();
      date.setDate(date.getDate() + offset);
      return {
        birthYear: String(date.getFullYear()),
        birthMonth: String(date.getMonth() + 1),
        birthDay: String(date.getDate()),
      };
    };

    expect(errors(fields(0))).toBeUndefined();
    expect(errors(fields(1))).toEqual({ birthYear: 'validation.person.date.future' });
  });

  test('një datë vdekjeje kërkon statusin "Ka vdekur"', () => {
    expect(errors({ deathYear: '1990' })).toEqual({
      lifeStatus: 'validation.person.deceasedRequired',
    });
    expect(errors({ deathYear: '1990', lifeStatus: 'DECEASED' })).toBeUndefined();
    expect(errors({ lifeStatus: 'DECEASED' })).toBeUndefined();
  });
});
