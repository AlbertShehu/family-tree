import { profileSchema } from '@family-tree/shared';
import { useTranslation } from 'react-i18next';
import { AgeConfirmation } from '../components/age-confirmation.tsx';
import { Field, FormError, SubmitButton } from '../components/form.tsx';
import { PageTitle } from '../components/page-title.tsx';
import { completeProfile, useReloadProfile } from '../lib/profile.ts';
import { useForm } from '../lib/use-form.ts';

const readForm = (form: FormData) => ({
  displayName: form.get('displayName'),
  // Zgjedhja e gjuhës shfaqet kur të ketë një përkthim të dytë
  language: 'sq',
  confirmsAge: form.has('confirmsAge'),
});

export function CompleteProfilePage() {
  const { t } = useTranslation();
  const reloadProfile = useReloadProfile();
  const { errors, formError, pending, onSubmit } = useForm(
    profileSchema,
    async (profile) => {
      const error = await completeProfile(profile);
      if (!error) {
        await reloadProfile();
      }
      return error;
    },
    readForm,
  );

  return (
    <div className="mx-auto max-w-sm">
      <PageTitle title={t('profile.complete.title')}>{t('profile.complete.intro')}</PageTitle>
      <form onSubmit={onSubmit} noValidate className="mt-6 space-y-5">
        <FormError error={formError} />
        <Field
          name="displayName"
          autoComplete="name"
          label={t('profile.displayName')}
          hint={t('profile.displayNameHint')}
          error={errors.displayName}
        />
        <AgeConfirmation error={errors.confirmsAge} />
        <SubmitButton pending={pending}>{t('profile.complete.submit')}</SubmitButton>
      </form>
    </div>
  );
}
