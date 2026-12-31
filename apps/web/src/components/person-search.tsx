import { useCallback } from 'react';
import { useTranslation } from 'react-i18next';
import { type Person, searchPersons } from '../lib/persons.ts';
import { useLoad } from '../lib/use-load.ts';
import { FormError } from './form.tsx';
import { PersonList } from './person-list.tsx';
import { RetryButton } from './retry-button.tsx';

/** Rezultatet e një kërkimi. Të mëparshmet mbeten derisa të vijnë të rejat. */
export function PersonSearch({
  treeId,
  query,
  excludedId,
  onSelect,
}: {
  treeId: string;
  query: string;
  /** Një person që nuk duhet të dalë, p.sh. ai të cilit i kërkohet një i afërm. */
  excludedId?: string;
  /** Pa të, një klikim hap profilin. */
  onSelect?: (person: Person) => void;
}) {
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
  const persons = state.data.filter(({ id }) => id !== excludedId);
  return persons.length ? (
    <PersonList
      treeId={treeId}
      items={persons.map((person) => ({ person }))}
      {...(onSelect && { onSelect })}
    />
  ) : (
    <p className="mt-6 text-stone-600">{t('persons.search.none')}</p>
  );
}
