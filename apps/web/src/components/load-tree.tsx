import { type ReactNode, useCallback } from 'react';
import { useTranslation } from 'react-i18next';
import { useParams } from 'react-router';
import type { ApiResult } from '../lib/api.ts';
import { useLoad } from '../lib/use-load.ts';
import { BackLink } from './back-link.tsx';
import { PageTitle } from './page-title.tsx';
import { RetryButton } from './retry-button.tsx';

interface LoadTreeProps<T> {
  /** Lexon trungun, vetëm ose bashkë me të dhëna të tjera. Është funksion i një skedari lib/. */
  read: (id: string) => Promise<ApiResult<T>>;
  /** reload lexon përsëri, p.sh. kur dikush tjetër i ka ndryshuar të dhënat. */
  children: (data: T, reload: () => Promise<void>) => ReactNode;
}

function LoadTreeById<T>({ id, read, children }: LoadTreeProps<T> & { id: string }) {
  const { t } = useTranslation();
  const { state, reload } = useLoad(useCallback(() => read(id), [read, id]));

  if (state.status === 'loading') {
    return <p className="text-stone-600">{t('app.loading')}</p>;
  }
  if (state.status === 'ready') {
    return children(state.data, reload);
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
export function LoadTree<T>({ read, children }: LoadTreeProps<T>) {
  const { id = '' } = useParams();

  return (
    <div className="mx-auto max-w-sm">
      <LoadTreeById key={id} id={id} read={read}>
        {children}
      </LoadTreeById>
    </div>
  );
}
