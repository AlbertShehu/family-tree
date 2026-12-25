import { displayNameFormSchema } from '@family-tree/shared';
import { useState } from 'react';
import { useTranslation } from 'react-i18next';
import { Field, FormError, SubmitButton } from '../components/form.tsx';
import { PageTitle } from '../components/page-title.tsx';
import { type Account, updateDisplayName, useAccount } from '../lib/profile.ts';
import { useForm } from '../lib/use-form.ts';

function ProfileDetails({ email, profile, setProfile }: Account) {
  const { t } = useTranslation();
  const [saved, setSaved] = useState(false);
  const { errors, formError, pending, onSubmit } = useForm(
    displayNameFormSchema,
    async ({ displayName }) => {
      const error = await updateDisplayName(displayName);
      if (!error) {
        setProfile({ displayName });
        setSaved(true);
      }
      return error;
    },
  );

  return (
    <div className="mx-auto max-w-sm">
      <PageTitle title={t('profile.mine.title')} />
      <p className="mt-6 font-medium">{t('auth.email')}</p>
      <p className="break-words text-stone-600">{email}</p>
      <form onSubmit={onSubmit} noValidate className="mt-5 space-y-5">
        <FormError error={formError} />
        <Field
          name="displayName"
          autoComplete="name"
          defaultValue={profile.displayName}
          onChange={() => setSaved(false)}
          label={t('profile.displayName')}
          hint={t('profile.displayNameHint')}
          error={errors.displayName}
        />
        <SubmitButton pending={pending}>{t('profile.mine.submit')}</SubmitButton>
      </form>
      <p role="status" className="mt-5 font-medium text-emerald-800">
        {saved && t('profile.mine.saved')}
      </p>
    </div>
  );
}

export function ProfilePage() {
  const account = useAccount();
  return account && <ProfileDetails {...account} />;
}
