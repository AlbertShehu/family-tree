import { setPasswordSchema, type TranslationKey } from '@family-tree/shared';
import { useTranslation } from 'react-i18next';
import { useForm } from '../lib/use-form.ts';
import { Field, FormError, SubmitButton } from './form.tsx';

interface NewPasswordFormProps {
  submitLabel: string;
  onSave: (password: string) => Promise<TranslationKey | null>;
}

export function NewPasswordForm({ submitLabel, onSave }: NewPasswordFormProps) {
  const { t } = useTranslation();
  const { errors, formError, pending, onSubmit } = useForm(setPasswordSchema, ({ password }) =>
    onSave(password),
  );

  return (
    <form onSubmit={onSubmit} noValidate className="mt-6 space-y-5">
      <FormError error={formError} />
      <Field
        name="password"
        type="password"
        autoComplete="new-password"
        label={t('auth.password')}
        hint={t('auth.passwordHint')}
        error={errors.password}
      />
      <Field
        name="passwordConfirmation"
        type="password"
        autoComplete="new-password"
        label={t('auth.passwordConfirmation')}
        error={errors.passwordConfirmation}
      />
      <SubmitButton pending={pending}>{submitLabel}</SubmitButton>
    </form>
  );
}
