import { useTranslation } from 'react-i18next';
import { formatDate } from '../lib/format-date.ts';
import type { Tree } from '../lib/trees.ts';

/** Data e fshirjes, vetëm te trungjet në pritje të saj. */
export function DeletionNotice({ tree: { deletionDueAt } }: { tree: Tree }) {
  const { t } = useTranslation();

  return (
    deletionDueAt && (
      <p className="mt-1 text-sm text-amber-800">
        {t('trees.pendingDeletion', { date: formatDate(t, deletionDueAt) })}
      </p>
    )
  );
}
