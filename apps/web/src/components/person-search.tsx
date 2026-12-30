import { useCallback } from 'react';
import { useTranslation } from 'react-i18next';
import { searchPersons } from '../lib/persons.ts';
import { useLoad } from '../lib/use-load.ts';
import { FormError } from './form.tsx';
import { PersonList } from './person-list.tsx';
import { RetryButton } from './retry-button.tsx';

/** Rezultatet e një kërkimi. Të mëparshmet mbeten derisa të vijnë të rejat. */
export function PersonSearch({ treeId, query }: { treeId: string; query: string }) {
  const { t } = useTranslation();
  const { state, reload } = useLoad(
    useCallback(() => searchPersons(treeId, query), [treeId, query]),
  );

  if (state.status === 'loading') {
    return <p className="mt-6 text-stone-600">{t('app.loading')}</p>;
  }
  if (state.status === 'failed') {
    return (
      <div className="mt-6 space-y-5">
        <FormError error={state.error} />
        <RetryButton onRetry={reload} />
      </div>
    );
  }
  return state.data.length ? (
    <PersonList treeId={treeId} items={state.data.map((person) => ({ person }))} />
  ) : (
    <p className="mt-6 text-stone-600">{t('persons.search.none')}</p>
  );
}
