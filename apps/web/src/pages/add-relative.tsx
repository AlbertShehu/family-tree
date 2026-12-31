import { useCallback, useState } from 'react';
import { useTranslation } from 'react-i18next';
import { useNavigate, useParams } from 'react-router';
import { BackLink } from '../components/back-link.tsx';
import { FormError } from '../components/form.tsx';
import { LinkForm } from '../components/link-form.tsx';
import { LoadPerson } from '../components/load-person.tsx';
import { PageTitle } from '../components/page-title.tsx';
import { PersonForm } from '../components/person-form.tsx';
import { PersonSearchBox } from '../components/person-search-box.tsx';
import { PersonSearch } from '../components/person-search.tsx';
import { RetryButton } from '../components/retry-button.tsx';
import { UnionForm } from '../components/union-form.tsx';
import { createPerson, personRefusal } from '../lib/edit-person.ts';
import { fullName, type PersonProfile, readTreePerson, type TreePerson } from '../lib/persons.ts';
import {
  createUnion,
  linkParent,
  type Relation,
  relations,
  suggestedUnion,
} from '../lib/relatives.ts';
import { useLoad } from '../lib/use-load.ts';
import { NotFoundPage } from './not-found.tsx';
import { PersonNotFound } from './person.tsx';

interface Chosen {
  id: string;
  /** Sapo u krijua. Personi mbetet edhe kur lidhja nuk ruhet. */
  isNew: boolean;
}

const linkButton = 'mt-5 min-h-11 text-left font-medium text-emerald-800 underline';

/** Hapi i parë: një person nga trungu, ose një person i ri. */
function ChoosePerson({
  treeId,
  excludedId,
  onChoose,
}: {
  treeId: string;
  excludedId: string;
  onChoose: (chosen: Chosen) => void;
}) {
  const { t } = useTranslation();
  const [isNew, setIsNew] = useState(false);

  return (
    <>
      <button type="button" onClick={() => setIsNew(!isNew)} className={linkButton}>
        {isNew ? t('persons.addRelative.existing') : t('persons.addRelative.new')}
      </button>
      {isNew ? (
        <PersonForm
          submit={t('persons.new.submit')}
          onSave={async (form) => {
            const { data: id, error } = await createPerson(treeId, form);
            if (id) {
              onChoose({ id, isNew: true });
            }
            return error ?? null;
          }}
        />
      ) : (
        <PersonSearchBox>
          {(query) =>
            query && (
              <PersonSearch
                treeId={treeId}
                query={query}
                excludedId={excludedId}
                onSelect={({ id }) => onChoose({ id, isNew: false })}
              />
            )
          }
        </PersonSearchBox>
      )}
    </>
  );
}

/** Hapi i dytë: lloji i lidhjes. Kur ruajtja dështon, provohet përsëri vetëm lidhja. */
function RelationForm({
  treeId,
  profile,
  other,
  relation,
}: {
  treeId: string;
  profile: PersonProfile;
  other: PersonProfile;
  relation: Relation;
}) {
  const { t } = useTranslation();
  const navigate = useNavigate();
  const submit = t('persons.addRelative.submit');
  const finish = () =>
    void navigate(`/trees/${treeId}/persons/${profile.person.id}`, { replace: true });

  if (relation === 'partner') {
    return (
      <UnionForm
        type={null}
        submit={submit}
        onSave={async (form) => {
          const error = await createUnion(treeId, profile.person.id, other.person.id, form);
          if (!error) {
            finish();
          }
          return error;
        }}
      />
    );
  }

  const [parent, child] = relation === 'parent' ? [other, profile] : [profile, other];
  return (
    <LinkForm
      value={{ unionId: suggestedUnion(parent, child) }}
      unions={parent.partners}
      submit={submit}
      onSave={async (form) => {
        const error = await linkParent(treeId, parent.person.id, child.person.id, form);
        if (!error) {
          finish();
        }
        return error;
      }}
    />
  );
}

function ChosenPerson({
  treeId,
  profile,
  relation,
  chosen,
  onChooseAnother,
}: {
  treeId: string;
  profile: PersonProfile;
  relation: Relation;
  chosen: Chosen;
  onChooseAnother: () => void;
}) {
  const { t } = useTranslation();
  const { state, reload } = useLoad(
    useCallback(() => readTreePerson(treeId, chosen.id), [treeId, chosen.id]),
  );
  const other = state.status === 'ready' ? state.data.profile : null;

  return (
    <>
      {state.status === 'loading' && <p className="mt-6 text-stone-600">{t('app.loading')}</p>}
      {state.status === 'failed' && (
        <div className="mt-6 space-y-5">
          <FormError error={state.error} />
          <RetryButton onRetry={reload} />
        </div>
      )}
      {state.status === 'ready' && !other && (
        <div className="mt-6">
          <FormError error="errors.person_not_found" />
        </div>
      )}
      {other && (
        <>
          {chosen.isNew && (
            <p role="status" className="mt-6 font-medium text-emerald-800">
              {t('persons.addRelative.created', { name: fullName(other.person) })}
            </p>
          )}
          <p className="mt-6 text-sm text-stone-600">{t('persons.addRelative.chosen')}</p>
          <p className="font-semibold break-words">{fullName(other.person)}</p>
          <RelationForm treeId={treeId} profile={profile} other={other} relation={relation} />
        </>
      )}
      <button type="button" onClick={onChooseAnother} className={linkButton}>
        {t('persons.addRelative.chooseAnother')}
      </button>
    </>
  );
}

export function AddRelative({ tree, profile, relation }: TreePerson & { relation: Relation }) {
  const { t } = useTranslation();
  const [chosen, setChosen] = useState<Chosen | null>(null);
  if (!profile) {
    return <PersonNotFound tree={tree} />;
  }
  const { person } = profile;
  const refusal = personRefusal(tree, person);

  return (
    <>
      <BackLink to={`/trees/${tree.id}/persons/${person.id}`}>{fullName(person)}</BackLink>
      <PageTitle title={t(`persons.addRelative.${relation}`)}>
        {!refusal && !chosen && t('persons.addRelative.for', { name: fullName(person) })}
      </PageTitle>
      {refusal && (
        <div className="mt-6">
          <FormError error={refusal} />
        </div>
      )}
      {!refusal && !chosen && (
        <ChoosePerson treeId={tree.id} excludedId={person.id} onChoose={setChosen} />
      )}
      {!refusal && chosen && (
        <ChosenPerson
          treeId={tree.id}
          profile={profile}
          relation={relation}
          chosen={chosen}
          onChooseAnother={() => setChosen(null)}
        />
      )}
    </>
  );
}

export function AddRelativePage() {
  const { relation: name } = useParams();
  const relation = relations.find((one) => one === name);

  return relation ? (
    <LoadPerson key={relation}>
      {(data) => <AddRelative {...data} relation={relation} />}
    </LoadPerson>
  ) : (
    <NotFoundPage />
  );
}
