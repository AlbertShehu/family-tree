import type { TranslationKey } from '@family-tree/shared';
import { useState } from 'react';
import { useTranslation } from 'react-i18next';
import { BackLink } from '../components/back-link.tsx';
import { ButtonLink } from '../components/button-link.tsx';
import { Field, FormError } from '../components/form.tsx';
import { LoadTree } from '../components/load-tree.tsx';
import { PageTitle } from '../components/page-title.tsx';
import { PersonList } from '../components/person-list.tsx';
import { PersonSearch } from '../components/person-search.tsx';
import { listPersons, PAGE_SIZE, readTreePersons, type TreePersons } from '../lib/persons.ts';
import { writeRefusal } from '../lib/trees.ts';
import { useDebounced } from '../lib/use-debounced.ts';

/** Kërkimi fillon nga dy shkronja, si te search_persons. */
const canSearch = (query: string) => (query.match(/[\p{L}\p{N}]/gu)?.length ?? 0) >= 2;

function AllPersons({ tree, persons: firstPage }: TreePersons) {
  const { t } = useTranslation();
  const [persons, setPersons] = useState(firstPage);
  const [hasMore, setHasMore] = useState(firstPage.length === PAGE_SIZE);
  const [error, setError] = useState<TranslationKey | null>(null);
  const [pending, setPending] = useState(false);

  async function showMore() {
    setPending(true);
    const next = await listPersons(tree.id, persons.at(-1));
    setPending(false);
    setError(next.error ?? null);
    if (next.data) {
      setPersons([...persons, ...next.data]);
      setHasMore(next.data.length === PAGE_SIZE);
    }
  }

  if (persons.length === 0) {
    return <p className="mt-6 text-stone-600">{t('persons.empty')}</p>;
  }
  return (
    <>
      <PersonList treeId={tree.id} items={persons.map((person) => ({ person }))} />
      <div className="mt-6 space-y-5">
        <FormError error={error} />
        {hasMore && (
          <button
            type="button"
            disabled={pending}
            onClick={() => void showMore()}
            className="h-12 w-full rounded-lg border border-stone-400 bg-white px-4 font-semibold hover:bg-stone-100 disabled:opacity-60"
          >
            {t('persons.showMore')}
          </button>
        )}
      </div>
    </>
  );
}

export function Persons({ tree, persons }: TreePersons) {
  const { t } = useTranslation();
  // Teksti nuk hyn në adresë, që emrat të mos mbeten te historiku i shfletuesit
  const [text, setText] = useState('');
  const query = useDebounced(text.trim());

  return (
    <>
      <BackLink to={`/trees/${tree.id}`}>{tree.name}</BackLink>
      <PageTitle title={t('persons.title')} />
      {!writeRefusal(tree) && (
        <ButtonLink to={`/trees/${tree.id}/persons/new`}>{t('persons.new.title')}</ButtonLink>
      )}
      <search className="mt-6 block">
        <Field
          name="query"
          type="search"
          autoComplete="off"
          maxLength={100}
          value={text}
          onChange={(event) => setText(event.target.value)}
          label={t('persons.search.label')}
          hint={t('persons.search.hint')}
        />
      </search>
      {canSearch(query) ? (
        <PersonSearch treeId={tree.id} query={query} />
      ) : (
        <AllPersons tree={tree} persons={persons} />
      )}
    </>
  );
}

export function PersonsPage() {
  return <LoadTree read={readTreePersons}>{(data) => <Persons {...data} />}</LoadTree>;
}
