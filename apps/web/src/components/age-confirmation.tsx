import type { TranslationKey } from '@family-tree/shared';
import { useId } from 'react';
import { useTranslation } from 'react-i18next';
import { LogOutButton } from './log-out-button.tsx';

/** Kutia 18+. Kush nuk e shënon, sheh pse nuk vazhdon dot dhe mund të dalë. */
export function AgeConfirmation({ error }: { error?: TranslationKey | undefined }) {
  const { t } = useTranslation();
  const id = useId();

  return (
    <div>
      <label className="flex min-h-11 items-start gap-3">
        <input
          type="checkbox"
          name="confirmsAge"
          aria-invalid={error ? true : undefined}
          aria-describedby={error ? id : undefined}
          className="mt-0.5 size-5.5 shrink-0 accent-emerald-800"
        />
        {t('profile.complete.confirmsAge')}
      </label>
      {error && (
        <div
          id={id}
          role="alert"
          className="mt-2 rounded-lg border border-amber-400 bg-amber-50 p-3 text-stone-900"
        >
          <p className="font-semibold">{t(error)}</p>
          <p className="mt-1">{t('profile.complete.ageHelp')}</p>
          <LogOutButton className="mt-3 h-11 rounded-lg border border-stone-400 bg-white px-5 font-semibold" />
        </div>
      )}
    </div>
  );
}
