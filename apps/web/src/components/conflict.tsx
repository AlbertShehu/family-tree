import { useCallback } from 'react';
import { useTranslation } from 'react-i18next';
import { formatDateTime } from '../lib/format-date.ts';
import { describeChange, readChangesSince } from '../lib/history.ts';
import { useLoad } from '../lib/use-load.ts';
import { FormError } from './form.tsx';

interface ConflictProps {
  treeId: string;
  /** Personi, lidhja ose bashkimi. */
  itemId: string;
  /** Versioni me të cilin u hap formulari. */
  version: number;
  onReload: () => Promise<void>;
}

/** Pas një version_conflict: çfarë ndryshoi, kush dhe kur. Nuk ka "ruaj gjithsesi" (FR-18). */
export function Conflict({ treeId, itemId, version, onReload }: ConflictProps) {
  const { t } = useTranslation();
  const { state } = useLoad(
    useCallback(() => readChangesSince(treeId, itemId, version), [treeId, itemId, version]),
  );

  return (
    <section className="rounded-lg border border-amber-400 bg-amber-50 p-4">
      <h2 className="font-semibold">{t('conflict.title')}</h2>
      {state.status === 'loading' && <p className="mt-2">{t('app.loading')}</p>}
      {state.status === 'failed' && <FormError error={state.error} />}
      {state.status === 'ready' && (
        <ul className="mt-2 space-y-3">
          {state.data.map((change) => (
            <li key={change.id}>
              <p className="text-sm text-stone-600">
                {change.actorName ?? t('history.bySystem')} · {formatDateTime(t, change.at)}
              </p>
              {change.fields.map((field) => (
                <p key={field.field} className="break-words whitespace-pre-line">
                  {describeChange(t, change.itemType, field)}
                </p>
              ))}
            </li>
          ))}
        </ul>
      )}
      <p className="mt-3 text-sm">{t('conflict.keepText')}</p>
      <button
        type="button"
        onClick={() => void onReload().then(() => window.scrollTo(0, 0))}
        className="mt-3 h-11 rounded-lg border border-stone-400 bg-white px-4 font-semibold"
      >
        {t('conflict.reload')}
      </button>
    </section>
  );
}
