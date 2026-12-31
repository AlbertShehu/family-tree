import { readdirSync, readFileSync } from 'node:fs';
import { describe, expect, test } from 'vitest';
import * as shared from './index';
import sq from './locales/sq.json';

const migrationsUrl = new URL('../../../supabase/migrations/', import.meta.url);
const migrations = readdirSync(migrationsUrl)
  .map((file) => readFileSync(new URL(file, migrationsUrl), 'utf8'))
  .join('\n');

/** Të gjithë çelësat e sq.json, me tekstet e tyre. */
function flatten(node: object, prefix = ''): [key: string, text: unknown][] {
  return Object.entries(node).flatMap(([name, value]) =>
    typeof value === 'object' && value !== null
      ? flatten(value, `${prefix}${name}.`)
      : [[`${prefix}${name}`, value] as [string, unknown]],
  );
}

const translations = new Map(flatten(sq));

describe('përkthimet', () => {
  test('asnjë tekst nuk është bosh', () => {
    const empty = [...translations].filter(([, text]) => typeof text !== 'string' || !text.trim());
    expect(empty).toEqual([]);
  });

  test('çdo gabim i skemave ka tekst, edhe kur mungojnë fushat', () => {
    const { emailFormSchema, setPasswordSchema, signInSchema } = shared;
    const { displayNameFormSchema, personSchema, profileSchema, treeSchema } = shared;
    const { linkSchema, unionSchema } = shared;
    const long = 'a'.repeat(200);

    const messages = [
      emailFormSchema,
      setPasswordSchema,
      signInSchema,
      displayNameFormSchema,
      personSchema,
      profileSchema,
      treeSchema,
      linkSchema,
      unionSchema,
    ].flatMap((schema) =>
      [
        {},
        { email: '', password: '', passwordConfirmation: '', displayName: '', name: '' },
        { email: 1, password: 1, passwordConfirmation: 1, displayName: 1, name: 1, language: 1 },
        { email: long, password: long, passwordConfirmation: long, displayName: long, name: long },
      ].flatMap((value) => schema.safeParse(value).error?.issues.map((issue) => issue.message)),
    );

    expect(messages.filter((key) => key !== undefined && !translations.has(key))).toEqual([]);
  });
});

describe('përputhja me databazën', () => {
  test('çdo kod gabimi i migrimeve njihet nga aplikacioni', () => {
    // Këto mbrojnë audit log-un dhe nuk i arrijnë kurrë përdoruesit
    const internal = ['audit_actor_unknown', 'audit_log_immutable'];

    const raised = [...migrations.matchAll(/raise exception '([a-z_]+)'/g)].map(
      ([, code]) => code!,
    );
    const expected = [...shared.apiErrorCodes, ...internal].sort();

    expect([...new Set(raised)].sort()).toEqual(expected);
  });

  test.each([
    ['display_name', shared.DISPLAY_NAME_MAX],
    ['name', shared.TREE_NAME_MAX],
    ['first_name', shared.PERSON_NAME_MAX],
    ['birth_place', shared.PERSON_PLACE_MAX],
    ['biography', shared.PERSON_TEXT_MAX],
  ])('kufiri i %s është i njëjtë me CHECK constraint-in', (column, max) => {
    const check = new RegExp(`char_length\\(${column}\\) between 1 and (\\d+)`).exec(migrations);
    expect(Number(check?.[1])).toBe(max);
  });

  test('gjuhët janë të njëjta me CHECK constraint-in', () => {
    const check = /check \(language in \(([^)]+)\)\)/.exec(migrations);
    expect(check?.[1]).toBe(shared.languages.map((language) => `'${language}'`).join(', '));
  });

  test('çdo rol i CHECK constraint-it ka një emër në shqip', () => {
    const check = /check \(role in \(([^)]+)\)\)/.exec(migrations);
    const names = Object.keys(sq.roles).map((role) => `'${role}'`);
    expect(check?.[1]).toBe(names.join(', '));
  });

  test.each([
    ['gender', sq.persons.genders],
    ['life_status', sq.persons.lifeStatuses],
    ['certainty', sq.persons.certainties],
    ['type', sq.persons.linkTypes],
    ['type', sq.persons.unionTypes],
  ])('çdo vlerë e %s ka një emër në shqip: %o', (column, names) => {
    const values = Object.keys(names).map((value) => `'${value}'`);
    expect(migrations).toContain(`check (${column} in (${values.join(', ')}))`);
  });
});
