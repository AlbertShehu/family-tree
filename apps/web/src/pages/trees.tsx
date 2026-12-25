import { useTranslation } from 'react-i18next';
import { ButtonLink } from '../components/button-link.tsx';
import { FormError } from '../components/form.tsx';
import { PageTitle } from '../components/page-title.tsx';
import { RetryButton } from '../components/retry-button.tsx';
import { TreeList } from '../components/tree-list.tsx';
import { readMyTrees } from '../lib/trees.ts';
import { useLoad } from '../lib/use-load.ts';

export function TreesPage() {
  const { t } = useTranslation();
  const { state, reload } = useLoad(readMyTrees);

  return (
    <div className="mx-auto max-w-sm">
      <PageTitle title={t('trees.title')} />
      {state.status === 'loading' && <p className="mt-2 text-stone-600">{t('app.loading')}</p>}
      {state.status === 'failed' && (
        <div className="mt-6 space-y-5">
          <FormError error={state.error} />
          <RetryButton onRetry={reload} />
        </div>
      )}
      {state.status === 'ready' && (
        <>
          <TreeList trees={state.data} />
          <ButtonLink to="/trees/new">{t('trees.create')}</ButtonLink>
        </>
      )}
    </div>
  );
}
