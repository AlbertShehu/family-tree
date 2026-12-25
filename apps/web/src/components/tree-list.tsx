import { useTranslation } from 'react-i18next';
import { Link } from 'react-router';
import type { Tree } from '../lib/trees.ts';
import { DeletionNotice } from './deletion-notice.tsx';

export function TreeList({ trees }: { trees: Tree[] }) {
  const { t } = useTranslation();

  if (trees.length === 0) {
    return <p className="mt-2 text-stone-600">{t('trees.empty')}</p>;
  }

  return (
    <ul className="mt-6 space-y-3">
      {trees.map((tree) => (
        <li key={tree.id}>
          <Link
            to={`/trees/${tree.id}`}
            className="block rounded-lg border border-stone-300 bg-white px-4 py-3.5 hover:border-emerald-800"
          >
            <p className="font-semibold break-words">{tree.name}</p>
            <p className="text-sm text-stone-600">{t(`roles.${tree.role}`)}</p>
            <DeletionNotice tree={tree} />
          </Link>
        </li>
      ))}
    </ul>
  );
}
