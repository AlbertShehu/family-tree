import type sq from './locales/sq.json';

type Leaves<T, Prefix extends string = ''> = {
  [K in keyof T & string]: T[K] extends string ? `${Prefix}${K}` : Leaves<T[K], `${Prefix}${K}.`>;
}[keyof T & string];

/** Çdo çelës që ekziston te sq.json, p.sh. "validation.email.invalid". */
export type TranslationKey = Leaves<typeof sq>;
