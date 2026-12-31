import type { TranslationKey } from '../translation-key';
import { message, z } from '../zod';

// Të njëjtët kufij si CHECK constraint-et e app.persons
export const PERSON_NAME_MAX = 100;
export const PERSON_PLACE_MAX = 200;
export const PERSON_TEXT_MAX = 10_000;
export const NAME_VARIANTS_MAX = 20;

export const genders = ['MALE', 'FEMALE', 'OTHER', 'UNKNOWN'] as const;
export type Gender = (typeof genders)[number];

export const lifeStatuses = ['ALIVE', 'DECEASED', 'UNKNOWN'] as const;
export type LifeStatus = (typeof lifeStatuses)[number];

/** Një datë ku mund të njihet vetëm viti, ose viti dhe muaji (FR-12). */
export interface DateFields {
  year: number | null;
  month: number | null;
  day: number | null;
  /** Vetëm kur njihet vetëm viti, dhe as ai me siguri. */
  approximate: boolean;
}

/** Një fushë bosh do të thotë që vlera nuk njihet. */
const text = (max: number) =>
  z
    .string(message('validation.person.tooLong'))
    .trim()
    .max(max, message('validation.person.tooLong'))
    .transform((value) => value || null);

const variants = z.string(message('validation.person.tooLong')).transform((value, context) => {
  const names = value
    .split(/[,\n]/)
    .map((name) => name.trim())
    .filter(Boolean);
  const unique = [...new Set(names)];

  if (unique.length > NAME_VARIANTS_MAX) {
    context.addIssue({ code: 'custom', message: 'validation.person.tooManyVariants' });
  } else if (unique.some((name) => name.length > PERSON_NAME_MAX)) {
    context.addIssue({ code: 'custom', message: 'validation.person.tooLong' });
  }
  return unique;
});

const digits = z.string(message('validation.person.date.invalid')).trim();

const checkbox = z.literal('on', message('validation.person.date.invalid')).optional();

/** NaN kur ka diçka tjetër përveç shifrave. */
const toNumber = (value: string) => {
  if (!value) {
    return null;
  }
  return /^\d{1,4}$/.test(value) ? Number(value) : NaN;
};

// Kalendari përsëritet çdo 400 vjet. Kështu shmangen vitet 0 deri 99, që Date i lexon si 19xx.
const daysInMonth = (year: number, month: number) =>
  new Date(Date.UTC(2000 + (year % 400), month, 0)).getUTCDate();

/** Pse nuk pranohet një datë, me të njëjtat rregulla si app.is_partial_date, ose null. */
function dateProblem(
  { year, month, day, approximate }: DateFields,
  today: Date,
): TranslationKey | null {
  if ([year, month, day].some((part) => Number.isNaN(part))) {
    return 'validation.person.date.invalid';
  }
  if (!year) {
    return year === 0 || month || day || approximate ? 'validation.person.date.needsYear' : null;
  }
  if (!month) {
    if (day !== null) {
      return 'validation.person.date.needsMonth';
    }
  } else if (approximate) {
    return 'validation.person.date.approximate';
  } else if (month > 12 || (day !== null && (day < 1 || day > daysInMonth(year, month)))) {
    return 'validation.person.date.invalid';
  }

  const start = new Date(today);
  start.setHours(0, 0, 0, 0);
  start.setFullYear(year, (month ?? 1) - 1, day ?? 1);
  return start > today ? 'validation.person.date.future' : null;
}

/** Formulari i një personi, siç vjen nga fushat: gjithçka është tekst. */
export const personSchema = z
  .object({
    firstName: text(PERSON_NAME_MAX),
    lastName: text(PERSON_NAME_MAX),
    birthLastName: text(PERSON_NAME_MAX),
    fatherName: text(PERSON_NAME_MAX),
    llagap: text(PERSON_NAME_MAX),
    nameVariants: variants,
    gender: z.enum(genders, message('validation.person.choose')),
    lifeStatus: z.enum(lifeStatuses, message('validation.person.choose')),
    birthYear: digits,
    birthMonth: digits,
    birthDay: digits,
    birthApproximate: checkbox,
    birthPlace: text(PERSON_PLACE_MAX),
    deathYear: digits,
    deathMonth: digits,
    deathDay: digits,
    deathApproximate: checkbox,
    biography: text(PERSON_TEXT_MAX),
    personalHistory: text(PERSON_TEXT_MAX),
    notes: text(PERSON_TEXT_MAX),
  })
  .transform((form, context) => {
    const refuse = (field: string, key: TranslationKey) =>
      context.addIssue({ code: 'custom', path: [field], message: key });
    const readDate = (name: 'birth' | 'death'): DateFields => {
      const date = {
        year: toNumber(form[`${name}Year`]),
        month: toNumber(form[`${name}Month`]),
        day: toNumber(form[`${name}Day`]),
        approximate: form[`${name}Approximate`] === 'on',
      };
      const problem = dateProblem(date, new Date());
      if (problem) {
        refuse(`${name}Year`, problem);
      }
      return date;
    };

    const { firstName, lastName, birthLastName, fatherName, llagap, nameVariants } = form;
    const { gender, lifeStatus, birthPlace, biography, personalHistory, notes } = form;
    if (!firstName && !lastName) {
      refuse('firstName', 'validation.person.nameRequired');
    }
    const birth = readDate('birth');
    const death = readDate('death');
    if (death.year && lifeStatus !== 'DECEASED') {
      refuse('lifeStatus', 'validation.person.deceasedRequired');
    }

    return {
      ...{ firstName, lastName, birthLastName, fatherName, llagap, nameVariants },
      ...{ gender, lifeStatus, birth, birthPlace, death, biography, personalHistory, notes },
    };
  });

export type PersonForm = z.infer<typeof personSchema>;
