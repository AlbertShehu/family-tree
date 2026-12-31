import type { TranslationKey } from '@family-tree/shared';
import { useState } from 'react';
import { useTranslation } from 'react-i18next';
import { useNavigate } from 'react-router';
import { BackLink } from '../components/back-link.tsx';
import { FormError } from '../components/form.tsx';
import { LoadPerson } from '../components/load-person.tsx';
import { PageTitle } from '../components/page-title.tsx';
import { PersonConflict } from '../components/person-conflict.tsx';
import { PersonForm } from '../components/person-form.tsx';
import { personRefusal, updatePerson } from '../lib/edit-person.ts';
import { fullName, type PersonDetails, readTreePerson, type TreePerson } from '../lib/persons.ts';
import type { Tree } from '../lib/trees.ts';
import { PersonNotFound } from './person.tsx';

function EditForm({
  tree,
  person,
  onReload,
}: {
  tree: Tree;
  person: PersonDetails;
  onReload: () => void;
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
        <PersonConflict
          treeId={tree.id}
          personId={person.id}
          version={version}
          onReload={onReload}
        />
      )}
    </PersonForm>
  );
}

export function EditPerson(initial: TreePerson) {
  const { t } = useTranslation();
  const [{ tree, profile }, setData] = useState(initial);
  const [error, setError] = useState<TranslationKey | null>(null);

  if (!profile) {
    return <PersonNotFound tree={tree} />;
  }
  const { person } = profile;
  const refusal = personRefusal(tree, person);

  async function reload() {
    const result = await readTreePerson(tree.id, person.id);
    setError(result.error ?? null);
    if (result.data) {
      setData(result.data);
      window.scrollTo(0, 0);
    }
  }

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
        <EditForm key={person.version} tree={tree} person={person} onReload={() => void reload()} />
      )}
      <div className="mt-5">
        <FormError error={error} />
      </div>
    </>
  );
}

export function EditPersonPage() {
  return <LoadPerson>{(data) => <EditPerson {...data} />}</LoadPerson>;
}
