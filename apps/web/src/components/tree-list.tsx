import { useTranslation } from 'react-i18next';
import { formatDate } from '../lib/format-date.ts';
import type { Tree } from '../lib/trees.ts';

export function TreeList({ trees }: { trees: Tree[] }) {
  const { t } = useTranslation();

  if (trees.length === 0) {
    return <p className="mt-2 text-stone-600">{t('trees.empty')}</p>;
  }

  return (
    <ul className="mt-6 space-y-3">
      {trees.map((tree) => (
        <li key={tree.id} className="rounded-lg border border-stone-300 bg-white px-4 py-3.5">
          <p className="font-semibold break-words">{tree.name}</p>
          <p className="text-sm text-stone-600">{t(`roles.${tree.role}`)}</p>
          {tree.deletionDueAt && (
            <p className="mt-1 text-sm text-amber-800">
              {t('trees.pendingDeletion', { date: formatDate(t, tree.deletionDueAt) })}
            </p>
          )}
        </li>
      ))}
    </ul>
  );
}
