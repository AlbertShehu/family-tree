import { useState } from 'react';
import { useTranslation } from 'react-i18next';
import { useNavigate } from 'react-router';
import { BackLink } from '../components/back-link.tsx';
import { Conflict } from '../components/conflict.tsx';
import { FormError } from '../components/form.tsx';
import { LoadPerson } from '../components/load-person.tsx';
import { PageTitle } from '../components/page-title.tsx';
import { PersonForm } from '../components/person-form.tsx';
import { personRefusal, updatePerson } from '../lib/edit-person.ts';
import { fullName, type PersonDetails, type TreePerson } from '../lib/persons.ts';
import type { Tree } from '../lib/trees.ts';
import { PersonNotFound } from './person.tsx';

function EditForm({
  tree,
  person,
  onReload,
}: {
  tree: Tree;
  person: PersonDetails;
  onReload: () => Promise<void>;
}) {
  const { t } = useTranslation();
  const navigate = useNavigate();
  const [hasConflict, setHasConflict] = useState(false);
  const version = person.version ?? 0;

  return (
    <PersonForm
      person={person}
      submit={t('persons.edit.submit')}
      onSave={async (form) => {
        const error = await updatePerson(tree.id, person.id, version, form);
        setHasConflict(error === 'errors.version_conflict');
        if (!error) {
          void navigate(`/trees/${tree.id}/persons/${person.id}`, { replace: true });
        }
        return error;
      }}
    >
      {hasConflict && (
        <Conflict treeId={tree.id} itemId={person.id} version={version} onReload={onReload} />
      )}
    </PersonForm>
  );
}

export function EditPerson({
  tree,
  profile,
  onReload,
}: TreePerson & { onReload: () => Promise<void> }) {
  const { t } = useTranslation();
  if (!profile) {
    return <PersonNotFound tree={tree} />;
  }
  const { person } = profile;
  const refusal = personRefusal(tree, person);

  return (
    <>
      <BackLink to={`/trees/${tree.id}/persons/${person.id}`}>{fullName(person)}</BackLink>
      <PageTitle title={t('persons.edit.title')} />
      {refusal ? (
        <div className="mt-6">
          <FormError error={refusal} />
        </div>
      ) : (
        // Me key, versioni i ri i mbush fushat nga e para
        <EditForm key={person.version} tree={tree} person={person} onReload={onReload} />
      )}
    </>
  );
}

export function EditPersonPage() {
  return <LoadPerson>{(data, reload) => <EditPerson {...data} onReload={reload} />}</LoadPerson>;
}
