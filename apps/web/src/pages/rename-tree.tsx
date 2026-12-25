import { treeSchema } from '@family-tree/shared';
import { useTranslation } from 'react-i18next';
import { useNavigate } from 'react-router';
import { BackLink } from '../components/back-link.tsx';
import { Field, FormError, SubmitButton } from '../components/form.tsx';
import { LoadTree } from '../components/load-tree.tsx';
import { PageTitle } from '../components/page-title.tsx';
import { readTree, renameRefusal, renameTree, type Tree } from '../lib/trees.ts';
import { useForm } from '../lib/use-form.ts';

function RenameForm({ tree }: { tree: Tree }) {
  const { t } = useTranslation();
  const navigate = useNavigate();
  const { errors, formError, pending, onSubmit } = useForm(treeSchema, async ({ name }) => {
    const error = await renameTree(tree.id, name);
    if (!error) {
      void navigate(`/trees/${tree.id}`, { replace: true });
    }
    return error;
  });

  return (
    <form onSubmit={onSubmit} noValidate className="space-y-5">
      <FormError error={formError} />
      <Field
        name="name"
        autoComplete="off"
        defaultValue={tree.name}
        label={t('trees.name')}
        hint={t('trees.rename.nameHint')}
        error={errors.name}
      />
      <SubmitButton pending={pending}>{t('trees.rename.submit')}</SubmitButton>
    </form>
  );
}

export function RenameTree({ tree }: { tree: Tree }) {
  const { t } = useTranslation();
  const refusal = renameRefusal(tree);

  return (
    <>
      <BackLink to={`/trees/${tree.id}`}>{tree.name}</BackLink>
      <PageTitle title={t('trees.rename.title')} />
      <div className="mt-6">
        {refusal ? <FormError error={refusal} /> : <RenameForm tree={tree} />}
      </div>
    </>
  );
}

export function RenameTreePage() {
  return <LoadTree read={readTree}>{(tree) => <RenameTree tree={tree} />}</LoadTree>;
}
