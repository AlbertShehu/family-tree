import { emailFormSchema } from '@family-tree/shared';
import { useTranslation } from 'react-i18next';
import { useLocation, useNavigate } from 'react-router';
import { CheckEmail, type SentEmail } from '../components/check-email.tsx';
import { Field, FormError, SubmitButton } from '../components/form.tsx';
import { PageTitle } from '../components/page-title.tsx';
import { TextLink } from '../components/text-link.tsx';
import { requestSignUp } from '../lib/auth.ts';
import { useForm } from '../lib/use-form.ts';

function RegisterForm({ onSent }: { onSent: (email: string) => void }) {
  const { t } = useTranslation();
  const { errors, formError, pending, onSubmit } = useForm(emailFormSchema, async ({ email }) => {
    const error = await requestSignUp(email);
    if (!error) {
      onSent(email);
    }
    return error;
  });

  return (
    <div className="mx-auto max-w-sm">
      <PageTitle title={t('auth.register.title')}>{t('auth.register.intro')}</PageTitle>
      <form onSubmit={onSubmit} noValidate className="mt-6 space-y-5">
        <FormError error={formError} />
        <Field
          name="email"
          type="email"
          autoComplete="email"
          label={t('auth.email')}
          error={errors.email}
        />
        <SubmitButton pending={pending}>{t('auth.register.submit')}</SubmitButton>
      </form>
      <TextLink text={t('auth.register.haveAccount')} to="/login">
        {t('auth.register.logIn')}
      </TextLink>
    </div>
  );
}

export function RegisterPage() {
  const navigate = useNavigate();

  // Ruhet te historiku i shfletuesit: mbetet pas rifreskimit, por emaili nuk del te adresa
  const sent = useLocation().state as SentEmail | null;

  if (!sent) {
    return (
      <RegisterForm
        onSent={(email) => void navigate('/register', { state: { email, at: Date.now() } })}
      />
    );
  }

  return (
    <CheckEmail
      sent={sent}
      changeAddressTo="/register"
      onResend={async () => {
        const error = await requestSignUp(sent.email);
        if (!error) {
          void navigate('/register', { replace: true, state: { ...sent, at: Date.now() } });
        }
        return error;
      }}
    />
  );
}
