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
  /** Ku ndryshohet lidhja me këtë person. */
  changePath?: string | undefined;
}

interface PersonListProps {
  treeId: string;
  items: PersonListItem[];
  /** Pa të, një klikim hap profilin. */
  onSelect?: (person: Person) => void;
}

export function PersonList({ treeId, items, onSelect }: PersonListProps) {
  const { t } = useTranslation();
  const style = 'block min-w-0 flex-1 px-4 py-3 text-left hover:bg-stone-100';

  return (
    <ul className="mt-3 divide-y divide-stone-200 rounded-lg border border-stone-300 bg-white">
      {items.map(({ person, note, changePath }) => {
        const text = details(t, person);
        const content = (
          <>
            <p className="font-semibold break-words">{fullName(person)}</p>
            {text && <p className="text-sm break-words text-stone-600">{text}</p>}
            {note && <p className="text-sm text-stone-600">{note}</p>}
          </>
        );
        return (
          <li key={person.id} className="flex items-stretch">
            {onSelect ? (
              <button type="button" onClick={() => onSelect(person)} className={style}>
                {content}
              </button>
            ) : (
              <Link to={`/trees/${treeId}/persons/${person.id}`} className={style}>
                {content}
              </Link>
            )}
            {changePath && (
              <Link
                to={changePath}
                aria-label={t('persons.relatives.changeFor', { name: fullName(person) })}
                className="flex items-center px-4 text-sm font-medium text-emerald-800 underline"
              >
                {t('persons.relatives.change')}
              </Link>
            )}
          </li>
        );
      })}
    </ul>
  );
}
