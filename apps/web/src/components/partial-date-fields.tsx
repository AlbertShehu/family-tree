import type { TranslationKey } from '@family-tree/shared';
import { useId } from 'react';
import { useTranslation } from 'react-i18next';
import { monthName } from '../lib/format-date.ts';
import type { PartialDate } from '../lib/partial-date.ts';
import { Field, Select } from './form.tsx';

interface PartialDateFieldsProps {
  name: 'birth' | 'death';
  legend: string;
  date: PartialDate | null | undefined;
  error: TranslationKey | undefined;
  onYearChange?: (year: string) => void;
}

/** Viti, muaji dhe dita, ku njihen. Një gabim i datës shfaqet te viti. */
export function PartialDateFields({
  name,
  legend,
  date,
  error,
  onYearChange,
}: PartialDateFieldsProps) {
  const { t } = useTranslation();
  const id = useId();
  const months = Array.from({ length: 12 }, (_, index) => ({
    value: String(index + 1),
    label: monthName(t, index + 1),
  }));

  return (
    <fieldset aria-describedby={`${id}-note`}>
      <legend className="text-lg font-semibold">{legend}</legend>
      <div className="mt-2 grid grid-cols-[1fr_1.5fr_1fr] gap-3">
        <Field
          name={`${name}Year`}
          inputMode="numeric"
          autoComplete="off"
          maxLength={4}
          defaultValue={date?.year}
          onChange={(event) => onYearChange?.(event.target.value)}
          aria-invalid={error ? true : undefined}
          label={t('persons.form.year')}
        />
        <Select
          name={`${name}Month`}
          defaultValue={date?.month ?? ''}
          options={[{ value: '', label: t('persons.form.unknownMonth') }, ...months]}
          label={t('persons.form.month')}
        />
        <Field
          name={`${name}Day`}
          inputMode="numeric"
          autoComplete="off"
          maxLength={2}
          defaultValue={date?.day ?? undefined}
          label={t('persons.form.day')}
        />
      </div>
      <p
        id={`${id}-note`}
        className={`mt-1.5 text-sm ${error ? 'text-red-800' : 'text-stone-600'}`}
      >
        {error ? t(error) : t('persons.form.dateHint')}
      </p>
      <label className="mt-1 flex min-h-11 items-center gap-3">
        <input
          type="checkbox"
          name={`${name}Approximate`}
          defaultChecked={date?.approximate}
          className="size-5.5 shrink-0 accent-emerald-800"
        />
        {t('persons.form.approximate')}
      </label>
    </fieldset>
  );
}
