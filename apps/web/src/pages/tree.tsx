import { useTranslation } from 'react-i18next';
import { BackLink } from '../components/back-link.tsx';
import { ButtonLink } from '../components/button-link.tsx';
import { DeletionNotice } from '../components/deletion-notice.tsx';
import { LoadTree } from '../components/load-tree.tsx';
import { PageTitle } from '../components/page-title.tsx';
import { readTree, renameRefusal, type Tree } from '../lib/trees.ts';

export function TreeDetails({ tree }: { tree: Tree }) {
  const { t } = useTranslation();

  return (
    <>
      <BackLink to="/">{t('trees.title')}</BackLink>
      <PageTitle title={tree.name}>{t(`trees.yourRole.${tree.role}`)}</PageTitle>
      <DeletionNotice tree={tree} />
      <ButtonLink to={`/trees/${tree.id}/persons`}>{t('persons.title')}</ButtonLink>
      <ButtonLink to={`/trees/${tree.id}/members`} variant="secondary">
        {t('members.title')}
      </ButtonLink>
      {!renameRefusal(tree) && (
        <ButtonLink to={`/trees/${tree.id}/rename`} variant="secondary">
          {t('trees.rename.open')}
        </ButtonLink>
      )}
      <p className="mt-6 text-stone-600">{t('trees.comingSoon')}</p>
    </>
  );
}

export function TreePage() {
  return <LoadTree read={readTree}>{(tree) => <TreeDetails tree={tree} />}</LoadTree>;
}
