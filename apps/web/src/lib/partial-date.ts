import type { TFunction } from 'i18next';
import { monthName } from './format-date.ts';

/** Një datë ku mund të njihet vetëm viti, ose viti dhe muaji (FR-12). */
export interface PartialDate {
  year: number;
  month: number | null;
  day: number | null;
  /** Vetëm kur njihet vetëm viti, dhe as ai me siguri. */
  approximate: boolean;
}

export function formatPartialDate(
  t: TFunction,
  { year, month, day, approximate }: PartialDate,
): string {
  if (!month) {
    return approximate ? t('date.approximate', { year }) : String(year);
  }
  return day
    ? t('date.long', { day, month: monthName(t, month), year })
    : t('date.monthYear', { month: monthName(t, month), year });
}
