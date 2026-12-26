import { emailFormSchema, type TranslationKey } from '@family-tree/shared';
import { useTranslation } from 'react-i18next';
import { useLocation, useNavigate } from 'react-router';
import { useForm } from '../lib/use-form.ts';
import { useCaptcha } from './captcha.tsx';
import { CheckEmail, type SentEmail } from './check-email.tsx';
import { Field, FormError, SubmitButton } from './form.tsx';
import { PageTitle } from './page-title.tsx';
import { TextLink } from './text-link.tsx';

interface EmailRequestProps {
  title: string;
  intro: string;
  submitLabel: string;
  logInText: string;
  sentText: 'auth.checkEmail.sent' | 'auth.forgotPassword.sent';
  request: (email: string, captchaToken?: string) => Promise<TranslationKey | null>;
}

function EmailForm({
  title,
  intro,
  submitLabel,
  logInText,
  request,
  onSent,
}: Omit<EmailRequestProps, 'sentText'> & { onSent: (email: string) => void }) {
  const { t } = useTranslation();
  const { captcha, withCaptcha } = useCaptcha();
  const { errors, formError, pending, onSubmit } = useForm(emailFormSchema, async ({ email }) => {
    const error = await withCaptcha((token) => request(email, token));
    if (!error) {
      onSent(email);
    }
    return error;
  });

  return (
    <div className="mx-auto max-w-sm">
      <PageTitle title={title}>{intro}</PageTitle>
      <form onSubmit={onSubmit} noValidate className="mt-6 space-y-5">
        <FormError error={formError} />
        <Field
          name="email"
          type="email"
          autoComplete="email"
          label={t('auth.email')}
          error={errors.email}
        />
        {captcha}
        <SubmitButton pending={pending}>{submitLabel}</SubmitButton>
      </form>
      <TextLink text={logInText} to="/login">
        {t('auth.register.logIn')}
      </TextLink>
    </div>
  );
}

/** Kërkon një link me email dhe pastaj tregon "Kontrollo emailin". */
export function EmailRequest({ sentText, ...form }: EmailRequestProps) {
  const navigate = useNavigate();
  const { pathname, state } = useLocation();

  // Ruhet te historiku i shfletuesit: mbetet pas rifreskimit, por emaili nuk del te adresa
  const sent = state as SentEmail | null;

  if (!sent) {
    return (
      <EmailForm
        {...form}
        onSent={(email) => void navigate(pathname, { state: { email, at: Date.now() } })}
      />
    );
  }

  return (
    <CheckEmail
      sent={sent}
      sentText={sentText}
      changeAddressTo={pathname}
      onResend={async (captchaToken) => {
        const error = await form.request(sent.email, captchaToken);
        if (!error) {
          void navigate(pathname, { replace: true, state: { ...sent, at: Date.now() } });
        }
        return error;
      }}
    />
  );
}
