import { useTranslation } from 'react-i18next';
import { EmailRequest } from '../components/email-request.tsx';
import { requestSignUp } from '../lib/auth.ts';

export function RegisterPage() {
  const { t } = useTranslation();

  return (
    <EmailRequest
      title={t('auth.register.title')}
      intro={t('auth.register.intro')}
      submitLabel={t('auth.register.submit')}
      logInText={t('auth.register.haveAccount')}
      sentText="auth.checkEmail.sent"
      request={requestSignUp}
    />
  );
}
