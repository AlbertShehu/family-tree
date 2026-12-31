import type { TFunction } from 'i18next';
import type { ReactNode } from 'react';
import { useTranslation } from 'react-i18next';
import { Link } from 'react-router';
import { fullName, type Person } from '../lib/persons.ts';

/** "1898 – 1971", ose vetëm viti që njihet. */
function lifeYears(t: TFunction, { birthYear, deathYear }: Person) {
  if (birthYear && deathYear) {
    return t('persons.years.both', { birthYear, deathYear });
  }
  if (birthYear) {
    return t('persons.years.birth', { birthYear });
  }
  return deathYear ? t('persons.years.death', { deathYear }) : null;
}

/** Vitet dhe fushat që dallojnë dy persona me të njëjtin emër. */
const details = (t: TFunction, person: Person) =>
  [
    lifeYears(t, person),
    person.fatherName && t('persons.father', { name: person.fatherName }),
    person.birthLastName && t('persons.bornAs', { name: person.birthLastName }),
    person.llagap && t('persons.llagapIs', { name: person.llagap }),
  ]
    .filter(Boolean)
    .join(' · ');

export interface PersonListItem {
  person: Person;
  /** P.sh. lloji i lidhjes, poshtë emrit. */
  note?: ReactNode;
}

export function PersonList({ treeId, items }: { treeId: string; items: PersonListItem[] }) {
  const { t } = useTranslation();

  return (
    <ul className="mt-3 divide-y divide-stone-200 rounded-lg border border-stone-300 bg-white">
      {items.map(({ person, note }) => {
        const text = details(t, person);
        return (
          <li key={person.id}>
            <Link
              to={`/trees/${treeId}/persons/${person.id}`}
              className="block px-4 py-3 hover:bg-stone-100"
            >
              <p className="font-semibold break-words">{fullName(person)}</p>
              {text && <p className="text-sm break-words text-stone-600">{text}</p>}
              {note && <p className="text-sm text-stone-600">{note}</p>}
            </Link>
          </li>
        );
      })}
    </ul>
  );
}
