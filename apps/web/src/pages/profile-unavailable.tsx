import type { TranslationKey } from '@family-tree/shared';
import { useState } from 'react';
import { useTranslation } from 'react-i18next';
import { PageTitle } from '../components/page-title.tsx';
import { Layout } from '../layout.tsx';

interface ProfileUnavailablePageProps {
  error: TranslationKey;
  onRetry: () => Promise<void>;
}

export function ProfileUnavailablePage({ error, onRetry }: ProfileUnavailablePageProps) {
  const { t } = useTranslation();
  const [pending, setPending] = useState(false);

  async function retry() {
    setPending(true);
    await onRetry();
    setPending(false);
  }

  return (
    <Layout canLogOut>
      <div className="mx-auto max-w-sm">
        <PageTitle title={t('profile.unavailable.title')}>{t(error)}</PageTitle>
        <button
          type="button"
          disabled={pending}
          onClick={() => void retry()}
          className="mt-6 h-12 w-full rounded-lg bg-emerald-800 px-4 font-semibold text-white hover:bg-emerald-900 disabled:opacity-60"
        >
          {t('profile.unavailable.retry')}
        </button>
      </div>
    </Layout>
  );
}
