import { useTranslation } from 'react-i18next';
import { useNavigate } from 'react-router';
import { BackLink } from '../components/back-link.tsx';
import { FormError } from '../components/form.tsx';
import { LoadTree } from '../components/load-tree.tsx';
import { PageTitle } from '../components/page-title.tsx';
import { PersonForm } from '../components/person-form.tsx';
import { createPerson } from '../lib/edit-person.ts';
import { readTree, type Tree, writeRefusal } from '../lib/trees.ts';

export function NewPerson({ tree }: { tree: Tree }) {
  const { t } = useTranslation();
  const navigate = useNavigate();
  const refusal = writeRefusal(tree);

  return (
    <>
      <BackLink to={`/trees/${tree.id}/persons`}>{t('persons.title')}</BackLink>
      <PageTitle title={t('persons.new.title')} />
      {refusal ? (
        <div className="mt-6">
          <FormError error={refusal} />
        </div>
      ) : (
        <PersonForm
          submit={t('persons.new.submit')}
          onSave={async (form) => {
            const { data: id, error } = await createPerson(tree.id, form);
            if (error) {
              return error;
            }
            // Me replace, "Prapa" nuk e hap përsëri formularin e plotësuar
            void navigate(`/trees/${tree.id}/persons/${id}`, { replace: true });
            return null;
          }}
        />
      )}
    </>
  );
}

export function NewPersonPage() {
  return <LoadTree read={readTree}>{(tree) => <NewPerson tree={tree} />}</LoadTree>;
}
