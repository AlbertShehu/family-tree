import type sq from '@family-tree/shared/locales/sq.json';
import type { TFunction } from 'i18next';

type Month = keyof typeof sq.date.months;

/**
 * Emri i një muaji, 1 deri 12. Vjen nga përkthimet, sepse Chrome nuk e njeh shqipen
 * te Intl dhe i shkruan muajt në gjuhën e vet.
 */
export const monthName = (t: TFunction, month: number) =>
  t(`date.months.${String(month) as Month}`);

/** Data me emrin e muajit, në orën e pajisjes. */
export const formatDate = (t: TFunction, date: Date) =>
  t('date.long', {
    day: date.getDate(),
    month: monthName(t, date.getMonth() + 1),
    year: date.getFullYear(),
  });
