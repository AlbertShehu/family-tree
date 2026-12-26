import { signInSchema } from '@family-tree/shared';
import { Trans, useTranslation } from 'react-i18next';
import { Link } from 'react-router';
import { useCaptcha } from '../components/captcha.tsx';
import { Field, FormError, SubmitButton } from '../components/form.tsx';
import { PageTitle } from '../components/page-title.tsx';
import { TextLink } from '../components/text-link.tsx';
import { logIn } from '../lib/auth.ts';
import { useForm } from '../lib/use-form.ts';

export function LoginPage() {
  const { t } = useTranslation();
  const { captcha, withCaptcha } = useCaptcha();
  // Pas hyrjes, faqja ndryshon vetë: gjendja bëhet "signedIn"
  const { errors, formError, pending, onSubmit } = useForm(signInSchema, ({ email, password }) =>
    withCaptcha((token) => logIn(email, password, token)),
  );

  return (
    <div className="mx-auto max-w-sm">
      <PageTitle title={t('auth.login.title')} />
      <form onSubmit={onSubmit} noValidate className="mt-6 space-y-5">
        <FormError error={formError}>
          {formError === 'errors.wrong_credentials' && (
            <Trans
              i18nKey="auth.login.unfinished"
              components={{ registerLink: <Link to="/register" className="underline" /> }}
            />
          )}
        </FormError>
        <Field
          name="email"
          type="email"
          autoComplete="username"
          label={t('auth.email')}
          error={errors.email}
        />
        <Field
          name="password"
          type="password"
          autoComplete="current-password"
          label={t('auth.password')}
          error={errors.password}
        />
        {captcha}
        <SubmitButton pending={pending}>{t('auth.login.submit')}</SubmitButton>
      </form>
      <p className="mt-5">
        <Link to="/forgot-password" className="text-emerald-800 underline">
          {t('auth.login.forgotPassword')}
        </Link>
      </p>
      <TextLink text={t('auth.login.noAccount')} to="/register">
        {t('auth.login.createOne')}
      </TextLink>
    </div>
  );
}
