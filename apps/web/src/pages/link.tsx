import { useState } from 'react';
import { Trans, useTranslation } from 'react-i18next';
import { Link, useNavigate } from 'react-router';
import { BackLink } from '../components/back-link.tsx';
import { Conflict } from '../components/conflict.tsx';
import { FormError } from '../components/form.tsx';
import { LinkForm } from '../components/link-form.tsx';
import { LoadRelation, RelationNotFound } from '../components/load-relation.tsx';
import { PageTitle } from '../components/page-title.tsx';
import { personRefusal } from '../lib/edit-person.ts';
import { fullName } from '../lib/persons.ts';
import { readLink, type TreeLink, updateLink } from '../lib/relatives.ts';

/** Ndryshon llojin, sigurinë dhe çiftin e një lidhjeje prind-fëmijë (FR-20, FR-22). */
export function EditLink({
  tree,
  person,
  link,
  parent,
  child,
  unions,
  onReload,
}: TreeLink & { onReload: () => Promise<void> }) {
  const { t } = useTranslation();
  const navigate = useNavigate();
  const [hasConflict, setHasConflict] = useState(false);
  if (!person || !link || !parent || !child) {
    return <RelationNotFound />;
  }

  const path = `/trees/${tree.id}/persons/${person.id}`;
  const version = link.version ?? 0;
  const refusal = personRefusal(tree, person);

  return (
    <>
      <BackLink to={path}>{fullName(person)}</BackLink>
      <PageTitle title={t('persons.link.title')}>
        <Trans
          i18nKey="persons.link.between"
          values={{ parent: fullName(parent), child: fullName(child) }}
          components={{ strong: <strong className="break-words text-stone-900" /> }}
        />
      </PageTitle>
      {refusal ? (
        <div className="mt-6">
          <FormError error={refusal} />
        </div>
      ) : (
        <>
          <LinkForm
            value={link}
            unions={unions}
            submit={t('persons.link.submit')}
            onSave={async (form) => {
              const error = await updateLink(tree.id, link.linkId, version, form);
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
                itemId={link.linkId}
                version={version}
                onReload={onReload}
              />
            )}
          </LinkForm>
          <p className="mt-5">
            <Link to={`${path}/links/${link.linkId}/delete`} className="text-red-700 underline">
              {t('persons.link.delete.open')}
            </Link>
          </p>
        </>
      )}
    </>
  );
}

export function LinkPage() {
  return (
    <LoadRelation read={readLink}>
      {(data, reload) => (
        // Me key, versioni i ri i mbush fushat nga e para
        <EditLink key={data.link?.version} {...data} onReload={reload} />
      )}
    </LoadRelation>
  );
}
