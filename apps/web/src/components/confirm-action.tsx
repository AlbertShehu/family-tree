import type { TranslationKey } from '@family-tree/shared';
import { useState } from 'react';
import { useTranslation } from 'react-i18next';
import { Link } from 'react-router';
import { FormError } from './form.tsx';

interface ConfirmActionProps {
  label: string;
  cancelTo: string;
  /** Kthen çelësin e një gabimi, ose null kur veprimi u krye. */
  onConfirm: () => Promise<TranslationKey | null>;
}

/** Butoni i një veprimi që nuk kthehet mbrapsht. Veprimi niset vetëm nga klikimi. */
export function ConfirmAction({ label, cancelTo, onConfirm }: ConfirmActionProps) {
  const { t } = useTranslation();
  const [error, setError] = useState<TranslationKey | null>(null);
  const [pending, setPending] = useState(false);

  async function confirm() {
    setPending(true);
    try {
      setError(await onConfirm());
    } catch {
      setError('errors.unknown');
    } finally {
      setPending(false);
    }
  }

  return (
    <div className="mt-6 space-y-5">
      <FormError error={error} />
      <button
        type="button"
        disabled={pending}
        onClick={() => void confirm()}
        className="h-12 w-full rounded-lg bg-red-700 px-4 font-semibold text-white hover:bg-red-800 disabled:opacity-60"
      >
        {label}
      </button>
      <p>
        <Link to={cancelTo} className="text-emerald-800 underline">
          {t('app.cancel')}
        </Link>
      </p>
    </div>
  );
}
