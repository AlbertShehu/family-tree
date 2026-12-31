import type { ReactNode } from 'react';
import { useTranslation } from 'react-i18next';
import { Link } from 'react-router';
import { BackLink } from '../components/back-link.tsx';
import { ButtonLink } from '../components/button-link.tsx';
import { LoadPerson } from '../components/load-person.tsx';
import { PageTitle } from '../components/page-title.tsx';
import { PersonList, type PersonListItem } from '../components/person-list.tsx';
import { formatPartialDate } from '../lib/partial-date.ts';
import {
  fullName,
  type LinkedPerson,
  type PersonDetails,
  type PersonProfile,
} from '../lib/persons.ts';
import { personRefusal, restrictRefusal } from '../lib/edit-person.ts';
import type { Relation } from '../lib/relatives.ts';
import { personWarnings } from '../lib/person-warnings.ts';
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

/** Paralajmërime për pronarin. Asnjëra nuk e bllokon ruajtjen (FR-16, FR-26). */
function Warnings({ profile }: { profile: PersonProfile }) {
  const { t } = useTranslation();

  return personWarnings(t, profile, new Date()).map((warning) => (
    <p
      key={warning}
      className="mt-3 rounded-lg border border-amber-400 bg-amber-50 px-4 py-3 text-sm"
    >
      {warning}
    </p>
  ));
}

/** Butonat e pronarit. Një veprim që nuk lejohet nuk shfaqet. */
function PersonActions({ tree, person }: { tree: Tree; person: PersonDetails }) {
  const { t } = useTranslation();
  const path = `/trees/${tree.id}/persons/${person.id}`;

  return (
    <>
      {!personRefusal(tree, person) && (
        <ButtonLink to={`${path}/edit`} variant="secondary">
          {t('persons.edit.open')}
        </ButtonLink>
      )}
      {!restrictRefusal(tree, person) && (
        <ButtonLink to={`${path}/restrict`} variant="secondary">
          {person.restrictedByOwner ? t('persons.unrestrict.open') : t('persons.restrict.open')}
        </ButtonLink>
      )}
    </>
  );
}

function Relatives({
  title,
  empty,
  treeId,
  items,
  add,
}: {
  title: string;
  /** Teksti kur nuk ka askënd. Pa të, seksioni bosh nuk shfaqet. */
  empty?: string;
  treeId: string;
  items: PersonListItem[];
  /** Ku shtohet një i afërm, kur lejohet. */
  add?: { path: string; label: string } | undefined;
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
      {add && (
        <p className="mt-3">
          <Link to={add.path} className="font-medium text-emerald-800 underline">
            {add.label}
          </Link>
        </p>
      )}
    </section>
  );
}

function AllRelatives({ tree, profile }: { tree: Tree; profile: PersonProfile }) {
  const { t } = useTranslation();
  const none = t('persons.relatives.none');
  const treeId = tree.id;
  const path = `/trees/${treeId}/persons/${profile.person.id}`;
  const canChange = !personRefusal(tree, profile.person);

  const add = (relation: Relation) =>
    canChange
      ? { path: `${path}/add/${relation}`, label: t(`persons.addRelative.${relation}`) }
      : undefined;

  const linked = ({ person, linkId, type, certainty }: LinkedPerson): PersonListItem => ({
    person,
    changePath: canChange ? `${path}/links/${linkId}` : undefined,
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
        add={add('parent')}
      />
      <Relatives
        treeId={treeId}
        title={t('persons.relatives.partners')}
        empty={none}
        items={profile.partners.map(({ person, unionId, type }) => ({
          person,
          changePath: canChange ? `${path}/unions/${unionId}` : undefined,
          note: type && t(`persons.unionTypes.${type}`),
        }))}
        add={add('partner')}
      />
      <Relatives
        treeId={treeId}
        title={t('persons.relatives.children')}
        empty={none}
        items={profile.children.map(linked)}
        add={add('child')}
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

/** Faqja kur personi nuk ekziston, është në kosh ose adresa është e gabuar. */
export function PersonNotFound({ tree }: { tree: Tree }) {
  const { t } = useTranslation();

  return (
    <>
      <BackLink to={`/trees/${tree.id}/persons`}>{t('persons.title')}</BackLink>
      <PageTitle title={t('persons.notFound.title')}>{t('persons.notFound.text')}</PageTitle>
    </>
  );
}

export function PersonView({ tree, profile }: { tree: Tree; profile: PersonProfile | null }) {
  const { t } = useTranslation();
  if (!profile) {
    return <PersonNotFound tree={tree} />;
  }

  return (
    <>
      <BackLink to={`/trees/${tree.id}/persons`}>{t('persons.title')}</BackLink>
      <PageTitle title={fullName(profile.person)} />
      <PrivacyNotes person={profile.person} />
      {tree.role === 'OWNER' && <Warnings profile={profile} />}
      <Facts person={profile.person} />
      <PersonActions tree={tree} person={profile.person} />
      <AllRelatives tree={tree} profile={profile} />
    </>
  );
}

export function PersonPage() {
  return <LoadPerson>{(data) => <PersonView {...data} />}</LoadPerson>;
}
