import { type ReactNode, useCallback } from 'react';
import { useTranslation } from 'react-i18next';
import { useParams } from 'react-router';
import { readTree, type Tree } from '../lib/trees.ts';
import { useLoad } from '../lib/use-load.ts';
import { BackLink } from './back-link.tsx';
import { PageTitle } from './page-title.tsx';
import { RetryButton } from './retry-button.tsx';

interface LoadTreeProps {
  children: (tree: Tree) => ReactNode;
}

function LoadTreeById({ id, children }: LoadTreeProps & { id: string }) {
  const { t } = useTranslation();
  const { state, reload } = useLoad(useCallback(() => readTree(id), [id]));

  if (state.status === 'loading') {
    return <p className="text-stone-600">{t('app.loading')}</p>;
  }
  if (state.status === 'ready') {
    return children(state.data);
  }
  return (
    <>
      <BackLink to="/">{t('trees.title')}</BackLink>
      <PageTitle title={t('trees.unavailable')}>{t(state.error)}</PageTitle>
      {state.error !== 'errors.tree_not_found' && (
        <div className="mt-6">
          <RetryButton onRetry={reload} />
        </div>
      )}
    </>
  );
}

/** Lexon trungun e adresës (:id) dhe ia jep faqes. Pa qasje, faqja nuk vizatohet. */
export function LoadTree({ children }: LoadTreeProps) {
  const { id = '' } = useParams();

  return (
    <div className="mx-auto max-w-sm">
      <LoadTreeById key={id} id={id}>
        {children}
      </LoadTreeById>
    </div>
  );
}
