import type { TranslationKey } from '@family-tree/shared';
import { useTranslation } from 'react-i18next';
import { PageTitle } from '../components/page-title.tsx';
import { RetryButton } from '../components/retry-button.tsx';
import { Layout } from '../layout.tsx';

interface ProfileUnavailablePageProps {
  error: TranslationKey;
  onRetry: () => Promise<void>;
}

export function ProfileUnavailablePage({ error, onRetry }: ProfileUnavailablePageProps) {
  const { t } = useTranslation();

  return (
    <Layout canLogOut>
      <div className="mx-auto max-w-sm space-y-6">
        <PageTitle title={t('profile.unavailable.title')}>{t(error)}</PageTitle>
        <RetryButton onRetry={onRetry} />
      </div>
    </Layout>
  );
}
