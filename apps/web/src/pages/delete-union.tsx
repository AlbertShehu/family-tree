import { Trans, useTranslation } from 'react-i18next';
import { useNavigate } from 'react-router';
import { BackLink } from '../components/back-link.tsx';
import { ConfirmAction } from '../components/confirm-action.tsx';
import { FormError } from '../components/form.tsx';
import { LoadRelation, RelationNotFound } from '../components/load-relation.tsx';
import { PageTitle } from '../components/page-title.tsx';
import { personRefusal } from '../lib/edit-person.ts';
import { fullName } from '../lib/persons.ts';
import { deleteUnion, readUnion, type TreeUnion } from '../lib/relatives.ts';

/** Para fshirjes tregon sa lidhje fëmijësh humbasin grupimin sipas këtij çifti. */
export function DeleteUnion({
  tree,
  person,
  partner,
  linkCount,
  onReload,
}: TreeUnion & { onReload: () => Promise<void> }) {
  const { t } = useTranslation();
  const navigate = useNavigate();
  if (!person || !partner) {
    return <RelationNotFound />;
  }

  const path = `/trees/${tree.id}/persons/${person.id}`;
  const refusal = personRefusal(tree, person);

  return (
    <>
      <BackLink to={path}>{fullName(person)}</BackLink>
      <PageTitle title={t('persons.union.delete.title')}>
        {!refusal && (
          <Trans
            i18nKey="persons.union.delete.question"
            values={{ first: fullName(person), second: fullName(partner.person) }}
            components={{ strong: <strong className="break-words text-stone-900" /> }}
          />
        )}
      </PageTitle>
      {refusal ? (
        <div className="mt-6">
          <FormError error={refusal} />
        </div>
      ) : (
        <>
          {linkCount > 0 && (
            <p className="mt-3 rounded-lg border border-amber-400 bg-amber-50 px-4 py-3 text-sm">
              {t('persons.union.delete.grouping', { links: linkCount })}
            </p>
          )}
          <ConfirmAction
            label={t('persons.union.delete.submit')}
            cancelTo={path}
            onConfirm={async () => {
              const error = await deleteUnion(
                tree.id,
                partner.unionId,
                partner.version ?? 0,
                linkCount,
              );
              if (!error) {
                void navigate(path, { replace: true });
              }
              // Pyetja shfaqet përsëri me gjendjen e re, para një prove tjetër
              if (error === 'errors.version_conflict') {
                await onReload();
              }
              return error;
            }}
          />
        </>
      )}
    </>
  );
}

export function DeleteUnionPage() {
  return (
    <LoadRelation read={readUnion}>
      {(data, reload) => <DeleteUnion {...data} onReload={reload} />}
    </LoadRelation>
  );
}
