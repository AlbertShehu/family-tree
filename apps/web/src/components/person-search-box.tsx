import { type ReactNode, useState } from 'react';
import { useTranslation } from 'react-i18next';
import { useDebounced } from '../lib/use-debounced.ts';
import { Field } from './form.tsx';

/** Kërkimi fillon nga dy shkronja, si te search_persons. */
const canSearch = (query: string) => (query.match(/[\p{L}\p{N}]/gu)?.length ?? 0) >= 2;

/** Fusha e kërkimit. children merr tekstin, ose null kur nuk ka ende dy shkronja. */
export function PersonSearchBox({ children }: { children: (query: string | null) => ReactNode }) {
  const { t } = useTranslation();
  // Teksti nuk hyn në adresë, që emrat të mos mbeten te historiku i shfletuesit
  const [text, setText] = useState('');
  const query = useDebounced(text.trim());

  return (
    <>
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
      {children(canSearch(query) ? query : null)}
    </>
  );
}
