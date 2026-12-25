import { useTranslation } from 'react-i18next';
import { EmailRequest } from '../components/email-request.tsx';
import { requestPasswordReset } from '../lib/auth.ts';

export function ForgotPasswordPage() {
  const { t } = useTranslation();

  return (
    <EmailRequest
      title={t('auth.forgotPassword.title')}
      intro={t('auth.forgotPassword.intro')}
      submitLabel={t('auth.forgotPassword.submit')}
      logInText={t('auth.forgotPassword.remembered')}
      sentText="auth.forgotPassword.sent"
      request={requestPasswordReset}
    />
  );
}
