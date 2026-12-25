import { treeSchema } from '@family-tree/shared';
import { useTranslation } from 'react-i18next';
import { useNavigate } from 'react-router';
import { BackLink } from '../components/back-link.tsx';
import { Field, FormError, SubmitButton } from '../components/form.tsx';
import { PageTitle } from '../components/page-title.tsx';
import { createTree } from '../lib/trees.ts';
import { useForm } from '../lib/use-form.ts';

export function NewTreePage() {
  const { t } = useTranslation();
  const navigate = useNavigate();

  // Kufirin e trungjeve e njeh vetëm databaza (P-09). Kur arrihet, ajo kthen owner_limit.
  const { errors, formError, pending, onSubmit } = useForm(treeSchema, async ({ name }) => {
    const { data: id, error } = await createTree(name);
    if (!error) {
      void navigate(`/trees/${id}`, { replace: true });
    }
    return error ?? null;
  });

  return (
    <div className="mx-auto max-w-sm">
      <BackLink to="/">{t('trees.title')}</BackLink>
      <PageTitle title={t('trees.new.title')} />
      <form onSubmit={onSubmit} noValidate className="mt-6 space-y-5">
        <FormError error={formError} />
        <Field
          name="name"
          autoComplete="off"
          label={t('trees.name')}
          hint={t('trees.new.nameHint')}
          error={errors.name}
        />
        <SubmitButton pending={pending}>{t('trees.new.submit')}</SubmitButton>
      </form>
    </div>
  );
}
