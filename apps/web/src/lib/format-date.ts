import type sq from '@family-tree/shared/locales/sq.json';
import type { TFunction } from 'i18next';

type Month = keyof typeof sq.date.months;

/**
 * Data me emrin e muajit, në orën e pajisjes. Muajt vijnë nga përkthimet,
 * sepse Chrome nuk e njeh shqipen te Intl dhe i shkruan në gjuhën e vet.
 */
export const formatDate = (t: TFunction, date: Date) =>
  t('date.long', {
    day: date.getDate(),
    month: t(`date.months.${String(date.getMonth() + 1) as Month}`),
    year: date.getFullYear(),
  });
