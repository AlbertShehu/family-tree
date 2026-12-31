import { type ReactNode, useCallback } from 'react';
import { useTranslation } from 'react-i18next';
import { useParams } from 'react-router';
import { BackLink } from '../components/back-link.tsx';
import { LoadTree } from '../components/load-tree.tsx';
import { PageTitle } from '../components/page-title.tsx';
import { PersonList, type PersonListItem } from '../components/person-list.tsx';
import { formatPartialDate } from '../lib/partial-date.ts';
import {
  fullName,
  type LinkedPerson,
  type PersonDetails,
  type PersonProfile,
  readTreePerson,
  type TreePerson,
} from '../lib/persons.ts';
import type { Tree } from '../lib/trees.ts';

/** Të dhënat e personit. Një fushë bosh nuk shfaqet fare. */
function Facts({ person }: { person: PersonDetails }) {
  const { t } = useTranslation();
  const { birth, death, gender, lifeStatus } = person;

  const facts: [label: string, value: ReactNode][] = [
    [t('persons.fields.birthLastName'), person.birthLastName],
    [t('persons.fields.fatherName'), person.fatherName],
    [t('persons.fields.llagap'), person.llagap],
    [t('persons.fields.nameVariants'), person.nameVariants.join(', ')],
    [t('persons.fields.gender'), gender && t(`persons.genders.${gender}`)],
    [t('persons.fields.lifeStatus'), lifeStatus && t(`persons.lifeStatuses.${lifeStatus}`)],
    [t('persons.fields.birth'), birth && formatPartialDate(t, birth)],
    [t('persons.fields.birthPlace'), person.birthPlace],
    [t('persons.fields.death'), death && formatPartialDate(t, death)],
    [t('persons.fields.biography'), person.biography],
    [t('persons.fields.personalHistory'), person.personalHistory],
    [t('persons.fields.notes'), person.notes],
  ];

  return (
    <dl className="mt-6 space-y-3">
      {facts
        .filter(([, value]) => value)
        .map(([label, value]) => (
          <div key={label}>
            <dt className="text-sm text-stone-600">{label}</dt>
            <dd className="break-words whitespace-pre-line">{value}</dd>
          </div>
        ))}
    </dl>
  );
}

/** Çfarë është e fshehur, dhe për kë. Pronari sheh si i shfaqet personi një shikuesi. */
function PrivacyNotes({ person }: { person: PersonDetails }) {
  const { t } = useTranslation();
  const isRestricted = person.restrictedByOwner || person.restrictedByOperator;
  const viewerAccess = person.viewerAccess && isRestricted ? 'RESTRICTED' : person.viewerAccess;
  const notes = [
    person.restrictedByOwner && t('persons.privacy.restrictedByOwner'),
    person.restrictedByOperator && t('persons.privacy.restrictedByOperator'),
    viewerAccess && t(`persons.privacy.viewerAccess.${viewerAccess}`),
    person.isMasked && t('persons.privacy.masked'),
  ].filter((note) => note !== false && note !== null);

  return notes.map((note) => (
    <p key={note} className="mt-3 rounded-lg bg-stone-200 px-4 py-3 text-sm">
      {note}
    </p>
  ));
}

function Relatives({
  title,
  empty,
  treeId,
  items,
}: {
  title: string;
  /** Teksti kur nuk ka askënd. Pa të, seksioni bosh nuk shfaqet. */
  empty?: string;
  treeId: string;
  items: PersonListItem[];
}) {
  if (items.length === 0 && !empty) {
    return null;
  }
  return (
    <section className="mt-8">
      <h2 className="text-lg font-semibold">{title}</h2>
      {items.length ? (
        <PersonList treeId={treeId} items={items} />
      ) : (
        <p className="mt-2 text-stone-600">{empty}</p>
      )}
    </section>
  );
}

function AllRelatives({ treeId, profile }: { treeId: string; profile: PersonProfile }) {
  const { t } = useTranslation();
  const none = t('persons.relatives.none');

  const linked = ({ person, type, certainty }: LinkedPerson): PersonListItem => ({
    person,
    note:
      type &&
      certainty &&
      t('persons.relatives.link', {
        type: t(`persons.linkTypes.${type}`),
        certainty: t(`persons.certainties.${certainty}`),
      }),
  });
  const plain = (person: PersonListItem['person']) => ({ person });

  return (
    <>
      <Relatives
        treeId={treeId}
        title={t('persons.relatives.parents')}
        empty={profile.person.areParentsHidden ? t('persons.relatives.parentsHidden') : none}
        items={profile.parents.map(linked)}
      />
      <Relatives
        treeId={treeId}
        title={t('persons.relatives.partners')}
        empty={none}
        items={profile.partners.map(({ person, type }) => ({
          person,
          note: type && t(`persons.unionTypes.${type}`),
        }))}
      />
      <Relatives
        treeId={treeId}
        title={t('persons.relatives.children')}
        empty={none}
        items={profile.children.map(linked)}
      />
      <Relatives
        treeId={treeId}
        title={t('persons.relatives.siblings')}
        items={profile.siblings.map(plain)}
      />
      <Relatives
        treeId={treeId}
        title={t('persons.relatives.possibleSiblings')}
        items={profile.possibleSiblings.map(plain)}
      />
    </>
  );
}

export function PersonView({ tree, profile }: { tree: Tree; profile: PersonProfile | null }) {
  const { t } = useTranslation();

  return (
    <>
      <BackLink to={`/trees/${tree.id}/persons`}>{t('persons.title')}</BackLink>
      {profile ? (
        <>
          <PageTitle title={fullName(profile.person)} />
          <PrivacyNotes person={profile.person} />
          <Facts person={profile.person} />
          <AllRelatives treeId={tree.id} profile={profile} />
        </>
      ) : (
        <PageTitle title={t('persons.notFound.title')}>{t('persons.notFound.text')}</PageTitle>
      )}
    </>
  );
}

export function PersonPage() {
  const { personId = '' } = useParams();
  const read = useCallback((treeId: string) => readTreePerson(treeId, personId), [personId]);

  // Me key, një person tjetër nuk shfaqet kurrë me të dhënat e të mëparshmit
  return (
    <LoadTree<TreePerson> key={personId} read={read}>
      {(data) => <PersonView {...data} />}
    </LoadTree>
  );
}
