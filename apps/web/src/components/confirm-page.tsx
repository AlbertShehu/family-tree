import type { TranslationKey } from '@family-tree/shared';
import type { ReactNode } from 'react';
import { useTranslation } from 'react-i18next';
import type { Tree } from '../lib/trees.ts';
import { BackLink } from './back-link.tsx';
import { ConfirmAction } from './confirm-action.tsx';
import { FormError } from './form.tsx';
import { PageTitle } from './page-title.tsx';

interface ConfirmPageProps {
  tree: Tree;
  title: string;
  /** Pse nuk lejohet veprimi. Atëherë del vetëm shpjegimi, pa pyetje dhe pa buton. */
  refusal: TranslationKey | null;
  question: ReactNode;
  submit: string;
  onConfirm: () => Promise<TranslationKey | null>;
}

/** Faqja që pyet para një ndryshimi te anëtarët. Hapja e saj nuk bën asgjë. */
export function ConfirmPage({
  tree,
  title,
  refusal,
  question,
  submit,
  onConfirm,
}: ConfirmPageProps) {
  const { t } = useTranslation();
  const membersPath = `/trees/${tree.id}/members`;

  return (
    <>
      <BackLink to={membersPath}>{t('members.title')}</BackLink>
      <PageTitle title={title}>{!refusal && question}</PageTitle>
      {refusal ? (
        <div className="mt-6">
          <FormError error={refusal} />
        </div>
      ) : (
        <ConfirmAction label={submit} cancelTo={membersPath} onConfirm={onConfirm} />
      )}
    </>
  );
}
