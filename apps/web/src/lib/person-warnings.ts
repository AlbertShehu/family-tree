import type { TFunction } from 'i18next';
import type { PartialDate } from './partial-date.ts';
import { fullName, type LinkedPerson, type Person, type PersonProfile } from './persons.ts';

/** "Rreth vitit 1950" mund të jetë deri në 10 vjet gabim, si te app.is_certainly_adult. */
const APPROXIMATE_YEARS = 10;

/** Dita e parë dhe e fundit e mundshme, si numra që krahasohen: 1926-05-14 është 19260514. */
const range = ({ year, month, day, approximate }: PartialDate) => {
  const tolerance = approximate ? APPROXIMATE_YEARS : 0;
  return {
    first: (year - tolerance) * 10_000 + (month ?? 1) * 100 + (day ?? 1),
    last: (year + tolerance) * 10_000 + (month ?? 12) * 100 + (day ?? 31),
  };
};

/** Një njerk ose një birësues mund të jetë më i ri, por jo një prind biologjik. */
const isByBirth = ({ type }: LinkedPerson) => type === 'GENETIC' || type === 'GESTATIONAL';

const isBornTooEarly = (child: Person, parent: Person) =>
  child.birthYear !== null && parent.birthYear !== null && child.birthYear <= parent.birthYear;

/** Paralajmërimet e një profili, për pronarin. */
export function personWarnings(t: TFunction, profile: PersonProfile, today: Date): string[] {
  const { person, parents, children } = profile;
  const { birth, death, lifeStatus, viewerAccess } = person;
  const warnings: string[] = [];

  if (birth && death && range(death).last < range(birth).first) {
    warnings.push(t('persons.warnings.deathBeforeBirth'));
  }

  const pairs = [
    ...parents.filter(isByBirth).map((parent) => ({ child: person, parent: parent.person })),
    ...children.filter(isByBirth).map((child) => ({ child: child.person, parent: person })),
  ];
  for (const { child, parent } of pairs) {
    if (isBornTooEarly(child, parent)) {
      warnings.push(
        t('persons.warnings.childBeforeParent', {
          child: fullName(child),
          parent: fullName(parent),
        }),
      );
    }
  }

  if (birth && lifeStatus !== 'DECEASED' && today.getFullYear() - birth.year > 110) {
    warnings.push(t('persons.warnings.veryOld'));
  }

  // Te një person i kufizuar, shikuesit nuk i shohin prindërit fare
  const isRestricted = person.restrictedByOwner || person.restrictedByOperator;
  if (parents.length > 2 && viewerAccess !== 'FULL' && !isRestricted) {
    warnings.push(t('persons.warnings.manyParents'));
  }

  return warnings;
}
