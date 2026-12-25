import { useState } from 'react';
import { useTranslation } from 'react-i18next';

export function RetryButton({ onRetry }: { onRetry: () => Promise<void> }) {
  const { t } = useTranslation();
  const [pending, setPending] = useState(false);

  async function retry() {
    setPending(true);
    await onRetry();
    setPending(false);
  }

  return (
    <button
      type="button"
      disabled={pending}
      onClick={() => void retry()}
      className="h-12 w-full rounded-lg bg-emerald-800 px-4 font-semibold text-white hover:bg-emerald-900 disabled:opacity-60"
    >
      {t('app.retry')}
    </button>
  );
}
