import { Trans, useTranslation } from 'react-i18next';
import { useNavigate } from 'react-router';
import { BackLink } from '../components/back-link.tsx';
import { ConfirmAction } from '../components/confirm-action.tsx';
import { FormError } from '../components/form.tsx';
import { LoadPerson } from '../components/load-person.tsx';
import { PageTitle } from '../components/page-title.tsx';
import { restrictRefusal, setRestricted } from '../lib/edit-person.ts';
import { fullName, type TreePerson } from '../lib/persons.ts';
import { PersonNotFound } from './person.tsx';

/** Ndez ose fik kufizimin (FR-19). Hapja e faqes nuk ndryshon asgjë. */
export function RestrictPerson({ tree, profile }: TreePerson) {
  const { t } = useTranslation();
  const navigate = useNavigate();
  if (!profile) {
    return <PersonNotFound tree={tree} />;
  }

  const { person } = profile;
  const action = person.restrictedByOwner ? 'unrestrict' : 'restrict';
  const refusal = restrictRefusal(tree, person);
  const path = `/trees/${tree.id}/persons/${person.id}`;

  return (
    <>
      <BackLink to={path}>{fullName(person)}</BackLink>
      <PageTitle title={t(`persons.${action}.title`)}>
        {!refusal && (
          <Trans
            i18nKey={`persons.${action}.question`}
            values={{ name: fullName(person) }}
            components={{ strong: <strong className="font-semibold text-stone-900" /> }}
          />
        )}
      </PageTitle>
      {refusal ? (
        <div className="mt-6">
          <FormError error={refusal} />
        </div>
      ) : (
        <ConfirmAction
          label={t(`persons.${action}.submit`)}
          cancelTo={path}
          onConfirm={async () => {
            const error = await setRestricted(tree.id, person.id, !person.restrictedByOwner);
            if (!error) {
              void navigate(path, { replace: true });
            }
            return error;
          }}
        />
      )}
    </>
  );
}

export function RestrictPersonPage() {
  return <LoadPerson>{(data) => <RestrictPerson {...data} />}</LoadPerson>;
}
