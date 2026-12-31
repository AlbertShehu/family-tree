import { Trans, useTranslation } from 'react-i18next';
import { useNavigate } from 'react-router';
import { BackLink } from '../components/back-link.tsx';
import { ConfirmAction } from '../components/confirm-action.tsx';
import { FormError } from '../components/form.tsx';
import { LoadRelation, RelationNotFound } from '../components/load-relation.tsx';
import { PageTitle } from '../components/page-title.tsx';
import { personRefusal } from '../lib/edit-person.ts';
import { fullName } from '../lib/persons.ts';
import { deleteLink, readLink, type TreeLink } from '../lib/relatives.ts';

export function DeleteLink({
  tree,
  person,
  link,
  parent,
  child,
  onReload,
}: TreeLink & { onReload: () => Promise<void> }) {
  const { t } = useTranslation();
  const navigate = useNavigate();
  if (!person || !link || !parent || !child) {
    return <RelationNotFound />;
  }

  const path = `/trees/${tree.id}/persons/${person.id}`;
  const refusal = personRefusal(tree, person);

  return (
    <>
      <BackLink to={path}>{fullName(person)}</BackLink>
      <PageTitle title={t('persons.link.delete.title')}>
        {!refusal && (
          <Trans
            i18nKey="persons.link.delete.question"
            values={{ parent: fullName(parent), child: fullName(child) }}
            components={{ strong: <strong className="break-words text-stone-900" /> }}
          />
        )}
      </PageTitle>
      {refusal ? (
        <div className="mt-6">
          <FormError error={refusal} />
        </div>
      ) : (
        <ConfirmAction
          label={t('persons.link.delete.submit')}
          cancelTo={path}
          onConfirm={async () => {
            const error = await deleteLink(tree.id, link.linkId, link.version ?? 0);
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
      )}
    </>
  );
}

export function DeleteLinkPage() {
  return (
    <LoadRelation read={readLink}>
      {(data, reload) => <DeleteLink {...data} onReload={reload} />}
    </LoadRelation>
  );
}
