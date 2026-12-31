import { useState } from 'react';
import { Trans, useTranslation } from 'react-i18next';
import { Link, useNavigate } from 'react-router';
import { BackLink } from '../components/back-link.tsx';
import { Conflict } from '../components/conflict.tsx';
import { FormError } from '../components/form.tsx';
import { LoadRelation, RelationNotFound } from '../components/load-relation.tsx';
import { PageTitle } from '../components/page-title.tsx';
import { UnionForm } from '../components/union-form.tsx';
import { personRefusal } from '../lib/edit-person.ts';
import { fullName } from '../lib/persons.ts';
import { readUnion, type TreeUnion, updateUnion } from '../lib/relatives.ts';

/** Ndryshon llojin e lidhjes së një çifti (FR-21). */
export function EditUnion({
  tree,
  person,
  partner,
  onReload,
}: TreeUnion & { onReload: () => Promise<void> }) {
  const { t } = useTranslation();
  const navigate = useNavigate();
  const [hasConflict, setHasConflict] = useState(false);
  if (!person || !partner) {
    return <RelationNotFound />;
  }

  const path = `/trees/${tree.id}/persons/${person.id}`;
  const version = partner.version ?? 0;
  const refusal = personRefusal(tree, person);

  return (
    <>
      <BackLink to={path}>{fullName(person)}</BackLink>
      <PageTitle title={t('persons.union.title')}>
        <Trans
          i18nKey="persons.union.between"
          values={{ first: fullName(person), second: fullName(partner.person) }}
          components={{ strong: <strong className="break-words text-stone-900" /> }}
        />
      </PageTitle>
      {refusal ? (
        <div className="mt-6">
          <FormError error={refusal} />
        </div>
      ) : (
        <>
          <UnionForm
            type={partner.type}
            submit={t('persons.union.submit')}
            onSave={async (form) => {
              const error = await updateUnion(tree.id, partner.unionId, version, form);
              setHasConflict(error === 'errors.version_conflict');
              if (!error) {
                void navigate(path, { replace: true });
              }
              return error;
            }}
          >
            {hasConflict && (
              <Conflict
                treeId={tree.id}
                itemId={partner.unionId}
                version={version}
                onReload={onReload}
              />
            )}
          </UnionForm>
          <p className="mt-5">
            <Link
              to={`${path}/unions/${partner.unionId}/delete`}
              className="text-red-700 underline"
            >
              {t('persons.union.delete.open')}
            </Link>
          </p>
        </>
      )}
    </>
  );
}

export function UnionPage() {
  return (
    <LoadRelation read={readUnion}>
      {(data, reload) => (
        // Me key, versioni i ri i mbush fushat nga e para
        <EditUnion key={data.partner?.version} {...data} onReload={reload} />
      )}
    </LoadRelation>
  );
}
