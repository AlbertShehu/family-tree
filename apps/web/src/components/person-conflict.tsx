import { useCallback } from 'react';
import { useTranslation } from 'react-i18next';
import { formatDateTime } from '../lib/format-date.ts';
import { describeChange, readChangesSince } from '../lib/history.ts';
import { useLoad } from '../lib/use-load.ts';
import { FormError } from './form.tsx';

interface PersonConflictProps {
  treeId: string;
  personId: string;
  /** Versioni me të cilin u hap formulari. */
  version: number;
  onReload: () => void;
}

/** Pas një version_conflict: çfarë ndryshoi, kush dhe kur. Nuk ka "ruaj gjithsesi" (FR-18). */
export function PersonConflict({ treeId, personId, version, onReload }: PersonConflictProps) {
  const { t } = useTranslation();
  const { state } = useLoad(
    useCallback(() => readChangesSince(treeId, personId, version), [treeId, personId, version]),
  );

  return (
    <section className="rounded-lg border border-amber-400 bg-amber-50 p-4">
      <h2 className="font-semibold">{t('persons.edit.conflict')}</h2>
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
                  {describeChange(t, field)}
                </p>
              ))}
            </li>
          ))}
        </ul>
      )}
      <p className="mt-3 text-sm">{t('persons.edit.keepText')}</p>
      <button
        type="button"
        onClick={onReload}
        className="mt-3 h-11 rounded-lg border border-stone-400 bg-white px-4 font-semibold"
      >
        {t('persons.edit.reload')}
      </button>
    </section>
  );
}
