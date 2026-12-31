import { type ReactNode, useCallback } from 'react';
import { useTranslation } from 'react-i18next';
import { useParams } from 'react-router';
import type { ApiResult } from '../lib/api.ts';
import { BackLink } from './back-link.tsx';
import { LoadTree } from './load-tree.tsx';
import { PageTitle } from './page-title.tsx';

interface LoadRelationProps<T> {
  read: (treeId: string, personId: string, relationId: string) => Promise<ApiResult<T>>;
  children: (data: T, reload: () => Promise<void>) => ReactNode;
}

/** Lexon lidhjen e adresës (:id, :personId dhe :relationId). */
export function LoadRelation<T>({ read, children }: LoadRelationProps<T>) {
  const { personId = '', relationId = '' } = useParams();
  const readBoth = useCallback(
    (treeId: string) => read(treeId, personId, relationId),
    [read, personId, relationId],
  );

  return (
    <LoadTree key={`${personId}/${relationId}`} read={readBoth}>
      {children}
    </LoadTree>
  );
}

/** Faqja kur lidhja nuk ekziston, është në kosh ose adresa është e gabuar. */
export function RelationNotFound() {
  const { t } = useTranslation();
  const { id = '', personId = '' } = useParams();

  return (
    <>
      <BackLink to={`/trees/${id}/persons/${personId}`}>{t('persons.title')}</BackLink>
      <PageTitle title={t('persons.link.notFoundTitle')}>
        {t('persons.link.notFoundText')}
      </PageTitle>
    </>
  );
}
